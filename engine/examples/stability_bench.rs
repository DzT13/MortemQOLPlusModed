//! Compare the complete publication sequence and measure each search stage.
use mortemqol_engine::{search, snapshot};
use serde_json::{json, Value};
use std::time::Instant;
fn main() {
    let requests = include_str!("../tests/live_b93/slow.jsonl");
    let stages = include_str!("../tests/live_b93/stages.jsonl");
    let filter = std::env::args().nth(1).map(|arg| arg.parse::<usize>().expect("case number"));
    assert!(filter.is_none_or(|i| i < requests.lines().count()));
    assert_eq!(requests.lines().count(), stages.lines().count());
    for (i, (line, baseline)) in requests.lines().zip(stages.lines()).enumerate() {
        if filter.is_some_and(|n| n != i) {
            continue;
        }
        let r: Value = serde_json::from_str(line).unwrap();
        let s = snapshot::parse(r["request"].to_string().as_bytes()).unwrap();
        let mut times = vec![];
        let mut expected = None;
        for _ in 0..if filter.is_some() { 1 } else { 3 } {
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
        eprintln!("{} stage and total ms {:?}", r["id"], times[times.len() / 2]);
        let output = json!({"id":r["id"],"results":expected});
        assert_eq!(output.to_string(), baseline);
    }
}
