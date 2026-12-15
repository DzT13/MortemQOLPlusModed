# Reshuffled candidate validation

**Merge and release blocked pending live Windows validation.** The Linux tests and cross-build succeeded. No Balatro executable, trusted game installation or player profile was available. The candidate has no live pass count. Earlier logs are reference observations only.

## Provenance

| Dependency | Revision used |
|---|---|
| Target branch point | DzT13/MortemQOLPlusModed main 0c4c8a6126b6bf2aade0b52042ef858aca8af0be |
| Overnight fixes | 363754c564da32387675dff6ce406f19d74b0e71 is an ancestor with identical tree |
| Other remote branches at baseline | debug/overnight-logs 0523fdc, feat/reshuffled-compatibility 116b1d2 |
| Reshuffled | 0.3.2, 0008ff7b396ad4addabb3624aa3d4aa1fa534627 |
| Steamodded | 26.1002.0, af0fdb1eb2c9e191262c128bc88bbc4da991e12d |
| LuaJIT | b82d612fe6d4d9901e63cb9fb9d7ddd201b03180 |
| Rust | stable 1.100.1, Linux x86_64, Windows GNU x86_64 cross target |
| Balatro and Lovely | No binaries used. Record G.VERSION and installed Lovely in the local replay. The README reports historical Lovely 0.10.0. |

## What the live archives establish

The [deterministic archive](https://github.com/DzT13/MortemQOLPlusModed/tree/88efd7146dd323cfc664a910fe4d035ab3184eaa/debug/parity-test) is from the earlier 0.3.2 candidate. Regression passed 53/53, parity 20/20 and Polychrome 4/4. All three overnight plays completed. The verifier recorded 112 matches, zero mismatches and 46 approximate comparisons. These 80 suite entries overlap. All remain runnable.

The [soak archive](https://github.com/DzT13/MortemQOLPlusModed/tree/833dfc905c18617890e53df0828532b808257aaa/debug/soak-test) ends at 6,740 hands, 1,046 runs, 1,045 game-over restarts, all 150 Joker types, zero stuck recoveries, forced restarts or logged autoplay errors, and a peak recorded frame of 72.7 ms. The old counters recorded 12,172 matches, 38 mismatches and 1,252 approximate comparisons. The 99.69% fraction uses only the first two counters. Each play can yield multiple comparisons. This statistic cannot measure overall accuracy or mechanic coverage.

All 49 diagnostic records reported 0.3.2. Rebuilding the corpus with `python tools/import_soak.py` requires the archive commit in the local Git object database. The checked-in corpus works without that history. The importer groups identical full snapshots and ordered plays. Each observation retains its file and one-based row, cause, dimension, original result and balance. The prediction, ordered Jokers, actual hand and scoring IDs are shared within each group.

| Cause on e0f8550 | Records | Distinct plays | New offline result |
|---|---:|---:|---|
| Debuffed Wild changed both hand and scoring list | 37 primary, 5 approximate, 2 hand | 39 | All identities match. 33 exact scores, 6 inside estimates. All 5 additional money assertions equal $0 |
| Blackboard on held debuffed red Wild | Primary 21 | 1 | 30 corrected to 10 |
| Wild cash read too early | Approximate 4, 5, 8 | 3 | All three actual scores equal the corrected modeled minimum |
| Hidden cards | Hand 2 | 1 | Unsupported, identities stay masked |

The initial failing replay reproduced all 48 visible diagnostics. The suit correction left only the three cash cases. The full test now checks 43 visible hands and ordered scoring lists, 34 deterministic scores, nine estimated scores, five deterministic settled balances and the one hidden limitation. Predictions inside an estimate do not prove the distribution. The first Head play now scores Pair with the two Twos in play order and 42 chips at 1 Mult.

### Why the three floors changed

The archived observations include scores and starting balances. **The three cash deltas below are predictions to test live.** No RNG state was inferred. A Wild dollar result adds $3 to settled hand money. It does not add to the balance used for that hand's Bull or Bootstraps calculation. Rough Gem and Gold seal still contribute during scoring.

| Approximate row | Old floor | Reconstructed scoring branch | Predicted cash and branch weight |
|---|---:|---|---|
| 4, Eye | 578 | High Card base Mult clamps to 1. Polychrome Jack and Photograph give 3, Obelisk resets, $33 gives Bootstraps +12. Castle contributes 19. 34 × 15 = 510 | +$3, 1/4 |
| 5, Small | 2500 | Flush without a Space level. Red Three included in 69 chips. Rough Gem raises $24 to $25 for Bull. Halved Mult 2 plus Abstract 18. 119 × 20 = 2380 | +$4, 3/16 |
| 8, Ox | 11418 | Most played was High Card, so Flush keeps $34. Four Fingers qualifies. Seltzer repeats Stone and two Gold-seal payments reach $40. Chips are 140 + 52 + 50 + 80. Two Holo effects and Polychrome give 33 Mult. 322 × 33 = 10626 | +$18, 1/256 |

The old fixture named `wild_card_money_bound_reaches_bull` retains its input and historical identifier. Its $10 cash branch now scores 36, with mean 152 and maximum 396. The separate $4 Rust control requires the exact pair (24, +$3). The model assumes independent evaluations. The actual repeated-key correlation and the payout timing still need live checks.

## Offline results

Linux x86-64 passed formatting, Clippy with warnings denied, 358 Rust tests (346 before this change), Linux release build and Windows GNU x86-64 cross-build. All 14 LuaJIT scripts passed, including native FFI, bridge, end to end, 39 verifier tests, 42 tactical tests and a mocked soak lifecycle. The fixture script checks 83 predictions, comprising the original 73 plus 10 focused controls. It does not run the game. Windows and macOS CI are separate.

Run from the checkout root with LuaJIT on PATH and the clean pinned checkouts in sibling directories.

```sh
(cd engine && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test && cargo build --release)
luajit tests/lua/test_ffi.lua engine/target/release/libmortemqol_engine.so
for t in tests/lua/test_*.lua; do
  [ "$t" = tests/lua/test_ffi.lua ] || luajit "$t" engine/target/release/ || exit 1
done
luajit tests/source_parity.lua engine/target/release ../resh ../smods
python3 tools/inventory.py ../resh
```

The source harness executes upstream Wild choices at controlled pool midpoints for 64 ordered paths, 17 straight sequences and 18 flush-family checks. All matched. The flush tests stub Card methods and run the pinned Steamodded final scoring pass with no optional modifiers. Caller arguments, ordered identities and evaluator behavior are checked. The base game's Card implementation is unavailable here.

## Performance

Linux release searches on the same machine. The baseline used e0f8550 with the identical benchmark drivers. Short timings vary across runs. The regular and extended drivers use eight cards and five Jokers. The Wild driver uses three Wilds among six Hearts. Its second scenario replaces Bull with Seltzer.

| Scenario | Earlier ms | Candidate ms |
|---|---:|---:|
| Ordinary median of three | 57.34 | 26.53 |
| Seven-card limit median of three | 75.88 | 30.27 |
| Ordinary Blueprint single run | 54.47 | 29.22 |
| Extended Blueprint single run | 73.45 | 28.20 |
| Ordinary Money single run | 59.20 | 37.97 |
| Extended Money single run | 73.28 | 30.16 |
| Wild and Bull median of three | 44.96 | 39.24 |
| Wild and Seltzer median of three | 266.19 | 219.27 |

Run `cargo run --release --example bench`, `cargo run --release --example bench -- --extended` and `cargo run --release --example soak_bench` in engine. Search reuses detection across Joker orders. It still simulates up to 256 Wild paths per mode per Space level. Retrigger-heavy searches can sample paths. Search timings exclude live frame delays.

## Windows staging and execution

Use an isolated Balatro installation and save with disposable **profile 3**, Lovely, Steamodded 26.1002.0 and Reshuffled 0.3.2 at the pins above. Back up saves and remove duplicate calculator installations. Autoplay changes the save, cards and run state. Never put the staged driver in a normal installation or release. Use Python 3.11+, Git and Rust with the x64 MSVC build tools. Start in PowerShell from a clean checkout. Replace the executable path if Steam uses another library.

```powershell
git switch dev/reshuffled-parity
git pull --ff-only
git rev-parse HEAD
cargo build --release --manifest-path engine/Cargo.toml
if ($LASTEXITCODE) { throw "DLL build failed" }
Get-FileHash engine/target/release/mortemqol_engine.dll -Algorithm SHA256
$game = "${env:ProgramFiles(x86)}\Steam\steamapps\common\Balatro\Balatro.exe"
$save = Join-Path $env:APPDATA Balatro
$stage = Join-Path $save 'Mods\MortemReplay'
$archive = Join-Path $save ('MortemReplay-' + (Get-Date -Format yyyyMMdd-HHmmss))
New-Item -ItemType Directory -Path $archive
function Invoke-MortemReplay([string]$Suite) {
    python tools/stage_replay.py $Suite $stage
    if ($LASTEXITCODE) { throw "Staging failed" }
    Start-Process -FilePath $game -WorkingDirectory (Split-Path $game) -Wait
    Move-Item -LiteralPath $stage -Destination (Join-Path $archive $Suite)
}
Invoke-MortemReplay focused
```

Let the runner start from the main menu. Wait for the marker, then quit the game so PowerShell can move the staged copy out of Mods. Inspect `$save\MortemQOLPlus\focused\complete` and autoplay.log. The ten controls cover the Head Pair, Goad Blackboard, three mixed Wild plays, Gold Green Joker with copy, Gold To Do List, and three additional Polychrome contexts. Require PASS, inspect each LIVE_SCORE and LIVE_MONEY and repeat the mixed plays across different runs in the soak. One successful draw does not exercise every branch. Keep failed logs before restarting. Run the other suites individually in the same shell.

```powershell
Invoke-MortemReplay regression
Invoke-MortemReplay parity
Invoke-MortemReplay polychrome_probe
Invoke-MortemReplay overnight
$env:MQOL_SEED = '2731'
$env:MQOL_HANDS = '1000'
$env:MQOL_RUNS = '0'
$env:MQOL_SECONDS = '0'
Invoke-MortemReplay soak
```

Check regression-replay-v2 (53), parity (20), polychrome-probe-v2 (4) and overnight-replay (3) under MortemQOLPlus. Require completion with no failed assertions. Preserve the marker, autoplay.log, observations and diagnostic JSONL files wherever present. Compare POLY_EFFECT with APPLIED and check actual score and cash. Staging refuses to overwrite an existing directory. Use a new archive directory before rerunning the same suite. The cross-built PE DLL tested for packaging here has SHA-256 `b88be965cb6f14fee41ba68227ca4b71022a6b3c5d557fc86d8da951a13b9e98`. A local rebuild will have its own identity. Test the exact candidate intended for distribution.

### Soak controls and evidence

* Default 1,000 settled hands. Set MQOL_HANDS to 5000 or 10000 for stress runs. Zero disables a target. At least one of hands, completed runs or active seconds must be positive. A run target stops before starting the next run. An in-flight play drains first. Hold by creating `$save\MortemQOLPlus\hold` and resume by removing it. Clear old menu, restart, scenarios and money switches before starting. Launch directly from this shell so the game inherits the variables.
* Each session writes to `MortemQOLPlus/soak/<UTC>-<seed>[-suffix]/`. The runner selects profile 3, alternates Win Now and Money, samples four decks and eight stakes, overlays a subset of real toggle entries without saving unlocks, uses registered borders and stake stickers, and requests up to the actual play limit. Verify actual deck, stake, play and discard limits, six/seven-card plays and effect coverage. Selected or held counts establish exposure only.
* Keep summary.json, COMPLETE, autoplay.log, runs.jsonl, plays.jsonl and every diagnostic. COMPLETE means the target was reached. Inspect errors, diagnostics, missing observations, advice legality, safe fallback and budget hits separately. An interrupted or unsettled play must not produce a success marker. The summary records the checkout revision at staging, staged DLL hash, mod versions, seed, counters, measured frame times and elapsed search start-to-poll times. Independently record the loader version and confirm a clean build at that revision. The seed reproduces the test generator given the same event sequence. It cannot guarantee identical game outcomes.
* Join verifier rows by play_id. verify_hand.jsonl records wrong names or ordered scoring lists independently. verify.jsonl holds deterministic errors or certified-range violations. verify_approximate.jsonl records estimate misses, including impossible modeled pairs inside both marginal intervals. unsupported.jsonl captures unsupported estimate differences during soak. search.jsonl includes failed or unavailable advice. Hidden information and unobserved transitions have separate counters. Legacy totals count comparisons. Estimated ranges now count as approximate, so the historic percentages are not directly comparable.
* The previous runner compared a serialized RNG table on the first frame outside HAND_PLAYED. That can happen before entry. Zero changes cannot establish an absence of rolls. The new test-only observer counts forwarded pseudorandom calls from submission through settlement, without examining arguments, values or hidden state. Calls can include other mods and miss local aliases. It measures activity, not random-state changes.

## Reproductions and remaining gaps

* **Overnight duplicate IDs.** Run test_parity and overnight. The first two historical logs contain 95 and 4715.71875 from ambiguous sort IDs. The subsequent reference file at debug/overnight-logs, debug/regression-replay-v2-Commit-c1e8472/autoplay.log records 308 and 202.5 for reconstructed unique IDs. The third score was 60.5. Case one deliberately supplies six selected entries with a reported cap of five. within_play_limit is false and scoring is preserved. Search will not recommend it.
* **Wild search.** Play two Aces and a Wild King without Jokers. A single King has mean (165 + 37.5 + 65 + 15) / 4 = 70.625, beating Pair at 64. A Wild Two preserves the original unscored control. The earlier fixture expected only the baseline. The single-Ace and Bull tests now require both attainable extrema and their means. Run parity for Red seals and multiple cards. Same-key pseudoseed advancement and cross-evaluation independence have not been empirically established. Three Red-sealed Wild cards at two picks exceed the budget. Sample extrema are never certified. Space and Wild use a conditional joint model. Mixed Lucky and other unmodeled chance effects lack a complete joint law.
* **Gold.** Run gold_main_poly, gold_blueprint, gold_target, gold_ticket_chad and gold_wee_state. The runner checks live numerical outcomes even though the general engine retains the tag. The trigger gate, no_retrigger, copied state changes, before-phase callbacks and interactions with third-party effects require more traces. Run the focused To Do List and Green Joker controls against the modeled before repeats.
* **Polychrome.** Run the focused probe with the exponent enabled. Historical callbacks returned 1.5 at global Mult 1 despite power 2, producing 120 versus 400 from accumulator exponentiation. Compare POLY_EFFECT and APPLIED for each owner. The required future global value is absent pre-play. The alternate path is an estimate.
* **Enhancements and transformations.** Warm the Steamodded cache with a second effective enhancement, then repeat with a cold cache. The calculator reports uncertainty in both cases and uses the cached ordered extras only on a warm cache. Try a Secured enhanced card and Vampire to check whether the failed removal counts. Try a Steel Deck with an empty then occupied enhancement slot. Death copying under locks is conservatively disabled.
* **Borders and economy.** Play an Infected Glass card alongside a Secured target and a normal card with destroy_dollars enabled. Check survival, target replacements, actual dissolve and payout separately. The transition list is conditional, does not resolve event races or model all random modifiers, and never pays a shatter. Compare a held Gold card with Mime, Red seal and a Green sticker at cashout. The component forecast estimates direct Mime and Red seal repetitions. Copied Mime, changing balances and some deck-side effects remain unresolved. Check Broken Joker destruction, Bloody zero-dollar loss and Death deck removal in separate rounds. Infinite ante is recorded. Alter cinematic state, NANINF victory and external big-number mods are unsupported.
* **Tactics.** For Three Pair hold AA KK Q 2 and put three Queens among four remaining cards. The one-card draw helper reports three outs. It only enumerates visible hands of size 6–10, one discard and six/seven-card candidate plays. Multi-draw custom targets, arbitrary suit/rank mods, ties in overlapping straight paths, order-dependent state changes and exhaustive consumable optimization remain open. Border Spectrals have a clone helper only. The modified destructive and random Spectrals in spectral_no_negatives.lua do not generate recommendations. Planet advice tests the current best selection, so it can miss a new optimum.
* **Verification.** Status fields separate score, money, hand legality, transitions and search. The legacy chance envelope is still used for some comparisons. No general certified-range claim is made. Capture nonstandard blind callbacks, unknown flags nested in runtime metadata, unsupported Joker state and ambiguous hand order as minimal fixtures before extending coverage.
