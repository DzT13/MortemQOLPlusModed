use mortemqol_engine::{score::score_request, snapshot};
use serde_json::{json, Value};

fn predict(r: &Value) -> Value {
    let request = json!({"snapshot": r["snapshot"],"play":r["play"]});
    serde_json::from_slice(&score_request(request.to_string().as_bytes()).unwrap()).unwrap()
}
fn close(a: &Value, b: &Value) -> bool {
    let b = b.as_f64().unwrap();
    (a.as_f64().unwrap() - b).abs() < 1e-9 * b.abs().max(1.)
}
#[test]
fn rejects_both_captured_ambiguous_hands() {
    for (raw, key) in [
        (include_str!("live_193/error.jsonl"), "snapshot"),
        (include_str!("live_193/search.jsonl"), "request"),
    ] {
        let r: Value = serde_json::from_str(raw).unwrap();
        let hand = r[key]["hand"].as_array().unwrap();
        assert_eq!(hand.len(), 14);
        for id in [336831, 336941, 336871] {
            assert_eq!(hand.iter().filter(|c| c["id"] == id).count(), 2);
        }
        assert_eq!(r["hand"]["index"], 829);
        assert!(snapshot::parse(r[key].to_string().as_bytes()).is_err());
    }
}
#[test]
fn submitted_observations() {
    let mut errors = vec![];
    let mut counts = (0, 0);
    for line in include_str!("live_193/observations.jsonl")
        .lines()
        .chain(include_str!("live_193/unsupported.jsonl").lines())
    {
        let r: Value = serde_json::from_str(line).unwrap();
        let p = predict(&r);
        let id = &r["play_id"];
        assert_eq!(p["hand"], r["actual_hand"], "{id}");
        assert_eq!(p["scored"], r["actual_scored"], "{id}");
        assert_eq!(p["within_play_limit"], true);
        assert_eq!(p["legal"], true);
        if r["actual_money"].is_number() {
            counts.1 += 1;
            if let Some(paths) = p["wild_outcomes"].as_array().filter(|v| !v.is_empty()) {
                assert!(
                    paths
                        .iter()
                        .any(|v| close(&v[0], &r["actual_score"])
                            && close(&v[1], &r["actual_money"])),
                    "{id}"
                );
            } else {
                assert!(close(&p["money_expected"], &r["actual_money"]), "{id}");
            }
        } else {
            counts.0 += 1;
            if p["wild_outcomes"].as_array().unwrap().is_empty()
                && !close(&p["expected"], &r["actual"])
            {
                errors.push(format!("{id} {} expected {}", p["expected"], r["actual"]));
            }
        }
    }
    assert_eq!(counts, (16, 10));
    assert!(errors.is_empty(), "{}", errors.join("\n"));
}
#[test]
fn ox_stone_position_changes_joint_support() {
    let mut r: Value =
        serde_json::from_str(include_str!("live_193/observations.jsonl").lines().nth(9).unwrap())
            .unwrap();
    let check = |r: &Value, floor: f64, mean: f64, ceiling: f64, hits: usize| {
        let p = predict(r);
        assert!(
            close(&p["floor"], &json!(floor))
                && close(&p["expected"], &json!(mean))
                && close(&p["ceiling"], &json!(ceiling))
        );
        let paths = p["wild_outcomes"].as_array().unwrap();
        assert_eq!(paths.len(), 256);
        assert_eq!(
            paths
                .iter()
                .filter(|v| close(&v[0], &json!(105757.5)) && close(&v[1], &json!(9)))
                .count(),
            hits
        );
    };
    check(&r, 15774., 89046.15087890625, 616171.875, 4);
    // Only change the scoring order, retaining all held cards and modifiers.
    r["play"].as_array_mut().unwrap().rotate_right(1);
    check(&r, 10626., 51361.17333984375, 415078.125, 0);
}
