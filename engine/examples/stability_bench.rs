//! Compare the complete publication sequence and measure each search stage.
use mortemqol_engine::{search, snapshot};
use serde_json::{json, Value};
use std::time::Instant;
fn main() {
    for line in include_str!("../tests/live_b93/slow.jsonl").lines() {
        let r: Value = serde_json::from_str(line).unwrap();
        let s = snapshot::parse(r["request"].to_string().as_bytes()).unwrap();
        let mut times = vec![];
        let mut expected = None;
        for _ in 0..3 {
            let mut start = Instant::now();
            let mut phases = vec![];
            let mut results = vec![];
            search::run(&s, &|| false, &mut |v| {
                phases.push(start.elapsed().as_secs_f64() * 1000.);
                results.push(v.to_json());
                start = Instant::now();
            });
            assert_eq!(results.last().unwrap()["done"], true);
            assert_eq!(expected.get_or_insert_with(|| results.clone()), &results);
            phases.push(phases.iter().sum());
            times.push(phases);
        }
        times.sort_by(|a, b| a.last().unwrap().total_cmp(b.last().unwrap()));
        eprintln!("{} stage and total ms {:?}", r["id"], times[1]);
        println!("{}", json!({"id":r["id"],"results":expected}));
    }
}
