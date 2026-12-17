//! Poker hand detection, following the game's get_flush, get_straight and get_X_same,
//! and Steamodded's hand definitions.
use crate::snapshot::Card;

#[derive(Debug, Clone, Copy, Default)]
pub struct Rules {
    pub four_fingers: bool,
    pub shortcut: bool,
    pub smeared: bool,
    pub pareidolia: bool,
    pub splash: bool,
    /// Enables Balatro: Reshuffled hand definitions and flush rules.
    pub reshuffled: bool,
    /// Reshuffled's optional Ace wrap-around rule.
    pub wrap_around: bool,
    pub suit_order: Option<[usize; 4]>,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Detected {
    pub name: &'static str,
    /// Indexes into the played cards, in play order.
    pub scoring: Vec<usize>,
    /// The poker hands this play contains, as checked by jokers such as Jolly Joker.
    pub contains: Vec<&'static str>,
}

impl Detected {
    pub fn has(&self, name: &str) -> bool {
        self.contains.contains(&name)
    }
}

pub(crate) const SUITS: [&str; 4] = ["Spades", "Hearts", "Clubs", "Diamonds"];

fn is_red(suit: &str) -> bool {
    suit == "Hearts" || suit == "Diamonds"
}

/// Rank for matching purposes. Stone cards have none.
pub fn rank_of(card: &Card) -> Option<i32> {
    if card.is_stone() || card.hidden || card.rank <= 0 {
        None
    } else {
        Some(card.rank)
    }
}

pub fn is_face(card: &Card, rules: &Rules) -> bool {
    !card.debuff && is_face_bypass(card, rules)
}

/// The Plant evaluates the underlying face even when the previous
/// enhancement was already debuffed. Ordinary Joker checks still use is_face.
pub(crate) fn is_face_bypass(card: &Card, rules: &Rules) -> bool {
    !card.hidden && (rules.pareidolia || matches!(rank_of(card), Some(11..=13)))
}

/// Card:is_suit outside of flush checks: debuffed cards match nothing.
pub fn is_suit(card: &Card, suit: &str, rules: &Rules) -> bool {
    is_suit_bypass(card, suit, false, rules)
}

/// Card:is_suit with its bypass_debuff argument.
pub fn is_suit_bypass(card: &Card, suit: &str, bypass_debuff: bool, rules: &Rules) -> bool {
    if card.hidden
        || (card.debuff && !bypass_debuff)
        || (card.is_stone() && !card.has_enh("m_wild"))
    {
        return false;
    }
    if card.has_enh("m_wild") {
        return true;
    }
    if rules.smeared && is_red(&card.suit) == is_red(suit) {
        return true;
    }
    card.suit == suit
}

/// Card:is_suit(suit, nil, true) keeps natural suits on debuffed cards.
/// Steamodded enhancement.toml gates any_suit on Card:can_calculate().
/// The blind's bypass_debuff path above instead checks an active enhancement
/// even when applying a new debuff to an already debuffed card.
pub fn flush_matches(card: &Card, suit: &str, rules: &Rules) -> bool {
    if card.hidden || (card.is_stone() && !card.has_enh("m_wild")) {
        return false;
    }
    (!card.debuff && card.has_enh("m_wild"))
        || card.suit == suit
        || (rules.smeared && is_red(&card.suit) == is_red(suit))
}

fn get_flush(played: &[&Card], rules: &Rules) -> Option<Vec<usize>> {
    let need = if rules.four_fingers { 4 } else { 5 };
    if played.len() < need {
        return None;
    }
    let mut best: Option<Vec<usize>> = None;
    // Reshuffled keeps the first maximum in SMODS.Suit.obj_buffer.
    let order =
        if rules.reshuffled { rules.suit_order.unwrap_or([3, 2, 1, 0]) } else { [0, 1, 2, 3] };
    for index in order {
        let suit = SUITS[index];
        let found: Vec<usize> =
            (0..played.len()).filter(|&i| flush_matches(played[i], suit, rules)).collect();
        if found.len() < need {
            continue;
        }
        if !rules.reshuffled {
            return Some(found);
        }
        if best.as_ref().is_none_or(|current| current.len() < found.len()) {
            best = Some(found);
        }
    }
    best
}

fn next_rank(rank: i32) -> i32 {
    if rank == 14 {
        2
    } else {
        rank + 1
    }
}

fn next_ranks(rank: i32, first_step: bool, skip: bool, wrap: bool) -> Vec<i32> {
    if rank == 14 && !first_step && !wrap {
        return Vec::new();
    }
    let step = next_rank(rank);
    let mut out = vec![step];
    if skip && (wrap || step != 14) {
        out.push(next_rank(step));
    }
    out
}

/// Finds the longest consecutive sequence with at least the requested number of distinct ranks.
fn get_straight_length(
    played: &[&Card],
    rules: &Rules,
    need: usize,
    allowed: Option<&[usize]>,
) -> Option<Vec<usize>> {
    if played.len() < need {
        return None;
    }
    let ranks: Vec<Option<i32>> = played.iter().map(|c| rank_of(c)).collect();
    let present = |rank: i32| {
        ranks
            .iter()
            .enumerate()
            .any(|(i, r)| r == &Some(rank) && allowed.is_none_or(|indices| indices.contains(&i)))
    };

    fn grow(
        sequence: &mut Vec<i32>,
        present: &dyn Fn(i32) -> bool,
        rules: &Rules,
        best: &mut Option<Vec<i32>>,
    ) {
        if sequence.len() >= best.as_ref().map_or(0, Vec::len) {
            *best = Some(sequence.clone());
        }
        // Steamodded allows an Ace at the start to continue through 6 and 7.
        // next_ranks enforces the edge only on a later visit.
        let last = *sequence.last().unwrap();
        for next in next_ranks(last, sequence.len() == 1, rules.shortcut, rules.wrap_around) {
            if !present(next) || sequence.contains(&next) {
                continue;
            }
            sequence.push(next);
            grow(sequence, present, rules, best);
            sequence.pop();
        }
    }

    let mut best: Option<Vec<i32>> = None;
    for rank in 2..=14 {
        if present(rank) {
            grow(&mut vec![rank], &present, rules, &mut best);
        }
    }
    let best = best.filter(|sequence| sequence.len() >= need)?;
    Some(
        (0..played.len())
            .filter(|&i| {
                ranks[i].is_some_and(|rank| best.contains(&rank))
                    && allowed.is_none_or(|indices| indices.contains(&i))
            })
            .collect(),
    )
}

fn get_straight(played: &[&Card], rules: &Rules) -> Option<Vec<usize>> {
    get_straight_length(played, rules, if rules.four_fingers { 4 } else { 5 }, None)
}

/// Bucket once per play, retaining input order within each rank. Larger
/// groups count at every lower threshold, highest qualifying rank first.
fn repeated_ranks(played: &[&Card]) -> Vec<Vec<usize>> {
    let mut ranks: [Vec<usize>; 13] = Default::default();
    for (i, card) in played.iter().enumerate() {
        if let Some(rank @ 2..=14) = rank_of(card) {
            ranks[(14 - rank) as usize].push(i);
        }
    }
    ranks.into_iter().filter(|g| g.len() >= 2).collect()
}

/// Card:get_nominal, used to choose the High Card.
fn nominal(card: &Card) -> f64 {
    let Some(rank) = rank_of(card) else {
        return -10000.0;
    };
    let chips = match rank {
        14 => 11.0,
        11..=13 => 10.0,
        r => r as f64,
    };
    let face = match rank {
        11 => 0.1,
        12 => 0.2,
        13 => 0.3,
        14 => 0.4,
        _ => 0.0,
    };
    let suit = match card.suit.as_str() {
        "Diamonds" => 0.01,
        "Clubs" => 0.02,
        "Hearts" => 0.03,
        "Spades" => 0.04,
        _ => 0.0,
    };
    10.0 * chips + suit + 10.0 * face
}

fn merged(a: &[usize], b: &[usize]) -> Vec<usize> {
    let mut out: Vec<usize> = a.iter().chain(b).copied().collect();
    out.sort_unstable();
    out.dedup();
    out
}

fn flat(groups: &[Vec<usize>]) -> Vec<usize> {
    let mut out: Vec<usize> = groups.iter().flatten().copied().collect();
    out.sort_unstable();
    out
}

type Classified = (&'static str, Vec<usize>, Vec<&'static str>);

fn pick_n_flush_first(group: &[usize], flush_set: &[usize], n: usize) -> Vec<usize> {
    let mut picked = Vec::new();
    for &i in group {
        if flush_set.contains(&i) && picked.len() < n {
            picked.push(i);
        }
    }
    for &i in group {
        if !flush_set.contains(&i) && picked.len() < n {
            picked.push(i);
        }
    }
    picked
}

fn same_suit_group(group: &[usize], played: &[&Card], rules: &Rules) -> bool {
    SUITS.iter().any(|suit| group.iter().all(|&i| flush_matches(played[i], suit, rules)))
}

fn classify(played: &[&Card], rules: &Rules) -> Classified {
    let flush = get_flush(played, rules);
    let straight = get_straight(played, rules);
    let twos = repeated_ranks(played);
    let threes: Vec<_> = twos.iter().filter(|g| g.len() >= 3).cloned().collect();
    let highest = |n: usize| twos.iter().find(|g| g.len() >= n);
    let four = highest(4);
    let five = highest(5);
    let six = highest(6);
    let seven = highest(7);

    let mut contains: Vec<&'static str> = Vec::new();
    let has_flush = flush.is_some();
    let has_straight = straight.is_some();
    let has_five = five.is_some();
    let has_four = four.is_some();
    let has_three = !threes.is_empty();
    let has_two_pair = twos.len() >= 2;
    let has_pair = !twos.is_empty();

    if !rules.reshuffled {
        if has_five && has_flush {
            contains.push("Flush Five");
        }
        if has_three && has_two_pair && has_flush {
            contains.push("Flush House");
        }
        if has_five {
            contains.push("Five of a Kind");
        }
        if has_straight && has_flush {
            contains.push("Straight Flush");
        }
        if has_four {
            contains.push("Four of a Kind");
        }
        if has_three && has_two_pair {
            contains.push("Full House");
        }
        if has_flush {
            contains.push("Flush");
        }
        if has_straight {
            contains.push("Straight");
        }
        if has_three {
            contains.push("Three of a Kind");
        }
        if has_two_pair {
            contains.push("Two Pair");
        }
        if has_pair {
            contains.push("Pair");
        }
        if !played.is_empty() {
            contains.push("High Card");
        }

        if let (Some(five), Some(f)) = (five, &flush) {
            return ("Flush Five", merged(five, f), contains);
        }
        if let (true, true, Some(f)) = (has_three, has_two_pair, &flush) {
            return ("Flush House", merged(&flat(&twos), f), contains);
        }
        if let Some(five) = five {
            return ("Five of a Kind", five.clone(), contains);
        }
        if let (Some(s), Some(f)) = (&straight, &flush) {
            return ("Straight Flush", merged(s, f), contains);
        }
        if let Some(four) = four {
            return ("Four of a Kind", four.clone(), contains);
        }
        if has_three && has_two_pair {
            return ("Full House", flat(&twos), contains);
        }
        if let Some(f) = flush {
            return ("Flush", f, contains);
        }
        if let Some(s) = straight {
            return ("Straight", s, contains);
        }
        if let Some(three) = threes.first() {
            return ("Three of a Kind", three.clone(), contains);
        }
        if has_two_pair {
            return ("Two Pair", flat(&twos), contains);
        }
        if let Some(two) = twos.first() {
            return ("Pair", two.clone(), contains);
        }
    } else {
        let flush_set = flush.as_deref().unwrap_or(&[]);
        let flush_five = five.and_then(|group| {
            let pick = pick_n_flush_first(group, flush_set, 5);
            (pick.len() == 5
                && pick.iter().filter(|i| flush_set.contains(i)).count()
                    >= if rules.four_fingers { 4 } else { 5 })
            .then(|| merged(&pick, flush_set))
        });
        let flush_house = threes.iter().find_map(|trip| {
            let trip_id = played[trip[0]].rank;
            let trip_pick = pick_n_flush_first(trip, flush_set, 3);
            if trip_pick.len() < 3 {
                return None;
            }
            twos.iter().find_map(|pair| {
                if played[pair[0]].rank == trip_id {
                    return None;
                }
                let pair_pick = pick_n_flush_first(pair, flush_set, 2);
                if pair_pick.len() < 2 {
                    return None;
                }
                let house = [trip_pick[0], trip_pick[1], trip_pick[2], pair_pick[0], pair_pick[1]];
                let suited = house.iter().filter(|i| flush_set.contains(i)).count();
                (suited >= if rules.four_fingers { 4 } else { 5 })
                    .then(|| merged(&house, flush_set))
            })
        });
        let straight_flush = flush.as_ref().and_then(|f| {
            let needed = if rules.four_fingers { 4 } else { 5 };
            get_straight_length(played, rules, needed, Some(f)).map(|s| merged(&s, f))
        });
        let straighter = get_straight_length(played, rules, 6, None);
        let straightest = get_straight_length(played, rules, 7, None);
        let six_flush = six.filter(|g| same_suit_group(g, played, rules));
        let seven_flush = seven.filter(|g| same_suit_group(g, played, rules));
        let fuller = (threes.len() >= 2).then(|| merged(&threes[0], &threes[1]));
        let fullest = four.and_then(|quad| {
            threes
                .iter()
                .find(|trip| played[trip[0]].rank != played[quad[0]].rank)
                .map(|trip| merged(quad, trip))
        });

        if straightest.is_some() {
            contains.push("Straightest");
        }
        if seven_flush.is_some() {
            contains.push("Flush Seven");
        }
        if seven.is_some() {
            contains.push("Seven of a Kind");
        }
        if six_flush.is_some() {
            contains.push("Flush Six");
        }
        if six.is_some() {
            contains.push("Six of a Kind");
        }
        if fullest.is_some() {
            contains.push("Fullest House");
        }
        if fuller.is_some() {
            contains.push("Fuller House");
        }
        if flush_five.is_some() {
            contains.push("Flush Five");
        }
        if straighter.is_some() {
            contains.push("Straighter");
        }
        if flush_house.is_some() {
            contains.push("Flush House");
        }
        if has_five {
            contains.push("Five of a Kind");
        }
        if straight_flush.is_some() {
            contains.push("Straight Flush");
        }
        if has_four {
            contains.push("Four of a Kind");
        }
        if has_three && has_two_pair {
            contains.push("Full House");
        }
        if has_flush {
            contains.push("Flush");
        }
        if has_straight {
            contains.push("Straight");
        }
        if twos.len() >= 3 {
            contains.push("Three Pair");
        }
        if has_three {
            contains.push("Three of a Kind");
        }
        if has_two_pair {
            contains.push("Two Pair");
        }
        if has_pair {
            contains.push("Pair");
        }
        if !played.is_empty() {
            contains.push("High Card");
        }

        if let Some(scoring) = straightest {
            return ("Straightest", scoring, contains);
        }
        if let Some(group) = seven_flush {
            return ("Flush Seven", group.clone(), contains);
        }
        if let Some(group) = seven {
            return ("Seven of a Kind", group.clone(), contains);
        }
        if let Some(group) = six_flush {
            return ("Flush Six", group.clone(), contains);
        }
        if let Some(group) = six {
            return ("Six of a Kind", group.clone(), contains);
        }
        if let Some(scoring) = fullest {
            return ("Fullest House", scoring, contains);
        }
        if let Some(scoring) = fuller {
            return ("Fuller House", scoring, contains);
        }
        if let Some(scoring) = flush_five {
            return ("Flush Five", scoring, contains);
        }
        if let Some(scoring) = flush_house {
            return ("Flush House", scoring, contains);
        }
        if let Some(group) = five {
            return ("Five of a Kind", group.clone(), contains);
        }
        if let Some(scoring) = straighter {
            return ("Straighter", scoring, contains);
        }
        if let Some(scoring) = straight_flush {
            return ("Straight Flush", scoring, contains);
        }
        if let Some(group) = four {
            return ("Four of a Kind", group.clone(), contains);
        }
        if has_three && has_two_pair {
            return ("Full House", flat(&twos), contains);
        }
        if let Some(group) = flush {
            return ("Flush", group, contains);
        }
        if let Some(group) = straight {
            return ("Straight", group, contains);
        }
        if let Some(group) = threes.first() {
            return ("Three of a Kind", group.clone(), contains);
        }
        if twos.len() >= 3 {
            return ("Three Pair", flat(&twos[..3]), contains);
        }
        if has_two_pair {
            return ("Two Pair", flat(&twos), contains);
        }
        if let Some(group) = twos.first() {
            return ("Pair", group.clone(), contains);
        }
    }

    let mut highest: Option<usize> = None;
    for i in 0..played.len() {
        if highest.is_none_or(|h| nominal(played[i]) > nominal(played[h])) {
            highest = Some(i);
        }
    }
    ("High Card", highest.into_iter().collect(), contains)
}

pub fn detect(played: &[&Card], rules: &Rules) -> Detected {
    let (name, base, contains) = classify(played, rules);
    let scoring = (0..played.len())
        .filter(|&i| rules.splash || played[i].is_stone() || base.contains(&i))
        .collect();
    Detected { name, scoring, contains }
}
