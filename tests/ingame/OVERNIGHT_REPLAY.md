> For dev/reshuffled-parity use the [current staging and validation instructions](../../docs/PARITY_VALIDATION.md). Rebuild the DLL. The procedures and results below document the earlier branch.

# Overnight mismatch replay

These are development-only files. They are not included in release packaging.

## Files

- `autoplay_overnight.lua`: deterministic replay driver. Use it **instead of** `autoplay.lua`.
- `overnight_replay_cases.lua`: the three captured mismatch fixtures.

The fixtures intentionally retain the historical duplicate `sort_id` values. Cards are recreated in-game, so each one receives a fresh unique `Card.ID`. The test then plays the captured card positions and checks the result through the normal MortemQOLPlus verifier.

## Run on Windows

1. Build/install the current `fix/overnight-scoring-mismatches` branch into your local Balatro mod test copy.
2. Copy both files into the installed mod, preserving the path `tests/ingame/`.
3. In the local dev-install step that appends `tests/ingame/autoplay.lua` to the test copy of `MortemQOL.lua`, substitute `tests/ingame/autoplay_overnight.lua`. Do not append both autoplay scripts.
4. Launch Balatro. The runner uses profile 3 and starts a fixed test run automatically. It replays the three captured cases and then stops.
5. Read the isolated output in the game's LÖVE save directory under `MortemQOLPlus/overnight-replay/`:
   - `autoplay.log`
   - `verify.jsonl`
   - `verify_approximate.jsonl`
   - `complete` (written when the replay finishes)

The normal `MortemQOLPlus/verify.jsonl` files are not overwritten.

## What is replayed

1. **Two Pair / duplicate identifiers:** reproduces the first captured hand and its six selected entries. The script assigns the hand a five-card selection limit but directly supplies the six captured selections, because the original verification record contained six highlighted entries despite that limit. Treat this as an identity/legacy-selection stress case, not a legal-play-limit test.
2. **Pair / duplicate identifiers:** reproduces the second hand with Ancient Joker, Bull, Seltzer, Troubadour, and Gift Card, including duplicate 9 of Clubs sort IDs.
3. **The Plant / Vampire interaction:** reproduces the third hand with Vampire, Holo Photograph, Matador, Fibonacci, Green Joker, the Stone King, and the captured debuffed face cards.

Each case logs the number of matches, mismatches, and approximate comparisons added during that replay. A mismatch is retained in the isolated `verify.jsonl`.

## Safety

Use a disposable/test profile. The runner loads profile 3 and starts a test run; do not use it against a save that you need to preserve. Remove the temporary autoplay injection or restore the normal `autoplay.lua` test driver after the replay.
