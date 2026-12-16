//! Windows validation against the archived submission, never the search request.
use mortemqol_engine::score::score_request;
use serde_json::{json, Value};

fn replay(r: &Value) -> Value {
    let request = json!({"play":r["play"],"snapshot":r["snapshot"]});
    serde_json::from_slice(&score_request(request.to_string().as_bytes()).unwrap()).unwrap()
}

#[test]
fn windows_validation() {
    let mut counts = [0; 8];
    let mut failed = vec![];
    for line in include_str!("live_d96/plays.jsonl").lines() {
        let r: Value = serde_json::from_str(line).unwrap();
        let id: usize =
            r["play_id"].as_str().unwrap().split('-').next_back().unwrap().parse().unwrap();
        let p = replay(&r);
        let v = &r["verification"];
        assert_eq!(r["play"], r["emplaced"]);
        assert_eq!(r["scheduled"], r["play"]);
        assert_eq!(r["snapshot_id"], v["snapshot_id"]);
        counts[0] += 1;
        for d in r["diagnostics"].as_array().unwrap() {
            assert_eq!(d["actual_play"], r["play"]);
            let dim = d["dimension"].as_str().unwrap();
            let file = d["file"].as_str().unwrap();
            let n = match (file, dim) {
                ("verify", "score") => 1,
                ("verify", "money") => 2,
                ("verify_approximate", "score") => 3,
                ("verify_approximate", "money") => 4,
                ("verify_approximate", "joint") => 5,
                ("verify_hand", "identity") => 6,
                ("unsupported", "score" | "money") => 7,
                _ => panic!("{d}"),
            };
            counts[n] += 1;
            let close = |a: f64, b: f64| (a - b).abs() <= 1e-10 * b.abs().max(1.);
            let actual = |key: &str| v[key].as_f64().unwrap();
            let pred = |key: &str| p[key].as_f64().unwrap();
            let ok = match n {
                1 | 3 => {
                    let a = actual("actual_score");
                    assert_eq!(d["actual"], v["actual_score"]);
                    close(pred("expected"), a)
                        || (n == 3
                            && p["has_chance"] == true
                            && pred("floor") <= a
                            && a <= pred("ceiling"))
                }
                2 | 4 => close(pred("money_expected"), actual("actual_money")),
                5 => {
                    close(pred("expected"), actual("actual_score"))
                        && close(pred("money_expected"), actual("actual_money"))
                }
                6 => p["hand"] == d["actual_hand"] && p["scored"] == d["actual_scored"],
                _ => r["prediction"]["confidence"][dim] == "unsupported",
            };
            if !ok {
                failed.push((id, n));
            }
        }
    }
    assert_eq!(counts, [193, 43, 2, 12, 2, 7, 32, 200]);
    assert!(failed.is_empty(), "{failed:?}");
}
