> For dev/reshuffled-parity use the [current staging and validation instructions](../../docs/PARITY_VALIDATION.md). Rebuild the DLL. The procedures and results below document the earlier branch.

# Full in-game regression suite

This is a development-only deterministic autoplay suite for the MortemQOLPlus PR. It combines the three original overnight mismatch fixtures with 46 targeted cases for the behavior changes added on the branch.

It is not included in release packaging.

## What it covers

The second-pass suite runs 53 cases in one disposable Balatro run (the original 49 plus four controls):

| Area | Cases | Coverage |
|---|---:|---|
| Original overnight regressions | 3 | Duplicate `sort_id` cards, Joker retriggers/money, The Plant + Vampire + Stone King + Photograph |
| Reshuffled extended hands | 9 | All nine custom hand base values through real in-game scoring |
| Wild Card model | 8 | Conservative score/money bounds, Bull, held/unscored Wilds, Vampire stripping, active/debuffed/hidden Gold-sticker approximation tags |
| Glass | 5 | Glass shattering does not earn the dissolve-only reward; Oops! All 6s, never-break, secured cards, and retriggers |
| Other Reshuffled scoring | 9 | Bonus/Mult scaling, Foil/Holo/Polychrome modifiers, halved base chips, scoring sticker, Stone Joker and permanent X-chips |
| Steel | 3 | Custom held/played X-multiplier and Steel immunity to The Plant reapplication |
| Psychic | 3 | Four cards rejected, exactly five allowed, six rejected in Reshuffled |
| Transformation debuffs | 5 | The Plant Stone King re-debuff; Goad/Pillar/Final Leaf blocks on already-debuffed cards; Plant blocks Midas Mask |
| Second-pass controls | 4 | Ordinary playing-card/Joker Polychrome, exponent Joker Polychrome, undebuffed Midas transformation |
| Live search and identity | 4 | Six/seven-card recommendations, duplicate `sort_id` resolution by runtime `Card.ID`, and play-specific Wild Card approximation tags |

Some checks are prediction-only by design. The active Gold-sticker case verifies that the engine flags the unsupported retrigger ordering as Approximate; it does not pretend that this behavior can be compared against an exact live score.

The suite also logs live scores, money deltas, verifier results, run start, and pseudorandom-state changes. RNG comparisons are taken only after a play has entered and exited Balatro's `HAND_PLAYED` state. It fails the affected case if an exact verifier mismatch occurs or an approximate result with meaningful bounds falls outside them. Hidden/unknown effects are approximate but cannot support finite bound assertions.

## Important test setup behavior

The runner also maintains a small reserve of draw cards in the disposable run. Because it intentionally plays dozens of hands without ending the blind, Balatro otherwise exhausts its original deck and can enter `GAME_OVER` between fixtures. The reserve is only a test-harness workaround; it does not change which cards a fixture selects for scoring.

The runner temporarily wraps `BRS.get_unlocked_effect_flags()` to set known scoring flags to deterministic baseline values, then applies per-case overrides. It also wraps `BRS.is_secured()` for the secured-glass fixture. These wrappers are restored when the run completes. This prevents unrelated unlocks on the disposable profile from changing fixture expectations.

The replay uses `MQOL.settings` in Classic calculator mode so it can exercise the live native search path without enabling planner actions. It still uses the native search to choose recommended cards in the search cases, and it submits every non-prediction-only case through Balatro's actual `G.FUNCS.play_cards_from_highlighted()` path.

**Use a disposable/test profile.** The runner loads profile 3, starts a seeded test run, changes run-local cards/blinds/Jokers, and temporarily changes the calculator mode. Do not run it against a save you need to preserve.

## Run on Windows

1. Update your local checkout to the latest `fix/overnight-scoring-mismatches` branch.
2. Build the native engine from that checkout:

   ```powershell
   cd engine
   cargo build --release
   ```

   Copy the resulting `engine\target\release\mortemqol_engine.dll` into the development mod's `native\windows\mortemqol_engine.dll` location, replacing the older test DLL.

3. Copy these files into the installed development mod, preserving `tests\ingame\`:
   - `tests/ingame/autoplay_regression.lua`
   - `tests/ingame/regression_cases.lua`
   - `tests/ingame/overnight_replay_cases.lua` (already in the branch)

4. In the local dev-install step that appends an autoplay script to the development copy of `MortemQOL.lua`, append `tests/ingame/autoplay_regression.lua` **instead of** `autoplay.lua` or `autoplay_overnight.lua`. Do not load two autoplay scripts together.

5. Launch Balatro with Balatro: Reshuffled enabled and the development mod loaded. The runner selects profile 3, starts its fixed-seed run, performs the cases, then stops.

6. Read the output in the LÖVE save directory under:

   `MortemQOLPlus/regression-replay-v2/`

   Files:
   - `autoplay.log` — setup, predictions, live scores/money, individual PASS/FAIL lines and final counters.
   - `verify.jsonl` — exact verifier mismatches (must be empty for a clean run).
   - `verify_approximate.jsonl` — approximate predictions that fell outside their bounds (must be empty for a clean run).
   - `complete` — starts with `PASS` or `FAIL` and gives the final case totals.

A clean run ends with `PASS` and `failed=0`, `mismatch=0`; both verifier JSONL files should be empty. If it fails, send all four files so the failing case can be diagnosed.

## Replay findings and rerun status

The first uploaded full replay (`debug/regression-replay` at commit `d2a34713`) passed eight cases (16 matching verifier checks, zero mismatches) and then stopped at the setup for `hand_seven_of_a_kind_base_value` with `unexpected_game_over`. The failure is consistent with the test harness depleting the game's draw deck across successive hands. This revision replenishes the draw reserve before every fixture and logs the deck/hand/discard counts on unexpected game over. The next uploaded full replay (`debug/49-case-regression-suite⁠` at commit `49b61b9`) **completed all 49 cases** with 38 passed, 11 failed, 4 exact verifier mismatches, and 19 failed assertions. This review fixes the demonstrated Glass shatter money modeling error, false unbounded hidden-Joker warnings, and fixture expectations contradicted by the actual game. The Polychrome exponentiation mismatch remains under investigation; the corrected suite has **not** been rerun.

## Validation boundaries

Reshuffled's `destroy_dollars` hook is in `Card:start_dissolve` for Default/Enhanced playing cards. Glass breaks through a different shatter/removal path and does **not** produce that payout, as verified by the in-game regression logs. The scoring engine must not infer a dollar reward from Glass shattering. Other non-Glass playing-card dissolves occur in separate game events and are not modeled as automatic play-scoring payouts. An outstanding separate investigation is needed for such events when they can be predicted from a score snapshot.

The Vanilla Psychic lower-bound case remains a Rust regression test because this runner deliberately requires Reshuffled to be active. The randomized soak-autoplay diagnostics in the existing `tests/ingame/autoplay.lua` are a separate test: run that script after the deterministic suite, instead of loading it at the same time. It exercises the run/restart/stuck counters and RNG diagnostics over normal seeded play. The in-game suite does not replace Rust or Lua unit tests. Run `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test`, and the Lua tests as separate checks. In particular, `tests/lua/test_live.lua` covers duplicate `sort_id` resolution in the live recommendation path, while `tests/lua/test_snapshot.lua` covers the new snapshot metadata and runtime IDs.

## Second-pass validation

Rebuild the DLL and install the updated Lua files (including `src/verify.lua`), then run the same autoplay entry point. The new output directory preserves the first run. Polychrome diagnostics record snapshot and raw edition state for the existing exponent playing-card case and three new controls. The exponent expectations remain strict: a mismatch is a failure, not an accepted baseline. The additional Midas control verifies an actual transformation without a blind debuff; it does not establish transformation-triggered blind reapplication. Glass cases also assert zero live money delta. This 53-case revision has not yet been executed in Balatro.

## Full replay v2 and Polychrome runtime diagnosis

The second full replay at commit `165aee8730509fe97ceed93e70f082ba1f30aa60` executed **53 cases: 51 passed and 2 failed**, with 96 exact verifier matches, 2 exact score mismatches, and 6 approximate checks. Both failures were the exponent Polychrome scenarios (400 predicted vs 120 actual).

The focused scoring callback probe at commit `4a430383b30c264d7ea7791778e7b81014a9cf6e` reproduced those results. For both Polychrome upgrade cases, the callback saw `edition_poly_emult=2` but Lua-global `mult=1`, returned ordinary `x_mult=1.5`, and produced a live score of 120. The Rust scoring accumulator was 5 at its corresponding edition point and incorrectly treated `5^2` as the exact result, predicting 400.

**Resolution:** The Lua-global Mult used by the installed Reshuffled callback is not present in the pre-play snapshot. For actually scoring Polychrome editions while the exponent upgrade is enabled, the engine now explicitly reports `reshuffled_polychrome_runtime_mult` (Approximate), with ordinary x1.5 as the observed baseline and a candidate score range spanning both ordinary and Rust-accumulator exponent outcomes. The two branches are not guaranteed bounds on arbitrary external Lua-global states; this intentionally remains an approximate prediction, not an invented exact or probabilistic result. Held/unscored editions are not tagged. `has_chance=true` is used to carry an uncertainty range through the current verifier format; no RNG event is implied.

The in-game exponent fixtures require the approximate tag, baseline score 120, a lower candidate bound at least 120 and an upper candidate bound at least 400. New Rust regression tests cover played-card, Joker, and unscored edition behavior. **The rebuilt engine and the complete 53-case suite have not yet been revalidated after this change.** PR #2 remains Draft until that validation and local unit checks are complete.
