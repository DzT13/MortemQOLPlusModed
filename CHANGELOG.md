# Changelog / Cambios

## Unreleased / Sin publicar

- Fixed stale deck counts and face debuffs during Broken Deck conversion. Added three replay controls, scoped confidence by dimension and reduced repeated work in extended searches. See the [offline report](docs/STABILIZATION.md).
- Se corrigieron los recuentos de la baraja y las penalizaciones de figuras al convertir cartas a Cristal. Se añadieron tres pruebas y se redujo el trabajo repetido en búsquedas de manos grandes.

- Projected Broken Deck Glass conversion before scoring, including blind rechecks, held effects and suit Joker overlays. Corrected tied flush membership on Death Deck.
- Added 298 archived diagnostics, 25 Broken controls, targeted deck and stake runs, slow request capture and full-precision score traces. Windows gameplay verification remains pending.
- Se corrigieron la conversión a Cristal al jugar y los empates de color. Se añadieron 298 registros y 25 pruebas para la baraja rota. Falta validar la nueva versión en Windows.

- Fixed identity collisions, blocked repeated-object advice and bound score and cash comparisons to the submitted order. Replayed the Ox change and seven Polychrome discrepancies from the 193feac Windows archive.
- Added a 96-row deck and reward inventory, profile comparisons, two-draw estimates, Bloody cash warnings and conditional Spectral effects. Reused Joker dispatch across chance branches.
- Extended development-only stress testing to twelve decks with matrix mode, activation counters and movement traces. New gameplay verification remains pending.
- Se corrigieron las colisiones de identidad, el orden de la jugada verificada y el cálculo de Policromo. Se añadieron pruebas de las 96 combinaciones y avisos de saldo para la Baraja Sangrienta. Falta validar el juego en Windows.

- Fixed debuffed Wild suits, held Blackboard checks and Wild payout timing with Bull and Bootstraps. Added 49 archived diagnostics grouped into 44 replay fixtures.
- Added weighted Wild and Space Joker outcomes, Gold before-effect estimates, cached enhancement ordering and faster Joker order searches. Kept the unknown-version guard.
- Split verification by hand, scoring order, score and settled cash. Added ten focused controls and a bounded development soak with per-session diagnostics. Windows verification remains pending.
- Se corrigieron los palos de los comodines debilitados, Pizarra y el momento del pago de los comodines. Se añadieron pruebas de regresión y sesiones de prueba con límite de manos.

- Added a versioned Reshuffled snapshot, joint Wild outcomes, partial Gold retriggers, conditional border events and separate score and money verification.
- Added extended-hand draw estimates, Planet simulation, bounded search, Linux native tests and additional replay cases. Live verification remains pending.
- Se incorporan reglas de Reshuffled, simulación de Planetas, estimaciones de descartes, repeticiones parciales y pruebas adicionales. Falta validar la versión en el juego.

## 1.2.1

### Added / Añadido
- Discard advisor now accounts for hand-type jokers (`Duo`, `Trio`, `Family`, `Order`, `Tribe`, `Card Sharp`, `Obelisk`, `Runner`, `Spare Trousers`), `Observatory`, `Mime` held-card scaling, `Banner`, `Mystic Summit`, and `Yorick`. / El asesor de descartes ahora considera jokers de tipo de mano (`Duo`, `Trio`, `Family`, `Order`, `Tribe`, `Card Sharp`, `Obelisk`, `Runner`, `Spare Trousers`), `Observatory`, escalado en mano con `Mime`, `Banner`, `Mystic Summit` y `Yorick`.
- Economy/synergy discards for `Mail-In Rebate`, `Trading Card` (first discard of a weak card), and `Burnt Joker` (first discard of a low-cost Pair). / Descartes de economía/sinergia para `Mail-In Rebate`, `Trading Card` (primer descarte de una carta débil) y `Burnt Joker` (primer descarte de una pareja de bajo costo).
- Tarot simulator: `The Lovers` (Wild Card) now checks Flush completion across all 4 suits, and `Strength` checks Straight completion and Full House pairs. / Simulador de Tarots: `Los Enamorados` ahora comprueba si completar Color en los 4 palos, y `La Fuerza` comprueba Escaleras y parejas para Full.

### Fixed / Corregido
- `Gluttonous Joker` key typo (`j_gluttenous_joker`) in discard synergy checks. / Error tipográfico en la clave de `Gluttonous Joker` (`j_gluttenous_joker`) en el asesor de descartes.
- `Ancient Joker` and `Castle` active suits now read from `round.ancient_suit` and `round.castle_suit` (`snapshot.lua` exports `mail_rank`, `castle_suit`, and `discards_used`). / Los palos activos de `Ancient Joker` y `Castle` ahora se leen desde `round.ancient_suit` y `round.castle_suit`.
- `Death` targeting Steel / held-value donors (`m_steel`, `Baron` Kings, `Shoot the Moon` Queens) now keeps both recipient and donor in hand during simulation instead of playing them. / `La Muerte` sobre donantes de retención en mano (`m_steel`, Reyes con `Barón`, Reinas con `Shoot the Moon`) ahora mantiene receptor y donante en mano al simular.

## 1.2.0 (first MortemQOLPlus release / primera versión de MortemQOLPlus)

### Added / Añadido
- Language selector: Auto (follows the game), Español, English. All text lives in `src/i18n.lua`. / Selector de idioma: Auto (sigue al juego), Español, English. Todo el texto está en `src/i18n.lua`.
- Blind planner, discard advice with odds from the remaining deck, Tarot simulator, "Anti-Defeat Safety" in Money mode. / Planificador de ciegas, consejos de descarte con probabilidades sobre el mazo restante, simulador de Tarots, "Seguro Anti-Derrota" en modo Dinero.
- Informational notes for more boss blinds (Flint, Manacle, Wall, Wheel, House, Mark, Fish, Violet Vessel, Cerulean Bell, Crimson Heart, Amber Acorn). / Avisos informativos para más jefes.
- In multiplayer lobbies only the calculator runs. / En lobbies multijugador solo funciona la calculadora.
- Tests in `tests/lua/` (`test_i18n`, `test_panel_text`, `test_tactics`). / Pruebas en `tests/lua/`.

### Fixed / Corregido
- The Mouth: after the first hand, the planner also forbade the only allowed hand type and discard advice stopped. / La Boca: tras la primera mano, el planificador prohibía también el único tipo permitido y los descartes dejaban de sugerirse.
- Death simulation: the left card is the one that changes, so the receiver is now always to the left of the donor; a donor with no enhancement, edition or seal strips them from the receiver. / Simulación de la Muerte: cambia la carta de la izquierda; el receptor queda siempre a la izquierda del donante y, si el donante no tiene mejora, edición o sello, el receptor los pierde.
- Planner read a `has_chance` flag the engine's search never returns; it is now derived from floor and ceiling. / El planificador leía un `has_chance` que la búsqueda no devuelve; ahora se deduce del mínimo y el máximo.
- Discard advice counted a hand's level twice. / El asesor de descartes contaba el nivel de la mano dos veces.
- Verdant Leaf's key is `bl_final_leaf`. / La clave de Hoja Verde es `bl_final_leaf`.
- A failure in the advice (planner, discards, Tarots) no longer takes the calculator down: the result stays and only the advice is dropped. / Un fallo en los consejos (planificador, descartes, Tarots) ya no tumba la calculadora: el resultado se conserva y solo se descartan los consejos.
- Card suits are written with letters, in case the game font lacks the symbols. / Los palos se escriben con letras, por si la fuente del juego no tiene los símbolos.
- `verify.jsonl` stops growing at 5 MB. / `verify.jsonl` deja de crecer a los 5 MB.

### Changed / Cambiado
- The project's Lua tests were updated for the new modes (`win`, `money`, `classic`), the language setting and the new modules, and `tests/ingame/autoplay.lua` uses the new folder name. / Los tests de Lua del proyecto se actualizaron para los modos nuevos, el ajuste de idioma y los módulos nuevos; `tests/ingame/autoplay.lua` usa el nuevo nombre de carpeta.
- Renamed to MortemQOLPlus (id `MortemQOLPlus`, save folder `MortemQOLPlus`); the config starts fresh. / Renombrado a MortemQOLPlus; la configuración empieza de cero.

## 1.1.1
Original version by MrMortem. / Versión original de MrMortem.
