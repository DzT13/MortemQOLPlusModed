//! Counterfactual CardArea:emplace views. Only an object actually selected
//! for play uses its entry view. Held cards always come from the snapshot.
use crate::{
    blinds, jokers,
    snapshot::{Card, Snapshot},
};
use serde_json::{json, Value};
use std::ops::Deref;

/// Changes to the full-deck counters between submission and evaluation.
/// A card can change these without belonging to the scoring subset.
#[derive(Clone, Copy, Default)]
pub(crate) struct TallyChange {
    pub steel: f64,
    pub stone: f64,
    pub enhanced: f64,
}

pub(crate) struct Entry<'a> {
    pub rules: crate::hand::Rules,
    pub initial: Vec<crate::score::JState>,
    visible: &'a Snapshot,
    converted: Vec<Option<Card>>,
}

impl Deref for Entry<'_> {
    type Target = Snapshot;
    fn deref(&self) -> &Snapshot {
        self.visible
    }
}

impl<'a> Entry<'a> {
    pub fn new(s: &'a Snapshot) -> Self {
        let mut view = Self {
            visible: s,
            rules: jokers::rules(s),
            initial: jokers::initial_state(s),
            converted: Vec::new(),
        };
        if view.active() {
            view.converted = s.hand.iter().map(|card| view.convert(card)).collect();
        }
        view
    }

    fn active(&self) -> bool {
        let r = &self.reshuffled.runtime;
        // Through d96 the snapshot used glass_jokers for brs_everything_glass.
        self.reshuffled.enabled
            && r["everything_glass"].as_bool().unwrap_or(r["glass_jokers"] == true)
            && r["glass_center"] != false
    }

    // secret_deck_mechanics.lua:587-605 calls set_ability(non-initial).
    // The Steel lock protects filled slots, Secured also protects empty ones.
    fn convert(&self, card: &Card) -> Option<Card> {
        let runtime = &self.reshuffled.runtime;
        if !self.active()
            || card.hidden
            || card.entry_blocked
            || card.has_enh("m_glass")
            || (card.secured && runtime["secured_bypass"] != true)
            || (runtime["lock"] == true && card.enh.is_some())
        {
            return None;
        }
        let mut next = card.clone();
        next.replace_primary(Some("m_glass".into()));
        next.enhancement_data = Value::Null;
        next.debuff = blinds::debuffs_after_ability_change(self, &next, &self.rules);
        Some(next)
    }

    pub fn played(&self, i: usize) -> &Card {
        self.converted.get(i).and_then(Option::as_ref).unwrap_or(&self.hand[i])
    }

    pub fn tally_change(&self, play: &[usize]) -> TallyChange {
        let mut delta = TallyChange::default();
        if self.converted.is_empty() {
            return delta;
        }
        // Steamodded fixes.toml checks effective enhancements for all three
        // counters. Only selected objects with a changed primary contribute.
        for &i in play {
            if let Some(after) = &self.converted[i] {
                let before = &self.hand[i];
                for (key, count) in [("m_steel", &mut delta.steel), ("m_stone", &mut delta.stone)] {
                    if before.has_enh(key) && !after.has_enh(key) {
                        *count -= 1.;
                    }
                }
                if before.enh.is_none() && before.extras().next().is_none() {
                    delta.enhanced += 1.;
                }
            }
        }
        delta
    }

    pub fn draws(&self) -> Vec<Card> {
        self.deck
            .contents
            .iter()
            .map(|g| {
                let c: Card = serde_json::from_value(json!({"id":-1,"rank":g.rank,"suit":g.suit,
                "enh":g.enh,"secured":g.secured}))
                .unwrap();
                self.convert(&c).unwrap_or(c)
            })
            .collect()
    }

    pub fn describe(c: &Card) -> Value {
        if c.hidden {
            json!({"id":c.id,"hidden":true})
        } else {
            json!({"id":c.id,"enh":c.enh,"debuff":c.debuff,"extra":c.extras().collect::<Vec<_>>()})
        }
    }
}
