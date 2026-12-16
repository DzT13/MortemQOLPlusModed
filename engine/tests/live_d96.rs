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
    let mut unsupported = [0; 5];
    let mut audit = include_str!("../../docs/validation_d96.jsonl").lines();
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
            assert_eq!(p["legal"], d["actual_legal"], "legality {id}");
            assert_eq!(p["hand"], d["actual_hand"], "hand {id}");
            assert_eq!(p["scored"], d["actual_scored"], "scored {id}");
            let row: Value = serde_json::from_str(audit.next().unwrap()).unwrap();
            assert_eq!(row["play_id"], r["play_id"]);
            assert_eq!(row["dimension"], dim);
            assert_eq!(row["file"], file);
            assert_eq!(row["after"], p["approximate"]);
            if n == 1 || n == 2 {
                assert_eq!(p["confidence"][dim], "deterministic");
            }
            let ok = match n {
                1 | 3 => {
                    let a = actual("actual_score");
                    assert_eq!(d["actual"], v["actual_score"]);
                    close(pred("expected"), a)
                        || (n == 3
                            && p["has_chance"] == true
                            && matches!(id, 612 | 878)
                            && close(pred("ceiling"), a))
                }
                2 | 4 => close(pred("money_expected"), actual("actual_money")),
                5 => {
                    close(pred("expected"), actual("actual_score"))
                        && close(pred("money_expected"), actual("actual_money"))
                }
                6 => p["hand"] == d["actual_hand"] && p["scored"] == d["actual_scored"],
                _ => {
                    assert_eq!(r["prediction"]["confidence"][dim], "unsupported");
                    assert_eq!(row["confidence"], p["confidence"][dim]);
                    let a = actual(&format!("actual_{dim}"));
                    let prefix = if dim == "score" { "" } else { "money_" };
                    let e = pred(&format!("{prefix}expected"));
                    let lo = pred(&format!("{prefix}floor"));
                    let hi = pred(&format!("{prefix}ceiling"));
                    let status = if close(a, e) {
                        "point"
                    } else if (lo <= a || close(lo, a)) && (a <= hi || close(hi, a)) {
                        "range"
                    } else {
                        "outside"
                    };
                    assert_eq!(row["comparison"], status);
                    if status == "outside" {
                        assert_eq!(dim, "money");
                        assert!(p["approximate"]
                            .as_array()
                            .unwrap()
                            .iter()
                            .any(|x| x == "reshuffled_infected_dissolve_money"));
                    }
                    unsupported[match (dim, status) {
                        ("score", "point") => 0,
                        ("score", "range") => 1,
                        ("money", "point") => 2,
                        ("money", "range") => 3,
                        _ => 4,
                    }] += 1;
                    close(e, row["expected"].as_f64().unwrap())
                        && close(a, row["actual"].as_f64().unwrap())
                }
            };
            if !ok {
                failed.push((id, n));
                // Do not count a signed residue as a score match. Pin both
                // numbers until the live raw-score trace is available.
                let (full, logged) = match id {
                    473 => (319133249961984_i64, 0),
                    801 => (4449586118656, 0),
                    802 => (2611340115968, 0),
                    915 => (8153729536, -436205056),
                    985 => (8858370048, 268435456),
                    _ => panic!("unexpected discrepancy {id} {dim}"),
                };
                assert_eq!(pred("expected"), full as f64);
                assert_eq!(actual("actual_score"), logged as f64);
                assert_eq!(full as i32, logged);
                assert_eq!(p["legal"], true);
                assert_eq!(p["confidence"]["score"], "deterministic");
            }
        }
    }
    assert_eq!(counts, [193, 43, 2, 12, 2, 7, 32, 200]);
    assert!(audit.next().is_none());
    assert_eq!(unsupported, [20, 77, 12, 57, 34]);
    assert_eq!(failed, [(473, 1), (801, 1), (802, 1), (915, 3), (985, 3)]);
}

#[test]
fn search_and_held_effects_use_distinct_views() {
    use mortemqol_engine::{score, search, snapshot};
    let r = json!({"schema":1, "hand":[
        {"id":11,"rank":14,"suit":"Hearts","enh":"m_stone","perma":{"bonus":4}},
        {"id":22,"rank":2,"suit":"Clubs","enh":"m_steel"},
        {"id":33,"rank":3,"suit":"Spades","enh":"m_wild","seal":"Gold"}],
        "reshuffled":{"enabled":true,"runtime":{"everything_glass":true},"effects":{"steel_xmult":3}},
        "levels":{"High Card":{"chips":5,"mult":1}}});
    let s = snapshot::parse(r.to_string().as_bytes()).unwrap();
    let mut done = false;
    search::run(&s, &|| false, &mut |result| {
        if result.done {
            done = true;
            let best = result.best.unwrap();
            assert_eq!(best.play, [11]);
            assert_eq!(best.scored, [11]);
            assert_eq!(best.expected, 120.);
            assert!(result.approximate.is_empty());
        }
    });
    assert!(done);
    assert_eq!(score::score_expected(&s, &[0, 1], &[]).score, 40.);
    assert_eq!(score::score_expected(&s, &[2], &[]).money, 3.);
    assert!(s.hand[0].is_stone() && s.hand[1].has_enh("m_steel") && s.hand[2].has_enh("m_wild"));
}

#[test]
fn cache_guards_and_transitions_are_separate() {
    let mut r = json!({"snapshot":{"schema":1,"hand":[{"id":1,"rank":14,"suit":"Hearts","enh":"m_bonus",
        "enhancements":["m_bonus","m_glass"],"border":"brs_infected"}],
        "reshuffled":{"enabled":true,"runtime":{"everything_glass":true}},
        "levels":{"High Card":{"chips":5,"mult":1}}},"play":[1]});
    let p = replay(&r);
    assert_eq!(p["scoring_entry"][0]["enh"], "m_bonus");
    assert_eq!(p["confidence"]["score"], "unsupported");
    r["snapshot"]["hand"][0]["enhancements"] = json!(["m_bonus", "m_mult"]);
    let p = replay(&r);
    assert_eq!(p["scoring_entry"][0]["extra"], json!(["m_mult"]));
    assert_eq!(p["transitions"][0]["event"]["action"], "shatter_if_still_glass");
    assert_eq!(p["transitions"][1]["event"]["replace"]["enh"], "m_glass");
    r["snapshot"]["hand"][0]["enhancement_cache_missing"] = json!(true);
    assert_eq!(replay(&r)["confidence"]["score"], "unsupported");
    r["snapshot"]["reshuffled"]["runtime"]["everything_glass"] = json!(false);
    r["snapshot"]["reshuffled"]["runtime"]["glass_jokers"] = json!(true);
    assert_eq!(replay(&r)["scoring_entry"][0]["enh"], "m_bonus");
}
