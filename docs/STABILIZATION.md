# Reshuffled 0.3.2 stabilization

## Broken Windows validation at f4a721c

**25/25 passed in one run.** The dedicated suite is complete. No further Windows replay is needed for this runner correction. PR #3 remains draft. The six soak totals below exclude this separate run.

The [Windows ZIP](https://github.com/DzT13/MortemQOLPlusModed/blob/dbcc8522e35652464b4fbbef9c6171abbd8b93e3/debug/parity-validation-8c6d63e/broken-validation-f4a721c.zip) has SHA-256 `143b646db2a98d53c3b8e8a4e15dede2310e8185a8e40ecb49e2bfcfcb3b2eae`. The build record, staged metadata and all 75 bindings identify checkout `f4a721ca7a1dcd109df2fdb2c906e7bdfd887e3b` and DLL SHA-256 `7ea3ef0c4038526b42b527721336b48329e83ca550b2ca823f543db6a37be56a`. The recorded hash matches the earlier Windows DLL. The ZIP contains no binary to rehash.

The [independent replay](../tools/audit_broken.py) checks 25 selections, 25 submissions and 25 settlements against the Lua fixtures and the native release engine. All 50 numeric comparisons are deterministic and exact. All blind decisions, hand names, submitted IDs and ordered scoring lists agree. The runner recorded zero failed assertions and all five diagnostic files are empty.

* **Movement.** The opening eight draws finished before setup. The Bonus Ace (959) stayed alone through submission, entered play as Glass and settled at 32 and $0. The only snapshot difference was the empty Joker area's limit refreshing from 1 to 8 on the first case. Predictions were unchanged. No fixture scheduled a refill between setup and submission. All 42 hand-to-play schedules match the ordered insertions. Forty cards became Glass, one was already Glass and one Secured Bonus stayed Bonus.
* **Control outcomes.** Steel lost immunity and scored 5. Wild cleared its debuff and scored 32. Held Steel remained held and the hand scored 48. Gold Foil paid $3 on 132. Ordinary and Glass Suit Mult scored 80 and 32. Psychic rejected the one-card play and settled at zero. The legal seven-card Straightest scored 413416372043776 in the round calculation, raw verifier string and serialized settlement.
* **Scope.** The Infected control forwarded one RNG call and settled at $0. It provides no new evidence for delayed $10 credits. The successful run validates fixture isolation and leaves the earlier interruption's exact cause unknown. The broader compatibility limits below still apply.
* **Loader diagnostic.** Steamodded ignored the Thunderstore `manifest.json` because it lacks a Steamodded mod ID. The separate `MortemQOL.json` supplies the mod metadata. Lovely logged the native engine loading and the runner passed preflight.

To reproduce on Linux with LuaJIT, Python 3.11+ and Rust, run from the repository root.

```sh
git fetch origin debug/overnight-logs
cargo build --locked --release --manifest-path engine/Cargo.toml
python3 tools/audit_broken.py
```

## Windows validation at 8c6d63e

The original archive below preserves the interrupted Broken attempt. The [subsequent run](#broken-windows-validation-at-f4a721c) used the same DLL and the corrected development runner.

| Identity | Value |
|---|---|
| [Owner archive](https://github.com/DzT13/MortemQOLPlusModed/tree/58808fac2ac081431ec30f375c22ec95f25549e2/debug/parity-validation-8c6d63e) | ZIP SHA-256 `fc9f14893e300ec7b07a67a55a7a719c62c694ec4e218c28de57a45faf7ae168` |
| Staged commit | `8c6d63e43f8cd88e884b8ddff1e924edf0f26db3` |
| Windows DLL reported by the six summaries and structured bindings | SHA-256 `7ea3ef0c4038526b42b527721336b48329e83ca550b2ca823f543db6a37be56a` |
| Logged versions | Balatro 1.0.1o-FULL, Reshuffled 0.3.2, Steamodded 26.1002.0, Lovely 0.10.0, MortemQOLPlus 1.2.1 |
| Runner correction | `5257ebc82512f76e45898a83a76b4b5ed0c9fe3e` |
| Audit and inventory | `8a6413a` |

The [audit](../tools/audit_8c6.py) checks the ZIP hash and CRC, imports directly from Git and replays bound inputs with the Linux release library. The archive contains logs, so the Windows binary identity is the recorded hash. The standalone overnight log lacks a build binding. PR #3 was draft at the candidate with 53 commits and no discussion or review entries when work resumed.

| Windows gate | Completed | Independent check |
|---|---:|---|
| Stabilization | 3/3 | 12 and +$8, 7.5 and $0, 1265 and $0 |
| Focused | 10/10 | All ten settlements including the Red Seal and Gold controls |
| Regression | 53/53 | 52 settlements plus the prediction-only active Gold control |
| Parity | 20/20 | Includes 12 Wild joint controls |
| Polychrome | 4/4 | Four settlements |
| Overnight | 3/3 | Completion marker, three result lines and six matches. Only the over-limit play has a full diagnostic input |
| Dedicated Broken | **Incomplete** | One selection, zero submissions or settlements, empty completion marker |

The five completed structured suites provide 90 selected and 89 submitted predictions. All replayed classifications, ordered scoring IDs, limits, confidence and point predictions and bounds agree with the recorded predictions. All 18 observed joint pairs remain reachable. The hidden Joker control settled at 144 against a visible-only projection of 16. Its score, cash and legality remain unsupported. Neither its missing state nor the prediction-only control counts as a verified live score.

### Soak results

All six sessions reached their stop conditions with **1,496/1,496 hands, 1,847 matches, 1,145 approximate comparisons, zero deterministic mismatches, zero autoplay or verifier errors, zero stuck recoveries and zero forced restarts**. These numeric counters exclude the structured suites. All selected snapshots matched submissions. Each play and snapshot ID joined through settlement. All 6,255 bound hand-to-play schedules, insertions, projected primary enhancements and debuffs agree in order. All 1,496 names, ordered scoring lists and blind decisions agree. Later moves without a play ID are outside this check.

| Session on 2026-12-17, seed 2731 | Hands | Matches | Approximate | Budget limited | Slow / total polls | Poll median / p95 / p99 / peak, ms |
|---|---:|---:|---:|---:|---:|---|
| 173700 Broken baseline | 100 | 170 | 30 | 1 | 0 / 317 | 15.78 / 402.36 / 531.08 / 768.36 |
| 174726 Broken all | 100 | 115 | 85 | 17 | 67 / 222 | 655.90 / 2228.00 / 3667.72 / 4208.98 |
| 180138 Death baseline | 100 | 132 | 68 | 8 | 0 / 318 | 14.94 / 421.42 / 589.22 / 665.82 |
| 181551 Death all | 100 | 98 | 102 | 47 | 38 / 273 | 402.19 / 1590.30 / 2166.96 / 2795.97 |
| 182724 baseline matrix | 96 | 192 | 0 | 0 | 0 / 407 | 5.69 / 12.98 / 16.67 / 31.29 |
| 184612 mixed | 1,000 | 1,140 | 860 | 224 | 103 / 3074 | 70.08 / 799.30 / 1561.42 / 3546.67 |

All 920 deterministic scores and 927 deterministic cash deltas agree. Of 1,145 approximate comparisons, 181 score and 178 cash estimates contain the outcome. The other 786 dimensions are unsupported. Float checks use the existing 1e-9 relative or absolute tolerance. All 1,496 Windows integer probes formatted 4294967296 as 0. The precise round calculation, last score, verifier string and numeric JSON agree for every hand, including 55 above 2147483647. This cannot recover the old truncated values.

### Diagnosis of the original Broken interruption

The proven defect is in fixture scheduling. The runner started setup on the first SELECTING_HAND update, replaced eight cards with a Bonus Ace and left the hand limit at eight. It used only a timer before submission. [Steamodded handle_card_limit](https://github.com/Steamodded/smods/blob/af0fdb1eb2c9e191262c128bc88bbc4da991e12d/src/utils.lua#L3934-L3975) can enqueue a second event during DRAW_TO_HAND. The first event clears draw_queued. The second checks current free slots and can still run in SELECTING_HAND. The [pinned-source test](../tests/source_parity.lua) reproduces a refill of seven versus zero with capacity set to one.

The 8c6d63e trace shows eight initial arrivals, eight removals, fixture object 839, High Card 32 (5 + 11, doubled by projected Glass), then seven deck-to-hand schedules. It ends before any of those seven arrivals. No play, timeout, exception or settlement is logged. The earlier passing b938a9e trace shares this prefix, then records seven arrivals, an eight-card submission and score 32. The new stabilization run also grew from three cards to eight on its first case. Thus the runner demonstrably allowed unrelated cards into fixtures. The seven calls fit a single refill. They cannot prove a loop, the cause of process termination or a gameplay failure. The two new Broken soaks completed 200 hands. No evidence supports a scoring change.

The [runner](../tests/ingame/autoplay_regression.lua) now waits for the queue callback and 0.8 seconds without movement, checks controller, area, draw and verifier readiness, and sizes the Broken hand to the fixture. It refreshes the Steamodded limit after creation, checks exact card and highlighted membership before calling play, and still requires matching submission, entry and settlement. It logs state changes, waits and submission attempts. A changed fixture fails explicitly. A stalled queue still hits the 120-second watchdog. No forced state advance or retry. The [runner test](../tests/lua/test_broken_runner.lua) exercises delayed draws, controller lock, one submission, pending settlement, object substitution and timeout. The subsequent Windows run passed all 25 cases.

### Remaining compatibility limits

[Per-session counts](coverage_8c6.json) and the [810-row inventory](unsupported_8c6.jsonl) cover 786 soak and 24 structured unsupported dimensions. The inventory joins all 293 soak diagnostics and the single structured diagnostic. It includes point agreements, which the diagnostic files omit. Tags overlap.

* **Unsupported results.** Of 395 unsupported soak scores, 271 agree at the point and 124 lie elsewhere inside diagnostic bounds. Of 391 unsupported cash observations, 222 agree at the point, 97 are elsewhere inside and 72 outside. No unsupported result is counted as deterministic. Two scores retain a protected Vampire warning.
* **Gold Sticker.** The tag occurs on 164 soak plays, ten with Blueprint or Brainstorm present. Detailed traces show 22 Gold returns of one repetition with the same physical owner and other_card. The parity controls scored 216, 208, 208, 60 and 39 for main, Blueprint, target, Ticket/Chad and Wee. Focused Green with copy scored 144, To Do List settled at +$8 and the Gold Polychrome owner scored 216. Copied state, suppression and foreign callbacks remain context dependent.
* **Runtime Polychrome.** Of 242 affected soak scores, 169 match at the point and 73 fall elsewhere inside diagnostic bounds. The focused Red Seal trace collects at Mult 1, then applies ×1.5 at 5. The repeat collects at 7.5, then adds 13.039595906444 at 11.5 for 662.56908947398. The held Steel case scores 120. The Gold owner applies two +4 effects before ×1.5. Future collection Mult cannot generally be known pre-play.
* **Wild.** All 64 observed soak score/cash pairs are in joint support. Mixed chance sources leave 62 Wild plays without a joint distribution. Three carry the sampling budget tag, including one overlapping mixed case. Independent evaluations, repeated keys and sampled extrema remain uncertified.
* **Infected.** All 72 outside cash results fit after subtracting one possible $10 dissolution reward in 69 or two in three. Detailed Broken all and Death all traces bind 27 matching Infected start_dissolve calls to the modeled source IDs on 25 plays. For example, Broken all hand 18 shows object 8712, $1 before and after the call, immediate $0 and settled +$10. The hook requests payment through ease_dollars. The trace does not isolate the eventual credit callback. The 47 mixed cases lack detailed callbacks. No unconditional payment or shatter reward was added.
* **Over-limit fixture.** Regression and overnight each record one selection mismatch. Both submit the same six objects in the observed order within their own run, report a cap of five, retain within_play_limit=false, pass the blind and score 308. The two diagnostics remain visible. All soak submissions match.
* **Search.** All 4,611 polls reconcile to the summaries. All 208 at or above 1,000 ms join to their slow requests. At play time 1,191 results were heuristic, 297 budget limited, seven pending and one calculating. Five hands lacked advice. No supplied recommendation was marked illegal. The 998 timed mixed hands have median / p95 / p99 / peak 111.31 / 1179.48 / 1839.59 / 3546.67 ms. Polls and hands have different denominators. The 32,768 selection and 200,000 order evaluation limits and Wild branch charges can prevent optimality.

Replaying the slowest poll in each session with slow requests through Linux release `search::run` three times preserved the chosen IDs, scoring order, Joker order, confidence and budget status. Median stage milliseconds for selection / Joker order / card order were 15 / 407 / 1137 for Broken all poll 156, 878 / 497 / 545 for Death all poll 211 and 52 / 443 / 1377 for mixed poll 1804. All three were budget limited. These native timings isolate expensive stages. Windows polling includes frame delays and the sessions differ in workload.

### Reproduce this audit

With Python 3.11+ on Linux from the checkout root, run the [offline checks](PARITY_VALIDATION.md#offline-results) and then

```sh
git fetch origin debug/overnight-logs
python3 tools/audit_8c6.py
git diff --exit-code -- docs/coverage_8c6.json docs/unsupported_8c6.jsonl
```

Rust 1.100.1 passed formatting, Clippy with warnings denied, all 374 tests and release builds. LuaJIT `b82d612` passed 18 test scripts including FFI, plus both pinned-source harnesses. Regenerating the previous b938a9e fixtures and audit left them unchanged. The Linux x64 release library SHA-256 was `210aa842c35facfd97ac40db1830a62628d02bee58f0153111fdd63fa1dc181e`. The local x86_64-pc-windows-gnu cross-build SHA-256 was `61388cc501df30a79d61563cff52e6646d401cf3c2dc7bbb91ec208b263611a3`. This separate cross-build was not used in the owner's run. No live game was run here.

## Historical stabilization against b938a9e

**Prior offline candidate.** Engine commit `b13d477469be5a44ed2c4541f899f3207eff694b`. Release Windows GNU x64 DLL SHA-256 `8eae7c4cb7deeb35e3b67ce6a39347707b6b8efdb05a2526cc9d0eee36de42ac`. A documentation commit can change the staging revision without changing the engine. Record the actual checkout and DLL hash together for each run. [Windows commands and validation order](PARITY_VALIDATION.md#windows-staging-and-execution).

## Evidence and results

The [owner ZIP](https://github.com/DzT13/MortemQOLPlusModed/tree/7bac72d9eecc9c019dd935ab162003b02a504f3f/debug/parity-validation-b938a9e) has SHA-256 `99ede41c39fa5c457e580541e863d90b128452f053d6abcb60484dc30b5eb4f0`. Its six summaries identify engine `b938a9e08315040c473b1865004968b3c4f97918` and DLL `cf1ce2193efd41f927c98cdd1868dae23e53a32bba28a8c45bd748f02c7a301c`. Those Windows sessions logged 1,496 hands, 1,923 matching, 1,066 approximate and three mismatching numeric observations, with zero runtime errors, forced restarts or stuck recoveries. The mixed run had no reported mismatch. The following replay uses submitted selections from that archive.

| Gate | Offline result |
|---|---|
| Five structured suites | All 112 selected predictions preserve classification, legality, scoring IDs, confidence and numeric bounds. The Windows markers report Broken 25, focused 10, parity 20, Polychrome v2 4 and regression v2 53 passed. There are 111 settled bindings and one prediction-only Gold control. |
| Six soaks | All 1,496 hand names, ordered scoring lists and blind legality results match. All 960 deterministic scores and 974 deterministic cash deltas match. All 172 estimated scores and 161 estimated cash deltas contain the result. |
| Baseline matrix within the soaks | 96/96 hands, 192/192 numeric checks exact. |
| Wild | All 69 previously observed score and money pairs across suites and soaks remain in joint support. The model still separates deferred Wild cash from immediate Bull balance. Sampled paths remain unsupported. |
| Identity and limits | Existing duplicate sort-ID, selection, live advice and snapshot checks pass. The intentionally over-limit legacy play still exercises the selection violation in regression and the separate overnight runner. Blind legality and selection validity are distinct checks. |
| Large values | All 1,496 Windows probes formatted 4294967296 with %d as 0. All 66 scores above 2147483647 match their precise raw strings numerically. This supports the serialization fix. It cannot recover the six historical d96dc1d values. |

The replay uses a 1e-9 relative or absolute tolerance for floating observations. The three new Rust controls assert exact equality. Archive replay cannot certify live callback order, random correlations, new search choices across every run or future state.

## Three deterministic failures

The [importer](../tools/import_stabilization.py) joins all three rows of `soak/20261216-114047-2731/verify.jsonl` to submissions and settlements using play and snapshot IDs. It checks the ordered objects entering play and the raw round calculation. [Original requests](../engine/tests/live_b93/verify.jsonl), [movement and effect evidence](../engine/tests/live_b93/trace.jsonl) and [tests](../engine/tests/live_b93.rs) are checked in. All three tests failed on the original implementation at test commit `496c89c`. All are still deterministic High Card predictions.

| Hand and blind | Previous → replay = actual | Independent explanation |
|---|---:|---|
| 5, The Window | 14 → 12 | The debuffed Polychrome Diamond Jack 2931 changes from Bonus to Glass and stays debuffed. It supplies no card points. Secured Steel 3026 survives. Played, unscored Steel 2826 becomes Glass. Steel Joker previously used two Steels. Its observed return is ×1.2 for one. High Card 5 × 1 × Ramen 2 × 1.2 = 12. Matador pays $8. |
| 81, The Plant | 195 → 7.5 | Foil Club King 28082 changes from Steel to Glass. The blind still sees a face. The previous predicate rejected already debuffed faces, clearing the flag and allowing rank, Foil and Glass. With those suppressed, held Steel 28067 still multiplies 5 by 1.5. Cash delta $0. |
| 94, The Plant | 1675 → 1265 | Polychrome Diamond King 31372 changes from Lucky to Glass. Its face debuff likewise persists, excluding card chips, Glass and Polychrome. Joker editions still apply. Foil Erosion adds 50 chips and Erosion adds 4 × (52 − 49) Mult. Holographic Mail adds 10 Mult. The result is (5 + 50) × (1 + 12 + 10). Cash delta $0. |

### Phase order and scope

The [source audit](RESHUFFLED_SOURCE_AUDIT.md) pins Reshuffled `0008ff7` and Steamodded `af0fdb1`. File references below use those revisions. Proprietary base-game code was unavailable. The movement traces and Joker returns provide direct evidence for these plays.

1. Reshuffled `secret_deck_mechanics.lua` 587–605 performs host emplacement first. It converts eligible playing cards to Glass, subject to active rule, area, center, effective enhancement, Steel lock (301–392) and Secured checks (`secret_borders.lua` 54–102, 408–412). Only selected cards enter play. Held objects retain their current state.
2. Steamodded `lovely/enhancement.toml` 260–330 refreshes enhancement state and blind debuffs. For this check the old debuff cannot hide rank or Pareidolia face membership (`lovely/playing_card.toml` 252–263). Ordinary Joker face checks still respect debuffs. This also permits a previously valid debuff to clear when its condition disappears.
3. The engine detects the hand on the entry view, checks blind legality, then runs before-scoring effects. Debuffed scoring cards retain membership but skip individual chips, enhancements, editions and repeats. Remaining held effects precede Joker main. Steamodded `lovely/fixes.toml` 506–522 and 552–558 uses effective enhancements for Steel, Stone and Driver's License counters. Apply the net change from every converted selected object, even outside the scoring set. Preserve retained extras. Reshuffled `joker_tweaks.lua` 11–36 uses the Stone count for X Chips.
4. Post-play copies, returns, shatter and Infected transfers remain conditional. The destroy reward is tied to dissolution. Shatter alone adds no immediate cash. Counter changes from other mods, later before-scoring mutations or newly created deck objects require separate evidence.

## Unsupported observations

The [row inventory](unsupported_b93.jsonl) covers all 771 historically unsupported dimensions, including 747 in soaks and 24 in structured settlements. All 235 nonempty diagnostic rows join to these observations, including 184 mixed, 50 other soak and one hidden Joker discrepancy. The diagnostic files alone miss unsupported predictions whose point agreed. [Aggregate data](coverage_b93.json) groups original tag combinations, remaining causes, Gold owners and all visible Joker exposures, with per-session counts and timings. Counts below are dimensions, so one play can contribute score, money and legality. Overlapping causes do not add to total coverage.

| Session | Unsupported score / money / legality before | After |
|---|---:|---:|
| Broken baseline | 11 / 11 / 2 | 10 / 9 / 0 |
| Broken all | 34 / 30 / 0 | 34 / 30 / 0 |
| Death baseline | 13 / 13 / 2 | 11 / 11 / 0 |
| Death all | 41 / 37 / 0 | 40 / 37 / 0 |
| Matrix | 0 / 0 / 0 | 0 / 0 / 0 |
| Mixed | 277 / 275 / 1 | 269 / 274 / 0 |
| **Soaks** | **376 / 366 / 5** | **364 / 361 / 0** |

Mixed score moves from 591 exact, 132 probabilistic and 277 unsupported to 591, 140 and 269. Money moves from 595, 130 and 275 to 596, 130 and 274. All 1,000 legality observations agree. Across all soaks nine score warnings became estimates, three scores, five money and five legality warnings became deterministic. No deterministic observation was downgraded.

| Cause | Evidence and disposition |
|---|---|
| Missing deterministic logic | Entry tally correction also fixes two previously unsupported point errors. Broken all 17 loses its last Steel and drops from 78,200.3531 to 65,166.9610. Mixed 758 loses the last Steel before a Gold repeat, removing two stale ×1.2 factors and changing 451.008 to 313.2. The independent Polychrome and Gold warnings remain. Only five score points change across the six soaks, including the three failures. |
| Random outcomes | `wild_cards.lua` 6–68 draws without replacement within an evaluation. Mixed Wild with other chance sources lacks a complete joint model on 36 mixed plays. Two mixed plays reach the sampling budget. These sets overlap. Space, Lucky and chance-based Jokers require their own rolls. Enumerated Wild keeps its score range when the only other uncertainty affects delayed cash. |
| Missing runtime information | `win_bonus_effects.lua` 288–350 derives Polychrome delta from global Mult during collection. The engine models the order but lacks a general guarantee about the runtime value, repeats and foreign hooks. This affects 154 mixed score observations. One regression play hides a Joker, so all three dimensions remain unknown. No hidden identity was inferred. |
| Intentionally unsupported transitions | `secret_borders.lua` 228–323 and `secret_deck_mechanics.lua` 521–553 make Infected dissolution and its $10 reward conditional. This affects 140 mixed money observations. Across all soaks 44 unsupported cash deltas fall outside immediate ranges. Subtracting one possible payout in 39 or two in five places them inside. This is a conditional explanation, without widening bounds or assuming a payout. All unsupported scores fall within their diagnostic ranges. |
| Conservative classification | `sticker_effects.lua` 90–105, 163–186 checks the physical Gold owner and callback context. The repeat is modeled, but eligibility, copied state and suppression remain unverified. Gold affects 124 mixed plays, including ten with Blueprint or Brainstorm present. The most frequent active owners each occur on three plays, including Cartomancer, Even Steven, Gift Card, Ice Cream, Misprint, Mystic Summit, Rocket and Superposition. Presence does not prove activation. |
| Scope corrected | Vampire's uncertain count applies only to protected eligible scoring enhancements. It cannot independently invalidate legality or cash. Two soak scores retain the warning, one mixed. Independent money-only and score-only tags no longer discard a complete Wild distribution in the other dimension. Mixed Gold plus Infected still affects 20 money observations and Gold plus Polychrome affects 20 scores including three mixed Wild combinations. |

All 45 upstream Lua modules remain indexed in the [951-entry inventory](reshuffled.jsonl). This is a source review and an observed coverage inventory. It does not prove every Joker, order, stake or transition works live.

## Search profile

Milliseconds, nearest-rank median / p95 / p99 / maximum. The first distribution covers only hands with a recorded search time. A hand can involve multiple polls. For all completed polls the archive retains a count, peak and every timing at or above 1,000 ms. Quantiles below that threshold are censored. The new development runner writes every completed timing to `timings.jsonl` with the same poll ID as the slow request.

| Session | Timed hands | Hand timings | Slow / all polls | Poll timings |
|---|---:|---|---:|---|
| Broken baseline | 100 | 25.84 / 502.27 / 736.96 / 1179.24 | 1 / 316 | <1000 / <1000 / <1000 / 1179.24 |
| Broken all | 84 | 2002.89 / 3247.48 / 3824.38 / 3824.38 | 101 / 176 | 1534.28 / 3297.70 / 3883.84 / 4279.67 |
| Death baseline | 100 | 29.71 / 621.71 / 1023.20 / 1335.11 | 3 / 311 | <1000 / <1000 / <1000 / 1335.11 |
| Death all | 93 | 975.52 / 2341.50 / 4065.39 / 4065.39 | 66 / 229 | <1000 / 2224.99 / 3291.48 / 4065.39 |
| Matrix | 96 | 11.84 / 26.41 / 56.66 / 56.66 | 0 / 407 | <1000 / <1000 / <1000 / 56.66 |
| Mixed | 988 | 159.66 / 1481.73 / 2877.84 / 4313.63 | 154 / 2937 | <1000 / 1038.99 / 2255.73 / 4457.96 |

Three alternating Linux release processes per version and request on the same host. Values are median wall milliseconds including startup. Stage times are rounded from representative baseline runs. These samples measure native work separately from Windows polling, frame scheduling and tracing.

| Archived poll | Hand / play limit / Jokers | Baseline selection / Joker order / card order | Total before → after |
|---|---|---|---:|
| Mixed 1964, Midas Mask and Sock and Buskin | 10 / 6 / 6 | 9 / 1197 / 209 | 1424 → 498 |
| Mixed 2087, extended Broken | 16 / 7 / 4 | 217 / 426 / 1477 | 2128 → 1163 |
| Mixed 337, Wild and Seltzer | 13 / 7 / 4 | 145 / 916 / 1593 | 2658 → 1971 |
| Death all 131, Space and Wild | 10 / 7 / 5 | 100 / 1202 / 1270 | 2577 → 2033 |

The six-Joker case spends most work evaluating orders. Extended plays spend more time permuting cards, with repeated chance evaluations on probabilistic inputs. The scorer now borrows cards across individual callbacks, precomputes held triggers and Mime repetitions per resolved order, reuses immutable initial Joker state with separate branch copies and groups ranks once per hand. The benchmark checks every published stage against [baseline results](../engine/tests/live_b93/stages.jsonl), including order, identities, bounds and optimality. All twelve publications match. No new pruning or budgets. The existing 32,768 selection ceiling, limited order search and chance sampling remain. All four results report budget_limited. No guarantee of global optimality or a new Windows peak follows from these samples.

## Reproduction

Run the [offline build and suite commands](PARITY_VALIDATION.md#offline-results) first. Then from the repository root with Python 3.11+ and the archive history available run

```sh
git fetch origin debug/overnight-logs
python3 tools/import_stabilization.py
python3 tools/audit_stabilization.py
python3 tools/import_validation.py
python3 tools/audit_validation.py
(cd engine && cargo run --release --example stability_bench)
git diff --exit-code -- engine/tests/live_b93 engine/tests/live_d96 docs/coverage_b93.json docs/unsupported_b93.jsonl docs/validation_d96.jsonl
```

For comparison use the same example and fixtures with engine sources from `b938a9e`. Append `-- 0` through `-- 3` to time one request once. The Windows sequence starts with three reduced controls. The third substitutes a fixed +12 Mult Joker for deck-size-dependent Erosion. The archived Rust regression retains the actual Erosion state. Recheck settlement, live entry counts, hidden information, Gold eligibility, Polychrome collection, Infected timing and search latency with a new DLL before assessing readiness.
