use mortemqol_engine::score::score_request;
use serde_json::{json, Value};

fn inside(x: f64, a: &Value, b: &Value) -> bool {
    let eps = x.abs().max(1.0) * 1e-9;
    a.as_f64().unwrap() <= x + eps && b.as_f64().unwrap() >= x - eps
}

#[test]
fn archived_soak() {
    let mut failures = vec![];
    let mut confidence = (0, 0, 0);
    let mut totals = (0, 0, 0, 0);
    for line in include_str!("soak_032.jsonl").lines() {
        let r: Value = serde_json::from_str(line).unwrap();
        let req = json!({"snapshot":r["snapshot"],"play":r["play"]});
        let p: Value =
            serde_json::from_slice(&score_request(req.to_string().as_bytes()).unwrap()).unwrap();
        match p["confidence"]["score"].as_str().unwrap() {
            "deterministic" => confidence.0 += 1,
            "estimate" => confidence.1 += 1,
            "unsupported" => confidence.2 += 1,
            other => panic!("unexpected confidence {other}"),
        }
        totals.0 += 1;
        for obs in r["observations"].as_array().unwrap() {
            totals.1 += 1;
            let id = &obs["source"];
            if obs["cause"] == "hidden_information" {
                assert_eq!(p["confidence"]["legality"], "unsupported");
                assert!(p["approximate"].as_array().unwrap().contains(&json!("hidden_card")));
                for card in
                    r["snapshot"]["hand"].as_array().unwrap().iter().filter(|c| c["hidden"] == true)
                {
                    assert_eq!(card.as_object().unwrap().len(), 2);
                }
                totals.2 += 1;
                continue;
            }
            if p["hand"] != r["actual_hand"] || p["scored"] != r["actual_scored"] {
                failures.push(format!(
                    "{id} {} {:?} vs {} {:?}",
                    p["hand"], p["scored"], r["actual_hand"], r["actual_scored"]
                ));
            }
            let actual = obs["actual"].as_f64().or_else(|| obs["actual_score"].as_f64()).unwrap();
            if obs["cause"] == "wild_cash_timing" {
                // Cash is the model's branch implication, not an observation.
                let (cash, branch_probability) = match id.as_str().unwrap() {
                    "verify_approximate:4" => (3., 0.25),
                    "verify_approximate:5" => (4., 0.1875),
                    "verify_approximate:8" => (18., 1. / 256.),
                    _ => unreachable!(),
                };
                let pairs = p["wild_outcomes"].as_array().unwrap();
                let weights = p["wild_probabilities"].as_array().unwrap();
                assert_eq!(weights.len(), pairs.len());
                assert!(
                    pairs.iter().zip(weights).any(|(v, w)| v[0].as_f64() == Some(actual)
                        && v[1].as_f64() == Some(cash)
                        && w.as_f64() == Some(branch_probability)),
                    "{id}"
                );
                assert!(
                    (weights.iter().map(|v| v.as_f64().unwrap()).sum::<f64>() - 1.).abs() < 1e-9
                );
                assert_eq!(p["floor"].as_f64(), Some(actual), "{id}");
            }
            if p["confidence"]["score"] == "deterministic" {
                assert!(inside(actual, &p["expected"], &p["expected"]), "{id}");
            }
            if !inside(actual, &p["floor"], &p["ceiling"]) {
                failures
                    .push(format!("{id} score {actual} outside {}..{}", p["floor"], p["ceiling"]));
            }
            if let Some(m) = obs["actual_money"].as_f64() {
                totals.3 += 1;
                assert_eq!(p["confidence"]["money"], "deterministic", "{id}");
                assert_eq!(p["money_expected"].as_f64(), Some(m), "{id}");
                if !inside(m, &p["money_floor"], &p["money_ceiling"]) {
                    failures.push(format!(
                        "{id} money {m} outside {}..{}",
                        p["money_floor"], p["money_ceiling"]
                    ));
                }
            }
        }
    }
    assert_eq!(confidence, (34, 9, 1));
    assert_eq!(totals, (44, 49, 1, 5));
    assert!(failures.is_empty(), "{}", failures.join("\n"));
}
