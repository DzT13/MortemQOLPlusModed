//! One-card draws into extended hands. Count each visible deck group once
//! per target and discard, even if several subsets make that same hand.
use crate::{
    blinds, hand, jokers,
    snapshot::{Card, Snapshot},
};
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet};

pub fn extended(s: &Snapshot) -> Vec<Value> {
    let mut result = vec![];
    let n = s.hand.len();
    if !s.reshuffled.enabled
        || s.reshuffled.max_discard == 0
        || s.reshuffled.max_played_cards < 6
        || !(6..=10).contains(&n)
        || s.hand.iter().any(|c| c.hidden)
        || s.deck.remaining <= 0.0
        || s.deck.contents.iter().map(|g| g.count).sum::<f64>() != s.deck.remaining
    {
        return result;
    }
    let rules = jokers::rules(s);
    let mut budget = 4096;
    for (i, discard) in s.hand.iter().enumerate() {
        if discard.forced {
            continue;
        }
        let mut counts = BTreeMap::new();
        for group in &s.deck.contents {
            let draw: Card = serde_json::from_value(
                json!({"id":-1,"rank":group.rank,"suit":group.suit,"enh":group.enh}),
            )
            .unwrap();
            let mut hits = BTreeSet::new();
            for mask in 0..(1usize << n) {
                let size = mask.count_ones() as usize + 1;
                if mask & (1 << i) != 0
                    || !(6..=s.reshuffled.max_played_cards.min(7)).contains(&size)
                {
                    continue;
                }
                if budget == 0 {
                    return result;
                }
                budget -= 1;
                let mut refs = vec![];
                for (j, card) in s.hand.iter().enumerate() {
                    if mask & (1 << j) != 0 {
                        refs.push(card);
                    }
                }
                refs.push(&draw);
                let name = hand::detect(&refs, &rules).name;
                if matches!(
                    name,
                    "Three Pair"
                        | "Fuller House"
                        | "Fullest House"
                        | "Straighter"
                        | "Straightest"
                        | "Six of a Kind"
                        | "Flush Six"
                        | "Seven of a Kind"
                        | "Flush Seven"
                ) && !blinds::debuffs_hand(s, name, size)
                    && s.levels.contains_key(name)
                {
                    hits.insert(name);
                }
            }
            for name in hits {
                *counts.entry(name).or_insert(0.0) += group.count;
            }
        }
        for (name, outs) in counts {
            result.push(json!({"cards":[discard.id],"target_hand":name,"target_label":name,
                "outs":outs,"draw_count":1,"probability":outs/s.deck.remaining}));
        }
    }
    result
}
