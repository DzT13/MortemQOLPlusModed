//! Recheck submitted selections against traced b938a9e Windows gameplay.
use mortemqol_engine::{score, snapshot};
use serde_json::{json, Value};

fn fixture(index: usize) {
    let row = |raw: &str| serde_json::from_str::<Value>(raw.lines().nth(index).unwrap()).unwrap();
    let r = row(include_str!("live_b93/verify.jsonl"));
    let trace = row(include_str!("live_b93/trace.jsonl"));
    let v = &trace["verification"];
    assert_eq!(v["play_id"], r["play_id"]);
    assert_eq!(v["snapshot_id"], r["snapshot_id"]);
    assert_eq!(r["prediction"]["confidence"]["score"], "deterministic");
    assert_ne!(r["prediction"]["expected"], r["actual"]);
    let input = json!({"snapshot":r["snapshot"],"play":r["play"]});
    let p: Value =
        serde_json::from_slice(&score::score_request(input.to_string().as_bytes()).unwrap())
            .unwrap();
    assert_eq!(p["confidence"]["score"], "deterministic");
    assert_eq!(p["hand"], v["hand"]);
    assert_eq!(p["scored"], v["actual_scored"]);
    assert_eq!(p["legal"], v["actual_legal"]);
    let actual = v["actual_score"].as_f64().unwrap();
    assert_eq!(trace["calculation"]["raw"].as_str().unwrap().parse::<f64>().unwrap(), actual);
    assert_eq!(p["expected"].as_f64().unwrap(), actual);
    assert_eq!(p["money_expected"].as_f64(), v["actual_money"].as_f64());
    let moves = trace["moves"].as_array().unwrap();
    assert_eq!(p["scoring_entry"].as_array().unwrap().len(), moves.len());
    for (i, e) in moves.iter().enumerate() {
        let c = &p["scoring_entry"][i];
        assert_eq!(c["id"], e["before"]["object"]);
        assert_eq!(c["id"], e["after"]["object"]);
        assert_eq!(c["enh"], e["after"]["enh"]);
        assert_eq!(c["debuff"], e["after"]["debuff"]);
    }
    let s = snapshot::parse(r["snapshot"].to_string().as_bytes()).unwrap();
    let play: Vec<_> = r["play"]
        .as_array()
        .unwrap()
        .iter()
        .map(|id| s.hand.iter().position(|c| id == c.id).unwrap())
        .collect();
    let order: Vec<_> = (0..s.jokers.len()).collect();
    assert_eq!(score::score_expected(&s, &play, &order).score, actual);
}

#[test]
fn window_5_unscored_steel() {
    fixture(0)
}
#[test]
fn plant_81_foil_king() {
    fixture(1)
}
#[test]
fn plant_94_polychrome_king() {
    fixture(2)
}

fn predict(hand: Value, play: Value, jokers: Value, glass: bool) -> Value {
    let request = json!({"play":play, "snapshot":{
        "schema":1, "hand":hand, "jokers":jokers,
        "levels":{"High Card":{"chips":5,"mult":1}},
        "reshuffled":{"enabled":true, "runtime":{"everything_glass":glass},
            "effects":{"destroy_dollars":10}}
    }});
    serde_json::from_slice(&score::score_request(request.to_string().as_bytes()).unwrap()).unwrap()
}

#[test]
fn counts_replaced_primary_but_not_retained_extra_or_held_stone() {
    let jokers = json!([{"id":8,"key":"j_stone","ab":{"stone_tally":1,"extra":0.5}}]);
    let mut hand = json!([{"id":1,"rank":14},{"id":2,"rank":4,"enh":"m_stone"}]);
    let p = |h: &Value, play| predict(h.clone(), play, jokers.clone(), true);
    assert_eq!(p(&hand, json!([1, 2]))["expected"], 32.);
    assert_eq!(p(&hand, json!([1]))["expected"], 48.);
    hand[1]["enh"] = json!("m_bonus");
    hand[1]["enhancements"] = json!(["m_bonus", "m_stone"]);
    assert_eq!(p(&hand, json!([1, 2]))["scoring_entry"][1]["extra"], json!(["m_stone"]));
    // An effective extra still counts toward X Chips after conversion.
    let base = predict(hand.clone(), json!([1, 2]), json!([]), true);
    assert_eq!(p(&hand, json!([1, 2]))["expected"], base["expected"].as_f64().unwrap() * 1.5);
}

#[test]
fn license_threshold_counts_only_newly_enhanced_objects() {
    let jokers = json!([{"id":8,"key":"j_drivers_license","ab":{"driver_tally":15}}]);
    let mut hand = json!([{"id":1,"rank":14,"enh":"m_bonus"},{"id":2,"rank":4}]);
    let p = |h: &Value, play| predict(h.clone(), play, jokers.clone(), true);
    assert_eq!(p(&hand, json!([1]))["expected"], 32.);
    assert_eq!(p(&hand, json!([1, 2]))["expected"], 96.);
    hand[1]["enhancements"] = json!(["m_steel"]);
    assert_eq!(p(&hand, json!([1, 2]))["expected"], 32.);
}

#[test]
fn secured_vampire_confidence_tracks_eligible_scoring_cards() {
    let jokers = json!([{"id":8,"key":"j_vampire"}]);
    let hand = json!([{"id":1,"rank":14},{"id":2,"rank":4,"enh":"m_bonus","secured":true}]);
    let p = |play| predict(hand.clone(), play, jokers.clone(), false)["confidence"].clone();
    assert_eq!(p(json!([1, 2]))["score"], "deterministic");
    assert_eq!(p(json!([1]))["score"], "deterministic");
    let scored = p(json!([2]));
    assert_eq!(scored["score"], "unsupported");
    assert_eq!(scored["money"], "deterministic");
    assert_eq!(scored["legality"], "deterministic");
}

#[test]
fn infected_preserves_enumerated_wild_score_bounds_only() {
    let mut hand = json!([{"id":1,"rank":14,"enh":"m_wild"}]);
    let plain = predict(hand.clone(), json!([1]), json!([]), false);
    hand[0]["border"] = json!("brs_infected");
    let p = predict(hand, json!([1]), json!([]), false);
    for key in [
        "expected",
        "floor",
        "ceiling",
        "money_floor",
        "money_ceiling",
        "wild_outcomes",
        "wild_probabilities",
    ] {
        assert_eq!(p[key], plain[key]);
    }
    assert_eq!(p["confidence"]["score"], "estimate");
    assert_eq!(p["confidence"]["money"], "unsupported");
}

#[test]
fn resolved_mime_repetitions_include_copy_and_gold_owner() {
    let hand = json!([{"id":1,"rank":14},{"id":2,"rank":13,"enh":"m_steel"}]);
    let jokers = json!([{"id":3,"key":"j_blueprint"},{"id":4,"key":"j_mime","stake":"gold"},
                       {"id":5,"key":"j_baron"}]);
    let p = predict(hand, json!([1]), jokers, false);
    // Four passes, each with Steel and Baron.
    assert_eq!(p["expected"], 16. * 1.5_f64.powi(8));
}
