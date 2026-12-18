//! The visible game state sent by the Lua layer. See the plan's Shared Contracts.
use serde::{Deserialize, Deserializer};
use serde_json::Value;
use std::collections::BTreeMap;

pub const SCHEMA: u32 = 1;

fn one() -> f64 {
    1.0
}

/// A number from the game. "naneinf" means an overflowed value; anything else that isn't a number
/// comes from another mod and is read as `default`.
fn number_or(v: Value, default: f64) -> f64 {
    match v {
        Value::Number(n) => n.as_f64().unwrap_or(default),
        Value::String(text) if text == "naneinf" => f64::INFINITY,
        _ => default,
    }
}

fn lenient_zero<'de, D: Deserializer<'de>>(d: D) -> Result<f64, D::Error> {
    Ok(number_or(Value::deserialize(d)?, 0.0))
}

fn lenient_one<'de, D: Deserializer<'de>>(d: D) -> Result<f64, D::Error> {
    Ok(number_or(Value::deserialize(d)?, 1.0))
}

fn lenient_int<'de, D: Deserializer<'de>>(d: D) -> Result<i32, D::Error> {
    Ok(number_or(Value::deserialize(d)?, 0.0) as i32)
}

#[derive(Debug, Clone, Deserialize)]
pub struct Perma {
    #[serde(default, deserialize_with = "lenient_zero")]
    pub bonus: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub mult: f64,
    #[serde(default = "one", deserialize_with = "lenient_one")]
    pub x_mult: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub x_chips: f64,
}

impl Default for Perma {
    fn default() -> Self {
        Perma { bonus: 0.0, mult: 0.0, x_mult: 1.0, x_chips: 0.0 }
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct Card {
    pub id: i64,
    /// 2 to 14. Zero when hidden.
    #[serde(default, deserialize_with = "lenient_int")]
    pub rank: i32,
    #[serde(default)]
    pub suit: String,
    #[serde(default)]
    pub value: String,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub nominal: f64,
    #[serde(default)]
    pub played_this_ante: bool,
    #[serde(default)]
    pub enh: Option<String>,
    #[serde(default)]
    pub entry_blocked: bool,
    #[serde(default)]
    pub extra_enhancement: bool,
    #[serde(default)]
    pub enhancements: Vec<String>,
    #[serde(default)]
    pub enhancement_cache_missing: bool,
    #[serde(default)]
    pub enhancement_data: Value,
    #[serde(default)]
    pub border: Option<String>,
    #[serde(default)]
    pub ed: Option<String>,
    #[serde(default)]
    pub edition_x_mult: Option<f64>,
    #[serde(default)]
    pub seal: Option<String>,
    /// Reshuffled's protected border/seal prevents a card from being destroyed.
    #[serde(default)]
    pub secured: bool,
    #[serde(default)]
    pub perma: Perma,
    #[serde(default)]
    pub debuff: bool,
    #[serde(default)]
    pub forced: bool,
    #[serde(default)]
    pub hidden: bool,
}

impl Card {
    pub fn has_enh(&self, key: &str) -> bool {
        self.enh.as_deref() == Some(key) || self.extras().any(|e| e == key)
    }
    pub fn extras(&self) -> impl Iterator<Item = &str> {
        self.enhancements
            .iter()
            .map(String::as_str)
            .filter(|&key| !self.enhancement_cache_missing && Some(key) != self.enh.as_deref())
    }
    pub fn replace_primary(&mut self, key: Option<String>) {
        self.enhancements.retain(|k| Some(k) != self.enh.as_ref());
        self.enh = key;
    }
    pub fn is_stone(&self) -> bool {
        self.has_enh("m_stone")
    }
    pub fn is_seal(&self, seal: &str) -> bool {
        self.seal.as_deref() == Some(seal)
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct Joker {
    pub id: i64,
    #[serde(default)]
    pub key: Option<String>,
    #[serde(default)]
    pub ed: Option<String>,
    #[serde(default)]
    pub edition_x_mult: Option<f64>,
    #[serde(default)]
    pub debuff: bool,
    #[serde(default)]
    pub hidden: bool,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub sell: f64,
    /// 1 common, 2 uncommon, 3 rare, 4 legendary.
    #[serde(default, deserialize_with = "lenient_int")]
    pub rarity: i32,
    #[serde(default)]
    pub ab: Value,
    /// Balatro: Reshuffled's optional stake-earned joker sticker.
    #[serde(default)]
    pub stake: Option<String>,
}

impl Joker {
    pub fn is(&self, key: &str) -> bool {
        self.key.as_deref() == Some(key)
    }
    /// Reads a number from `ability`, falling back when missing or not numeric.
    pub fn num(&self, name: &str, default: f64) -> f64 {
        self.ab.get(name).and_then(Value::as_f64).unwrap_or(default)
    }
    /// Reads a number from `ability.extra`, falling back when missing or not numeric.
    pub fn extra_num(&self, name: &str, default: f64) -> f64 {
        self.ab.get("extra").and_then(|e| e.get(name)).and_then(Value::as_f64).unwrap_or(default)
    }
    /// Reads `ability.extra` itself as a number.
    pub fn extra(&self, default: f64) -> f64 {
        self.ab.get("extra").and_then(Value::as_f64).unwrap_or(default)
    }
    /// Reads a string from `ability.extra`.
    pub fn extra_str(&self, name: &str) -> Option<&str> {
        self.ab.get("extra").and_then(|e| e.get(name)).and_then(Value::as_str)
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct Level {
    #[serde(default = "one", deserialize_with = "lenient_one")]
    pub level: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub chips: f64,
    #[serde(default = "one", deserialize_with = "lenient_one")]
    pub mult: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub l_chips: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub l_mult: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub played: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub played_round: f64,
    #[serde(default)]
    pub visible: bool,
}

#[derive(Debug, Clone, Deserialize, Default)]
pub struct Blind {
    #[serde(default)]
    pub key: String,
    #[serde(default)]
    pub disabled: bool,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub target: f64,
    /// The active blind's card-level debuff rules, used when an effect changes a card's ability.
    #[serde(default)]
    pub debuff: Value,
}

#[derive(Debug, Clone, Deserialize, Default)]
pub struct Idol {
    #[serde(default, deserialize_with = "lenient_int")]
    pub rank: i32,
    #[serde(default)]
    pub suit: String,
}

#[derive(Debug, Clone, Deserialize, Default)]
pub struct Round {
    #[serde(default, deserialize_with = "lenient_zero")]
    pub hands_left: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub discards_left: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub dollars: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub chips: f64,
    /// The Idol's current target.
    #[serde(default)]
    pub idol: Idol,
    /// Ancient Joker's current suit.
    #[serde(default)]
    pub ancient_suit: String,
    /// Hands played this run, before the play being scored.
    #[serde(default, deserialize_with = "lenient_zero")]
    pub hands_played: f64,
    /// Hands played this round, before the play being scored.
    #[serde(default, deserialize_with = "lenient_zero")]
    pub round_hands: f64,
    /// Tarot cards used this run.
    #[serde(default, deserialize_with = "lenient_zero")]
    pub tarot_used: f64,
    /// The hand The Ox punishes.
    #[serde(default)]
    pub most_played: String,
}

#[derive(Debug, Clone, Deserialize, Default)]
pub struct Deck {
    #[serde(default)]
    pub back: String,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub remaining: f64,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub total: f64,
    /// Deck size at the start of the run.
    #[serde(default, deserialize_with = "lenient_zero")]
    pub starting: f64,
    #[serde(default)]
    pub contents: Vec<DeckGroup>,
}

/// How many remaining deck cards share these traits. Grouping and sorting mean this holds no order.
#[derive(Debug, Clone, Deserialize)]
pub struct DeckGroup {
    #[serde(default)]
    pub secured: bool,
    #[serde(default, deserialize_with = "lenient_int")]
    pub rank: i32,
    #[serde(default)]
    pub suit: String,
    #[serde(default)]
    pub enh: Option<String>,
    #[serde(default)]
    pub ed: Option<String>,
    #[serde(default)]
    pub seal: Option<String>,
    #[serde(default, deserialize_with = "lenient_zero")]
    pub count: f64,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Objective {
    #[default]
    Score,
    Money,
}

#[derive(Debug, Clone, Default, Deserialize)]
pub struct Options {
    #[serde(default)]
    pub objective: Objective,
    #[serde(default)]
    pub discards: bool,
    #[serde(default)]
    pub seeded: bool,
}

#[derive(Debug, Clone, Deserialize)]
pub struct Consumable {
    #[serde(default)]
    pub key: String,
}

/// Optional Balatro: Reshuffled run data. Absent in Vanilla snapshots.
#[derive(Debug, Clone, Deserialize, Default)]
#[serde(deny_unknown_fields)]
pub struct Reshuffled {
    #[serde(default)]
    pub rules_version: u32,
    #[serde(default)]
    pub invalid_rules: bool,
    #[serde(default)]
    pub runtime: Value,
    #[serde(default = "five")]
    pub max_discard: usize,
    #[serde(default)]
    pub highlight_limit: Option<usize>,
    #[serde(default)]
    pub enabled: bool,
    #[serde(default)]
    pub wrap_around: bool,
    #[serde(default = "five")]
    pub max_played_cards: usize,
    #[serde(default)]
    pub halve_base_chips: bool,
    #[serde(default)]
    pub halve_base_mult: bool,
    #[serde(default)]
    pub double_base_chips: bool,
    #[serde(default)]
    pub double_base_mult: bool,
    #[serde(default)]
    pub effects: ReshuffledEffects,
}

fn five() -> usize {
    5
}

#[derive(Debug, Clone, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ReshuffledEffects {
    #[serde(default = "two")]
    pub stone_card: f64,
    #[serde(default)]
    pub stone_flat: f64,
    #[serde(default = "two")]
    pub glass_xmult: f64,
    #[serde(default = "four")]
    pub glass_odds: f64,
    #[serde(default)]
    pub glass_never_break: bool,
    #[serde(default)]
    pub destroy_dollars: f64,
    #[serde(default = "one_point_five")]
    pub steel_xmult: f64,
    #[serde(default)]
    pub steel_when_played: bool,
    #[serde(default)]
    pub steel_no_debuff: bool,
    #[serde(default = "one")]
    pub mult_card: f64,
    #[serde(default = "one")]
    pub bonus_card: f64,
    #[serde(default)]
    pub edition_foil_xchips: Option<f64>,
    #[serde(default)]
    pub edition_holo_xmult: Option<f64>,
    #[serde(default)]
    pub edition_poly_emult: Option<f64>,
    #[serde(default)]
    pub lucky_twice: bool,
    #[serde(default = "one_usize")]
    pub wild_pick: usize,
    #[serde(default)]
    pub retrigger_bonus: bool,
    #[serde(default)]
    pub retrigger_mult: bool,
    #[serde(default)]
    pub retrigger_stone: bool,
    #[serde(default)]
    pub retrigger_glass: bool,
    #[serde(default)]
    pub retrigger_steel: bool,
    #[serde(default)]
    pub retrigger_lucky: bool,
    #[serde(default)]
    pub planet_subhands: bool,
}

fn two() -> f64 {
    2.0
}
fn four() -> f64 {
    4.0
}
fn one_point_five() -> f64 {
    1.5
}
fn one_usize() -> usize {
    1
}

impl Default for ReshuffledEffects {
    fn default() -> Self {
        Self {
            stone_card: 2.0,
            stone_flat: 0.0,
            glass_xmult: 2.0,
            glass_odds: 4.0,
            glass_never_break: false,
            destroy_dollars: 0.0,
            steel_xmult: 1.5,
            steel_when_played: false,
            steel_no_debuff: false,
            mult_card: 1.0,
            bonus_card: 1.0,
            edition_foil_xchips: None,
            edition_holo_xmult: None,
            edition_poly_emult: None,
            lucky_twice: false,
            wild_pick: 1,
            retrigger_bonus: false,
            retrigger_mult: false,
            retrigger_stone: false,
            retrigger_glass: false,
            retrigger_steel: false,
            retrigger_lucky: false,
            planet_subhands: false,
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct Snapshot {
    pub schema: u32,
    #[serde(default)]
    pub hand: Vec<Card>,
    #[serde(default)]
    pub jokers: Vec<Joker>,
    #[serde(default)]
    pub levels: BTreeMap<String, Level>,
    #[serde(default)]
    pub blind: Blind,
    #[serde(default)]
    pub round: Round,
    #[serde(default)]
    pub deck: Deck,
    #[serde(default)]
    pub vouchers: Vec<String>,
    #[serde(default)]
    pub consumables: Vec<Consumable>,
    #[serde(default)]
    pub lobby: bool,
    #[serde(default)]
    pub options: Options,
    #[serde(default)]
    pub reshuffled: Reshuffled,
}

pub fn parse(json: &[u8]) -> Result<Snapshot, String> {
    let s: Snapshot = serde_json::from_slice(json).map_err(|e| e.to_string())?;
    if s.schema != SCHEMA {
        return Err(format!("unsupported snapshot schema {}", s.schema));
    }
    // Every order, selection and scoring observation addresses one object per id.
    for (i, card) in s.hand.iter().enumerate() {
        if s.hand[..i].iter().any(|prior| prior.id == card.id) {
            return Err(format!("duplicate hand identity {}", card.id));
        }
    }
    let r = &s.reshuffled;
    if r.enabled
        && (r.rules_version > 1
            || r.invalid_rules
            || r.max_played_cards == 0
            || r.highlight_limit.is_some_and(|n| n < r.max_played_cards || n < r.max_discard)
            || !(1..=4).contains(&r.effects.wild_pick))
    {
        return Err("unsupported Reshuffled rules or limits".into());
    }
    if s.options.discards || s.options.seeded {
        return Err("suggested discards and seeded mode aren't implemented".to_string());
    }
    Ok(s)
}
