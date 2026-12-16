//! Median full search time for a controlled six-card Wild-heavy hand.
use mortemqol_engine::{search, snapshot};
use serde_json::json;
use std::time::Instant;
fn main() {
    for (repeat, picks) in [(false, 1), (true, 1), (false, 2), (true, 2)] {
        let hand = (0..6)
            .map(|i| {
                json!({"id":i,"rank":([14,13,10,8,6,3][i]),"suit":"Hearts",
            "enh":if i<3 {Some("m_wild")} else {None}})
            })
            .collect::<Vec<_>>();
        let mut v = json!({"schema":1,"hand":hand,"jokers":[{"id":8,"key":"j_bull","ab":{"extra":2}}],
            "round":{"dollars":10},"reshuffled":{"enabled":true,"max_played_cards":6},
            "levels":{"High Card":{"chips":5,"mult":1},"Flush":{"chips":35,"mult":4}}});
        if repeat {
            v["jokers"][0] = json!({"id":8,"key":"j_selzer","ab":{"extra":10}});
        }
        v["reshuffled"]["effects"] = json!({"wild_pick":picks});
        let mut status = None;
        let s = snapshot::parse(v.to_string().as_bytes()).unwrap();
        let mut times = vec![];
        for _ in 0..3 {
            let start = Instant::now();
            search::run(&s, &|| false, &mut |r| {
                if r.done {
                    assert!(r.best.is_some());
                    status = Some((r.budget_hit, r.approximate.clone()));
                }
            });
            times.push(start.elapsed());
        }
        times.sort();
        println!(
            "Seltzer={repeat} picks={picks} median {:?} (budget_hit, tags) {:?}",
            times[1],
            status.unwrap()
        );
    }
}
