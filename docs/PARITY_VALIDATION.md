# Reshuffled candidate validation

**PR #3 remains draft.** The [8c6d63e audit](STABILIZATION.md#windows-validation-at-8c6d63e) verifies the five structured suites, overnight run and 1,496 soak hands. The dedicated Broken suite stopped before submission. The current correction affects the development runner only. Keep the completed runs and use the targeted retest below. The full sequence later in this document is for future runtime changes.

## Broken-only Windows retest

Use the same isolated Balatro installation, disposable profile **3**, Lovely 0.10.0, Steamodded 26.1002.0 and Reshuffled 0.3.2. Back up saves, close the game and disable duplicate calculator installs. The driver edits the run and save. Run from a clean clone in PowerShell with Python 3.11+ and Git. Adjust the Steam path if needed. The block reuses the earlier Windows DLL when its hash matches. If the local build is missing or different, point `$dll` at an archived staged copy or use the rebuild path with Rust and x64 MSVC tools. It records the actual hash either way.

```powershell
$ErrorActionPreference = 'Stop'
git switch dev/reshuffled-parity
if ($LASTEXITCODE) { throw 'Branch switch failed' }
git pull --ff-only
if ($LASTEXITCODE) { throw 'Branch update failed' }
if (git status --porcelain) { throw 'Use a clean checkout' }
git merge-base --is-ancestor 5257ebc82512f76e45898a83a76b4b5ed0c9fe3e HEAD
if ($LASTEXITCODE) { throw 'Missing Broken runner correction' }
git diff --exit-code 8c6d63e43f8cd88e884b8ddff1e924edf0f26db3 HEAD -- engine src MortemQOL.lua config.lua
if ($LASTEXITCODE) { throw 'Runtime changed. Reassess DLL and test scope.' }
$revision = git rev-parse HEAD
$expected = '7ea3ef0c4038526b42b527721336b48329e83ca550b2ca823f543db6a37be56a'
$dll = 'engine\target\release\mortemqol_engine.dll'
if (!(Test-Path $dll) -or (Get-FileHash $dll -Algorithm SHA256).Hash -ne $expected) {
    cargo build --locked --release --manifest-path engine/Cargo.toml
    if ($LASTEXITCODE) { throw 'DLL build failed' }
    $dll = 'engine\target\release\mortemqol_engine.dll'
}
$hash = (Get-FileHash $dll -Algorithm SHA256).Hash.ToLowerInvariant()
$game = "${env:ProgramFiles(x86)}\Steam\steamapps\common\Balatro\Balatro.exe"
$save = Join-Path $env:APPDATA Balatro
$stage = Join-Path $save 'Mods\MortemReplay'
$logs = Join-Path $save 'MortemQOLPlus\broken'
$archive = Join-Path $save ('BrokenReplay-' + (Get-Date -Format yyyyMMdd-HHmmss))
if (!(Test-Path $game) -or (Test-Path $stage) -or (Test-Path "$save\MortemQOLPlus\hold")) {
    throw 'Check the game path, previous staged mod and hold flag before launch'
}
New-Item -ItemType Directory -Path $archive
if (Test-Path $logs) { Move-Item -LiteralPath $logs -Destination "$archive\previous" }
"checkout=$revision dll_sha256=$hash" | Tee-Object -FilePath "$archive\build.txt"
python tools/stage_replay.py broken $stage --dll $dll
if ($LASTEXITCODE) { throw 'Staging failed' }
try {
    Start-Process -FilePath $game -WorkingDirectory (Split-Path $game) -Wait
} finally {
    Move-Item -LiteralPath $stage -Destination "$archive\staged"
    if (Test-Path $logs) { Copy-Item -Recurse -LiteralPath $logs -Destination "$archive\broken" }
}
$marker = Get-Content "$logs\complete" -Raw
if (!$marker -or $marker -notmatch '^PASS\r?\nCOMPLETE reason=complete cases=25 passed=25 failed=0 assertions_failed=0 .*mismatch=0 ') {
    throw "Broken incomplete or failed. Preserve $archive"
}
$rows = Get-Content "$logs\bindings.jsonl" | ForEach-Object { $_ | ConvertFrom-Json }
foreach ($phase in 'selected','submitted','settled') {
    $group = @($rows | Where-Object { $_.phase -eq $phase })
    if ($group.Count -ne 25 -or @($group.case | Sort-Object -Unique).Count -ne 25) {
        throw "Check $phase bindings in $archive"
    }
}
foreach ($submission in ($rows | Where-Object { $_.phase -eq 'submitted' })) {
    $result = $rows | Where-Object { $_.phase -eq 'settled' -and $_.case -eq $submission.case }
    $v = $result.verification
    if (!$v -or $v.play_id -ne $submission.play_id -or $v.snapshot_id -ne $submission.snapshot_id -or
        $v.submission -ne 'match' -or $v.legality -ne 'match' -or $v.hand_result -ne 'match' -or
        $v.scoring_cards -ne 'match' -or $submission.snapshot.hand.Count -ne
        ($rows | Where-Object { $_.phase -eq 'selected' -and $_.case -eq $submission.case }).snapshot.hand.Count) {
        throw "Check submission and settlement for $($submission.case) in $archive"
    }
}
$first = $rows | Where-Object { $_.case -eq 'enter_bonus' -and $_.phase -eq 'submitted' }
if ($first.snapshot.hand.Count -ne 1 -or $first.engine.dll_sha256 -ne $hash -or $first.engine.engine_commit -ne $revision) {
    throw "Check first fixture and build identity in $archive"
}
$marker
$archive
```

Let the runner start from the menu. While PowerShell waits, monitor the files in a second PowerShell window. Wait for a **nonempty** completion marker before quitting normally. On a crash or stall, retain the logs, Lovely output and any crash report. The 120-second watchdog requires game updates to keep running.

```powershell
$logs = Join-Path $env:APPDATA 'Balatro\MortemQOLPlus\broken'
Get-Content "$logs\autoplay.log" -Tail 20 -Wait
# After COMPLETE, press Ctrl+C in this monitoring window.
Get-Content "$logs\complete"
```

Check the first Bonus Ace stays alone until submission, enters play as Glass and settles at 32 and $0. Inspect MOVEMENT, STATE, SUBMIT, PLAY, events and the bound verification. Require 25 matching settlements, including the blocked Psychic zero, large legal Straightest and ordinary versus Glass Suit Mult. Retain every diagnostic. No repeat of the matrix, mixed soak, targeted deck runs or completed structured suites is requested for this runner fix.

## Windows evidence at b938a9e

The [stabilization report](STABILIZATION.md) covers the updated archive, three deterministic corrections, per-Joker and interaction counts, remaining limitations, performance and reproduction. The [offline audit](coverage_b93.json) preserves the 112 selected suite controls and replays all 1,496 soak submissions, including the 96-row baseline. All three deterministic failures now match. The three reduced stabilization controls subsequently passed at 8c6d63e.

Engine commit `b13d477469be5a44ed2c4541f899f3207eff694b`, Windows GNU x64 release DLL SHA-256 `8eae7c4cb7deeb35e3b67ce6a39347707b6b8efdb05a2526cc9d0eee36de42ac`. The live observations below describe earlier revisions.

## Windows evidence at d96dc1d

The [pinned archive](https://github.com/DzT13/MortemQOLPlusModed/tree/3190560c80be50da7fd916a9c0c6f9bd09005c73/debug/parity-validation-d96dc1d) has SHA-256 `9e0e335d4a433367c58076fd8d98937593f565aa31c9747f69ab8a4cf602cd78`. The owner ran `d96dc1d77d8fa21226fca282d2406b174b425bdb`, DLL `c141f69cb0af2d56908645e5f8df7ae106bfc12d30613c84df3db69cc56ca67a`, Balatro 1.0.1o-FULL, Reshuffled 0.3.2, Steamodded 26.1002.0 and Lovely 0.10.0 with seed 2731.

The existing 90 targeted cases completed successfully (10 focused, 53 regression, 20 parity, four Polychrome and three overnight). Session `20261216-073726-2731` covered 96 baseline configurations. All 192 score and money checks still match offline. That baseline omitted the mixed enhancement changes that exposed the movement bug.

Session `20261216-075409-2731` settled 1,000 hands in 172 runs, with no errors, recoveries or forced restarts. It encountered all 150 Jokers, 12 decks, eight stakes and 80 distinct combinations, including 352 six-card and 60 seven-card plays. All submissions matched. Legality had 999 matches and one unsupported observation. Of 2,000 numeric observations, 1,170 matched, 45 differed and 785 were approximate.

### Replay results

The [per-dimension audit](validation_d96.jsonl) covers 298 records on 193 plays. The [corpus](../engine/tests/live_d96/plays.jsonl) preserves original inputs, predictions, diagnostics and settlement. The importer factors out identical fields only after checking equality. It joins search bindings by session and index, checks the selected snapshot against the submission, then checks both IDs and the ordered movement objects. All 1,000 selected snapshots matched submissions, although 498 differed from the initial request. The archive establishes movement and final scoring membership. Its movement events omit before and after centers.

The first regression run at `e73fad7` reproduced all 98 disputed numeric, joint and identity records before the implementation changed. The following results use the new engine against the same submissions. Tests pin the outstanding raw differences separately.

| Archived records | Offline result |
|---|---|
| 43 primary score and two money mismatches on 44 Broken plays | 40 scores and both money deltas match. Three recorded zeros remain different |
| 12 score estimates, two money estimates and seven joint misses on 15 Broken plays | Eight score points match. Two more equal the Space Joker success branch (612 and 878). Two require precision checks. Both money points and all seven score/cash pairs match after Wild conversion. All 42 previously observed joint pairs retain support |
| 32 hand records, including ten wrong classifications and 29 wrong ordered scoring lists | All names and ordered scoring IDs match, including the 31 Broken plays and Death 772 |
| 200 unsupported disagreements on 138 plays | 20 of 97 scores and 12 of 103 money points match. Another 77 scores and 57 money observations lie inside diagnostic ranges. All 34 outside are money observations with Infected |

Only three of those 20 score points and four of those 12 money points now have deterministic confidence. Eleven additional score observations now have bounded estimates. The remaining 182 records are unsupported. Original tags overlap across 88 Wild, 84 Infected, 65 Gold Sticker, 59 Polychrome and six Wild budget records. Glass and Steel appear in the visible hands of 104 and 91 records respectively. Three Gold records have a copy Joker present. None report a second effective enhancement. Exposure cannot establish which callbacks ran. The seven historical Polychrome corrections and prior Wild distribution tests remain separate gates.

Each outside money record has a $10 destroy reward. Subtracting one possible dissolve in 29 cases or two in five cases places settlement in the original immediate range. These are conditional explanations. No range was enlarged and no shatter payout was added. Check actual dissolution, copied callbacks and cash timing on Windows.

| Hand | Previous score | Replay and observation | Distinguishing evidence |
|---|---:|---:|---|
| 125 | 6,916,608 | 857,088 | Three Aces score. The former Stone Six drops out |
| 129 | 414,321.6 | 31,600.8 | Only the pair scores |
| 284 | 30,720 | 80 | High Card scores without the Stone Nine |
| 309 | 2,446,680 | 194,884,201,523.00003 | The former Stone Five completes Full House. The Secured Mult retains its center |
| 314 | 37,632 | 254,803,968 | The two Gold Twos enter as Glass alongside the Glass Two |
| 471 | 2,282,112 | 2,064,384 | Already Glass. The Joker overlay overwrote Suit Mult. The difference is exactly the two missing Heart bonuses |
| 772 | Wild estimate | Flush, observed 20,896.875 and $3 | Four Wilds tie two suits. The natural Diamond replaces the Spade in scoring order. The pair occurs in the 256 modeled paths |

### Large-score evidence still needed

| Hand | Recorded | Projected score | Independent checks |
|---|---:|---:|---|
| 473 | 0 | 319133249961984 | Psychic accepted exactly five, Straight |
| 801 | 0 | 4449586118656 | Ox accepted Straight. High Card was most played |
| 802 | 0 | 2611340115968 | Goad accepted Full House. No played Spades |
| 915 | −436205056 | 8153729536 | Estimate miss |
| 985 | 268435456 | 8858370048 | Estimate miss |
| 806 | 1858140617 | 25904805902793 | The archive recorded the same truncated value for prediction and actual, so this control was outside the diagnostic corpus |

Every recorded value equals the signed low 32 bits of the projection. The three zeros have matching ordered IDs and positive legality observations. A simulated 32-bit integer formatter reproduces the pattern. Local LuaJIT preserves the integers, so the exact narrowing site in Windows remains unproven. JSON now uses `%.17g` beyond signed 32-bit magnitude. Predictions retain full precision. A complete mixed replay has 619 deterministic score agreements, these six raw differences, 145 in-range score estimates and 230 unsupported scores. Money has 633 deterministic agreements, 133 compatible estimates and 234 unsupported results. No prior numeric match changed except the serialized 806 control.

The b938a9e archive confirms integer formatting wraps to zero on the Windows host. All 66 large numeric scores there retain their raw values. For new captures compare `round_score` and its parameters, `last_score.raw`, `format_probe` (record whether `4294967296` becomes `0`), `verification.raw_score`, numeric settlement and the blind context. An intact raw value alongside a shortened number isolates logging. A zero already present in the calculation requires a scoring trace. Never substitute the low bits for a score.

### Reproduce the audit

The checked-in Rust tests work without the ZIP. For regeneration, fetch the archive history and use the Linux release build from the offline commands below.

```sh
git fetch origin debug/overnight-logs
python3 tools/import_validation.py
python3 tools/audit_validation.py
git diff --exit-code -- engine/tests/live_d96 docs/validation_d96.jsonl
(cd engine && cargo run --release --example live_bench)
```

The archived 2,862 polls averaged 308.78 ms with a 4,141.04 ms peak. Frames averaged 5.55 ms and peaked at 100 ms. There were 213 budget-limited hands. The [three slowest bound requests](../engine/tests/live_d96/slow.jsonl) are distinct from the unbound peak. Linux medians over three full native searches exclude polling and live frame delays.

| Hand | Bound Windows ms | Linux ms | Workload |
|---|---:|---:|---|
| 531 | 4067 | 2595 | Nine cards, two Wilds, two picks and Seltzer repeats. Budget hit |
| 711 | 4006 | 2094 | Four Wilds in 14 cards, five Jokers and two picks. Budget hit |
| 213 | 3978 | 820 | Eleven cards, Bloodstone and no Wilds. Card order still matters. No budget hit |

Normal and extended bench medians were 33.53 and 31.83 ms. Six-card Wild medians with Bull and Seltzer were 31.52 and 183.42 ms for one pick, 74.73 and 126.18 ms for two. Timing varies by host and sampling. Each search now builds its entry views and suit rules once. No search or probability budget was relaxed.

## Windows evidence at 193feac and current offline replay

The [update archive](https://github.com/DzT13/MortemQOLPlusModed/tree/dddfa2196019f668f22f9fd4f31b68ac20b3c67f/debug/soak-test-update) came from `193feac4ac4d0566a88a239dadd1d822ca90102a`, Windows DLL SHA-256 `a3786ba936f4cbac6250b565d76d0165516264a643f068b8c4e5e3fb8f1ed234`, Balatro 1.0.1o-FULL, Lovely 0.10.0, Steamodded 26.1002.0, Reshuffled 0.3.2 and soak seed 2731. The archive was extracted and checked for ZIP errors. With that Git object available, `python3 tools/import_update.py` reproduces [the retained inputs](../engine/tests/live_193). The full archive remains on the debug branch. No game source or player save is needed for offline tests.

| Historical Windows run | Evidence |
|---|---|
| Regression, parity, Polychrome, overnight | 53/53, 20/20, 4/4 and 3/3 completed. Zero overnight mismatches |
| Focused | 8/10 passed. Ox failed the selected joint assertion. Red Seal failed the live score assertion |
| Soak | 828/1,000 settled across 136 runs. 1,066 matches, 590 approximate comparisons, zero deterministic mismatches. Six unsupported score disagreements. Hand 829 stopped before submission |
| Exposure | 150 Jokers, 32 combinations across four decks, eight stickers and four borders. These counts do not measure callback activation |
| Timing | Mean and peak frame 4.24 and 40.79 ms. Mean and peak search start-to-poll 170.53 and 4,924.64 ms |

### What changed after that run

* **Identity.** Run 136, Black Deck, Blue Stake, The Club. Both the error and last search record have 14 entries with 11 unique IDs. The attempted order was 336916, 336851, 336831, 336831, 336956, 336761. D7 336831, S3 336941 and H2 336871 each occur twice with identical serialized fields. The old search diagnostic captured the runner's selection snapshot. Error capture followed restoration of the reward overlay, explaining why the two records can have different flags. Neither proves Lua object identity. Rust rejects both archived inputs. Lua tests and FFI cover distinct copies, reloads, legacy sort collisions, ambiguous references, stale selection, and six/seven-card search. Repeating and delayed duplicate insertions remain hypotheses. The legality assertion still stops the session.
* **Ox.** The five-card setup put Stone first. Submission recorded 2276, 2281, 2286, 2291, 2271 with Stone last, plus held QH 1398, TH 1403 and 9C 1248. The old focused assertion compared settlement with the setup prediction made before a 0.8 second wait. The verifier captured a fresh prediction on submission. Only the submitted snapshot survives in full. Rotating Stone alone while keeping even the extra held cards fixed reproduces both predictions below. The evidence isolates a sufficient order change. It cannot identify the callback that moved the card or prove all other fields stayed fixed.
* **Joint support.** Seltzer repeats both Gold Seal and Wild evaluations. Starting from $34, two buffered $3 seals give Bull $40 to read. A delayed $3 Wild payout produces +$9 at settlement. Chips are `(35 + 2 × (8 + 7 + 4 + 2 + 5)) × 4 + 80 + 50 = 478`. The logged effect sequence supports Mult 22 → 55 → 137.5 → 147.5 → 221.25. The result is 105757.5. A repeated key advances its own state. Four equally weighted choices per callback give a useful model of possible sequences. Their joint frequency and independence remain unverified. No envelope was widened.

| Ox replay | Floor | Mean | Ceiling | Cash | Paths matching score and cash |
|---|---:|---:|---:|---:|---:|
| Stone first | 10626 | 51361.17333984375 | 415078.125 | 6–18 | 0/256 |
| Stone last | 15774 | 89046.15087890625 | 616171.875 | 6–18 | 4/256 |

**Polychrome.** The old expected value always selected ordinary multiplication. At collection Mult 1, zero delta returns ×1.5, applied at 5 to reach 7.5. On the repeat, collection at 7.5 returns +13.039595906444. It applies at 11.5. The 27 chips give 662.56908947398. [The replay](../engine/tests/live_update.rs) checks ordered identities, hand, limits, legality, 16 score records and 10 settlements. All seven previously discrepant scores now agree within numerical tolerance. The six unsupported records contain score observations only. Global Mult and foreign hooks remain unsupported for general certification.

| Case | Relevant scoring context | Old point estimate | Observed and replayed |
|---|---|---:|---:|
| Focused Red Seal | Mult Ace, retrigger | 465.75 | 662.56908947398 |
| 195 | Held Steel, post-Cavendish | 128.25 | 106.363448015713 |
| 253 | Mult Ace, Purple Seal | 2574 | 1936.6173157302032 |
| 445 | Glass Ace, Red Seal | 9216 | 5978.667127742703 |
| 580 | Two Pair, Glass Two | 2256 | 1581.872149726142 |
| 623 | Mult Queen and Stone | 11610 | 8096.2236636408625 |
| 805 | Stuntman with Orange sticker, post-Joker | 2236.53375 | 2052.4786284576717 |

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

Linux x86-64 passed formatting, Clippy with warnings denied, 374 Rust tests, Linux release build and Windows GNU x86-64 cross-build. All 18 LuaJIT scripts passed, including native FFI, bridge, end to end, 41 verifier tests, 45 tactical tests, 1,000 synthetic settlements and a separate 96-row mock matrix. Eight development runners stage with the recorded revision and DLL. A separate LuaJIT script checks 25 Broken and three stabilization oracles. The fixture script checks 83 predictions, comprising the original 73 plus 10 focused controls. It does not run the game. Windows and macOS CI are separate.

Run from the checkout root with LuaJIT on PATH and the clean pinned checkouts in sibling directories.

```sh
(cd engine && cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test && cargo build --release)
luajit tests/lua/test_ffi.lua engine/target/release/libmortemqol_engine.so
for t in tests/lua/test_*.lua; do
  [ "$t" = tests/lua/test_ffi.lua ] || luajit "$t" engine/target/release/ || exit 1
done
luajit tests/source_parity.lua engine/target/release ../resh ../smods
luajit tests/progression.lua engine/target/release ../resh
python3 tools/inventory.py ../resh
(cd engine && cargo build --release --target x86_64-pc-windows-gnu)
```

The source harness executes upstream Wild choices at controlled pool midpoints for 64 ordered paths, 17 straight sequences and 18 flush-family checks plus the Death tie. The progression harness exercises 16 emplace controls and the Glass Joker overlay. All matched. The flush tests stub Card methods and run the pinned Steamodded final scoring pass with no optional modifiers. Caller arguments, ordered identities and evaluator behavior are checked. The base game's Card implementation is unavailable here.

## Historical performance at d96dc1d

Linux release medians of three full searches on the same host. The eight-card, five-Joker driver took 27.41 ms ordinary and 31.70 ms extended, compared with 26.53 and 30.27 ms on 193feac. The respective single Blueprint runs were 25.16 and 29.41 ms, Money runs 29.27 and 31.03 ms. Timing varies between runs.

| Six Hearts, three Wilds | Bull ms | Seltzer ms |
|---|---:|---:|
| 193feac, one pick | 39.24 | 219.27 |
| Before caching dispatch in this revision, one pick | 35.45 | 224.60 |
| After caching, one pick | 32.06 | 189.75 |
| After caching, two picks | 75.70 | 129.89 |

`score.rs::Evaluation` shares immutable copy resolution, Oops count and initial Joker values across branches of one order. Mutable state resets on each branch. Both two-pick runs hit the order budget. Both Seltzer runs hit the separate Wild path cap. This explains why duration alone cannot compare quality. At most 32,768 selections enter stage one. Each order phase budgets 200,000 weighted evaluations. The charge estimates Wild branching including Red seals, and can undercount other repetitions. Above six Jokers the search hill climbs. Card permutations cover up to 32 leading plays. Each Space level and mode uses up to 256 Wild paths. Search remains heuristic, including when the Joker phase is exhaustive. The returned status distinguishes pending and budget-limited searches. The archived 4.9 second peak lacks a complete request and timing breakdown. Check the new bindings and timing logs on Windows.

Run `cargo run --release --example bench`, `cargo run --release --example bench -- --extended` and `cargo run --release --example soak_bench` in engine. Search reuses detection across Joker orders. It still simulates up to 256 Wild paths per mode per Space level. Retrigger-heavy searches can sample paths. Search timings exclude live frame delays.

## Windows staging and execution

For the current runner correction use the [Broken-only retest](#broken-only-windows-retest). This full sequence is retained for runtime changes. Wait for the suite marker before quitting each launch. Use an isolated Balatro installation and save with disposable **profile 3**, Lovely, Steamodded 26.1002.0 and Reshuffled 0.3.2 at the pins above. Back up saves and remove duplicate calculator installations. Autoplay changes the save, cards and run state. Never put the staged driver in a normal installation or release. Use Python 3.11+, Git and Rust with the x64 MSVC build tools. Start in PowerShell from a clean checkout. Replace the executable path if Steam uses another library.

```powershell
$ErrorActionPreference = 'Stop'
git switch dev/reshuffled-parity
if ($LASTEXITCODE) { throw "Branch switch failed" }
git pull --ff-only
if ($LASTEXITCODE) { throw "Branch update failed" }
if (git status --porcelain) { throw "Use a clean checkout" }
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
    $label = $Suite + '-' + (Get-Date -Format yyyyMMdd-HHmmss-fff)
    Move-Item -LiteralPath $stage -Destination (Join-Path $archive $label)
}
Remove-Item Env:MQOL_DECK,Env:MQOL_STAKE -ErrorAction SilentlyContinue
$env:MQOL_PROFILE = 'mixed'
$env:MQOL_MATRIX = '0'
$env:MQOL_TRACE = '0'
Invoke-MortemReplay stabilization
$marker = Join-Path $save 'MortemQOLPlus\stabilization\complete'
if ((Get-Content $marker -First 1) -ne 'PASS') { throw "Stabilization failed" }
```

Wait for each completion marker before closing the game. The helper waits for exit. Inspect `MortemQOLPlus\stabilization` for three passes and zero failed assertions. Retain bindings and events. Require deterministic High Card predictions and exactly one debuffed scoring card in each case. Expect Window 12 with +$8, Plant Foil 7.5 with $0, then Plant Polychrome 1265 with $0. The last control fixes the Joker bonus at +12 so it is independent of deck size. Confirm the Steel count drops from two to one and both Kings stay debuffed after movement. Stop on any discrepancy and preserve the staged build and logs. Continue in the same session.

```powershell
Invoke-MortemReplay focused
```

Let the runner start from the main menu. Wait for the marker, then quit the game so PowerShell can move the staged copy out of Mods. Inspect `$save\MortemQOLPlus\focused\complete` and autoplay.log. The ten controls cover the Head Pair, Goad Blackboard, three mixed Wild plays, Gold Green Joker with copy, Gold To Do List, and three additional Polychrome contexts. Require PASS, inspect each LIVE_SCORE and LIVE_MONEY and repeat the mixed plays across different runs in the soak. One successful draw does not exercise every branch. Keep failed logs before restarting. Run the other suites individually in the same shell.

```powershell
Invoke-MortemReplay regression
Invoke-MortemReplay parity
Invoke-MortemReplay polychrome_probe
Invoke-MortemReplay overnight
```

Check regression-replay-v2 (53), parity (20), polychrome-probe-v2 (4) and overnight-replay (3) under MortemQOLPlus. Require completion with no failed assertions. Preserve the marker, autoplay.log, observations and diagnostic JSONL files wherever present. Compare POLY_EFFECT with APPLIED and check actual score and cash. Staging refuses to overwrite an existing directory. Each staged copy receives a timestamp in the archive. Save case logs before repeating a suite. The cross-built PE DLL tested for packaging here has SHA-256 `8eae7c4cb7deeb35e3b67ce6a39347707b6b8efdb05a2526cc9d0eee36de42ac`. A local rebuild will have its own identity. Test the exact candidate intended for distribution.

### Broken and Death runs

After defining `Invoke-MortemReplay` above, run these commands in the same shell. The 25 Broken cases turn the rule on after hand setup so a real insertion is required. Wait for `$save\MortemQOLPlus\broken\complete` with PASS, then quit. Check `events.jsonl` for each before and after center, object handle, rank, suit, debuff and score. Check the blocked Psychic control independently from the large legal Straightest. Keep `bindings.jsonl` and all diagnostics. Stop on a failure and preserve the run.

```powershell
Invoke-MortemReplay broken
$env:MQOL_SEED = '2731'
$env:MQOL_RUNS = '0'
$env:MQOL_SECONDS = '0'
$env:MQOL_SLOW_MS = '1000'
$env:MQOL_MATRIX = '0'
$env:MQOL_TRACE = '1'
$env:MQOL_HANDS = '100'
$env:MQOL_STAKE = '5'
foreach ($deck in 'b_brs_broken','b_brs_death') {
    $env:MQOL_DECK = $deck
    foreach ($profile in 'baseline','all') {
        $env:MQOL_PROFILE = $profile
        Invoke-MortemReplay soak
    }
}
Remove-Item Env:MQOL_DECK,Env:MQOL_STAKE -ErrorAction SilentlyContinue
$env:MQOL_MATRIX = '1'
$env:MQOL_PROFILE = 'baseline'
Invoke-MortemReplay soak
$env:MQOL_MATRIX = '0'
$env:MQOL_TRACE = '0'
$env:MQOL_PROFILE = 'mixed'
$env:MQOL_HANDS = '1000'
Invoke-MortemReplay soak
```

Choose stake 1 through 8 or clear it for a random stake. A targeted baseline randomizes cards and Jokers with no account upgrades. The untargeted baseline remains the original plain configuration. The matrix runs 96 configurations regardless of `MQOL_HANDS`. For each soak check the new session's `COMPLETE`, summary, errors, submissions, dimensions and movement before quitting to advance. `slow.jsonl` saves completed requests and results at the threshold with their search ID. `timings.jsonl` records every completed search. Join to slow requests by poll ID and compare p50, p95, p99 and maximum within the same configuration. Trace mode also captures individual Joker returns, shatter and dissolve calls. A scheduled event alone cannot establish payout. Detailed tracing changes timings.

### Soak controls and evidence

* Default 1,000 settled hands. Set MQOL_HANDS to 5000 or 10000 for stress runs. Zero disables a target. At least one of hands, completed runs or active seconds must be positive. A run target stops before starting the next run. An in-flight play drains first. Hold by creating `$save\MortemQOLPlus\hold` and resume by removing it. Clear old menu, restart, scenarios and money switches before starting. Launch directly from this shell so the game inherits the variables.
* Each session writes to `MortemQOLPlus/soak/<UTC>-<seed>[-suffix]/`. The runner selects profile 3, alternates Win Now and Money, samples all twelve decks and eight stakes, overlays a subset of real toggle entries without saving unlocks, uses registered borders and stake stickers, and requests up to the actual play limit. Verify actual deck, stake, play and discard limits, six/seven-card plays and effect coverage. Selected or held counts establish exposure only.
* Keep summary.json, COMPLETE, autoplay.log, runs.jsonl, plays.jsonl and every diagnostic. COMPLETE means the target was reached. Inspect errors, diagnostics, missing observations, advice legality, safe fallback and budget hits separately. An interrupted or unsettled play must not produce a success marker. The summary records the checkout revision at staging, staged DLL hash, mod versions, seed, counters, measured frame times and elapsed search start-to-poll times. Independently record the loader version and confirm a clean build at that revision. The seed reproduces the test generator given the same event sequence. It cannot guarantee identical game outcomes.
* Join verifier rows by play_id. verify_hand.jsonl records wrong names or ordered scoring lists independently. verify.jsonl holds deterministic errors or certified-range violations. verify_approximate.jsonl records estimate misses, including impossible modeled pairs inside both marginal intervals. unsupported.jsonl captures unsupported estimate differences during soak. search.jsonl includes failed or unavailable advice. Hidden information and unobserved transitions have separate counters. Legacy totals count comparisons. Estimated ranges now count as approximate, so the historic percentages are not directly comparable.
* The previous runner compared a serialized RNG table on the first frame outside HAND_PLAYED. That can happen before entry. Zero changes cannot establish an absence of rolls. The new test-only observer counts forwarded pseudorandom calls from submission through settlement, without examining arguments, values or hidden state. Calls can include other mods and miss local aliases. It measures activity, not random-state changes.

### Matrix and diagnostics

To repeat just the matrix, use the same isolated PowerShell session with MQOL_DECK and MQOL_STAKE cleared. The matrix requests eight sequential stakes for each deck and restarts after one settled play. An actual deck/stake disagreement or missing row is an error. For the full 96, leave run/time stops at zero.

```powershell
$archive = Join-Path $save ('MortemMatrix-' + (Get-Date -Format yyyyMMdd-HHmmss))
New-Item -ItemType Directory -Path $archive
$env:MQOL_MATRIX = '1'
$env:MQOL_PROFILE = 'baseline'
$env:MQOL_TRACE = '1'
Invoke-MortemReplay soak
$env:MQOL_MATRIX = '0'
$env:MQOL_TRACE = '0'
$env:MQOL_PROFILE = 'mixed'
```

Keep each session directory. Choose `baseline` for no reward overlay entries, `mixed` for random enabled entries, `all` for every entry, `secret` for random secret decks, `stickers` or `borders` for forced fixture generation, `extended` for both size rewards, and `mixed_effects` for combined stress. Matrix mode overrides deck choice and the hand target. The overlays never grant saved wins. The fixture driver changes cards, blind, counters and target for stress and can encounter blocked plays. A missing winning recommendation under Psychic with fewer than five cards is logged separately from an invalid selection. The runner checks advice and actual selection separately.

Preserve `bindings.jsonl`, `submitted.jsonl` in soak, `events.jsonl`, `verify_legality.jsonl`, `unsupported.jsonl` and any `error.jsonl`. The focused suite puts selection, recommendation when requested, submission and settlement in bindings. Compare stage snapshots by case or session and hand index, then join by play_id and snapshot_id. Each snapshot carries configuration and rules. Build hashes are in the bindings or session summary. Check the selected and submitted predictions independently whenever card or Joker order changes. The setup floor of 10626 and the submitted joint assertion are separate gates. The historical over-limit fixture remains a reported selection violation. Trace activation counts reflect observed nonempty callback returns or scheduled effects. They cannot guarantee a delayed payout or destruction completed. Baseline movement logs remain on. MQOL_TRACE adds scoring callbacks, global and applied Mult, repeats, effect values, visible dollars and buffer. Detailed logging can affect frame times.

For the movement control run `luajit tests/lua/test_trace.lua` and `luajit tests/progression.lua engine/target/release ../resh` in the test checkout. They deliberately copy both numeric hints and simulate a repeated insertion without touching gameplay. In the game use the borders profile with seed 2731 and tracing. Preserve the sequence from the first copy or schedule through actual removals, inserts, highlights, submission, scoring and settlement. A timing race may not recur with the same seed. To resolve the historical cause, supply that trace if duplication recurs, plus the focused bindings and events for Ox, Polychrome and Gold. No proprietary game dump is required.

## Reproductions and remaining gaps

* **Overnight duplicate IDs.** Run test_parity and overnight. The first two historical logs contain 95 and 4715.71875 from ambiguous sort IDs. The subsequent reference file at debug/overnight-logs, debug/regression-replay-v2-Commit-c1e8472/autoplay.log records 308 and 202.5 for reconstructed unique IDs. The third score was 60.5. Case one deliberately supplies six selected entries with a reported cap of five. within_play_limit is false and scoring is preserved. Search will not recommend it.
* **Wild search.** Play two Aces and a Wild King without Jokers. A single King has mean (165 + 37.5 + 65 + 15) / 4 = 70.625, beating Pair at 64. A Wild Two preserves the original unscored control. The earlier fixture expected only the baseline. The single-Ace and Bull tests now require both attainable extrema and their means. Run parity for Red seals and multiple cards. Owner source findings establish per-key advancement. Cross-evaluation independence has not been established. Three Red-sealed Wild cards at two picks exceed the budget. Sample extrema are never certified. Space and Wild use a conditional joint model. Mixed Lucky and other unmodeled chance effects lack a complete joint law.
* **Gold.** Run gold_main_poly, gold_blueprint, gold_target, gold_ticket_chad and gold_wee_state. The runner checks live numerical outcomes even though the general engine retains the tag. The trigger gate, no_retrigger, copied state changes, before-phase callbacks and interactions with third-party effects require more traces. Run the focused To Do List and Green Joker controls against the modeled before repeats.
* **Polychrome.** Run the focused probe with the exponent enabled. Historical callbacks returned 1.5 at global Mult 1 despite power 2, producing 120 versus 400 from accumulator exponentiation. Compare POLY_EFFECT and APPLIED for each owner. The required future global value is absent pre-play. The alternate path is an estimate.
* **Enhancements and transformations.** Warm the Steamodded cache with a second effective enhancement, then repeat with a cold cache. The calculator reports uncertainty in both cases and uses the cached ordered extras only on a warm cache. Try a Secured enhanced card and Vampire to check whether the failed removal counts. Try a Steel Deck with an empty then occupied enhancement slot. Death copying under locks is conservatively disabled.
* **Borders and economy.** Play an Infected Glass card alongside a Secured target and a normal card with destroy_dollars enabled. Check survival, target replacements, actual dissolve and payout separately. The transition list is conditional, does not resolve event races or model all random modifiers, and never pays a shatter. Compare a held Gold card with Mime, Red seal and a Green sticker at cashout. The component forecast estimates direct Mime and Red seal repetitions. Copied Mime, changing balances and some deck-side effects remain unresolved. Check Broken Joker destruction, Bloody zero-dollar loss and Death deck removal in separate rounds. Infinite ante is recorded. Alter cinematic state, NANINF victory and external big-number mods are unsupported.
* **Tactics.** For Three Pair hold AA KK Q 2 and put three Queens among four remaining cards. The one-card draw helper reports three outs. It only enumerates visible hands of size 6–10, one or two discards and six/seven-card candidate plays. Three or more draws into custom targets, arbitrary suit/rank mods, ties in overlapping straight paths, order-dependent state changes and exhaustive consumable optimization remain open. Border Spectrals have a clone helper only. Modified Spectrals have conditional previews only. Planet advice tests the current best selection, so it can miss a new optimum.
* **Verification.** Status fields separate score, money, hand legality, transitions and search. The legacy chance envelope is still used for some comparisons. No general certified-range claim is made. Capture nonstandard blind callbacks, unknown flags nested in runtime metadata, unsupported Joker state and ambiguous hand order as minimal fixtures before extending coverage.
