-- Usage: luajit tests/lua/test_tactics.lua   (from the mod's root folder)
-- Planner, discard advisor and Tarot simulator, with a fake score engine.
local SRC = os.getenv("MQOL_SRC") or "src"
local failures, passes = 0, 0
local function check(cond, label)
  if cond then passes = passes + 1
  else failures = failures + 1; print("FAIL " .. label) end
end

local language = "en"
local captured = {}
MQOL = {}
MQOL.settings = {
  language = function() return language end,
  mode = function() return "win" end, is_classic = function() return false end,
  safe_money_enabled = function() return false end, discard_enabled = function() return true end,
  consumables_enabled = function() return true end, planner_enabled = function() return true end,
}
MQOL.bridge = {
  available = function() return true end,
  score = function(req)
    local decoded = MQOL.json.decode(req)
    captured[#captured + 1] = decoded
    local pts = 1000 * math.max(1, #(decoded and decoded.play or {}))
    return 1, string.format('{"expected":%d,"floor":%d,"ceiling":%d,"legal":true,"has_chance":false}', pts, pts, pts)
  end,
}
local function load(name) return assert(loadfile(SRC .. "/" .. name .. ".lua"))() end
MQOL.i18n = load("i18n"); MQOL.json = load("json"); MQOL.planner = load("planner")
MQOL.discard = load("discard"); MQOL.consumables = load("consumables"); MQOL.format = load("format")

local function card(id, rank, suit, extra)
  local c = { id = id, rank = rank, suit = suit, perma = { bonus = 0, mult = 0, x_mult = 1 } }
  for k, v in pairs(extra or {}) do c[k] = v end
  return c
end
local function snap(over)
  local s = {
    schema = 1, hand = {}, jokers = {}, levels = {},
    blind = { key = "bl_small", target = 1000, disabled = false },
    round = { hands_left = 3, discards_left = 3, dollars = 4, chips = 0, round_hands = 0, hands_played = 0, most_played = "Pair" },
    deck = { remaining = 30, total = 52, starting = 52, contents = {} },
    vouchers = {}, consumables = {}, lobby = false,
  }
  for k, v in pairs(over or {}) do s[k] = v end
  return s
end

-- The Mouth and The Eye
local levels = { Pair = { level = 1, chips = 10, mult = 2, played = 1, played_round = 1 } }
local res = { best = { hand = "Pair", floor = 100, expected = 100, ceiling = 100, play = {1, 2}, blind_pct = 10 }, approximate = {} }
local function plan_for(blindkey)
  return MQOL.planner.evaluate(snap({ levels = levels, blind = { key = blindkey, target = 1000 } }), res, "win")
end
do
  local s=snap({reshuffled={enabled=true,runtime={tax=true,lose_at_zero=true,ante=4}}})
  local p=MQOL.planner.evaluate(s,res,"win")
  check(p.economy.survival_risk and p.warning:find("$5",1,true) and p.remaining==1000,"Bloody reserve and live blind")
  s.round.dollars=5
  check(not MQOL.planner.economy(s,res.best).survival_risk,"Bloody above tax")
  check(MQOL.planner.economy(s,{money_floor=-1}).survival_risk,"Bloody play downside")
end
local mouth = plan_for("bl_mouth").boss or {}
check(mouth.locked_hand == "Pair", "Boca: bloquea en Pair")
check(not (mouth.forbidden_hands and mouth.forbidden_hands["Pair"]), "Boca: Pair no queda prohibida")
local eye = plan_for("bl_eye").boss or {}
check(eye.forbidden_hands and eye.forbidden_hands["Pair"] == true, "Ojo: Pair prohibida")
check(eye.locked_hand == nil, "Ojo: sin mano bloqueada")

-- has_chance is derived from floor and ceiling
local risky = { best = { hand = "Pair", floor = 0, expected = 100, ceiling = 500, play = {1} }, approximate = {} }
local p = MQOL.planner.evaluate(snap(), risky, "win")
local safe_100
for k, v in pairs(p) do if type(v) == "number" and v == 100 and k:find("safe") then safe_100 = k end end
check(safe_100 == nil, "floor 0 con rango: expected no se trata como seguro")

-- Texts follow the language, including cached advice
language = "en"
check(plan_for("bl_mouth").warning == "The Mouth: only 1 hand type", "aviso de jefe (en)")
language = "es"
check(plan_for("bl_mouth").warning == "La Boca: 1 solo tipo de mano", "aviso de jefe (es)")
local sure = { best = { hand = "Pair", floor = 2000, expected = 2000, ceiling = 2000, play = {1, 2} }, approximate = {} }
language = "en"; check(MQOL.planner.evaluate(snap(), sure, "win").summary == "Wins in 1 hand", "resumen del plan (en)")
language = "es"; check(MQOL.planner.evaluate(snap(), sure, "win").summary == "Gana en 1 mano", "resumen del plan (es)")
language = "en"

-- Death copies the right card onto the left one
local function death_case(hand)
  captured = {}
  local s = snap({ hand = hand, consumables = { { key = "c_death" } } })
  local plan = { wins_guaranteed = false, remaining = 1e9, effective_hands = 1, on_pace = false, required_per_hand = 1 }
  local out = MQOL.consumables.evaluate(s, { best = { play = { hand[1].id }, expected = 10 } }, plan)
  return out, captured[1]
end
local function pos(hand, id) for i, c in ipairs(hand) do if c.id == id then return i end end end

local h1 = { card(1, 2, "Clubs", { enh = "m_bonus", ed = "e_foil", seal = "Red" }), card(2, 5, "Spades"), card(3, 13, "Hearts") }
local out, req = death_case(h1)
check(out ~= nil, "Muerte: hay sugerencia")
if out then
  check(pos(h1, out.targets[1]) < pos(h1, out.targets[2]), "Muerte: receptor a la izquierda del donante")
  local sent
  for _, c in ipairs(req.snapshot.hand) do if c.id == out.targets[1] then sent = c end end
  check(sent and sent.rank == 13 and sent.suit == "Hearts", "Muerte: el receptor copia rango y palo")
  check(sent and sent.enh == nil and sent.ed == nil and sent.seal == nil, "Muerte: pierde mejora, edicion y sello")
  check(out.summary:find("Death", 1, true) and out.target_labels:find("(left)", 1, true), "Muerte: texto en ingles")
  language = "es"
  local es_out = death_case(h1)
  language = "en"
  check(es_out.summary:find("La Muerte", 1, true) and es_out.target_labels:find("(izq)", 1, true), "Muerte: texto en español")
end

local h2 = { card(1, 14, "Spades"), card(2, 3, "Clubs"), card(3, 13, "Hearts") }
out = death_case(h2)
check(out ~= nil and pos(h2, out.targets[1]) < pos(h2, out.targets[2]), "Muerte: si el mejor donante no tiene a nadie a la izquierda, usa otro")
local h3 = { card(1, 14, "Spades"), card(2, 14, "Hearts") }
out = death_case(h3)
check(out == nil or pos(h3, out.targets[1]) < pos(h3, out.targets[2]), "Muerte: nunca invierte el orden")

-- Death with a Steel donor keeps both recipient and donor in hand
do
  captured = {}
  local h_steel = {
    card(1, 2, "Clubs"),
    card(2, 9, "Diamonds"),
    card(3, 9, "Clubs"),
    card(4, 13, "Hearts", { enh = "m_steel" }),
  }
  local s = snap({ hand = h_steel, consumables = { { key = "c_death" } } })
  local plan = { wins_guaranteed = false, remaining = 1e9, effective_hands = 1, on_pace = false, required_per_hand = 1 }
  local steel_out = MQOL.consumables.evaluate(s, { best = { play = { 2, 3 }, expected = 10 } }, plan)
  check(steel_out ~= nil, "Muerte Acero: hay sugerencia")
  if steel_out then
    local played = {}
    for _, pid in ipairs(steel_out.play) do played[pid] = true end
    check(not played[1] and not played[4], "Muerte Acero: receptor y donante permanecen en mano")
    check(played[2] and played[3], "Muerte Acero: juega el resto de la mejor mano")
  end
end

-- Discard advisor recognizes j_gluttenous_joker, round.ancient_suit, and round.castle_suit
do
  local hand = {
    card(1, 10, "Clubs"), card(2, 7, "Clubs"), card(3, 4, "Clubs"), card(4, 2, "Clubs"),
    card(5, 3, "Diamonds"), card(6, 5, "Spades"), card(7, 8, "Hearts"), card(8, 9, "Spades"),
  }
  local contents = {}
  for r = 2, 14 do contents[#contents + 1] = { rank = r, suit = "Clubs", count = 1 } end
  local s = snap({
    hand = hand,
    jokers = { { id = 99, key = "j_gluttenous_joker", ab = {} }, { id = 100, key = "j_castle", ab = {} } },
    levels = { Flush = { level = 1, chips = 35, mult = 4, played = 0, played_round = 0 } },
    round = { hands_left = 3, discards_left = 3, dollars = 4, chips = 0, castle_suit = "Diamonds", ancient_suit = "Clubs" },
    blind = { key = "bl_small", target = 5000 },
    deck = { remaining = 30, total = 52, starting = 52, contents = contents },
  })
  local r = { best = { hand = "High Card", floor = 40, expected = 40, ceiling = 40, play = { 8 } }, approximate = {} }
  local d = MQOL.discard.evaluate(s, r, MQOL.planner.evaluate(s, r, "win"))
  check(d ~= nil and d.target_hand == "Flush", "Gluttonous/Castle: busca Color de Tréboles")
  if d then
    local discarded = {}
    for _, cid in ipairs(d.cards) do discarded[cid] = true end
    check(discarded[5] == true, "Castle: prioriza descartar el palo de Castle (Diamonds)")
  end
end

-- Mail-In Rebate, Trading Card, Burnt Joker, and The Order in discard.lua
do
  local hand = {
    card(1, 7, "Hearts"), card(2, 7, "Clubs"),
    card(3, 2, "Spades"), card(4, 9, "Diamonds"), card(5, 11, "Clubs"),
  }
  local s = snap({
    hand = hand,
    jokers = { { id = 1, key = "j_mail", ab = { extra = 5 } } },
    round = { hands_left = 4, discards_left = 3, dollars = 4, chips = 0, mail_rank = 7, discards_used = 0 },
    blind = { key = "bl_small", target = 300 },
    deck = { remaining = 30, total = 52, starting = 52, contents = {} },
  })
  local r = { best = { hand = "Pair", floor = 500, expected = 500, ceiling = 500, play = { 1, 2 } }, approximate = {} }
  local d = MQOL.discard.evaluate(s, r, MQOL.planner.evaluate(s, r, "win"))
  check(d ~= nil and d.target_hand == "j_mail" and d.money_gain == 10, "Mail-In Rebate: descarta cartas del rango objetivo (+$10)")
end

do
  local hand = {
    card(1, 2, "Spades", { debuff = true }),
    card(2, 13, "Hearts", { enh = "m_steel" }),
    card(3, 14, "Spades"),
  }
  local s = snap({
    hand = hand,
    jokers = { { id = 1, key = "j_trading", ab = { extra = 3 } } },
    round = { hands_left = 4, discards_left = 3, dollars = 4, chips = 0, discards_used = 0 },
    blind = { key = "bl_small", target = 300 },
    deck = { remaining = 30, total = 52, starting = 52, contents = {} },
  })
  local r = { best = { hand = "High Card", floor = 500, expected = 500, ceiling = 500, play = { 3 } }, approximate = {} }
  local d = MQOL.discard.evaluate(s, r, MQOL.planner.evaluate(s, r, "win"))
  check(d ~= nil and d.target_hand == "j_trading" and #d.cards == 1 and d.cards[1] == 1, "Trading Card: descarta 1 carta débil en el primer descarte")
end

do
  local hand = {
    card(1, 4, "Hearts"), card(2, 4, "Clubs"), card(3, 9, "Spades"), card(4, 12, "Diamonds"),
  }
  local s = snap({
    hand = hand,
    jokers = { { id = 1, key = "j_burnt", ab = {} } },
    round = { hands_left = 4, discards_left = 3, dollars = 4, chips = 0, discards_used = 0 },
    blind = { key = "bl_small", target = 300 },
    deck = { remaining = 30, total = 52, starting = 52, contents = {} },
  })
  local r = { best = { hand = "High Card", floor = 500, expected = 500, ceiling = 500, play = { 4 } }, approximate = {} }
  local d = MQOL.discard.evaluate(s, r, MQOL.planner.evaluate(s, r, "win"))
  check(d ~= nil and d.target_hand == "j_burnt" and #d.cards == 2, "Burnt Joker: descarta una Pareja en el primer descarte")
end

-- Lovers completing a Flush and Strength completing a Straight
do
  captured = {}
  local hand = {
    card(1, 2, "Hearts"), card(2, 5, "Hearts"), card(3, 8, "Hearts"), card(4, 11, "Hearts"),
    card(5, 9, "Clubs"),
  }
  local s = snap({ hand = hand, consumables = { { key = "c_lovers" } } })
  local plan = { wins_guaranteed = false, remaining = 1e9, effective_hands = 1, on_pace = false, required_per_hand = 1 }
  local out = MQOL.consumables.evaluate(s, { best = { play = { 4 }, expected = 10 } }, plan)
  check(out ~= nil and out.targets[1] == 5 and #out.play == 5, "Lovers: convierte en Wild la carta fuera de palo para completar Color")
end

do
  captured = {}
  local hand = {
    card(1, 5, "Spades"), card(2, 7, "Hearts"), card(3, 8, "Clubs"), card(4, 9, "Diamonds"), card(5, 10, "Spades"),
  }
  local s = snap({ hand = hand, consumables = { { key = "c_strength" } } })
  local plan = { wins_guaranteed = false, remaining = 1e9, effective_hands = 1, on_pace = false, required_per_hand = 1 }
  local out = MQOL.consumables.evaluate(s, { best = { play = { 5 }, expected = 10 } }, plan)
  check(out ~= nil and out.targets[1] == 1 and #out.play == 5, "Strength: sube el 5 a 6 para completar Escalera")
end

-- Discard advisor does not fail under The Mouth
local ok, err = pcall(function()
  local hand = { card(1, 13, "Hearts"), card(2, 13, "Spades"), card(3, 4, "Clubs"), card(4, 7, "Diamonds"), card(5, 9, "Clubs"), card(6, 2, "Hearts"), card(7, 5, "Spades"), card(8, 11, "Clubs") }
  local s = snap({ hand = hand, levels = levels, blind = { key = "bl_mouth", target = 5000 },
    deck = { remaining = 20, total = 52, starting = 52, contents = { { rank = 13, suit = "Clubs", count = 1 }, { rank = 13, suit = "Diamonds", count = 1 } } } })
  local r = { best = { hand = "Pair", floor = 40, expected = 40, ceiling = 40, play = { 1, 2 } }, approximate = {} }
  MQOL.discard.evaluate(s, r, MQOL.planner.evaluate(s, r, "win"))
end)
check(ok, "descartes bajo La Boca sin error" .. (ok and "" or (": " .. tostring(err))))

-- A real draw: four spades in hand, spades in the deck
do
  local hand = { card(1, 2, "Spades"), card(2, 5, "Spades"), card(3, 9, "Spades"), card(4, 12, "Spades"), card(5, 3, "Hearts"), card(6, 7, "Clubs"), card(7, 10, "Diamonds"), card(8, 4, "Hearts") }
  local contents = {}
  for r = 2, 14 do contents[#contents + 1] = { rank = r, suit = "Spades", count = 1 } end
  local s = snap({ hand = hand, levels = { Flush = { level = 1, chips = 35, mult = 4, played = 0, played_round = 0 }, Pair = { level = 1, chips = 10, mult = 2, played = 0, played_round = 0 } },
    blind = { key = "bl_small", target = 5000 }, deck = { remaining = 30, total = 52, starting = 52, contents = contents } })
  local r = { best = { hand = "High Card", floor = 40, expected = 40, ceiling = 40, play = { 4 } }, approximate = {} }
  local plan = MQOL.planner.evaluate(s, r, "win")
  language = "en"; local en = MQOL.discard.evaluate(s, r, plan)
  language = "es"; local es = MQOL.discard.evaluate(s, r, plan)
  language = "en"
  check(en and en.reason == "Draw to Flush (Spades) (91%, 13 outs)", "descarte de color (en)")
  check(es and es.reason == "Busca Color (Picas) (91%, 13 outs)", "descarte de color (es)")
end

do
  local s = snap({hand={card(1,14,"Spades"),card(2,13,"Hearts",{enh="m_gold"})},
    jokers={{stake="purple"}}, consumables={{key="c_brs_ganymede",hand_type="Three Pair"}},
    levels={["Three Pair"]={chips=35,mult=3,l_chips=15,l_mult=2},Pair={level=1,chips=10,mult=2,l_chips=15,l_mult=1}},
    reshuffled={enabled=true,max_played_cards=7,max_discard=0,effects={planet_subhands=true},
      runtime={lock=true,tax=true,ante=3,interest_per=3,interest_amount=2,flags={gold_card=2,retrigger_gold=true}}}})
  local plan={remaining=300,effective_hands=1,required_per_hand=300,should_discard=true,discards_left=2}
  local r={best={play={1},expected=10}}
  local choice=MQOL.consumables.evaluate(s,r,plan)
  local sim=captured[#captured].snapshot
  check(choice and choice.key=="c_brs_ganymede" and sim.levels.Pair.chips==25 and sim.levels["Three Pair"].mult==5,"Planet subhands")
  check(sim.reshuffled.enabled and #sim.consumables==0 and s.levels.Pair.chips==10 and #s.consumables==1,"cloned level and Observatory inventory")
  check(not MQOL.discard.evaluate(s,r,plan),"zero discards permitted")
  local e=MQOL.planner.economy(s,r.best)
  check(e.stickers==3 and e.held_gold==12 and e.round_tax==-3 and e.interest_at_current_balance==2,"separate forecast horizons")
  s.hand[2].seal="Red"
  s.jokers[2]={key="j_mime",ab={extra=1}}
  check(MQOL.planner.economy(s,r.best).held_gold==36,"held Red seal and Mime")
  check(MQOL.planner.economy(s,{play={2}}).held_gold==0,"played Gold excluded from round forecast")
  s.consumables={{key="c_justice"}}
  check(MQOL.consumables.evaluate(s,r,plan)~=nil,"Steel allows filling an empty slot")
  s.hand[1].enh="m_mult"
  check(not MQOL.consumables.evaluate(s,r,plan),"Steel lock")
  local ward=MQOL.consumables.border_snapshot(s,"c_brs_ward",1)
  local blight=MQOL.consumables.border_snapshot(ward,"c_brs_blight",1)
  check(ward.hand[1].secured and not blight.hand[1].secured and blight.hand[1].border=="brs_infected" and not s.hand[1].border,"border bypass stays hypothetical")
  s.reshuffled.runtime.lock=false
  s.hand[1].secured=true
  check(not MQOL.consumables.evaluate(s,r,plan),"Secured target")
end
do
  local claim={best={floor=1200,expected=1300,ceiling=1500,play={1},confidence={score="estimate"}}}
  check(not MQOL.planner.evaluate(snap(),claim,"win").wins_guaranteed,"estimated floor cannot certify a win")
  claim.best.confidence.score="verified_range"
  check(MQOL.planner.evaluate(snap(),claim,"win").wins_guaranteed,"certified floor supports a win")
end
assert(failures == 0, failures .. " failed")
print("test_tactics: ok (" .. passes .. ")")
