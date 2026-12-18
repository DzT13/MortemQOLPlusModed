> For dev/reshuffled-parity use the [current staging and validation instructions](../../docs/PARITY_VALIDATION.md). Rebuild the DLL. The procedures and results below document the earlier branch.

# Polychrome runtime probe (4 cases)

The full replay at commit 165aee8730509fe97ceed93e70f082ba1f30aa60 completed 53 cases, 51 passed and two failed: `polychrome_joker_exponent` and `reshuffled_polychrome_emult`. Both live scores were 120 versus 400 predicted. Normal Polychrome baseline Joker and playing-card cases scored 120 and passed. Exponent snapshots showed `edition_poly_emult=2`.

This dev-only entrypoint narrows the existing 53-case runner to its four Polychrome cases; it does **not** alter scoring code or expected values. It wraps `G.P_CENTERS.e_polychrome.calculate` temporarily to log the edition's runtime flag, scoring context, current `mult`, and whether the callback returned `mult_mod` or `x_mult`. The wrapper restores the original function when the run completes.

## Windows procedure

1. Update `fix/overnight-scoring-mismatches` and install the latest Lua test files in the development mod. The native DLL is unchanged by this commit, so no new Rust rebuild is required.
2. Append **only** `tests/ingame/autoplay_polychrome_probe.lua` to the development copy of `MortemQOL.lua`. Do not load the full regression autoplay entrypoint separately.
3. Launch Balatro with Reshuffled enabled, using disposable profile 3.
4. Upload the four files from the LÖVE save folder `MortemQOLPlus/polychrome-probe/`: `autoplay.log`, `verify.jsonl`, `verify_approximate.jsonl`, `complete`.

The probe distinguishes a missing/overridden edition callback, a missing runtime flag, a fallback result `x_mult=1.5`, and a `mult_mod` result not reflected in the score. Keep PR #2 Draft until Polychrome is resolved and validation repeated.


# Polychrome probe v2: runtime scoring callback

The original focused probe completed 4 cases: 2 passed (standard Polychrome), 2 failed (exponent Polychrome), with 2 exact mismatches and zero approximate violations. The recorded score discrepancies were the same as the full suite: engine 400, Balatro 120.

**Instrumentation defect identified in the first probe:** it logged only the first 80 callback calls across the whole run. All 80 occurred during preview/UI calls in the first baseline case, with no useful scoring context. The per-case total callback counts (463, 417, 385, 298) confirm the callback is called, but not which effects it returns during actual scoring. As a result, that run did NOT prove that the exponent upgrade was ignored by the callback.

This revision no longer caps logs globally: it logs every scoring-context invocation and the first invocation of each case, and aggregates callback return types per case. It records whether the original Reshuffled callback returned `mult_mod`, `x_mult`, or no scoring effect. It does **not** replace the callback return value or change scoring.

## Run

1. Pull the latest PR branch `fix/overnight-scoring-mismatches`.
2. Install the updated Lua test files in your development mod. The native engine is unchanged; you do not need to rebuild the Rust DLL.
3. Append only `tests/ingame/autoplay_polychrome_probe.lua` to the local development copy of `MortemQOL.lua`. Keep other autoplay entrypoints disabled.
4. Launch Balatro with Reshuffled active using disposable profile 3.

The new logs are written under `MortemQOLPlus/polychrome-probe-v2/` to preserve the prior probe. Upload `autoplay.log`, `verify.jsonl`, `verify_approximate.jsonl`, and `complete`.

## Interpretation

- If scoring-context callbacks return `x_mult=1.5` when `power=2`, the installed Reshuffled implementation is taking a fallback path.
- If scoring-context callbacks return `mult_mod` but the final score remains 120, investigate the Steamodded scoring effect application or callback ordering.
- If callbacks are invoked only with non-scoring contexts, the registered edition callback is not the path applying live Polychrome effects.

Do not change the engine to match 120 for exponent upgrades without confirming what actually runs. PR #2 remains Draft.

## Scoring callback conclusion and engine follow-up

Probe v2 established that Reshuffled sees `edition_poly_emult=2` at the scoring callback but reads Lua-global `mult=1`, leading it to return ordinary `x_mult=1.5` rather than a `mult_mod` exponent delta. The observed behavior is consistent across both playing-card and Joker Polychrome cases. The engine's own accumulated Mult differs from this callback-global value; applying exponentiation directly was not an exact model.

Rather than hard-coding the observed score 120 for all runs, the PR engine now identifies an active exponent-upgrade Polychrome as **Approximate**, exposes the ordinary x1.5 baseline and the alternate exponent branch in its score envelope, and tags it `reshuffled_polychrome_runtime_mult`. These candidate paths are not rigorous bounds for arbitrary unknown Lua-global states. It would take an upstream Reshuffled fix or additional callback-global state to provide a precise prediction.

Next: rebuild the native engine, install updated fixtures, run the normal 53-case `autoplay_regression.lua` (not this diagnostic probe), and check for 53 passes and zero exact verifier mismatches. Keep the PR Draft until those are observed.
