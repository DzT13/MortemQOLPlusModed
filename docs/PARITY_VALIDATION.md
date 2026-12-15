# Reshuffled candidate validation

**Release gate open.** The Linux tests and cross-build succeeded. No Balatro executable, trusted game installation or player profile was available. The candidate has no live pass count. Earlier logs are reference observations only.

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

## Offline results

All four CI commands below passed on Linux. The baseline had 332 Rust passes and the candidate has 346. The candidate counts are 3 library, 5 coverage, 19 hand detection, 99 direct Joker, 41 stateful Joker, 3 replay, 83 base scoring, 24 money, 4 property, 48 search and 17 snapshot tests. No ignored failures.

At baseline, 10 of 12 Lua scripts passed. On Linux, test_bridge and test_end_to_end stopped at “no native engine for Linux”. The bridge and native test staging now recognize Linux ELF libraries. All 13 candidate scripts passed, including native FFI, bridge, end to end, 30 snapshot checks, 38 tactical checks, 35 verifier checks and the new offline fixture test. macOS and Windows CI were not executed.

Run from the checkout root with LuaJIT on PATH. Use the matching dylib or DLL for the direct FFI argument on other platforms.

```sh
(cd engine && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test && cargo build --release)
luajit tests/lua/test_ffi.lua engine/target/release/libmortemqol_engine.so
for t in tests/lua/test_*.lua; do
  [ "$t" = tests/lua/test_ffi.lua ] || luajit "$t" engine/target/release/ || exit 1
done
luajit tests/source_parity.lua engine/target/release ../resh ../smods
python3 tools/inventory.py ../resh
```

The last two commands require clean upstream checkouts at the pins above. The source harness loads the actual Wild calculation and supplies midpoints for each successive pool index. It checks all 4, 12, 24 and 24 ordered choices for one through four picks, including support and means for a single Ace. It also loads the actual custom hand evaluators and Steamodded get_straight for 17 ordered six/seven-rank runs. It uses mock card objects. It does not test game RNG or the final score accumulator.

test_parity evaluates predictions for three reconstructed overnight plays, 50 other regression cases and 20 additional cases. It uses fixture values and synthetic visible snapshots. Its four search cases call the native worker. It cannot exercise card transformations in the game, live identities, delayed callbacks or animation queues.

## Performance

Release example, eight visible cards, five Jokers, one machine. Median of three timed searches after the two additional scenarios. Values in ms. The extended run changes the allowed play size to seven. The benchmark does not contain Wild Cards.

| Scenario | Baseline | Candidate |
|---|---:|---:|
| Ordinary median | 67.04 | 58.25 |
| Extended median | 92.26 | 74.40 |
| Ordinary Blueprint single run | 66.83 | 54.81 |
| Extended Blueprint single run | 84.86 | 71.05 |
| Ordinary Money single run | 69.61 | 55.91 |
| Extended Money single run | 84.95 | 73.93 |

Run `cargo run --release --example bench` and `cargo run --release --example bench -- --extended` in engine. The baseline used the same benchmark driver at f01cce9 before any Rust engine changes. Short runs are noisy. Wild evaluation can cost up to 256 branch simulations per mode and Space Joker level, and the synchronous discard advisor can perform 4,096 subset checks. Frame time, pathological combinations and OS-specific performance remain unmeasured.

## Live replay on Windows

Use a disposable Balatro save with **profile 3** and an isolated Mods directory. The runner actually changes cards, starts runs, plays hands and writes logs. Keep a normal installation separate. Start with no other copy of this calculator in Mods. Install the pinned Reshuffled and Steamodded and log the exact game, loader and other mod versions. From the candidate root run the following in PowerShell.

```powershell
Push-Location engine
cargo build --release
Pop-Location
python tools/stage_replay.py regression "$env:APPDATA\Balatro\Mods\MortemReplay"
```

The helper copies the DLL and exactly one driver into a fresh directory. To exercise the cross-built DLL from the development archive, append `--dll native/windows/mortemqol_engine.dll` instead of rebuilding. The cross-build SHA-256 was 64aaabb1deb6db0c99fb2b16ab2a4f5fde24eb156fd8e15f994ac876f1e3b391. It was staged in isolated development copies and inspected as PE, never loaded into Balatro.

Launch Balatro once per suite. After completion, exit the game and move the staged folder outside Mods before staging the next suite. Repeat the staging command with parity, polychrome_probe, overnight and soak in place of regression. Soak is randomized and separate. Remove the replay mod after testing. Normal builds never append a driver.

Read the LÖVE save folder under MortemQOLPlus. Check regression-replay-v2 (53), parity (20), polychrome-probe-v2 (4) and overnight-replay (3). Preserve autoplay.log and complete for each run. Require zero failed assertions and inspect verify.jsonl, verify_hand.jsonl, verify_approximate.jsonl and observations.jsonl where present. The first three must be empty or absent for a clean regression run. Observations include the prediction, ordered snapshot Jokers and play, actual score and, when captured, scoring identities and settled money. Probe APPLIED lines distinguish the Steamodded parameter from Lua-global Mult. Check the exact DLL intended for release again after any rebuild.

## Reproductions and remaining gaps

* **Overnight duplicate IDs.** Run test_parity and overnight. The first two historical logs contain 95 and 4715.71875 from ambiguous sort IDs. The subsequent reference file at debug/overnight-logs, debug/regression-replay-v2-Commit-c1e8472/autoplay.log records 308 and 202.5 for reconstructed unique IDs. The third score was 60.5. Case one deliberately supplies six selected entries with a reported cap of five. within_play_limit is false and scoring is preserved. Search will not recommend it.
* **Wild search.** Play two Aces and a Wild King without Jokers. A single King has mean (165 + 37.5 + 65 + 15) / 4 = 70.625, beating Pair at 64. A Wild Two preserves the original unscored control. The earlier fixture expected only the baseline. The single-Ace and Bull tests now require both attainable extrema and their means. Run parity for Red seals and multiple cards. Same-key pseudoseed advancement and cross-evaluation independence have not been empirically established. Three Red-sealed Wild cards at two picks exceed the budget. Sample extrema are never certified. Mixed Lucky, Space and Wild effects lack a complete joint law.
* **Gold.** Run gold_main_poly, gold_blueprint, gold_target, gold_ticket_chad and gold_wee_state. The runner checks live numerical outcomes even though the general engine retains the tag. The trigger gate, no_retrigger, copied state changes, before-phase callbacks and interactions with third-party effects require more traces. Gold on a before-only ability such as To Do List can underpredict.
* **Polychrome.** Run the focused probe with the exponent enabled. Historical callbacks returned 1.5 at global Mult 1 despite power 2, producing 120 versus 400 from accumulator exponentiation. Compare POLY_EFFECT and APPLIED for each owner. The required future global value is absent pre-play. The alternate path is an estimate.
* **Enhancements and transformations.** Warm the Steamodded cache with a second effective enhancement, then repeat with a cold cache. The calculator reports uncertainty in both cases and scores only the primary. Try a Secured enhanced card and Vampire to check whether the failed removal counts. Try a Steel Deck with an empty then occupied enhancement slot. Death copying under locks is conservatively disabled.
* **Borders and economy.** Play an Infected Glass card alongside a Secured target and a normal card with destroy_dollars enabled. Check survival, target replacements, actual dissolve and payout separately. The transition list is conditional, does not resolve event races or model all random modifiers, and never pays a shatter. Compare a held Gold card with Mime, Red seal and a Green sticker at cashout. The component forecast omits Mime, seal repetitions, changing balances and some deck-side effects. Check Broken Joker destruction, Bloody zero-dollar loss and Death deck removal in separate rounds. Infinite ante is recorded. Alter cinematic state, NANINF victory and external big-number mods are unsupported.
* **Tactics.** For Three Pair hold AA KK Q 2 and put three Queens among four remaining cards. The one-card draw helper reports three outs. It only enumerates visible hands of size 6–10, one discard and six/seven-card candidate plays. Multi-draw custom targets, arbitrary suit/rank mods, ties in overlapping straight paths, order-dependent state changes and exhaustive consumable optimization remain open. Border Spectrals have a clone helper only. The modified destructive and random Spectrals in spectral_no_negatives.lua do not generate recommendations. Planet advice tests the current best selection, so it can miss a new optimum.
* **Verification.** Status fields separate score, money, hand legality, transitions and search. The legacy chance envelope is still used for some comparisons. No general certified-range claim is made. Capture nonstandard blind callbacks, unknown flags nested in runtime metadata, unsupported Joker state and ambiguous hand order as minimal fixtures before extending coverage.
