//! Replay the slowest bound Windows requests. Wall time here excludes polling.
use mortemqol_engine::{search, snapshot};
use serde_json::Value;
use std::time::Instant;

fn main() {
    for line in include_str!("../tests/live_d96/slow.jsonl").lines() {
        let row: Value = serde_json::from_str(line).unwrap();
        let s = snapshot::parse(row["request"].to_string().as_bytes()).unwrap();
        let mut times = vec![];
        let mut budget = false;
        for _ in 0..3 {
            let start = Instant::now();
            let mut done = false;
            search::run(&s, &|| false, &mut |r| {
                if r.done {
                    assert!(r.best.is_some());
                    budget = r.budget_hit;
                    done = true;
                }
            });
            assert!(done);
            times.push(start.elapsed());
        }
        times.sort();
        println!("{} median {:?} budget={budget}", row["snapshot_id"], times[1]);
    }
}
