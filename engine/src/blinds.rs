//! Boss blind effects on a play, following Blind:debuff_hand and Blind:modify_hand.
use crate::hand::{self, Rules};
use crate::snapshot::{Card, Snapshot};

fn active(s: &Snapshot, key: &str) -> bool {
    !s.blind.disabled && s.blind.key == key
}

/// True when the blind makes this hand score nothing.
pub fn debuffs_hand(s: &Snapshot, hand: &str, played_count: usize) -> bool {
    if active(s, "bl_psychic") {
        // Vanilla's h_size_ge = 5 is a lower bound. Reshuffled also sets
        // h_size_le = 5, so its Psychic blind requires exactly five cards.
        let invalid_size = if s.reshuffled.enabled {
            played_count != 5
        } else {
            played_count < 5
        };
        if invalid_size {
            return true;
        }
    }
    let played_round = |name: &str| s.levels.get(name).is_some_and(|l| l.played_round > 0.0);
    if active(s, "bl_eye") && played_round(hand) {
        return true;
    }
    if active(s, "bl_mouth") && s.levels.iter().any(|(k, l)| k != hand && l.played_round > 0.0) {
        return true;
    }
    false
}

/// The Arm lowers the played hand's level before scoring.
pub fn arm_lowers(s: &Snapshot, level: f64) -> bool {
    active(s, "bl_arm") && level > 1.0
}

/// The Ox takes all money when the most played hand is played.
pub fn ox_takes_money(s: &Snapshot, hand: &str) -> bool {
    active(s, "bl_ox") && s.round.most_played == hand
}

/// The Tooth takes $1 for each played card when the hand is played.
pub fn tooth_cost(s: &Snapshot, played_count: usize) -> f64 {
    if active(s, "bl_tooth") {
        played_count as f64
    } else {
        0.0
    }
}

pub fn flint_active(s: &Snapshot) -> bool {
    active(s, "bl_flint")
}


/// Whether the active blind would debuff a playing card after Card:set_ability
/// re-evaluates it. Vampire strips enhancements during context.before, and the
/// game immediately calls Blind:debuff_card on each transformed card.
pub fn debuffs_after_ability_change(s: &Snapshot, card: &Card, rules: &Rules) -> bool {
    // Reshuffled wraps Card:set_debuff: Steel Cards ignore debuff attempts while this
    // win bonus is active, including the re-debuff after Card:set_ability.
    if s.reshuffled.enabled
        && s.reshuffled.effects.steel_no_debuff
        && card.has_enh("m_steel")
    {
        return false;
    }
    if s.blind.disabled {
        return false;
    }

    let debuff = &s.blind.debuff;
    if let Some(suit) = debuff.get("suit").and_then(serde_json::Value::as_str) {
        if hand::is_suit_bypass(card, suit, true, rules) {
            return true;
        }
    }
    if debuff.get("is_face").and_then(serde_json::Value::as_str) == Some("face")
        && hand::is_face(card, rules)
    {
        return true;
    }
    if s.blind.key == "bl_pillar" && card.played_this_ante {
        return true;
    }
    if let Some(value) = debuff.get("value").and_then(serde_json::Value::as_str) {
        if value == card.value {
            return true;
        }
    }
    if let Some(nominal) = debuff.get("nominal").and_then(serde_json::Value::as_f64) {
        if (nominal - card.nominal).abs() < 1e-9 {
            return true;
        }
    }
    s.blind.key == "bl_final_leaf"
}
