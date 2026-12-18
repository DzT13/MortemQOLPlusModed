# MortemQOLPlus

[English](#english) · [Español](#español)

Based on [MortemQOL](https://github.com/MrMortem/MortemQOL) 1.1.1 by **MrMortem** (MIT). / Basado en MortemQOL 1.1.1 de **MrMortem** (MIT).

---

## English

A live calculator for Balatro. While you pick cards, a panel shows the best-scoring play in your hand and whether reordering your jokers would score more. This fork adds a blind planner, discard advice, a Tarot simulator and a language selector (English / Spanish).

### What it shows

- **Best play:** the poker hand, its score and the share of the blind it covers.
- **Range** shows modeled score estimates for chance effects such as Lucky cards and Misprint. Plays are ranked by expected score.
- **Your selection:** the score of the cards you have picked, to compare.
- **Joker order:** when a different order scores more, the panel shows the gain and blue numbers appear over your jokers.
- **Card order:** when position matters (Photograph, for example), purple numbers show the order.
- **Blind plan:** the pace you need per hand, the risk of running out of deck, and notes about the current boss blind.
- **Discards:** what to discard, with odds computed from the cards left in your deck, plus discards that pay (Faceless Joker, Purple Seal).
- **Tarots:** if a Tarot you hold could win the blind, it simulates the effect and tells you which to use and on which cards.

**Select Play** and **Select Discard** pick the recommended cards for you. The mod never plays a hand, discards, or moves cards or jokers by itself.

### Language

Open the gear menu (top left, during a run) or the mod's Config tab and use **Language**: *Auto* follows the game's language, or force *Español* or *English*. The change applies immediately.

### Gear menu

- **Assistance:** turns everything on or off.
- **Mode:** *Win Now* (maximize score), *Money* (maximize this hand's money) or *Calc Only* (calculator without tactical advice).
- **Blind Planner**, **Suggest Discards**, **Tarot Simulator:** switch each tactical feature on or off.
- **Anti-Defeat Safety:** in Money mode, switches to winning the blind when you are behind.
- **Language:** see above.

### Money mode

Recommends the play that earns the most money this hand, with score as the tiebreaker. If no play earns money, it recommends the same as *Win Now*.

- **Counted as gain:** Gold Seals, Lucky cards, Golden Ticket, Rough Gem, Business Card, Reserved Parking, To Do List and Matador.
- **Counted as loss:** The Tooth and The Ox.
- **Not counted:** end-of-round money (Gold cards held, interest, spare hands).

This mode can cost you the run because it favors money over score. On your last hand the panel warns you if the recommended play will not beat the blind.

### Install

Needs [Lovely](https://github.com/ethangreen-dev/lovely-injector) and [Steamodded](https://github.com/Steamodded/smods), or a mod manager such as r2modman / r2modmac.

1. Download `MortemQOLPlus-<version>.zip` from the [Releases](https://github.com/n0ske/MortemQOLPlus/releases) page.
2. Import it as a local mod in your manager, or unzip it into your `Mods` folder.
3. Start the game. The console prints `native engine loaded` when the calculator is ready.

Do not install it together with the original MortemQOL: both use the same internal names.

**Tested on:** Windows (Steam) with Lovely 0.10.0 and Steamodded v26.1002.0, alongside JokerDisplay, JokerRunInfo, SpeedTweaks, MoreSpeed, NaneinfCrashFix, BetterSpanishLocale, Malverk, Vocalatro, SpotifyBalatro and nativefs. Not tested with Talisman, Cryptid or Multiplayer. macOS (Apple Silicon and Intel) is supported by the engine; the original project verified it.

### Multiplayer

**Turn this mod off in your profile before ranked games.** It does not turn itself off.

In a multiplayer lobby only the calculator runs: the planner, discard advice and Tarot simulator are disabled, and results are marked "Approximate".

### What "Approximate" means

Hover over the label for the reason. It appears when the result cannot be exact:

- a joker, enhancement, edition or seal from another mod (treated as doing nothing)
- a face-down card or joker (only what you can see is used)
- The Hook, which discards random cards before scoring
- any multiplayer lobby

### Balatro: Reshuffled compatibility

On Broken Deck the calculator projects Glass conversion before scoring, rechecks face and suit debuffs and updates Steel, Stone and enhanced-card counts. All three disputed scores now match [offline replay](docs/STABILIZATION.md). The [Windows audit](docs/STABILIZATION.md) verified 1,496 soak hands with zero deterministic mismatches. The [dedicated Broken replay](docs/STABILIZATION.md#broken-windows-validation-at-f4a721c) passed all 25 cases on Windows.

The current draft uses stable per-object card handles, checks the actual submitted play and models Polychrome effects at collection and application. The [193feac replay](docs/PARITY_VALIDATION.md) resolves the seven captured score differences offline. The cause of repeated objects or IDs in hand 829 still needs a movement trace. The [96-row matrix](docs/progression.jsonl) covers all decks, stakes and permanent rewards. Shop optimization, future removals and arbitrary mod callbacks remain outside certified scoring.

**Development branch.** The 0.3.2 soak fixes preserve the natural suit of a debuffed Wild, correct held-card checks for Blackboard and separate delayed Wild cash from Bull and Bootstraps. The offline replay matches hand names and scoring order on all 43 visible plays. One hidden play stays unsupported. The [Windows test guide](docs/PARITY_VALIDATION.md#windows-staging-and-execution) covers ten focused controls and a 1,000-hand soak on disposable profile 3.

The calculator uses separate play and discard limits, tests legal Wild bonus combinations, replays selected Gold sticker contexts and evaluates held Planets with the native engine. The discard advisor can estimate one- and two-card draws to extended hands. Search may stop at a budget. Money mode ranks immediate cash only. See [validation, limitations and local replay](docs/PARITY_VALIDATION.md).

The calculator automatically detects Balatro: Reshuffled through its BRS runtime API. No profile toggle is required: without Reshuffled, the engine uses the original Vanilla rules. In Reshuffled runs it reads the live poker-hand levels and current run modifiers, evaluates the nine added poker hands (including six- and seven-card hands), and applies supported changes to Stone, Glass, Steel, Bonus and Mult cards, Stone Joker, card/Joker editions, enhancement retriggers, and stake stickers.

The play calculator models Glass Card scoring multipliers, break-protection rules, and Steel Card debuff immunity. **Glass shattering does not pay Reshuffled's destroy-dollar bonus:** that reward is attached to `Card:start_dissolve`, not to the Glass `Card:shatter` path. Separate discard, dissolve, and end-of-round rewards are not included in the immediate play-money forecast.

Reshuffled Wild Cards (seeded bonuses), Gold Joker stake stickers (retrigger ordering), and upgraded Polychrome editions (the upstream callback reads runtime Mult) are explicitly Approximate. Extra Steamodded enhancements and a possible Infected-border dissolve reward are also flagged rather than claimed exact. See [the source-to-engine audit](docs/RESHUFFLED_SOURCE_AUDIT.md) for the supported, approximate, and out-of-scope mechanics. Other unsupported custom content continues to use the normal Approximate warning.

### Limits

- Discard odds use the composition of your remaining deck, as the game's deck view shows it. The order of the deck is never read.
- With more than 6 jokers, or very large hands, the joker order is the best found, not guaranteed. The panel says so.
- Discard advice, the planner and the Tarot simulator are heuristics, not exact calculations.
- Scores use standard floating-point numbers; Talisman-scale scores are not supported.
- Some boss blinds only show an informational note; the engine does not change its math for them.

### Reporting a wrong score

The mod compares every play with the score and money the game gives. If they differ, the panel shows the number of mismatches and details go to `MortemQOLPlus/verify.jsonl` in Balatro's save folder (`%AppData%\Balatro` on Windows, `~/Library/Application Support/Balatro` on macOS). The file stops growing at 5 MB. Please attach it to an issue.

### Development

- `src/`: the Lua mod. All player-facing text lives in `src/i18n.lua`.
- `engine/`: the Rust score engine (only `serde` and `serde_json` as dependencies).
- `tests/lua/`: tests for the Lua modules. Run one with `luajit tests/lua/test_i18n.lua` from the repository root.
- Pushing a `v*` tag builds the engine for Windows and macOS and publishes a release. The tag must match the version in `manifest.json` and `MortemQOL.json`.
- The files `MortemQOL.lua` and `MortemQOL.json` keep their original names because the release workflow copies them by name.

To add a language, add a table with the same keys as `en` in `src/i18n.lua`; `tests/lua/test_i18n.lua` checks that no key is missing and that placeholders match.

### License

MIT. Copyright MrMortem (original project) and n0ske (changes). See `LICENSE`.

---

## Español

Una calculadora en vivo para Balatro. Mientras eliges cartas, un panel muestra la jugada que más puntúa de tu mano y si reordenar los jokers puntuaría más. Este fork añade un planificador de ciegas, consejos de descarte, un simulador de Tarots y un selector de idioma (español / inglés).

### Qué muestra

- **Mejor jugada:** la mano de póker, su puntuación y el porcentaje de la ciega que cubre.
- **Rango:** puntuación mínima y máxima cuando interviene el azar (cartas de la Suerte, Misprint...). Las jugadas se ordenan por puntuación esperada.
- **Tu selección:** la puntuación de las cartas que tienes elegidas, para comparar.
- **Orden de jokers:** si otro orden puntúa más, el panel muestra la ganancia y aparecen números azules sobre los jokers.
- **Orden de cartas:** cuando la posición importa (por ejemplo con Photograph), unos números morados indican el orden.
- **Plan de la ciega:** el ritmo necesario por mano, el riesgo de quedarte sin mazo y notas sobre el jefe actual.
- **Descartes:** qué descartar, con probabilidades calculadas sobre las cartas que quedan en el mazo, y descartes que dan dinero (Comodín sin cara, Sello Morado).
- **Tarots:** si un Tarot que llevas permitiría ganar la ciega, simula el efecto y te dice cuál usar y sobre qué cartas.

**Elegir Jugada** y **Elegir Descarte** seleccionan las cartas recomendadas. El mod nunca juega una mano, ni descarta, ni mueve cartas o jokers por ti.

### Idioma

Abre el menú del engranaje (arriba a la izquierda, durante una partida) o la pestaña Config del mod y usa **Idioma**: *Auto* sigue el idioma del juego, o fuerza *Español* o *English*. El cambio se aplica al instante.

### Menú del engranaje

- **Asistencia General:** enciende o apaga todo.
- **Rumbo:** *Ganar Ya* (maximiza la puntuación), *Dinero* (maximiza el dinero de esta mano) o *Solo Calc* (calculadora sin consejos tácticos).
- **Planificador Ciegas**, **Sugerir Descartes** y **Simulador de Tarots:** activan cada función táctica por separado.
- **Seguro Anti-Derrota:** en modo Dinero, pasa a priorizar ganar la ciega si vas atrasado.
- **Idioma:** ver arriba.

### Modo Dinero

Recomienda la jugada que más dinero da con esta mano, usando la puntuación como desempate. Si ninguna jugada da dinero, recomienda lo mismo que *Ganar Ya*.

- **Cuenta como ganancia:** Sellos Dorados, cartas de la Suerte, Golden Ticket, Rough Gem, Business Card, Reserved Parking, To Do List y Matador.
- **Cuenta como pérdida:** El Diente y El Buey.
- **No cuenta:** dinero de fin de ronda (cartas Doradas en mano, intereses, manos sobrantes).

Este modo puede costarte la partida porque prioriza el dinero sobre la puntuación. En tu última mano el panel avisa si la jugada recomendada no vence la ciega.

### Instalación

Necesitas [Lovely](https://github.com/ethangreen-dev/lovely-injector) y [Steamodded](https://github.com/Steamodded/smods), o un gestor como r2modman / r2modmac.

1. Descarga `MortemQOLPlus-<versión>.zip` desde la página de [Releases](https://github.com/n0ske/MortemQOLPlus/releases).
2. Impórtalo como mod local en tu gestor, o descomprímelo en tu carpeta `Mods`.
3. Inicia el juego. La consola muestra `native engine loaded` cuando la calculadora está lista.

No lo instales junto al MortemQOL original: usan los mismos nombres internos.

**Probado en:** Windows (Steam) con Lovely 0.10.0 y Steamodded v26.1002.0, junto a JokerDisplay, JokerRunInfo, SpeedTweaks, MoreSpeed, NaneinfCrashFix, BetterSpanishLocale, Malverk, Vocalatro, SpotifyBalatro y nativefs. Sin probar con Talisman, Cryptid ni Multiplayer. El motor admite macOS (Apple Silicon e Intel); el proyecto original lo verificó.

### Multijugador

**Desactiva este mod en tu perfil antes de partidas clasificatorias.** No se apaga solo.

En un lobby multijugador solo funciona la calculadora: el planificador, los descartes y los Tarots se desactivan, y los resultados se marcan "Aproximado".

### Qué significa "Aproximado"

Pasa el cursor por la etiqueta para ver el motivo. Aparece cuando el resultado no puede ser exacto:

- un comodín, mejora, edición o sello de otro mod (se trata como si no hiciera nada)
- una carta o comodín boca abajo (solo se usa lo que ves)
- El Gancho, que descarta cartas al azar antes de puntuar
- cualquier lobby multijugador

### Compatibilidad con Balatro: Reshuffled

La calculadora anticipa la conversión a Cristal, vuelve a comprobar las penalizaciones de figuras y palos y actualiza los recuentos de Acero, Piedra y cartas mejoradas. Las tres puntuaciones ya coinciden en la [reproducción sin conexión](docs/STABILIZATION.md). La [auditoría de Windows](docs/STABILIZATION.md) verificó 1496 manos sin discrepancias deterministas. Los 25 casos de la [prueba específica de Broken](docs/STABILIZATION.md#broken-windows-validation-at-f4a721c) pasaron en Windows.

El borrador distingue copias por objeto, verifica la jugada enviada y calcula Policromo en dos fases. Las siete diferencias de puntuación se reproducen correctamente en las pruebas locales. La [matriz](docs/progression.jsonl) incluye las 96 combinaciones de baraja y apuesta. Falta confirmar la causa de los identificadores repetidos en la mano 829.

**Rama de desarrollo.** Se conserva el palo natural del comodín debilitado, se corrige Pizarra y se separa el pago diferido del comodín del saldo que usan Toro y Botas. La repetición local coincide en el tipo de mano y el orden de las cartas puntuadas en las 43 jugadas visibles. La jugada con cartas ocultas queda sin evaluar. Se usan límites separados para jugar y descartar. Se evalúan combinaciones válidas de comodines, algunas repeticiones doradas, Planetas y descartes de una carta para manos ampliadas. El modo Dinero solo considera ingresos inmediatos. La búsqueda tiene un límite de cálculo. [Pruebas y limitaciones](docs/PARITY_VALIDATION.md).

La calculadora detecta automáticamente Balatro: Reshuffled mediante su API BRS. Sin Reshuffled, conserva las reglas originales de Vanilla. En las partidas con Reshuffled, lee los niveles de póker y modificadores activos, reconoce las nueve manos añadidas (incluidas las de seis y siete cartas) y aplica los cambios compatibles a las cartas Piedra, Cristal, Acero, Bonus y Mult, al Joker Piedra, a las ediciones de cartas y jokers, a las repeticiones de mejoras y a las pegatinas de apuesta.

El cálculo de la jugada respeta el multiplicador de Cristal y la inmunidad a penalizaciones de las cartas Acero. **Romper una carta Cristal no concede la recompensa por destrucción de Reshuffled:** dicha recompensa se ejecuta al disolver una carta, no al romperla. Los pagos por descartes, disoluciones independientes y fin de ronda quedan fuera del cálculo inmediato.

Se muestran como aproximados las cartas Wild, las pegatinas doradas que repiten jokers y las ediciones Policromas con exponente, porque dependen de resultados o estados de ejecución no incluidos en la captura. También se señalan las mejoras adicionales y el posible pago tras disolver un borde Infectado. Consulta la [auditoría de compatibilidad](docs/RESHUFFLED_SOURCE_AUDIT.md). El contenido personalizado no compatible sigue apareciendo en el aviso de aproximación.

### Límites

- Las probabilidades de descarte usan la composición del mazo restante, tal como la muestra la vista del mazo del juego. Nunca se lee el orden del mazo.
- Con más de 6 jokers o manos muy grandes, el orden de jokers es el mejor encontrado, no garantizado. El panel lo indica.
- Los consejos de descarte, el planificador y el simulador de Tarots son heurísticas, no cálculos exactos.
- Las puntuaciones usan números de coma flotante estándar; no se admiten puntuaciones a escala Talisman.
- Algunos jefes solo muestran una nota informativa; el motor no cambia su cálculo por ellos.

### Reportar una puntuación incorrecta

El mod compara cada jugada con la puntuación y el dinero que otorga el juego. Si no coinciden, el panel muestra el número de discrepancias y los detalles van a `MortemQOLPlus/verify.jsonl` en la carpeta de guardado de Balatro (`%AppData%\Balatro` en Windows, `~/Library/Application Support/Balatro` en macOS). El archivo deja de crecer a los 5 MB. Adjúntalo a tu issue.

### Desarrollo

- `src/`: el mod en Lua. Todo el texto que ve el jugador está en `src/i18n.lua`.
- `engine/`: el motor de puntuación en Rust (solo `serde` y `serde_json` como dependencias).
- `tests/lua/`: pruebas de los módulos Lua. Ejecuta una con `luajit tests/lua/test_i18n.lua` desde la raíz del repositorio.
- Al subir una etiqueta `v*`, se compila el motor para Windows y macOS y se publica una release. La etiqueta debe coincidir con la versión de `manifest.json` y `MortemQOL.json`.
- Los archivos `MortemQOL.lua` y `MortemQOL.json` conservan su nombre original porque el workflow de release los copia por nombre.

Para añadir un idioma, agrega en `src/i18n.lua` una tabla con las mismas claves que `en`; `tests/lua/test_i18n.lua` comprueba que no falte ninguna y que los marcadores coincidan.

### Licencia

MIT. Copyright de MrMortem (proyecto original) y n0ske (cambios). Ver `LICENSE`.
