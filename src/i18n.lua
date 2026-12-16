-- Every piece of text the player reads: the panel, the menu and the advice.
-- English strings match the original mod's. Each key has an English and a Spanish text.
-- Strings with no arguments are returned as they are; strings with arguments go through
-- string.format, so a literal percent sign needs to be written as %% only in those.

local M = {}

local EN = {
    ["panel.limited"] = "Search budget reached",
    ["reason.wild_budget"] = "Wild outcomes sampled. Unseen scores may lie outside the displayed values.",
	-- Panel
	["panel.percent"] = "%s of blind",
	["panel.range"] = "Range %s",
	["panel.selected"] = "Selected: %s",
	["panel.blocked"] = "Blocked: scores 0",
	["panel.no_play"] = "No scoring play",
	["panel.reorder"] = "Reorder jokers: +%s",
	["panel.reorder_best"] = "Reorder jokers (best found): +%s",
	["panel.calculating"] = "Calculating...",
	["panel.unavailable"] = "Engine unavailable",
	["panel.approximate"] = "Approximate (hover)",
	["panel.mismatch_one"] = "%d score mismatch logged",
	["panel.mismatch_many"] = "%d score mismatches logged",
	["panel.blind_warning"] = "Won't beat the blind",
	["panel.wins"] = " (Wins!)",
	["panel.money_to"] = " to ",
	["panel.approximate_title"] = "Approximate",

	-- Buttons and menu
	["ui.select_play"] = "Select Play",
	["ui.select_discard"] = "Select Discard",
	["mode.win"] = "Win Now",
	["mode.money"] = "Money",
	["mode.classic"] = "Calc Only",
	["gear.assist"] = "Assistance",
	["gear.mode"] = "Mode",
	["gear.planner"] = "Blind Planner",
	["gear.discard"] = "Suggest Discards",
	["gear.consumables"] = "Tarot Simulator",
	["gear.safe_money"] = "Anti-Defeat Safety",
	["gear.language"] = "Language",
	["language.auto"] = "Auto",
	["language.es"] = "Español",
	["language.en"] = "English",

	-- Why a result is approximate
	["reason.hidden_card"] = "A face-down card is in hand, so its effect is unknown.",
	["reason.hidden_joker"] = "A face-down joker's effect is unknown.",
	["reason.lobby"] = "Multiplayer rulesets can change scoring.",
	["reason.hook"] = "The Hook discards random cards before scoring.",
	["reason.reshuffled_wild_card"] = "Reshuffled Wild Cards roll a random scoring bonus; this result is estimated.",
	["reason.reshuffled_gold_sticker"] = "A Gold stake sticker retriggers a Joker; the extra trigger is not fully modeled.",
	["reason.reshuffled_polychrome_runtime_mult"] = "Reshuffled Polychrome exponent reads runtime Mult; this score is only an estimate.",
	["reason.reshuffled_extra_enhancement"] = "A card has an additional enhancement that is not modeled by this calculator.",
	["reason.reshuffled_infected_dissolve_money"] = "An Infected border may earn delayed destruction money after the play; the payout is not modeled.",
	["reason.prefix.joker"] = "This joker isn't modeled: ",
	["reason.prefix.enhancement"] = "This enhancement isn't modeled: ",
	["reason.prefix.edition"] = "This edition isn't modeled: ",
	["reason.prefix.seal"] = "This seal isn't modeled: ",
	["reason.default"] = "Something here isn't modeled, so this is an estimate.",

	-- Poker hands (the engine names them in English)
	["hand.High Card"] = "High Card",
	["hand.Pair"] = "Pair",
	["hand.Two Pair"] = "Two Pair",
	["hand.Three of a Kind"] = "Three of a Kind",
	["hand.Straight"] = "Straight",
	["hand.Flush"] = "Flush",
	["hand.Full House"] = "Full House",
	["hand.Four of a Kind"] = "Four of a Kind",
	["hand.Straight Flush"] = "Straight Flush",
	["hand.Five of a Kind"] = "Five of a Kind",
	["hand.Flush House"] = "Flush House",
	["hand.Flush Five"] = "Flush Five",
	["hand.Three Pair"] = "Three Pair",
	["hand.Fuller House"] = "Fuller House",
	["hand.Fullest House"] = "Fullest House",
	["hand.Six of a Kind"] = "Six of a Kind",
	["hand.Straighter"] = "Straighter",
	["hand.Flush Six"] = "Flush Six",
	["hand.Seven of a Kind"] = "Seven of a Kind",
	["hand.Flush Seven"] = "Flush Seven",
	["hand.Straightest"] = "Straightest",

	-- Suits and colors
	["suit.Spades"] = "Spades",
	["suit.Hearts"] = "Hearts",
	["suit.Clubs"] = "Clubs",
	["suit.Diamonds"] = "Diamonds",
	["suit.Red"] = "Red",
	["suit.Black"] = "Black",
	["suit.short.Spades"] = "s",
	["suit.short.Hearts"] = "h",
	["suit.short.Clubs"] = "c",
	["suit.short.Diamonds"] = "d",
	["card.label"] = "%s%s",
	["card.stone"] = "Stone",

	-- Boss blind notes
	["boss.bl_needle"] = "The Needle: 1 hand only",
	["boss.bl_mouth"] = "The Mouth: only 1 hand type",
	["boss.bl_eye"] = "The Eye: no repeat hand types",
	["boss.bl_psychic"] = "The Psychic: play 5 cards",
	["boss.bl_ox"] = "The Ox: most played hand leaves $0",
	["boss.bl_tooth"] = "The Tooth: -$1 per card played",
	["boss.bl_arm"] = "The Arm: lowers the hand's level",
	["boss.bl_hook"] = "The Hook: discards 2 at random",
	["boss.bl_serpent"] = "The Serpent: always draws 3 cards",
	["boss.bl_water"] = "The Water: 0 discards",
	["boss.bl_window"] = "The Window: Diamonds debuffed",
	["boss.bl_head"] = "The Head: Hearts debuffed",
	["boss.bl_club"] = "The Club: Clubs debuffed",
	["boss.bl_goad"] = "The Goad: Spades debuffed",
	["boss.bl_plant"] = "The Plant: face cards debuffed",
	["boss.bl_pillar"] = "The Pillar: cards already played are debuffed",
	["boss.bl_final_leaf"] = "Verdant Leaf: cards debuffed until a joker is sold",
	["boss.bl_final_vessel"] = "Violet Vessel: blind x6",
	["boss.bl_final_bell"] = "Cerulean Bell: 1 card always selected",
	["boss.bl_final_heart"] = "Crimson Heart: disables a random joker",
	["boss.bl_final_acorn"] = "Amber Acorn: flips and shuffles jokers",
	["boss.bl_flint"] = "The Flint: base chips and mult halved",
	["boss.bl_manacle"] = "The Manacle: -1 hand size",
	["boss.bl_wall"] = "The Wall: blind x4",
	["boss.bl_wheel"] = "The Wheel: 1 in 7 cards face down",
	["boss.bl_house"] = "The House: first hand face down",
	["boss.bl_mark"] = "The Mark: face cards face down",
	["boss.bl_fish"] = "The Fish: cards face down after a hand",

	-- Blind plan
	["plan.safe_last"] = "SAFE: last hand, going for max score",
	["plan.safe_pace"] = "SAFE: behind pace, prioritizing the win",
	["plan.safe_gold"] = "Safe win: maximize gold",
	["plan.win_one"] = "Wins in 1 hand",
	["plan.win_expected"] = "Winning play expected",
	["plan.margin"] = "Safe margin (%d hands): farm gold",
	["plan.short_discard"] = "Not enough: discard to improve",
	["plan.pace_discard"] = "Pace: %d hands (discard to improve)",
	["plan.last_no_discards"] = "Last hand, no discards: play max",
	["plan.no_discards"] = "No discards: secure points (%d hands)",
	["plan.on_pace_one"] = "On pace: wins in ~%d hand",
	["plan.on_pace_many"] = "On pace: wins in ~%d hands",
	["plan.best_hand"] = "Play best hand (%d left)",
	["plan.warn_tax"] = "Bloody Deck, reserve $%d for tax and survival",
	["plan.warn_ox"] = "Careful, The Ox: hand leaves $0",
	["plan.warn_tooth"] = "The Tooth: -$1 per card played",
	["plan.warn_deck_low"] = "Low deck (%d cards): watch your draws",

	-- Discards
	["discard.faceless_label"] = "Faceless Joker",
	["discard.faceless_reason"] = "Discard 3 face cards: +$%d (Faceless)",
	["discard.purple_label"] = "Purple Seal",
	["discard.purple_reason"] = "Discard Purple Seal (+%d Tarot)",
	["discard.mail_label"] = "Mail-In Rebate",
	["discard.mail_reason"] = "Discard %d matching card(s): +$%d (Mail)",
	["discard.trading_label"] = "Trading Card",
	["discard.trading_reason"] = "Discard 1 card: +$%d & destroy (Trading)",
	["discard.burnt_label"] = "Burnt Joker",
	["discard.burnt_reason"] = "Discard %s: +1 level (Burnt)",
	["discard.improve"] = "Improve %s (%s)",
	["discard.hand_suit"] = "%s (%s)",
	["discard.pairs"] = "Draw two for %s (%d%%, %d combinations)",
	["discard.seek"] = "Draw to %s (%d%%, %d outs)",

	-- Tarots
	["tarot.use"] = "Use %s on %s",
	["tarot.death_pair"] = "%s (left) -> %s (right)",
	["tarot.c_justice"] = "Justice",
	["tarot.c_empress"] = "The Empress",
	["tarot.c_heirophant"] = "The Hierophant",
	["tarot.c_magician"] = "The Magician",
	["tarot.c_lovers"] = "The Lovers",
	["tarot.c_chariot"] = "The Chariot",
	["tarot.c_tower"] = "The Tower",
	["tarot.c_star"] = "The Star",
	["tarot.c_moon"] = "The Moon",
	["tarot.c_sun"] = "The Sun",
	["tarot.c_world"] = "The World",
	["tarot.c_strength"] = "Strength",
	["tarot.c_death"] = "Death",
}

local ES = {
    ["panel.limited"] = "Búsqueda limitada",
    ["reason.wild_budget"] = "Muestra parcial de comodines. Puede haber resultados fuera del intervalo.",
	-- Panel
	["panel.percent"] = "%s de la ciega",
	["panel.range"] = "Rango %s",
	["panel.selected"] = "Elegida: %s",
	["panel.blocked"] = "Bloqueada: puntúa 0",
	["panel.no_play"] = "Sin jugada que puntúe",
	["panel.reorder"] = "Reordenar jokers: +%s",
	["panel.reorder_best"] = "Reordenar jokers (mejor hallado): +%s",
	["panel.calculating"] = "Calculando...",
	["panel.unavailable"] = "Motor no disponible",
	["panel.approximate"] = "Aproximado (ver cursor)",
	["panel.mismatch_one"] = "%d discrepancia registrada",
	["panel.mismatch_many"] = "%d discrepancias registradas",
	["panel.blind_warning"] = "No vence la ciega en 1 mano",
	["panel.wins"] = " (¡Gana!)",
	["panel.money_to"] = " a ",
	["panel.approximate_title"] = "Aproximado",

	-- Buttons and menu
	["ui.select_play"] = "Elegir Jugada",
	["ui.select_discard"] = "Elegir Descarte",
	["mode.win"] = "Ganar Ya",
	["mode.money"] = "Dinero",
	["mode.classic"] = "Solo Calc",
	["gear.assist"] = "Asistencia General",
	["gear.mode"] = "Rumbo",
	["gear.planner"] = "Planificador Ciegas",
	["gear.discard"] = "Sugerir Descartes",
	["gear.consumables"] = "Simulador de Tarots",
	["gear.safe_money"] = "Seguro Anti-Derrota",
	["gear.language"] = "Idioma",
	["language.auto"] = "Auto",
	["language.es"] = "Español",
	["language.en"] = "English",

	-- Why a result is approximate
	["reason.hidden_card"] = "Hay una carta boca abajo en la mano: su efecto es desconocido.",
	["reason.hidden_joker"] = "Hay un comodín boca abajo: su efecto es desconocido.",
	["reason.lobby"] = "Las reglas de multijugador pueden cambiar la puntuación.",
	["reason.hook"] = "El Gancho descarta cartas al azar antes de puntuar.",
	["reason.reshuffled_wild_card"] = "Las cartas comodín de Reshuffled generan una bonificación aleatoria; el resultado es estimado.",
	["reason.reshuffled_gold_sticker"] = "Una pegatina dorada de apuesta repite el efecto del comodín; la repetición adicional no está modelada por completo.",
	["reason.reshuffled_polychrome_runtime_mult"] = "El exponente Policromo de Reshuffled usa el Mult de ejecución; la puntuación es estimada.",
	["reason.reshuffled_extra_enhancement"] = "Una carta tiene una mejora adicional que esta calculadora no modela.",
	["reason.reshuffled_infected_dissolve_money"] = "El borde Infectado puede dar dinero al destruirse después de jugar; el pago no está modelado.",
	["reason.prefix.joker"] = "Este comodín no está modelado: ",
	["reason.prefix.enhancement"] = "Esta mejora no está modelada: ",
	["reason.prefix.edition"] = "Esta edición no está modelada: ",
	["reason.prefix.seal"] = "Este sello no está modelado: ",
	["reason.default"] = "Algo aquí no está modelado, así que es una estimación.",

	-- Poker hands
	["hand.High Card"] = "Carta Alta",
	["hand.Pair"] = "Pareja",
	["hand.Two Pair"] = "Doble Pareja",
	["hand.Three of a Kind"] = "Trío",
	["hand.Straight"] = "Escalera",
	["hand.Flush"] = "Color",
	["hand.Full House"] = "Full",
	["hand.Four of a Kind"] = "Póker",
	["hand.Straight Flush"] = "Escalera Color",
	["hand.Five of a Kind"] = "Quintilla",
	["hand.Flush House"] = "Full de Color",
	["hand.Flush Five"] = "Quintilla Color",
	["hand.Three Pair"] = "Trío de parejas",
	["hand.Fuller House"] = "Casa doble",
	["hand.Fullest House"] = "Casa mayor",
	["hand.Six of a Kind"] = "Sextilla",
	["hand.Straighter"] = "Escalera de seis",
	["hand.Flush Six"] = "Sextilla de color",
	["hand.Seven of a Kind"] = "Septilla",
	["hand.Flush Seven"] = "Septilla de color",
	["hand.Straightest"] = "Escalera de siete",

	-- Suits and colors
	["suit.Spades"] = "Picas",
	["suit.Hearts"] = "Corazones",
	["suit.Clubs"] = "Tréboles",
	["suit.Diamonds"] = "Diamantes",
	["suit.Red"] = "Rojas",
	["suit.Black"] = "Negras",
	["suit.short.Spades"] = "Pi",
	["suit.short.Hearts"] = "Co",
	["suit.short.Clubs"] = "Tr",
	["suit.short.Diamonds"] = "Di",
	["card.label"] = "%s %s",
	["card.stone"] = "Piedra",

	-- Boss blind notes
	["boss.bl_needle"] = "La Aguja: solo 1 mano",
	["boss.bl_mouth"] = "La Boca: 1 solo tipo de mano",
	["boss.bl_eye"] = "El Ojo: sin repetir manos",
	["boss.bl_psychic"] = "El Psíquico: juega 5 cartas",
	["boss.bl_ox"] = "El Buey: la mano más jugada deja $0",
	["boss.bl_tooth"] = "El Diente: -$1 por carta jugada",
	["boss.bl_arm"] = "El Brazo: baja el nivel de la mano",
	["boss.bl_hook"] = "El Gancho: descarta 2 al azar",
	["boss.bl_serpent"] = "La Serpiente: roba siempre 3 cartas",
	["boss.bl_water"] = "El Agua: 0 descartes",
	["boss.bl_window"] = "La Ventana: diamantes debilitados",
	["boss.bl_head"] = "La Cabeza: corazones debilitados",
	["boss.bl_club"] = "El Trébol: tréboles debilitados",
	["boss.bl_goad"] = "La Pica: picas debilitadas",
	["boss.bl_plant"] = "La Planta: figuras debilitadas",
	["boss.bl_pillar"] = "El Pilar: cartas ya jugadas debilitadas",
	["boss.bl_final_leaf"] = "Hoja Verde: cartas debilitadas hasta vender un comodín",
	["boss.bl_final_vessel"] = "Vasija Violeta: ciega x6",
	["boss.bl_final_bell"] = "Campana: 1 carta siempre seleccionada",
	["boss.bl_final_heart"] = "Corazón Carmesí: desactiva 1 comodín al azar",
	["boss.bl_final_acorn"] = "Bellota: mezcla y voltea los comodines",
	["boss.bl_flint"] = "El Pedernal: chips y mult base a la mitad",
	["boss.bl_manacle"] = "Los Grilletes: -1 carta en mano",
	["boss.bl_wall"] = "La Muralla: ciega x4",
	["boss.bl_wheel"] = "La Rueda: 1 de cada 7 cartas boca abajo",
	["boss.bl_house"] = "La Casa: primera mano boca abajo",
	["boss.bl_mark"] = "La Marca: figuras boca abajo",
	["boss.bl_fish"] = "El Pez: cartas boca abajo tras jugar",

	-- Blind plan
	["plan.safe_last"] = "SEGURO: última mano, busca máx. puntos",
	["plan.safe_pace"] = "SEGURO: ritmo bajo, prioriza ganar",
	["plan.safe_gold"] = "Gana seguro: maximiza oro",
	["plan.win_one"] = "Gana en 1 mano",
	["plan.win_expected"] = "Jugada ganadora esperada",
	["plan.margin"] = "Margen seguro (%d manos): farmea oro",
	["plan.short_discard"] = "No alcanza: descarta buscando mejora",
	["plan.pace_discard"] = "Ritmo: %d manos (descarta para subir)",
	["plan.last_no_discards"] = "Última mano sin descartes: juega al máximo",
	["plan.no_discards"] = "Sin descartes: asegura puntos (%d manos)",
	["plan.on_pace_one"] = "En ritmo: gana en ~%d mano",
	["plan.on_pace_many"] = "En ritmo: gana en ~%d manos",
	["plan.best_hand"] = "Juega la mejor mano (%d rest.)",
	["plan.warn_tax"] = "Baraja Sangrienta, reserva $%d para sobrevivir al impuesto",
	["plan.warn_ox"] = "Cuidado El Buey: la mano deja $0",
	["plan.warn_tooth"] = "El Diente: -$1 por carta jugada",
	["plan.warn_deck_low"] = "Mazo bajo (%d cartas): cuida los robos",

	-- Discards
	["discard.faceless_label"] = "Comodín sin cara",
	["discard.faceless_reason"] = "Descarta 3 figuras: +$%d (Sin cara)",
	["discard.purple_label"] = "Sello Morado",
	["discard.purple_reason"] = "Descarta Sello Morado (+%d Tarot)",
	["discard.mail_label"] = "Reembolso",
	["discard.mail_reason"] = "Descarta %d carta(s) objetivo: +$%d (Correo)",
	["discard.trading_label"] = "Cromo",
	["discard.trading_reason"] = "Descarta 1 carta: +$%d y destruye (Cromo)",
	["discard.burnt_label"] = "Comodín quemado",
	["discard.burnt_reason"] = "Descarta %s: +1 nivel (Quemado)",
	["discard.improve"] = "Mejora %s (%s)",
	["discard.hand_suit"] = "%s (%s)",
	["discard.pairs"] = "Roba dos para %s (%d%%, %d combinaciones)",
	["discard.seek"] = "Busca %s (%d%%, %d outs)",

	-- Tarots
	["tarot.use"] = "Usa %s en %s",
	["tarot.death_pair"] = "%s (izq) -> %s (der)",
	["tarot.c_justice"] = "La Justicia",
	["tarot.c_empress"] = "La Emperatriz",
	["tarot.c_heirophant"] = "El Hierofante",
	["tarot.c_magician"] = "El Mago",
	["tarot.c_lovers"] = "Los Enamorados",
	["tarot.c_chariot"] = "El Carro",
	["tarot.c_tower"] = "La Torre",
	["tarot.c_star"] = "La Estrella",
	["tarot.c_moon"] = "La Luna",
	["tarot.c_sun"] = "El Sol",
	["tarot.c_world"] = "El Mundo",
	["tarot.c_strength"] = "La Fuerza",
	["tarot.c_death"] = "La Muerte",
}

local STRINGS = { en = EN, es = ES }

-- The game names its languages "en-us", "es_419", "es_ES" and so on.
local function game_language()
	local settings = G and G.SETTINGS
	local name = settings and settings.language
	if type(name) == "string" and name:sub(1, 2) == "es" then
		return "es"
	end
	return "en"
end

local function preference()
	local settings = MQOL and MQOL.settings
	if settings and settings.language then
		return settings.language()
	end
	return "auto"
end

-- "es" or "en": the player's choice, or the game's own language when the choice is "auto".
function M.language()
	local pref = preference()
	if STRINGS[pref] then
		return pref
	end
	return game_language()
end

function M.has(key)
	return EN[key] ~= nil
end

function M.t(key, ...)
	local text = STRINGS[M.language()][key] or EN[key]
	if text == nil then
		return key
	end
	if select("#", ...) > 0 then
		local ok, out = pcall(string.format, text, ...)
		if ok then
			return out
		end
	end
	return text
end

-- Exposed so tests can check that both languages have the same keys.
M._strings = STRINGS

return M
