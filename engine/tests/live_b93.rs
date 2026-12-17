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
