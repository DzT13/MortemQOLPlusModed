# Polychrome runtime probe (4 cases)

The full replay at commit 165aee8730509fe97ceed93e70f082ba1f30aa60 completed 53 cases, 51 passed and two failed: `polychrome_joker_exponent` and `reshuffled_polychrome_emult`. Both live scores were 120 versus 400 predicted. Normal Polychrome baseline Joker and playing-card cases scored 120 and passed. Exponent snapshots showed `edition_poly_emult=2`.

This dev-only entrypoint narrows the existing 53-case runner to its four Polychrome cases; it does **not** alter scoring code or expected values. It wraps `G.P_CENTERS.e_polychrome.calculate` temporarily to log the edition's runtime flag, scoring context, current `mult`, and whether the callback returned `mult_mod` or `x_mult`. The wrapper restores the original function when the run completes.

## Windows procedure

1. Update `fix/overnight-scoring-mismatches` and install the latest Lua test files in the development mod. The native DLL is unchanged by this commit, so no new Rust rebuild is required.
2. Append **only** `tests/ingame/autoplay_polychrome_probe.lua` to the development copy of `MortemQOL.lua`. Do not load the full regression autoplay entrypoint separately.
3. Launch Balatro with Reshuffled enabled, using disposable profile 3.
4. Upload the four files from the LÖVE save folder `MortemQOLPlus/polychrome-probe/`: `autoplay.log`, `verify.jsonl`, `verify_approximate.jsonl`, `complete`.

The probe distinguishes a missing/overridden edition callback, a missing runtime flag, a fallback result `x_mult=1.5`, and a `mult_mod` result not reflected in the score. Keep PR #2 Draft until Polychrome is resolved and validation repeated.
