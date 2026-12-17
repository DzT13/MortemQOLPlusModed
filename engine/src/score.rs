//! Scores one play. This follows G.FUNCS.evaluate_play and SMODS.score_card without touching
//! any game state.
use crate::blinds;
use crate::hand::{self, Detected, Rules};
use crate::jokers;
use crate::snapshot::{self, Card, Snapshot};
use serde::Deserialize;
use serde_json::{json, Value};
use std::borrow::Cow;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Mode {
    /// No chance effect fires.
    Floor,
    /// Each chance effect is replaced by its mean.
    Expected,
    /// Every chance effect fires at its highest.
    Ceiling,
}

fn collected_poly(current: f64, g: f64, power: f64, ordinary: f64) -> f64 {
    let delta = if g > 0.0 { g.powf(power) - g } else { 0.0 };
    if delta == 0.0 {
        current * ordinary
    } else {
        current + delta
    }
}

/// How chance effects resolve during an evaluation.
pub trait Chance {
    /// The weight of an effect that fires with probability `p`.
    fn weight(&mut self, p: f64) -> f64;
    /// A value from a random range.
    fn pick(&mut self, min: f64, max: f64) -> f64;
    /// Whether any chance effect was met.
    fn used(&self) -> bool;

    /// Applies one legal Wild subset selected by the branch index.
    /// Other Chance implementations may leave this unsupported.
    fn reshuffled_wild_card(&mut self, _chips: &mut f64, _mult: &mut f64, _dollars: &mut f64) {}

    /// Whether a Reshuffled Wild Card effect actually ran in this evaluation.
    fn reshuffled_wild_card_used(&self) -> bool {
        false
    }

    /// SMODS collects an eval's effects before applying any of them. The
    /// collection-time global and the later accumulator can differ.
    fn reshuffled_polychrome(&mut self, mult: &mut f64, g: f64, power: f64, ordinary: f64) {
        *mult = collected_poly(*mult, g, power, ordinary);
    }

    fn reshuffled_polychrome_used(&self) -> bool {
        false
    }
}

/// Resolves chance by the floor, expected or ceiling rule.
pub struct ModeChance {
    mode: Mode,
    used: bool,
    wild_calls: u32,
    choices: &'static [u8],
    branch: u64,
    reshuffled_polychrome_used: bool,
}

impl ModeChance {
    pub fn new(mode: Mode) -> Self {
        ModeChance {
            mode,
            used: false,
            wild_calls: 0,
            choices: &[1, 2, 4, 8],
            branch: 0,
            reshuffled_polychrome_used: false,
        }
    }
}

impl Chance for ModeChance {
    fn weight(&mut self, p: f64) -> f64 {
        self.used = true;
        match self.mode {
            Mode::Floor => 0.0,
            Mode::Expected => p,
            Mode::Ceiling => 1.0,
        }
    }

    fn pick(&mut self, min: f64, max: f64) -> f64 {
        self.used = true;
        match self.mode {
            Mode::Floor => min,
            Mode::Expected => (min + max) / 2.0,
            Mode::Ceiling => max,
        }
    }

    fn used(&self) -> bool {
        self.used || self.wild_calls > 0
    }

    fn reshuffled_wild_card(&mut self, chips: &mut f64, mult: &mut f64, dollars: &mut f64) {
        self.wild_calls += 1;
        let radix = self.choices.len() as u64;
        let mask = self.choices[(self.branch % radix) as usize];
        self.branch /= radix;
        if mask & 1 != 0 {
            *mult += 10.0;
        }
        if mask & 2 != 0 {
            *mult *= 2.5;
        }
        if mask & 4 != 0 {
            *chips += 50.0;
        }
        if mask & 8 != 0 {
            *dollars += 3.0;
        }
    }

    fn reshuffled_wild_card_used(&self) -> bool {
        self.wild_calls > 0
    }

    fn reshuffled_polychrome(&mut self, mult: &mut f64, g: f64, power: f64, ordinary: f64) {
        self.used = true;
        self.reshuffled_polychrome_used = true;
        let modeled = collected_poly(*mult, g, power, ordinary);
        // Preserve the legacy probe's two counterfactuals for diagnostics.
        // Neither extremum is certified or assigned probability mass.
        *mult = match self.mode {
            Mode::Expected => modeled,
            Mode::Floor => {
                modeled.min(*mult * ordinary).min(collected_poly(*mult, *mult, power, ordinary))
            }
            Mode::Ceiling => {
                modeled.max(*mult * ordinary).max(collected_poly(*mult, *mult, power, ordinary))
            }
        };
    }

    fn reshuffled_polychrome_used(&self) -> bool {
        self.reshuffled_polychrome_used
    }
}

/// The score and money of one evaluation. Money is the change from the balance at play time.
#[derive(Debug, Clone, Copy, Default)]
pub struct Expected {
    pub score: f64,
    pub money: f64,
}

/// Joker values that can change during a hand.
#[derive(Debug, Clone, Copy, Default)]
pub struct JState {
    pub mult: f64,
    pub x_mult: f64,
    pub chips: f64,
}

pub struct ScoreCtx<'a> {
    pub s: &'a Snapshot,
    pub chance: &'a mut dyn Chance,
    pub order: &'a [usize],
    pub dispatch: &'a [jokers::Dispatch],
    pub played: Vec<Cow<'a, Card>>,
    pub held: Vec<Cow<'a, Card>>,
    pub det: &'a Detected,
    pub rules: Rules,
    pub chips: f64,
    pub mult: f64,
    pub level_chips: f64,
    pub level_mult: f64,
    pub dollars: f64,
    // Wild returns a delayed dollars effect without adding to dollar_buffer.
    deferred_wild_dollars: f64,
    pub hands_left: f64,
    pub blind_triggered: bool,
    pub oops: f64,
    pub jstate: Vec<JState>,
    pub perma_add: Vec<f64>,
    /// Playing cards added during this hand, such as DNA's copy.
    pub cards_added: f64,
    pub(crate) tally: crate::entry::TallyChange,
}

impl ScoreCtx<'_> {
    /// Probability of a `1 in denominator` effect, after Oops! All 6s.
    pub fn prob(&self, denominator: f64) -> f64 {
        if denominator <= 0.0 {
            return 1.0;
        }
        (self.oops / denominator).min(1.0)
    }

    /// Weight of an effect that fires with probability `p` in the current mode.
    pub fn weight(&mut self, p: f64) -> f64 {
        if p >= 1.0 {
            return 1.0;
        }
        if p <= 0.0 {
            return 0.0;
        }
        self.chance.weight(p)
    }

    pub fn x_mult(&mut self, x: f64) {
        self.mult *= x;
    }

    /// Reshuffled adds effects that multiply Chips independently of Mult.
    pub fn x_chips(&mut self, x: f64) {
        self.chips *= x;
    }

    pub fn chance_mult(&mut self, p: f64, amount: f64) {
        self.mult += amount * self.weight(p);
    }

    pub fn chance_x_mult(&mut self, p: f64, x: f64) {
        let w = self.weight(p);
        self.mult *= 1.0 + (x - 1.0) * w;
    }

    pub fn chance_dollars(&mut self, p: f64, amount: f64) {
        self.dollars += amount * self.weight(p);
    }

    pub fn reshuffled_wild_card(&mut self) {
        let chance = &mut self.chance;
        let chips = &mut self.chips;
        let mult = &mut self.mult;
        let dollars = &mut self.deferred_wild_dollars;
        chance.reshuffled_wild_card(chips, mult, dollars);
    }

    pub fn reshuffled_polychrome(&mut self, g: f64, power: f64, ordinary: f64) {
        self.chance.reshuffled_polychrome(&mut self.mult, g, power, ordinary);
    }
}

#[derive(Debug, Clone)]
pub struct Scored {
    pub hand: String,
    /// Card ids that score.
    pub scored: Vec<i64>,
    pub floor: f64,
    pub expected: f64,
    pub ceiling: f64,
    pub legal: bool,
    pub has_chance: bool,
    pub approximate: Vec<String>,
    pub money_floor: f64,
    pub money_expected: f64,
    pub money_ceiling: f64,
    pub wild_outcomes: Vec<Expected>,
    pub wild_probabilities: Vec<f64>,
}

/// Numbers that JSON cannot represent cross the boundary as "naneinf".
pub fn to_json_number(x: f64) -> Value {
    if x.is_finite() {
        json!(x)
    } else {
        json!("naneinf")
    }
}

impl Scored {
    pub fn score_uncertain(&self) -> bool {
        self.approximate.iter().any(|t| t != "reshuffled_infected_dissolve_money")
    }
    pub fn confidence(&self) -> Value {
        // A complete Wild distribution can still bound one dimension when
        // a callback only affects the other. Never certify sampled paths.
        let unknown = |money: bool| {
            self.approximate.iter().any(|tag| match tag.as_str() {
                "reshuffled_wild_card" => self.wild_probabilities.is_empty(),
                "reshuffled_infected_dissolve_money" => money,
                "reshuffled_polychrome_runtime_mult" | "unknown_secured_vampire_count" => !money,
                _ => true,
            })
        };
        let classify = |unknown: bool, lo: f64, hi: f64| {
            if unknown || !lo.is_finite() || !hi.is_finite() {
                "unsupported"
            } else if lo != hi {
                "estimate"
            } else {
                "deterministic"
            }
        };
        let legality_unknown = self.approximate.iter().any(|t| {
            t.contains("hidden")
                || t.contains("enhancement")
                || (t.starts_with("unknown_") && t != "unknown_secured_vampire_count")
        });
        json!({"score":classify(unknown(false),self.floor,self.ceiling),
            "money":classify(unknown(true),self.money_floor,self.money_ceiling),
            "legality":if legality_unknown {"unsupported"} else {"deterministic"},
            "transitions":"unsupported"})
    }

    pub fn to_json(&self) -> Value {
        json!({
            "wild_outcomes": self.wild_outcomes.iter().map(|v| json!([to_json_number(v.score),to_json_number(v.money)])).collect::<Vec<_>>(),
            "wild_probabilities":self.wild_probabilities,
            "wild_model":if !self.wild_probabilities.is_empty() { "independent_evaluations" }
                else if !self.wild_outcomes.is_empty() { "sampled" }
                else { "no_joint_distribution" },
            "confidence":self.confidence(),
            "engine_version":env!("CARGO_PKG_VERSION"),
            "hand": self.hand,
            "scored": self.scored,
            "floor": to_json_number(self.floor),
            "expected": to_json_number(self.expected),
            "ceiling": to_json_number(self.ceiling),
            "legal": self.legal,
            "has_chance": self.has_chance,
            "approximate": self.approximate,
            "money_floor": to_json_number(self.money_floor),
            "money_expected": to_json_number(self.money_expected),
            "money_ceiling": to_json_number(self.money_ceiling),
        })
    }
}

const KNOWN_ENHANCEMENTS: [&str; 8] =
    ["m_bonus", "m_mult", "m_wild", "m_glass", "m_steel", "m_stone", "m_gold", "m_lucky"];
const KNOWN_EDITIONS: [&str; 4] = ["e_foil", "e_holo", "e_polychrome", "e_negative"];
const KNOWN_SEALS: [&str; 4] = ["Red", "Blue", "Gold", "Purple"];

fn push_unique(tags: &mut Vec<String>, tag: String) {
    if !tags.contains(&tag) {
        tags.push(tag);
    }
}

/// The reasons a snapshot's results cannot be exact.
pub fn approximate_tags(s: &Snapshot, scored_wild: Option<bool>) -> Vec<String> {
    let mut tags = Vec::new();
    for card in &s.hand {
        if card.hidden {
            push_unique(&mut tags, "hidden_card".to_string());
        }
        if card.extra_enhancement
            || card.enhancement_cache_missing
            || card.enhancements.iter().any(|key| Some(key) != card.enh.as_ref())
        {
            push_unique(&mut tags, "reshuffled_extra_enhancement".to_string());
        }
        if let Some(e) = card.enh.as_deref().filter(|e| !KNOWN_ENHANCEMENTS.contains(e)) {
            push_unique(&mut tags, format!("unknown_enhancement:{e}"));
        }
        if let Some(e) = card.ed.as_deref().filter(|e| !KNOWN_EDITIONS.contains(e)) {
            push_unique(&mut tags, format!("unknown_edition:{e}"));
        }
        if let Some(e) = card.seal.as_deref().filter(|e| !KNOWN_SEALS.contains(e)) {
            push_unique(&mut tags, format!("unknown_seal:{e}"));
        }
    }
    for joker in &s.jokers {
        if joker.hidden {
            push_unique(&mut tags, "hidden_joker".to_string());
        } else if let Some(key) = joker.key.as_deref().filter(|k| !jokers::is_known(k)) {
            push_unique(&mut tags, format!("unknown_joker:{key}"));
        }
    }
    if !s.blind.disabled && s.blind.key == "bl_hook" {
        push_unique(&mut tags, "hook".to_string());
    }
    if s.lobby {
        push_unique(&mut tags, "lobby".to_string());
    }
    if s.reshuffled.enabled {
        if let Some(version) = s.reshuffled.runtime["version"].as_str() {
            if version != "0.3.2" {
                push_unique(&mut tags, format!("unknown_reshuffled_version:{version}"));
            }
        }
        if s.hand.iter().any(|c| c.secured && c.enh.is_some())
            && s.jokers.iter().any(|j| j.is("j_vampire") && !j.debuff)
        {
            push_unique(&mut tags, "unknown_secured_vampire_count".into());
        }
        let wild_is_scored = scored_wild
            .unwrap_or_else(|| s.hand.iter().any(|card| card.has_enh("m_wild") && !card.debuff));
        if wild_is_scored {
            // Reshuffled's Wild Card rolls a per-card bonus; its seed is not in the snapshot.
            push_unique(&mut tags, "reshuffled_wild_card".to_string());
        }
        if s.jokers
            .iter()
            .any(|joker| !joker.debuff && !joker.hidden && joker.stake.as_deref() == Some("gold"))
        {
            push_unique(&mut tags, "reshuffled_gold_sticker".to_string());
        }
    }
    tags
}

fn chip_value(card: &Card) -> f64 {
    match hand::rank_of(card) {
        Some(14) => 11.0,
        Some(11..=13) => 10.0,
        Some(r) => r as f64,
        None => 0.0,
    }
}

/// Base chips a played card gives, from Card:get_chip_bonus.
fn card_chips(card: &Card, s: &Snapshot) -> f64 {
    let bonus = card.perma.bonus;
    match card.enh.as_deref() {
        Some("m_stone") if s.reshuffled.enabled => bonus + s.reshuffled.effects.stone_flat,
        Some("m_stone") => 50.0 + bonus,
        Some("m_bonus") if s.reshuffled.enabled => {
            chip_value(card)
                + card.enhancement_data["bonus"].as_f64().unwrap_or(30.0)
                    * s.reshuffled.effects.bonus_card
                + bonus
        }
        Some("m_bonus") => chip_value(card) + 30.0 + bonus,
        _ => chip_value(card) + bonus,
    }
}

fn apply_edition(ctx: &mut ScoreCtx, card: &Card, collected: f64) {
    let ed = card.ed.as_deref();
    let ordinary = card.edition_x_mult.unwrap_or(1.5);
    let enabled = ctx.s.reshuffled.enabled;
    let foil_xchips = ctx.s.reshuffled.effects.edition_foil_xchips;
    let holo_xmult = ctx.s.reshuffled.effects.edition_holo_xmult;
    let poly_emult = ctx.s.reshuffled.effects.edition_poly_emult;
    match ed {
        Some("e_foil") => {
            if enabled {
                if let Some(x) = foil_xchips {
                    ctx.x_chips(x);
                } else {
                    ctx.chips += 50.0;
                }
            } else {
                ctx.chips += 50.0;
            }
        }
        Some("e_holo") => {
            if enabled {
                if let Some(x) = holo_xmult {
                    ctx.x_mult(x);
                } else {
                    ctx.mult += 10.0;
                }
            } else {
                ctx.mult += 10.0;
            }
        }
        Some("e_polychrome") => {
            if enabled {
                if let Some(power) = poly_emult {
                    ctx.reshuffled_polychrome(collected, power, ordinary);
                } else {
                    ctx.mult *= ordinary;
                }
            } else {
                ctx.mult *= ordinary;
            }
        }
        _ => {}
    }
}

fn reshuffled_enhancement_repetitions(ctx: &ScoreCtx, card: &Card) -> u32 {
    if !ctx.s.reshuffled.enabled {
        return 0;
    }
    let flags = &ctx.s.reshuffled.effects;
    let repeat = |key| match key {
        Some("m_bonus") => flags.retrigger_bonus,
        Some("m_mult") => flags.retrigger_mult,
        Some("m_stone") => flags.retrigger_stone,
        Some("m_glass") => flags.retrigger_glass,
        Some("m_steel") => flags.retrigger_steel,
        Some("m_lucky") => flags.retrigger_lucky,
        _ => false,
    };
    u32::from(repeat(card.enh.as_deref()))
        + card.extras().filter(|&key| repeat(Some(key))).count() as u32
}

// Glass shatters through Card:shatter(), not Card:start_dissolve().
// Reshuffled's destroy_dollars hook pays only for playing-card dissolves,
// so hand scoring must not invent a payout when Glass shatters.

fn apply_enhancement(ctx: &mut ScoreCtx, i: usize, card: &Card, key: Option<&str>) -> f64 {
    let mut lucky_p = 0.0;
    let extra = key != card.enh.as_deref();
    let flags = &ctx.s.reshuffled.effects;
    // win_bonus_effects.lua overrides get_chip_bonus, including for a
    // temporary quantum center. Vanilla SMODS only adds its own bonus.
    if extra && ctx.s.reshuffled.enabled {
        ctx.chips += card.perma.bonus
            + ctx.perma_add[i]
            + if key == Some("m_stone") {
                flags.stone_flat
            } else if card.nominal > 0. {
                card.nominal
            } else {
                match card.rank {
                    14 => 11.,
                    n => n.clamp(0, 10) as f64,
                }
            };
    }
    match key {
        Some("m_bonus") if extra => {
            ctx.chips += 30. * if ctx.s.reshuffled.enabled { flags.bonus_card } else { 1. }
        }
        Some("m_stone") if extra && !ctx.s.reshuffled.enabled => ctx.chips += 50.,
        Some("m_mult") if ctx.s.reshuffled.enabled => {
            ctx.mult +=
                (if extra { 4. } else { card.enhancement_data["mult"].as_f64().unwrap_or(4.0) })
                    * ctx.s.reshuffled.effects.mult_card;
        }
        Some("m_mult") => ctx.mult += 4.0,
        Some("m_lucky") => {
            let lucky_twice = ctx.s.reshuffled.enabled && ctx.s.reshuffled.effects.lucky_twice;
            let (p_mult, p_money) = (
                ctx.prob(if lucky_twice { 2.5 } else { 5.0 }),
                ctx.prob(if lucky_twice { 7.5 } else { 15.0 }),
            );
            ctx.chance_mult(p_mult, 20.0);
            lucky_p = 1.0 - (1.0 - p_mult) * (1.0 - p_money);
            ctx.chance_dollars(p_money, 20.0);
        }
        Some("m_glass") if ctx.s.reshuffled.enabled => {
            ctx.x_mult(ctx.s.reshuffled.effects.glass_xmult);
        }
        Some("m_glass") => ctx.x_mult(2.0),
        Some("m_steel")
            if ctx.s.reshuffled.enabled && ctx.s.reshuffled.effects.steel_when_played =>
        {
            ctx.x_mult(ctx.s.reshuffled.effects.steel_xmult);
        }
        Some("m_stone") if ctx.s.reshuffled.enabled => {
            ctx.x_chips(
                ctx.s.reshuffled.effects.stone_card
                    * (1.0 + if extra { 0. } else { card.perma.x_chips }),
            );
        }
        Some("m_wild") if ctx.s.reshuffled.enabled => ctx.reshuffled_wild_card(),
        _ => {}
    }
    lucky_p
}

fn score_played_card(ctx: &mut ScoreCtx, i: usize) {
    let card = ctx.played[i].clone();
    if card.debuff {
        ctx.blind_triggered = true;
        return;
    }
    let reps = 1
        + u32::from(card.is_seal("Red"))
        + reshuffled_enhancement_repetitions(ctx, &card)
        + jokers::card_repetitions(ctx, i);
    for _ in 0..reps {
        let collected = ctx.mult;
        ctx.chips += card_chips(&card, ctx.s) + ctx.perma_add[i];
        ctx.mult += card.perma.mult;
        let mut lucky_p = apply_enhancement(ctx, i, &card, card.enh.as_deref());
        if card.perma.x_mult != 1.0 && card.perma.x_mult > 0.0 {
            ctx.x_mult(card.perma.x_mult);
        }
        if card.is_seal("Gold") {
            ctx.dollars += 3.0;
        }
        apply_edition(ctx, &card, collected);
        // Each extra is a separate eval after the primary effects, with
        // neither edition nor seal replayed (SMODS better_calc.toml).
        for key in card.extras() {
            lucky_p += apply_enhancement(ctx, i, &card, Some(key));
        }
        jokers::per_card(ctx, i, &card, lucky_p);
    }
}

fn score_held_card(ctx: &mut ScoreCtx, i: usize, effects: &jokers::HeldEffects) {
    if ctx.held[i].debuff || ctx.held[i].hidden {
        return;
    }
    let steel = ctx.held[i].has_enh("m_steel");
    let reps = 1 + u32::from(ctx.held[i].is_seal("Red")) + effects.repetitions;
    for _ in 0..reps {
        if steel {
            let x =
                if ctx.s.reshuffled.enabled { ctx.s.reshuffled.effects.steel_xmult } else { 1.5 };
            ctx.x_mult(x);
        }
        if effects.individual {
            jokers::held_card(ctx, i);
        }
    }
}

fn observatory(ctx: &mut ScoreCtx) {
    if !ctx.s.vouchers.iter().any(|v| v == "v_observatory") {
        return;
    }
    let count =
        ctx.s.consumables.iter().filter(|c| planet_hand(&c.key) == Some(ctx.det.name)).count();
    for _ in 0..count {
        ctx.x_mult(1.5);
    }
}

fn planet_hand(key: &str) -> Option<&'static str> {
    Some(match key {
        "c_pluto" => "High Card",
        "c_mercury" => "Pair",
        "c_uranus" => "Two Pair",
        "c_venus" => "Three of a Kind",
        "c_saturn" => "Straight",
        "c_jupiter" => "Flush",
        "c_earth" => "Full House",
        "c_mars" => "Four of a Kind",
        "c_neptune" => "Straight Flush",
        "c_planet_x" => "Five of a Kind",
        "c_ceres" => "Flush House",
        "c_eris" => "Flush Five",
        "c_brs_ganymede" => "Three Pair",
        "c_brs_phobos" => "Fuller House",
        "c_brs_europa" => "Fullest House",
        "c_brs_io" => "Six of a Kind",
        "c_brs_titan" => "Straighter",
        "c_brs_hyperion" => "Seven of a Kind",
        "c_brs_vulcan" => "Flush Six",
        "c_brs_nibiru" => "Flush Seven",
        "c_brs_tyche" => "Straightest",
        _ => return None,
    })
}

/// Immutable for all chance branches of one play in one Joker order.
/// Every branch still gets private mutable state for before/individual effects.
struct Evaluation<'a> {
    s: &'a crate::entry::Entry<'a>,
    play: &'a [usize],
    order: &'a [usize],
    det: &'a Detected,
    rules: Rules,
    dispatch: Vec<jokers::Dispatch>,
    held_effects: jokers::HeldEffects,
    tally: crate::entry::TallyChange,
    oops: f64,
}

impl<'a> Evaluation<'a> {
    fn new(
        s: &'a crate::entry::Entry<'a>,
        play: &'a [usize],
        order: &'a [usize],
        det: &'a Detected,
        rules: Rules,
    ) -> Self {
        let oops = s.jokers.iter().filter(|j| j.is("j_oops") && !j.debuff).count();
        let dispatch = jokers::dispatch(s, order);
        Self {
            s,
            play,
            order,
            det,
            rules,
            held_effects: jokers::held_effects(s, &dispatch),
            dispatch,
            tally: s.tally_change(play),
            oops: 2f64.powi(oops as i32),
        }
    }

    fn run(&self, chance: &mut dyn Chance, level_ups: u32) -> Expected {
        let Self { s, play, order, det, rules, .. } = *self;
        let played: Vec<Cow<Card>> = play.iter().map(|&i| Cow::Borrowed(s.played(i))).collect();
        let held: Vec<Cow<Card>> = s
            .hand
            .iter()
            .enumerate()
            .filter(|(i, _)| !play.contains(i))
            .map(|(_, c)| Cow::Borrowed(c))
            .collect();
        let level = s.levels.get(det.name);
        let (mut lvl_chips, mut lvl_mult) = level.map_or((0.0, 1.0), |l| (l.chips, l.mult));
        let (l_chips, l_mult) = level.map_or((0.0, 0.0), |l| (l.l_chips, l.l_mult));
        let mut blind_triggered = false;
        if level.is_some_and(|l| blinds::arm_lowers(s, l.level)) {
            lvl_chips = (lvl_chips - l_chips).max(0.0);
            lvl_mult = (lvl_mult - l_mult).max(1.0);
            blind_triggered = true;
        }
        let mut dollars = s.round.dollars;
        if blinds::ox_takes_money(s, det.name) {
            dollars = 0.0;
            blind_triggered = true;
        }
        dollars -= blinds::tooth_cost(s, play.len());
        let mut ctx = ScoreCtx {
            dispatch: &self.dispatch,
            s,
            chance,
            order,
            perma_add: vec![0.0; played.len()],
            played,
            held,
            det,
            rules,
            chips: 0.0,
            mult: 0.0,
            level_chips: lvl_chips + l_chips * level_ups as f64,
            level_mult: lvl_mult + l_mult * level_ups as f64,
            dollars,
            deferred_wild_dollars: 0.0,
            hands_left: s.round.hands_left - 1.0,
            blind_triggered,
            oops: self.oops,
            jstate: s.initial.clone(),
            cards_added: 0.0,
            tally: self.tally,
        };

        jokers::before(&mut ctx);
        ctx.chips = ctx.level_chips;
        ctx.mult = ctx.level_mult;
        if blinds::flint_active(s) {
            ctx.mult = (ctx.mult * 0.5 + 0.5).floor().max(1.0);
            ctx.chips = (ctx.chips * 0.5 + 0.5).floor().max(0.0);
            ctx.blind_triggered = true;
        }
        if s.reshuffled.enabled {
            if s.reshuffled.halve_base_mult {
                ctx.mult = (ctx.mult * 0.5 + 0.5).floor().max(1.0);
            }
            if s.reshuffled.halve_base_chips {
                ctx.chips = (ctx.chips * 0.5 + 0.5).floor().max(0.0);
            }
            if s.reshuffled.double_base_mult {
                ctx.mult = (ctx.mult * 2.0 + 0.5).floor().max(1.0);
            }
            if s.reshuffled.double_base_chips {
                ctx.chips = (ctx.chips * 2.0 + 0.5).floor().max(0.0);
            }
        }
        for i in 0..ctx.played.len() {
            if det.scoring.contains(&i) {
                score_played_card(&mut ctx, i);
            }
        }
        for i in 0..ctx.held.len() {
            score_held_card(&mut ctx, i, &self.held_effects);
        }
        jokers::main_phase(&mut ctx);
        observatory(&mut ctx);
        if s.deck.back == "b_plasma" {
            let half = ((ctx.chips + ctx.mult) / 2.0).floor();
            ctx.chips = half;
            ctx.mult = half;
        }
        Expected {
            score: ctx.chips * ctx.mult,
            money: ctx.dollars - s.round.dollars + ctx.deferred_wild_dollars,
        }
    }
}
fn binomial(n: u32, k: u32) -> f64 {
    (0..k).fold(1.0, |acc, i| acc * (n - i) as f64 / (i + 1) as f64)
}

/// Space Joker's trigger count and chance for this order.
fn space_chance(s: &Snapshot, order: &[usize]) -> (u32, u32, f64) {
    let oops = s.jokers.iter().filter(|j| j.is("j_oops") && !j.debuff).count();
    if !s.jokers.iter().any(|j| j.is("j_space")) {
        return (0, 0, 0.);
    }
    let (plain, gold) = jokers::space_triggers(s, order);
    (plain + 2 * gold, gold, (2f64.powi(oops as i32) / jokers::space_odds(s)).min(1.0))
}

// Search uses the same branches but needs only the mean, without the
// diagnostic vectors, range passes or serialized explanation.
fn wild_paths(
    mode: Mode,
    picks: usize,
    retain: bool,
    outcomes: &mut Vec<Expected>,
    mut evaluate: impl FnMut(&mut ModeChance) -> Expected,
) -> (Expected, bool, bool, bool, bool, bool) {
    let mut chance = ModeChance::new(mode);
    chance.choices = match picks {
        2 => &[3, 5, 9, 6, 10, 12],
        3 => &[7, 11, 13, 14],
        4 => &[15],
        _ => &[1, 2, 4, 8],
    };
    let first = evaluate(&mut chance);
    let mut result = first;
    let mut sampled = false;
    if chance.wild_calls > 0 {
        // wild_cards.lua merges distinct picks into one effect table. Each
        // subset has the same number of permutations. Branch per evaluation,
        // including Red seals, without reading any pseudoseed state.
        const LIMIT: u64 = 256;
        let paths = (chance.choices.len() as u64).saturating_pow(chance.wild_calls);
        sampled = paths > LIMIT;
        let count = paths.min(LIMIT);
        if retain && mode == Mode::Expected {
            outcomes.reserve(count as usize);
            outcomes.push(first);
        }
        for i in 1..count {
            // Reproducible subset of paths when enumeration exceeds budget.
            chance.branch = if sampled { i.wrapping_mul(0x9e3779b97f4a7c15) } else { i };
            chance.wild_calls = 0;
            let v = evaluate(&mut chance);
            match mode {
                Mode::Expected => {
                    result.score += v.score;
                    result.money += v.money;
                    if retain {
                        outcomes.push(v);
                    }
                }
                Mode::Floor => {
                    result.score = result.score.min(v.score);
                    result.money = result.money.min(v.money);
                }
                Mode::Ceiling => {
                    result.score = result.score.max(v.score);
                    result.money = result.money.max(v.money);
                }
            }
        }
        if mode == Mode::Expected {
            result.score /= count as f64;
            result.money /= count as f64;
        }
    }
    (
        result,
        chance.used(),
        chance.reshuffled_wild_card_used(),
        chance.reshuffled_polychrome_used(),
        sampled,
        chance.used,
    )
}

/// Scores `play` (indexes into `s.hand`, in play order) with jokers in `order` (indexes into
/// `s.jokers`).
pub fn score_play(s: &Snapshot, play: &[usize], order: &[usize]) -> Scored {
    score_entry(&crate::entry::Entry::new(s), play, order)
}

pub(crate) fn score_entry(s: &crate::entry::Entry, play: &[usize], order: &[usize]) -> Scored {
    let rules = s.rules;
    let refs: Vec<&Card> = play.iter().map(|&i| s.played(i)).collect();
    let det = hand::detect(&refs, &rules);
    let hand_blocked = blinds::debuffs_hand(s, det.name, play.len());
    let scored = det.scoring.iter().map(|&i| refs[i].id).collect();
    let mut out = Scored {
        hand: det.name.to_string(),
        scored,
        floor: 0.0,
        expected: 0.0,
        ceiling: 0.0,
        legal: true,
        has_chance: false,
        approximate: approximate_tags(s, Some(false)),
        money_floor: 0.0,
        money_expected: 0.0,
        money_ceiling: 0.0,
        wild_outcomes: Vec::new(),
        wild_probabilities: Vec::new(),
    };
    // Vampire is evaluated after hand detection, on eligible scoring
    // cards only. A protected card elsewhere cannot affect the count.
    if hand_blocked
        || !det.scoring.iter().any(|&i| {
            let c = refs[i];
            c.secured && !c.debuff && c.enh.is_some()
        })
    {
        out.approximate.retain(|tag| tag != "unknown_secured_vampire_count");
    }
    if s.reshuffled.enabled && !s.levels.contains_key(det.name) {
        push_unique(&mut out.approximate, "unknown_hand_level".into());
    }
    if s.reshuffled.enabled
        && s.reshuffled.effects.destroy_dollars > 0.0
        && play.iter().any(|&i| s.hand[i].border.as_deref() == Some("brs_infected"))
    {
        // Infected triggers a post-play Card:start_dissolve; its seeded
        // roll and delayed money payout are not available pre-play.
        push_unique(&mut out.approximate, "reshuffled_infected_dissolve_money".to_string());
    }
    if hand_blocked {
        out.legal = false;
        let money = jokers::debuffed_hand_money(s, order);
        out.money_floor = money;
        out.money_expected = money;
        out.money_ceiling = money;
        return out;
    }
    let (triggers, gold, p) = space_chance(s, order);
    let eval = Evaluation::new(s, play, order, &det, rules);
    let run_at = |mode, k, outcomes: &mut Vec<Expected>| {
        wild_paths(mode, s.reshuffled.effects.wild_pick, true, outcomes, |chance| {
            eval.run(chance, k)
        })
    };
    if triggers == 0 || p >= 1.0 {
        let k = if p >= 1.0 { triggers } else { 0 };
        let (expected, used, wild_used, poly_used, sampled, other_chance) =
            run_at(Mode::Expected, k, &mut out.wild_outcomes);
        if sampled {
            push_unique(&mut out.approximate, "wild_budget".into());
        }
        out.expected = expected.score;
        out.money_expected = expected.money;
        out.has_chance = used;
        if wild_used {
            push_unique(&mut out.approximate, "reshuffled_wild_card".to_string());
        }
        if poly_used {
            push_unique(&mut out.approximate, "reshuffled_polychrome_runtime_mult".to_string());
        }
        // Avoid three complete traversals when Wilds are the only random input.
        if wild_used && !other_chance {
            if !sampled {
                let n = out.wild_outcomes.len();
                out.wild_probabilities = vec![1.0 / n as f64; n];
            }
            out.floor = f64::INFINITY;
            out.ceiling = f64::NEG_INFINITY;
            out.money_floor = f64::INFINITY;
            out.money_ceiling = f64::NEG_INFINITY;
            for v in &out.wild_outcomes {
                out.floor = out.floor.min(v.score);
                out.ceiling = out.ceiling.max(v.score);
                out.money_floor = out.money_floor.min(v.money);
                out.money_ceiling = out.money_ceiling.max(v.money);
            }
            return out;
        }
        // Mixed chance paths are conditional estimates, not a joint distribution.
        out.wild_outcomes.clear();
        let (floor, ceiling) = if used {
            (run_at(Mode::Floor, k, &mut Vec::new()).0, run_at(Mode::Ceiling, k, &mut Vec::new()).0)
        } else {
            (expected, expected)
        };
        out.floor = floor.score;
        out.ceiling = ceiling.score;
        out.money_floor = floor.money;
        out.money_ceiling = ceiling.money;
        return out;
    }
    out.has_chance = true;
    let (floor, ceiling) = (
        run_at(Mode::Floor, 0, &mut Vec::new()).0,
        run_at(Mode::Ceiling, triggers, &mut Vec::new()).0,
    );
    out.floor = floor.score;
    out.ceiling = ceiling.score;
    out.money_floor = floor.money;
    out.money_ceiling = ceiling.money;
    let mut wild_used = false;
    let mut poly_used = false;
    let mut joint = true;
    let mean = weighted_mean(triggers, gold, p, |k, w| {
        let start = out.wild_outcomes.len();
        let (result, _, wild, poly, sampled, other) =
            run_at(Mode::Expected, k, &mut out.wild_outcomes);
        let n = out.wild_outcomes.len() - start;
        joint &= n > 0 && !sampled && !other;
        if joint {
            out.wild_probabilities.resize(start + n, w / n as f64);
        }
        if sampled {
            push_unique(&mut out.approximate, "wild_budget".into());
        }
        wild_used |= wild;
        poly_used |= poly;
        result
    });
    if wild_used {
        push_unique(&mut out.approximate, "reshuffled_wild_card".to_string());
    }
    if poly_used {
        push_unique(&mut out.approximate, "reshuffled_polychrome_runtime_mult".to_string());
    }
    if !joint {
        out.wild_outcomes.clear();
        out.wild_probabilities.clear();
    }
    out.expected = mean.score;
    out.money_expected = mean.money;
    out
}

/// The average over how many of `triggers` Space Joker level-ups fire.
fn weighted_mean(
    triggers: u32,
    gold: u32,
    p: f64,
    mut at: impl FnMut(u32, f64) -> Expected,
) -> Expected {
    let mut mean = Expected::default();
    let plain = triggers - 2 * gold;
    let mut weights: Vec<_> = (0..=plain)
        .map(|k| binomial(plain, k) * p.powi(k as i32) * (1.0 - p).powi((plain - k) as i32))
        .collect();
    // better_calc.toml only requests retriggers after a successful return.
    for _ in 0..gold {
        let mut next = vec![0.; weights.len() + 2];
        for (k, w) in weights.into_iter().enumerate() {
            next[k] += w * (1. - p);
            next[k + 1] += w * p * (1. - p);
            next[k + 2] += w * p * p;
        }
        weights = next;
    }
    for (k, w) in weights.into_iter().enumerate() {
        let k = k as u32;
        let result = at(k, w);
        mean.score += w * result.score;
        mean.money += w * result.money;
    }
    mean
}

/// Just the expected score and money, for the search's hot loop.
pub fn score_expected(s: &Snapshot, play: &[usize], order: &[usize]) -> Expected {
    expected_entry(&crate::entry::Entry::new(s), play, order)
}
pub(crate) fn expected_entry(s: &crate::entry::Entry, play: &[usize], order: &[usize]) -> Expected {
    prepare_expected(s, play)(order)
}

/// Poker hand and scoring identities are invariant under Joker permutation.
/// Copy resolution, before-state changes and chance still run per order.
pub(crate) fn prepare_expected<'a>(
    s: &'a crate::entry::Entry<'a>,
    play: &'a [usize],
) -> impl Fn(&[usize]) -> Expected + 'a {
    let rules = s.rules;
    let refs: Vec<&Card> = play.iter().map(|&i| s.played(i)).collect();
    let det = hand::detect(&refs, &rules);
    let wild = s.reshuffled.enabled && det.scoring.iter().any(|&i| refs[i].has_enh("m_wild"));
    move |order| {
        if blinds::debuffs_hand(s, det.name, play.len()) {
            return Expected { score: 0.0, money: jokers::debuffed_hand_money(s, order) };
        }
        let (triggers, gold, p) = space_chance(s, order);
        let eval = Evaluation::new(s, play, order, &det, rules);
        let at = |k| {
            if wild {
                return wild_paths(
                    Mode::Expected,
                    s.reshuffled.effects.wild_pick,
                    false,
                    &mut Vec::new(),
                    |chance| eval.run(chance, k),
                )
                .0;
            }
            let mut chance = ModeChance::new(Mode::Expected);
            eval.run(&mut chance, k)
        };
        if triggers == 0 {
            at(0)
        } else if p >= 1.0 {
            at(triggers)
        } else {
            weighted_mean(triggers, gold, p, |k, _| at(k))
        }
    }
}
/// Evaluates one play under any chance rule. Each Space Joker trigger counts as firing only at
/// full weight.
pub fn run_with(
    s: &Snapshot,
    play: &[usize],
    order: &[usize],
    chance: &mut dyn Chance,
) -> Expected {
    let s = &crate::entry::Entry::new(s);
    let rules = s.rules;
    let refs: Vec<&Card> = play.iter().map(|&i| s.played(i)).collect();
    let det = hand::detect(&refs, &rules);
    if blinds::debuffs_hand(s, det.name, play.len()) {
        return Expected { score: 0.0, money: jokers::debuffed_hand_money(s, order) };
    }
    let (triggers, gold, p) = space_chance(s, order);
    let mut fired = (0..triggers - 2 * gold).filter(|_| chance.weight(p) >= 1.0).count() as u32;
    for _ in 0..gold {
        if chance.weight(p) >= 1. {
            fired += 1 + u32::from(chance.weight(p) >= 1.);
        }
    }
    Evaluation::new(s, play, order, &det, rules).run(chance, fired)
}

#[derive(Deserialize)]
struct ScoreRequest {
    #[serde(default)]
    extended_draws: bool,
    #[serde(default)]
    entry_views: bool,
    snapshot: Value,
    play: Vec<i64>,
}

/// Handles an `mqol_score` call. Card ids in `play` are looked up in the snapshot's hand.
pub fn score_request(json: &[u8]) -> Result<Vec<u8>, String> {
    let req: ScoreRequest = serde_json::from_slice(json).map_err(|e| e.to_string())?;
    let s = snapshot::parse(req.snapshot.to_string().as_bytes())?;
    if req.extended_draws {
        return serde_json::to_vec(&crate::discard::extended(&s)).map_err(|e| e.to_string());
    }
    let entry = crate::entry::Entry::new(&s);
    if req.entry_views {
        let view = json!({"hand": (0..s.hand.len()).map(|i|crate::entry::Entry::describe(entry.played(i))).collect::<Vec<_>>(),
            "draws":entry.draws().iter().map(crate::entry::Entry::describe).collect::<Vec<_>>()});
        return serde_json::to_vec(&view).map_err(|e| e.to_string());
    }
    let mut play = Vec::with_capacity(req.play.len());
    for id in req.play {
        if play.iter().any(|&i: &usize| s.hand[i].id == id) {
            return Err("duplicate card selection".into());
        }
        let index = s.hand.iter().position(|c| c.id == id);
        play.push(index.ok_or_else(|| format!("card {id} is not in hand"))?);
    }
    let order: Vec<usize> = (0..s.jokers.len()).collect();
    let scored = score_entry(&entry, &play, &order);
    let mut response = scored.to_json();
    // Historical plays may exceed the reported limit. Keep their observed scoring path.
    response["within_play_limit"] =
        json!(play.len() <= if s.reshuffled.enabled { s.reshuffled.max_played_cards } else { 5 });
    if s.reshuffled.enabled {
        response["scoring_entry"] = Value::Array(
            play.iter().map(|&i| crate::entry::Entry::describe(entry.played(i))).collect(),
        );
        response["transitions"] = Value::Array(transition_candidates(&entry, &play));
    }
    serde_json::to_vec(&response).map_err(|e| e.to_string())
}

// Conditional after-play events on scoring-entry cards. An event may be
// cancelled by an intervening shatter/removal or a probability modifier.
fn transition_candidates(s: &crate::entry::Entry, play: &[usize]) -> Vec<Value> {
    let mut events = Vec::new();
    let oops = s.jokers.iter().filter(|j| j.is("j_oops") && !j.debuff).count();
    let chance = (2f64.powi(oops as i32) / 4.0).min(1.0);
    for &index in play {
        let c = s.played(index);
        if c.hidden || c.secured {
            continue;
        }
        if c.has_enh("m_glass") && !c.debuff && !s.reshuffled.effects.glass_never_break {
            let odds = s.reshuffled.effects.glass_odds;
            let probability =
                if odds > 0.0 { (2f64.powi(oops as i32) / odds).min(1.0) } else { 1.0 };
            events.push(
                json!({"source":c.id,"phase":"destroy_card","estimated_probability":probability,
                "event":{"action":"shatter_if_still_glass","dollars":0}}),
            );
        }
        let event = match c.border.as_deref() {
            Some("brs_mirrored") => json!({"action":"copy_to_deck","copy_border":null}),
            Some("brs_repeating") => json!({"action":"return_if_surviving"}),
            Some("brs_infected") => {
                let targets: Vec<_> = play
                    .iter()
                    .map(|&i| s.played(i))
                    .filter(|t| t.id != c.id && !t.secured && !t.hidden)
                    .map(|t| t.id)
                    .collect();
                json!({"action":"dissolve_and_transfer","targets":targets,
                    "replace":{"enh":c.enh,"seal":c.seal,"ed":c.ed,"border":c.border},
                    "on_dissolve_dollars":s.reshuffled.effects.destroy_dollars,
                    "tarot_if_space":s.reshuffled.runtime["flags"]["destroy_creates_tarot"] == true})
            }
            _ => continue,
        };
        events.push(
            json!({"source":c.id,"phase":"after","estimated_probability":chance,"event":event}),
        );
    }
    events
}
