//! One or two draws into extended hands. Count a draw once per reachable
//! target, regardless of how many playing subsets make it.
use crate::{
    blinds, hand, jokers,
    snapshot::{Card, Snapshot},
};
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet};

fn extended_hand(name: &str) -> bool {
    matches!(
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
    )
}

pub fn extended(s: &Snapshot) -> Vec<Value> {
    let mut result = vec![];
    let n = s.hand.len();
    let groups = &s.deck.contents;
    let total = s.deck.remaining;
    if !s.reshuffled.enabled
        || s.reshuffled.max_discard == 0
        || s.reshuffled.max_played_cards < 6
        || !(6..=10).contains(&n)
        || s.hand.iter().any(|c| c.hidden)
        || (!s.blind.disabled && matches!(s.blind.key.as_str(), "bl_serpent" | "bl_psychic"))
        || total <= 0.
        || groups.iter().any(|g| g.count < 1. || g.count.fract() != 0.)
        || groups.iter().map(|g| g.count).sum::<f64>() != total
    {
        return result;
    }
    let draws: Vec<Card> = groups
        .iter()
        .map(|g| {
            serde_json::from_value(json!({"id":-1,"rank":g.rank,"suit":g.suit,"enh":g.enh}))
                .unwrap()
        })
        .collect();
    let rules = jokers::rules(s);
    let full = (1usize << n) - 1;
    let forced =
        s.hand.iter().enumerate().fold(0, |mask, (i, c)| mask | ((c.forced as usize) << i));
    let masks: Vec<_> = (1..=full)
        .filter(|m| {
            m & forced == forced
                && (6..=s.reshuffled.max_played_cards.min(7)).contains(&(m.count_ones() as usize))
        })
        .collect();
    for count in 1..=s.reshuffled.max_discard.min(2).min(total as usize) {
        // Separate budgets preserve one-draw coverage. Never emit a probability
        // calculated from a partially explored set of draws.
        let mut budget = 4096;
        'discard: for discard in 1..=full {
            if discard & forced != 0 || discard.count_ones() as usize != count {
                continue;
            }
            let indices: Vec<_> = (0..n).filter(|i| discard & (1 << i) != 0).collect();
            let ids: Vec<_> = indices.iter().map(|&i| s.hand[i].id).collect();
            let mut cards: Vec<_> = s.hand.iter().collect();
            let mut wins = BTreeMap::new();
            for (i, g) in groups.iter().enumerate() {
                cards[indices[0]] = &draws[i];
                let end = if count == 1 { i + 1 } else { groups.len() };
                for j in i..end {
                    let weight = if count == 1 {
                        g.count
                    } else {
                        cards[indices[1]] = &draws[j];
                        if i == j {
                            g.count * (g.count - 1.) / 2.
                        } else {
                            g.count * groups[j].count
                        }
                    };
                    if weight == 0. {
                        continue;
                    }
                    let mut hits = BTreeSet::new();
                    for &mask in &masks {
                        if mask & discard == 0 {
                            continue;
                        }
                        if budget == 0 {
                            break 'discard;
                        }
                        budget -= 1;
                        let refs: Vec<_> = cards
                            .iter()
                            .enumerate()
                            .filter_map(|(k, &c)| (mask & (1 << k) != 0).then_some(c))
                            .collect();
                        let name = hand::detect(&refs, &rules).name;
                        if extended_hand(name)
                            && !blinds::debuffs_hand(s, name, refs.len())
                            && s.levels.contains_key(name)
                        {
                            hits.insert(name);
                        }
                    }
                    for name in hits {
                        *wins.entry(name).or_insert(0.) += weight;
                    }
                }
            }
            let denom = if count == 1 { total } else { total * (total - 1.) / 2. };
            for (name, weight) in wins {
                result.push(
                    json!({"cards":ids,"target_hand":name,"target_label":name,"draw_count":count,
                    "outs":if count==1 {Some(weight)} else {None},"winning_combinations":weight,
                    "probability":weight/denom,"confidence":"visible_composition_estimate"}),
                );
            }
        }
    }
    result
}
