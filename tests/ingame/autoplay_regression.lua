-- DEV ONLY. Full deterministic in-game regression suite for the MortemQOLPlus PR.
-- Append this file to the local development copy of MortemQOL.lua instead of autoplay.lua.
-- It intentionally uses a disposable profile and a controlled Reshuffled flag overlay.

local function load_cases(path)
  local ok, loader = pcall(SMODS.load_file, path)
  assert(ok and loader, "missing regression fixture: " .. path)
  local cases = loader()
  assert(type(cases) == "table", "regression fixture did not return a case table: " .. path)
  return cases
end

local CASES = load_cases("tests/ingame/overnight_replay_cases.lua")
for _, case in ipairs(load_cases("tests/ingame/regression_cases.lua")) do
  CASES[#CASES + 1] = case
end
local FOCUS = rawget(_G, "MQOL_REGRESSION_FOCUS")
local entry_suite = FOCUS=="broken" or FOCUS=="stabilization"
local original_glass,fixture_game
local broken = FOCUS == "broken"
local original_hand, original_limit
local movement, barrier, last_wait = 0, nil, nil
if entry_suite then
  CASES=load_cases("tests/ingame/"..FOCUS.."_cases.lua")
elseif FOCUS == "focused" then
  CASES = load_cases("tests/ingame/focused_cases.lua")
elseif FOCUS == "parity" then
  CASES = load_cases("tests/ingame/parity_cases.lua")
elseif FOCUS == "polychrome" then
  local cases = {}
  for _, spec in ipairs(CASES) do
    if spec.name:find("polychrome", 1, true) then cases[#cases + 1] = spec end
  end
  CASES = cases
end
assert(#CASES > 0, "regression suite has no cases")

local DIR = rawget(_G, "MQOL_REGRESSION_LOG_DIR") or "MortemQOLPlus/regression-replay-v2"
local TARGET = 1e300
local SETUP_DELAY = 0.8
local STUCK_LIMIT = 120
local SEARCH_TIMEOUT = 40
local MIN_DRAW_RESERVE = 16

local PHASE = "boot"
local timer, stuck, last_state = 0, 0, nil
local case_index, active = 0, nil
local active_failed = false
local cases_passed, cases_failed, assertion_failures = 0, 0, 0
local completed = false
local counts_before = nil
local saw_play_state = false
local run_count = 0
local original_rng, rng_calls, rng_check_pending = nil, 0, false
local rng_saw_play_state = false
local rng_observed_plays = 0
local rng_observed_by_case = false
local BASE_HANDS = nil
local saved_mode, saved_assist, saved_gamespeed = nil, nil, nil
local original_verify_write = nil
local original_verify_after_score = nil
local original_live_update = nil
local poly_center, poly_original_calc, poly_calls = nil, nil, 0

local EDITIONS = {
  e_foil = { foil = true },
  e_holo = { holo = true },
  e_polychrome = { polychrome = true },
}

-- Neutralize known Reshuffled scoring upgrades, then layer each fixture's exact settings on top.
-- The wrapper is test-local and is restored when the suite exits.
local BASE_FLAGS = {
  double_base_chips = false, double_base_mult = false,
  stone_card = 2, stone_flat = 0,
  glass_xmult = 2, glass_odds = 4, glass_never_break = false, destroy_dollars = 0,
  steel_xmult = 1.5, steel_when_played = false, steel_no_debuff = false,
  mult_card = 1, bonus_card = 1,
  lucky_twice = false, wild_pick = 1,
  retrigger_bonus = false, retrigger_mult = false, retrigger_stone = false,
  retrigger_glass = false, retrigger_steel = false, retrigger_lucky = false,
  planet_subhands = false,
}
local active_flags = {}
local cleared_optional_flags = {
  edition_foil_xchips = true,
  edition_holo_xmult = true,
  edition_poly_emult = true,
}
local secured_card = nil
local original_get_flags = nil
local original_is_secured = nil
local original_wrap_around = nil
local reshuffled_hooks_installed = false

local function log(message)
  love.filesystem.createDirectory(DIR)
  love.filesystem.append(DIR .. "/autoplay.log", tostring(message) .. "\n")
end

local function record(ok, message)
  if ok then return true end
  active_failed = true
  assertion_failures = assertion_failures + 1
  log("ASSERT_FAIL case=" .. tostring(active and active.name or "suite") .. " " .. tostring(message))
  return false
end

local function copy_table(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for key, item in pairs(value) do out[key] = copy_table(item) end
  return out
end

local function install_reshuffled_test_hooks()
  assert(type(BRS) == "table", "Balatro: Reshuffled API BRS is not loaded")
  assert(type(BRS.get_unlocked_effect_flags) == "function", "BRS.get_unlocked_effect_flags is unavailable")
  original_get_flags = BRS.get_unlocked_effect_flags
  original_is_secured = BRS.is_secured
  BRS.get_unlocked_effect_flags = function(...)
    local source = original_get_flags(...)
    local out = copy_table(type(source) == "table" and source or {})
    for key, value in pairs(BASE_FLAGS) do out[key] = value end
    for key in pairs(cleared_optional_flags) do out[key] = nil end
    for key, value in pairs(active_flags) do out[key] = value end
    return out
  end
  BRS.is_secured = function(card, ...)
    if secured_card and card == secured_card then return true end
    if original_is_secured then return original_is_secured(card, ...) end
    return false
  end
  reshuffled_hooks_installed = true
end

local function set_case_flags(spec)
  active_flags = copy_table(spec.flags or {})
  secured_card = nil
end

local function restore_reshuffled_test_hooks()
  if not reshuffled_hooks_installed then return end
  BRS.get_unlocked_effect_flags = original_get_flags
  BRS.is_secured = original_is_secured
  active_flags = {}
  secured_card = nil
  reshuffled_hooks_installed = false
end

-- Read-only tracing wrapper around the installed Polychrome edition calculator.
local original_effect
local function accumulator(key)
  local param = SMODS.Scoring_Parameters and SMODS.Scoring_Parameters[key]
  return param and (param.current or param.default_value)
end

local function install_poly_trace()
  if FOCUS ~= "polychrome" and FOCUS ~= "focused" and not entry_suite then return end
  local center = G.P_CENTERS and G.P_CENTERS.e_polychrome
  log("POLY_CENTER exists=" .. tostring(center ~= nil)
    .. " owner=" .. tostring(center and center.mod and center.mod.id)
    .. " calculate=" .. tostring(center and type(center.calculate)))
  if not center or type(center.calculate) ~= "function" then return end
  poly_center, poly_original_calc = center, center.calculate
  original_effect = SMODS.calculate_individual_effect
  SMODS.calculate_individual_effect = function(effect, scored, key, amount, edition, ...)
    local m, c = accumulator("mult"), accumulator("chips")
    local result = original_effect(effect, scored, key, amount, edition, ...)
    if active and (edition or key == "x_mult" or key == "mult_mod") then
      log("APPLIED case=" .. active.name .. " card=" .. tostring(scored and scored.ID)
        .. " key=" .. tostring(key) .. " amount=" .. tostring(amount)
        .. " edition=" .. tostring(edition) .. " mult=" .. tostring(m) .. "->" .. tostring(accumulator("mult"))
        .. " chips=" .. tostring(c) .. "->" .. tostring(accumulator("chips")))
    end
    return result
  end
  center.calculate = function(self, card, context)
    local value = poly_original_calc(self, card, context)
    -- Many calculate invocations are UI or preview calls. Log only the four
    -- selected fixtures and summarize outcomes, without flooding the log.
    local spec = active
    if spec and spec.name and spec.name:find("polychrome", 1, true) then
      poly_calls = poly_calls + 1
      local state = spec.poly_trace or {
        total = 0, without_context = 0, play = 0, post = 0, other = 0,
        returned_none = 0, returned_xmult = 0, returned_multmod = 0,
      }
      spec.poly_trace = state
      state.total = state.total + 1
      if type(context) ~= "table" then state.without_context = state.without_context + 1 end
      if context and context.main_scoring and context.cardarea == G.play then
        state.play = state.play + 1
      elseif context and context.post_joker then
        state.post = state.post + 1
      else
        state.other = state.other + 1
      end
      if type(value) == "table" and value.mult_mod ~= nil then
        state.returned_multmod = state.returned_multmod + 1
      elseif type(value) == "table" and value.x_mult ~= nil then
        state.returned_xmult = state.returned_xmult + 1
      else
        state.returned_none = state.returned_none + 1
      end
      local flags = BRS and BRS.get_unlocked_effect_flags and BRS.get_unlocked_effect_flags() or {}
      local scoring = context and (context.post_joker or (context.main_scoring and context.cardarea == G.play))
      if scoring or (context and context.main_scoring and context.cardarea==G.hand) or (state.total == 1) then
        log("POLY_EFFECT case=" .. spec.name
          .. " call=" .. tostring(state.total)
          .. " scoring=" .. tostring(scoring)
          .. " power=" .. tostring(flags.edition_poly_emult)
          .. " id=" .. tostring(card and card.ID)
          .. " owner=" .. tostring(card and card.config and card.config.center.key)
          .. " stake=" .. tostring(card and card.ability and card.ability.brs_stake)
          .. " edition=" .. tostring(card and card.edition and card.edition.key)
          .. " held=" .. tostring(context and context.cardarea==G.hand)
          .. " seal=" .. tostring(card and card.seal)
          .. " repetition_trigger=" .. tostring(card and card.repetition_trigger)
          .. " pre=" .. tostring(context and context.pre_joker)
          .. " repeat=" .. tostring(context and (context.retrigger_joker or context.repetition))
          .. " accumulator=" .. tostring(accumulator("mult"))
          .. " global_mult=" .. tostring(rawget(_G, "mult"))
          .. " context_main=" .. tostring(context and context.main_scoring)
          .. " context_post=" .. tostring(context and context.post_joker)
          .. " result_mult_mod=" .. tostring(type(value) == "table" and value.mult_mod)
          .. " result_x_mult=" .. tostring(type(value) == "table" and value.x_mult))
      end
    end
    return value
  end
end

local function restore_poly_trace()
  if original_effect then SMODS.calculate_individual_effect = original_effect end
  if poly_center and poly_original_calc then poly_center.calculate = poly_original_calc end
  poly_center, poly_original_calc = nil, nil
end

local build = SMODS.load_file("tests/ingame/soak_build.lua")
local engine = build and build() or {}
local function bind(phase,snapshot,play,prediction,entry)
  local row={case=active.name,phase=phase,snapshot=snapshot,play=play,prediction=prediction,
    engine=engine,play_id=entry and entry.play_id,snapshot_id=entry and entry.snapshot_id or active.name.."/"..phase}
  if phase=="settled" then row.verification=entry end
  MQOL.verify._write("bindings.jsonl", MQOL.json.encode(row).."\n")
end

local trace=assert(SMODS.load_file("tests/ingame/trace.lua"))()
local restore_events
local function reset_logs()
  love.filesystem.createDirectory(DIR)
  original_verify_write = MQOL.verify._write
  original_rng=pseudorandom
  pseudorandom=function(...)
    if rng_check_pending then rng_calls=rng_calls+1 end
    return original_rng(...)
  end
  MQOL.verify.trace, MQOL.verify.audit_estimates = true, true
  MQOL.verify.on_submit = function(entry)
    active.submitted=entry
    bind("submitted",entry.snapshot,entry.play,entry.prediction,entry)
    local chosen={}
    for _,id in ipairs(active.setup_play) do chosen[id]=true end
    for _,id in ipairs(entry.play) do
      record(chosen[id],"unexpected submitted object "..id)
      chosen[id]=nil
    end
    record(next(chosen)==nil,"missing submitted objects")
  end
  for _,file in ipairs({"bindings","unsupported","verify_legality","events"}) do love.filesystem.write(DIR.."/"..file..".jsonl","") end
  love.filesystem.write(DIR .. "/observations.jsonl", "")
  love.filesystem.write(DIR .. "/verify_hand.jsonl", "")
  original_verify_after_score = MQOL.verify.after_score
  original_live_update = MQOL.live.update
  -- Keep the verifier ticking for direct-play cases; only run native background
  -- search in the four cases that explicitly exercise live recommendations.
  MQOL.live.update = function(dt)
    if active and active.search then return original_live_update(dt) end
    if MQOL.verify then MQOL.verify.tick() end
  end
  MQOL.verify.after_score = function(actual)
    if active then
      active.live_score = actual
      log("LIVE_SCORE " .. active.name .. " actual=" .. tostring(actual))
    end
    return original_verify_after_score(actual)
  end
  love.filesystem.write(DIR .. "/autoplay.log", "")
  love.filesystem.write(DIR .. "/verify.jsonl", "")
  love.filesystem.write(DIR .. "/verify_approximate.jsonl", "")
  love.filesystem.write(DIR .. "/complete", "")
  MQOL.verify._write = function(file, contents)
    local path = DIR .. "/" .. file
    assert(love.filesystem.append(path, contents))
  end
  if FOCUS=="focused" or entry_suite then
    restore_events=trace.install(function(event,row)
      if broken and (event == "schedule" or event == "emplace" or event == "remove_card") then
        movement = movement + 1
        row.state, row.queued, row.drawing = G.STATE, SMODS.draw_queued, SMODS.cards_to_draw
      end
      if active and active.entries and event=="emplace" and row.area=="play" and row.after then
        active.entries[row.after.object]=row
      end
      row.event,row.case,row.phase=event,active and active.name,PHASE
      row.play_id=active and active.submitted and active.submitted.play_id
      MQOL.verify._write("events.jsonl",MQOL.json.encode(row).."\n")
    end,function() end,true)
  end
  log("START suite=" .. (FOCUS or "full-regression-v2") .. " cases=" .. #CASES .. " seed=MQOL_FULL_REGRESSION")
end

local function log_size(file)
  local info = love.filesystem.getInfo(DIR .. "/" .. file)
  return info and info.size or 0
end

local function current_counts()
  local c = MQOL.verify.counts()
  return { match = c.match or 0, mismatch = c.mismatch or 0, approximate = c.approximate or 0 }
end

local function count_delta(after, before)
  return {
    match = after.match - before.match,
    mismatch = after.mismatch - before.mismatch,
    approximate = after.approximate - before.approximate,
  }
end

local function add_joker(spec)
  local joker = SMODS.add_card({ key = spec.key, set = "Joker", area = G.jokers, edition = "e_base" })
  assert(joker, "failed to create Joker " .. tostring(spec.key))
  for key, value in pairs(spec.ab or {}) do joker.ability[key] = copy_table(value) end
  if spec.glass then BRS.make_joker_glass(joker) end
  if spec.stake then joker.ability.brs_stake = spec.stake end
  if spec.debuff then joker.debuff = true end
  if spec.hidden then joker.facing = "back" end
  if spec.ed then joker:set_edition(copy_table(assert(EDITIONS[spec.ed], "unknown edition " .. spec.ed)), true, true) end
  return joker
end

local function clear_jokers()
  for i = #G.jokers.cards, 1, -1 do G.jokers.cards[i]:remove() end
  G.jokers.config.card_limit = 8
end

local function clear_hand()
  G.hand:unhighlight_all()
  for i = #G.hand.cards, 1, -1 do G.hand.cards[i]:remove() end
end

-- The regression suite never completes a normal blind/round. Without replacement
-- draw cards, the seed's original deck eventually empties and Balatro calls
-- end_round() even though this runner resets hands_left before every test case.
-- Keep a small reserve so DRAW_TO_HAND can finish after each actual play.
local function ensure_draw_reserve()
  assert(G.deck and G.deck.cards, "test deck is unavailable")
  local before = #G.deck.cards
  local front = assert(G.P_CARDS.S_2, "missing reserve card front S_2")
  while #G.deck.cards < MIN_DRAW_RESERVE do
    assert(create_playing_card({ front = front, center = G.P_CENTERS.c_base }, G.deck, true, true),
      "failed to replenish regression draw deck")
  end
  if #G.deck.cards ~= before then
    log("DRAW_RESERVE replenished=" .. (#G.deck.cards - before) .. " deck=" .. #G.deck.cards)
  end
end

local function create_card(spec)
  local front = assert(G.P_CARDS[spec.front], "missing card front " .. tostring(spec.front))
  local card = create_playing_card({ front = front, center = G.P_CENTERS.c_base }, G.hand, true, true)
  card.sort_id = spec.legacy_sort_id or card.sort_id
  if spec.enh then card:set_ability(assert(G.P_CENTERS[spec.enh], "missing enhancement " .. spec.enh), nil, true) end
  if spec.ed then card:set_edition(copy_table(assert(EDITIONS[spec.ed], "unknown edition " .. spec.ed)), true, true) end
  if spec.seal then card:set_seal(spec.seal, true, true) end
  if spec.border then BRS.set_border(card,spec.border,true) end
  card.ability.perma_bonus = spec.perma_bonus or 0
  card.ability.perma_mult = spec.perma_mult or 0
  card.ability.perma_x_mult = spec.perma_x_mult or 0
  card.ability.perma_x_chips = spec.perma_x_chips or 0
  if spec.played_this_ante then card.ability.played_this_ante = true end
  card.debuff = spec.debuff == true
  return card
end

local function set_hand_levels(spec)
  if BASE_HANDS then G.GAME.hands = copy_table(BASE_HANDS) end
  for name, values in pairs(spec.levels or {}) do
    local level = G.GAME.hands[name] or {
      level = 1, chips = 0, mult = 1, l_chips = 0, l_mult = 0,
      played = 0, played_this_round = 0, visible = true,
    }
    G.GAME.hands[name] = level
    level.level = values.level or 1
    level.chips = values.chips
    level.mult = values.mult
    level.l_chips = values.l_chips or 0
    level.l_mult = values.l_mult or 0
    level.played = values.played or 0
    level.played_this_round = values.played_round or 0
    level.visible = true
  end
end

local function assign_highlighted(cards)
  G.hand:unhighlight_all()
  G.hand.highlighted = cards
  for _, card in ipairs(cards) do card:highlight(true) end
end

local function selected_cards_from_indices(indices)
  local cards = {}
  for _, index in ipairs(indices or {}) do
    cards[#cards + 1] = assert(G.hand.cards[index], "missing selected hand index " .. tostring(index))
  end
  return cards
end

local function set_case_state(spec)
  if entry_suite then
    if fixture_game~=G.GAME then fixture_game,original_glass=G.GAME,G.GAME.brs_everything_glass end
    G.GAME.brs_everything_glass=false
    spec.entries={}
  end
  set_case_flags(spec)
  -- Replenish before removing the previous case's hand, so the game can never
  -- observe both an empty hand and an empty deck during the setup transition.
  ensure_draw_reserve()
  clear_jokers()
  clear_hand()

  G.GAME.dollars = spec.dollars or 10
  G.GAME.hands_played = spec.hands_played or 0
  G.GAME.brs_halve_base_chips = spec.halve_base_chips == true
  G.GAME.brs_halve_base_mult = spec.halve_base_mult == true
  G.GAME.current_round.hands_left = spec.hands_left or 4
  G.GAME.current_round.discards_left = spec.discards_left or 0
  G.GAME.current_round.hands_played = spec.round_hands or 0
  G.GAME.current_round.most_played_poker_hand = "High Card"
  G.GAME.current_round.ancient_card = G.GAME.current_round.ancient_card or {}
  G.GAME.current_round.ancient_card.suit = spec.ancient_suit or "Spades"
  G.GAME.consumeable_usage_total = G.GAME.consumeable_usage_total or {}
  G.GAME.consumeable_usage_total.tarot = 0
  set_hand_levels(spec)

  G.GAME.blind:set_blind(assert(G.P_BLINDS[spec.blind or "bl_small"], "missing blind " .. tostring(spec.blind)), nil, true)
  G.GAME.blind.chips = TARGET

  for _, joker_spec in ipairs(spec.jokers or {}) do add_joker(joker_spec) end

  if broken then
    -- A deferred Steamodded draw rechecks free slots even after SELECTING_HAND.
    -- Leave room only for the fixture. Normal post-play draws remain enabled.
    if original_hand ~= G.hand then original_hand, original_limit = G.hand, G.hand.config.card_limit end
    G.hand.config.card_limit = #spec.cards
  else
    G.hand.config.card_limit = math.max(#spec.cards, 8)
  end
  G.hand.config.highlighted_limit = spec.play_limit or 5
  G.GAME.starting_params = G.GAME.starting_params or {}
  G.GAME.starting_params.play_limit = spec.play_limit or 5

  local created = {}
  for _, card_spec in ipairs(spec.cards) do created[#created + 1] = create_card(card_spec) end
  -- Steamodded writes the modifier first and refreshes total_slots on update.
  if broken then G.hand:handle_card_limit() end
  for _, card in ipairs(created) do G.GAME.blind:debuff_card(card) end
  for i, card_spec in ipairs(spec.cards) do created[i].debuff = card_spec.debuff == true end

  -- Re-ask the active blind to debuff selected fixture cards when the case specifically
  -- tests Reshuffled's Card:set_debuff override (Steel immunity). The first debuff pass above
  -- is normalized to fixture state so unrelated blind timing does not leak between cases.
  for _, index in ipairs(spec.force_blind_redebuff_indices or {}) do
    local card = assert(created[index], "missing forced re-debuff card index " .. index)
    G.GAME.blind:debuff_card(card)
    if spec.expect and spec.expect.redebuff_stays_steel_safe then
      record(card.debuff ~= true, "Steel card was debuffed by the active blind")
    end
  end

  for _, index in ipairs(spec.secured_card_indices or {}) do
    secured_card = assert(created[index], "missing secured card index " .. tostring(index))
  end
  if entry_suite then G.GAME.brs_everything_glass=true end
  active.watch_cards = created
  active.sort_collisions = 0
  local sort_ids = {}
  for _, card in ipairs(created) do
    if sort_ids[card.sort_id] then active.sort_collisions = active.sort_collisions + 1 end
    sort_ids[card.sort_id] = true
  end
  if spec.play then assign_highlighted(selected_cards_from_indices(spec.play)) else G.hand:unhighlight_all() end

  local snapshot = MQOL.snapshot.build()
  local runtime_ids, runtime_duplicates = {}, 0
  for _, card in ipairs(snapshot.hand) do
    if runtime_ids[card.id] then runtime_duplicates = runtime_duplicates + 1 end
    runtime_ids[card.id] = true
  end
  record(snapshot.reshuffled and snapshot.reshuffled.enabled == true, "snapshot did not detect Balatro: Reshuffled")
  if spec.halve_base_chips ~= nil then
    record(snapshot.reshuffled.halve_base_chips == spec.halve_base_chips, "snapshot did not capture halve_base_chips")
  end
  if spec.halve_base_mult ~= nil then
    record(snapshot.reshuffled.halve_base_mult == spec.halve_base_mult, "snapshot did not capture halve_base_mult")
  end
  if spec.flags then
    for key, value in pairs(spec.flags) do
      local got = snapshot.reshuffled.effects[key]
      record(got == value, "snapshot effect " .. key .. "=" .. tostring(got) .. " expected " .. tostring(value))
    end
  end
  record(runtime_duplicates == 0, "duplicate calculator handles in snapshot: " .. runtime_duplicates)
  if spec.require_sort_collision then record(active.sort_collisions > 0, "fixture did not produce duplicate legacy sort_id values") end

  if spec.name:find("polychrome", 1, true) then
    log("POLY_DIAGNOSTIC " .. spec.name .. " snapshot=" .. MQOL.json.encode(snapshot))
    for i, card in ipairs(created) do
      log("POLY_CARD index=" .. i .. " edition=" .. MQOL.json.encode(card.edition or {}))
    end
    for i, joker in ipairs(G.jokers.cards) do
      log("POLY_JOKER index=" .. i .. " edition=" .. MQOL.json.encode(joker.edition or {}))
    end
  end
  local selected_ids = MQOL.snapshot.selected_ids()
  local selected_unique = {}
  for _, id in ipairs(selected_ids) do selected_unique[id] = true end
  local selected_unique_count = 0
  for _ in pairs(selected_unique) do selected_unique_count = selected_unique_count + 1 end
  record(#selected_ids == selected_unique_count, "selected runtime IDs are not unique")

  if spec.expect and spec.expect.secured then
    local idx = spec.secured_card_indices and spec.secured_card_indices[1]
    record(idx and snapshot.hand[idx] and snapshot.hand[idx].secured == true, "secured card state missing from snapshot")
  end
  if spec.expect and spec.expect.snapshot_suit_metadata then
    record(snapshot.blind.debuff and snapshot.blind.debuff.suit == "Spades", "snapshot did not capture The Goad suit rule")
  end
  if spec.expect and spec.expect.snapshot_pillar_metadata then
    record(snapshot.blind.key == "bl_pillar", "snapshot did not capture The Pillar blind key")
    local idx = spec.watch_index or 1
    record(snapshot.hand[idx] and snapshot.hand[idx].played_this_ante == true, "snapshot did not capture played_this_ante for The Pillar")
  end
  if MQOL.live and MQOL.live._reset then MQOL.live._reset() end
  if spec.expect and spec.expect.snapshot_face_metadata then
    local idx = spec.watch_index or 1
    local card = snapshot.hand[idx]
    record(card and card.value == "King", "snapshot did not capture transformed-card value")
    record(card and type(card.nominal) == "number", "snapshot did not capture card nominal")
    record(card and card.played_this_ante == true, "snapshot did not capture played_this_ante")
    record(snapshot.blind.debuff and snapshot.blind.debuff.is_face == "face", "snapshot did not capture The Plant face rule")
  end

  log(string.format(
    "SETUP %s hand=%d selected=%d ids_unique=%d sort_collisions=%d limit=%d blind=%s",
    spec.name, #G.hand.cards, #selected_ids, selected_unique_count, active.sort_collisions,
    G.hand.config.highlighted_limit, spec.blind or "bl_small"
  ))
end

local function includes(list, value)
  for _, item in ipairs(list or {}) do if item == value then return true end end
  return false
end

local function score_selected(spec)
  local snapshot = MQOL.snapshot.build()
  local ids = MQOL.snapshot.selected_ids()
  local status, json = MQOL.bridge.score(MQOL.json.encode({ snapshot = snapshot, play = ids }))
  record(status == 1 and json ~= nil, "native score call failed: status=" .. tostring(status) .. " result=" .. tostring(json))
  if status ~= 1 or not json then return end
  local prediction = MQOL.json.decode(json)
  active.prediction, active.setup_play = prediction, ids
  bind("selected",snapshot,ids,prediction)
  local expected = spec.expect or {}
  if expected.hand then record(prediction.hand == expected.hand, "predicted hand " .. tostring(prediction.hand) .. " expected " .. expected.hand) end
  if expected.legal ~= nil then record(prediction.legal == expected.legal, "legal=" .. tostring(prediction.legal) .. " expected " .. tostring(expected.legal)) end
  if expected.score ~= nil then
    local got = prediction.expected
    record(type(got) == "number" and math.abs(got - expected.score) < 1e-7, "expected score=" .. tostring(got) .. " expected " .. tostring(expected.score))
  end
  if expected.scored then
    local wanted={}
    for _,i in ipairs(expected.scored) do wanted[#wanted+1]=snapshot.hand[i].id end
    record(MQOL.json.encode(wanted)==MQOL.json.encode(prediction.scored),"wrong ordered scoring cards")
  end
  if expected.floor_exact then record(prediction.floor == expected.floor_exact, "wrong minimum") end
  if expected.ceiling_exact then record(prediction.ceiling == expected.ceiling_exact, "wrong maximum") end
  if expected.floor_min then record(type(prediction.floor) == "number" and prediction.floor >= expected.floor_min, "score floor below " .. expected.floor_min) end
  if expected.ceiling_min then record(type(prediction.ceiling) == "number" and prediction.ceiling >= expected.ceiling_min, "score ceiling below " .. expected.ceiling_min) end
  if expected.money_floor_min then record(type(prediction.money_floor) == "number" and prediction.money_floor >= expected.money_floor_min, "money floor below " .. expected.money_floor_min) end
  if expected.money_floor ~= nil then record(type(prediction.money_floor) == "number" and math.abs(prediction.money_floor - expected.money_floor) < 1e-7, "money floor=" .. tostring(prediction.money_floor) .. " expected " .. tostring(expected.money_floor)) end
  if expected.money_ceiling_min then record(type(prediction.money_ceiling) == "number" and prediction.money_ceiling >= expected.money_ceiling_min, "money ceiling below " .. expected.money_ceiling_min) end
  if expected.money_ceiling ~= nil then record(type(prediction.money_ceiling) == "number" and math.abs(prediction.money_ceiling - expected.money_ceiling) < 1e-7, "money ceiling=" .. tostring(prediction.money_ceiling) .. " expected " .. tostring(expected.money_ceiling)) end
  if expected.has_chance ~= nil then record(prediction.has_chance == expected.has_chance, "has_chance=" .. tostring(prediction.has_chance) .. " expected " .. tostring(expected.has_chance)) end
  if expected.approximate_tag then record(includes(prediction.approximate, expected.approximate_tag), "missing approximate tag " .. expected.approximate_tag) end
  if expected.no_approximate_tag then record(not includes(prediction.approximate, expected.no_approximate_tag), "unexpected approximate tag " .. expected.no_approximate_tag) end
  log(string.format(
    "PREDICTION %s hand=%s legal=%s floor=%s expected=%s ceiling=%s money=[%s,%s] approximate=%s",
    spec.name, tostring(prediction.hand), tostring(prediction.legal), tostring(prediction.floor),
    tostring(prediction.expected), tostring(prediction.ceiling), tostring(prediction.money_floor),
    tostring(prediction.money_ceiling), table.concat(prediction.approximate or {}, ",")
  ))
end

local function validate_search_and_select(spec)
  local state = MQOL.live.state()
  local result = state and state.result
  local best = result and result.best
  if not best then
    record(false, "search completed without a best play")
    return false
  end
  local expected = spec.expect or {}
  if expected.best_hand then record(best.hand == expected.best_hand, "best hand " .. tostring(best.hand) .. " expected " .. expected.best_hand) end
  if expected.best_count then record(#(best.play or {}) == expected.best_count, "best play size " .. tostring(#(best.play or {})) .. " expected " .. expected.best_count) end
  if expected.best_score then
    record(type(best.expected) == "number" and math.abs(best.expected - expected.best_score) < 1e-7,
      "best expected score=" .. tostring(best.expected) .. " expected " .. expected.best_score)
  end
  if expected.approximate_tag then record(includes(result.approximate, expected.approximate_tag), "search result missing approximate tag " .. expected.approximate_tag) end
  if expected.no_approximate_tag then record(not includes(result.approximate, expected.no_approximate_tag), "search result included unscored-card approximation " .. expected.no_approximate_tag) end

  bind("recommendation",state.snapshot,best.play,result)
  local ok = MQOL.live.select_best()
  record(ok == true, "MQOL.live.select_best did not select the native recommendation")
  if not ok then return false end
  local selected_ids = MQOL.snapshot.selected_ids()
  local best_ids = {}
  for _, id in ipairs(best.play or {}) do best_ids[id] = true end
  local selected_unique = {}
  for _, id in ipairs(selected_ids) do selected_unique[id] = true end
  local count = 0
  for _ in pairs(selected_unique) do count = count + 1 end
  record(#selected_ids == #(best.play or {}) and count == #selected_ids, "recommended IDs did not resolve one-to-one")
  for _, id in ipairs(selected_ids) do record(best_ids[id] == true, "selected runtime ID not present in best play: " .. tostring(id)) end
  if expected.selected_ids_unique then record(count == #selected_ids, "selected runtime IDs are not unique") end
  log(string.format("SEARCH %s hand=%s cards=%d expected=%s ids=%s tags=%s", spec.name, tostring(best.hand), #selected_ids, tostring(best.expected), table.concat(selected_ids, ","), table.concat(result.approximate or {}, ",")))
  score_selected(spec)
  return true
end

local function check_after_state(spec)
  local expected = spec.expect and spec.expect.after
  if not expected then return end
  local card = active.watch_cards and active.watch_cards[spec.watch_index or 1]
  if not card then record(false, "watched card no longer available"); return end
  log("POST_CARD " .. spec.name .. " center=" .. tostring(card.config and card.config.center and card.config.center.key) .. " debuff=" .. tostring(card.debuff) .. " shattered=" .. tostring(card.shattered))
  if expected.debuff ~= nil then record((card.debuff == true) == expected.debuff, "post-play debuff=" .. tostring(card.debuff) .. " expected " .. tostring(expected.debuff)) end
  if expected.center then
    local center = card.config and card.config.center and card.config.center.key
    record(center == expected.center, "post-play center=" .. tostring(center) .. " expected " .. expected.center)
  end
  if expected.destroyed ~= nil then
    local destroyed = card.removed == true or card.destroyed == true or card.shattered == true or card.getting_sliced == true
    record(destroyed == expected.destroyed, "post-play destroyed=" .. tostring(destroyed) .. " expected " .. tostring(expected.destroyed))
  end
end

local function finish_case()
  if (FOCUS == "polychrome" or FOCUS=="focused") and active then
    local t = active.poly_trace or {}
    log("POLY_TRACE_SUMMARY case=" .. active.name
      .. " callback_calls=" .. tostring(poly_calls - (active.poly_calls_before or 0))
      .. " main_play=" .. tostring(t.play or 0)
      .. " post_joker=" .. tostring(t.post or 0)
      .. " no_context=" .. tostring(t.without_context or 0)
      .. " returned_xmult=" .. tostring(t.returned_xmult or 0)
      .. " returned_multmod=" .. tostring(t.returned_multmod or 0)
      .. " returned_none=" .. tostring(t.returned_none or 0))
  end
  if active.entries and active.submitted then
    record(#active.submitted.prediction.scoring_entry==#active.submitted.play,"incomplete scoring-entry prediction")
    for _,view in ipairs(active.submitted.prediction.scoring_entry) do
      local move=active.entries[view.id]
      record(move and move.before and move.before.object==view.id and move.after.enh==view.enh
        and (not not move.after.debuff)==view.debuff,"scoring entry differs for "..view.id)
      if active.name~="infected" then
        for _,c in ipairs(active.watch_cards) do
          if MQOL.snapshot.id(c)==view.id then record(not c.shattered,"protected Glass shattered") end
        end
      end
    end
  end
  check_after_state(active)
  local after = current_counts()
  local d = count_delta(after, counts_before)
  if not active.prediction_only then
    record(active.live_score ~= nil, "live verifier did not capture the actual hand score")
    if active.live_expected then
      record(active.live_score==active.live_expected or (active.name=="polychrome_red_seal" and active.live_score and math.abs(active.live_score-active.live_expected)<1e-10), "unexpected live score "..tostring(active.live_score))
    end
    local last, submitted = MQOL.verify.last_settled(), active.submitted
    if record(last and submitted and last.snapshot_id==submitted.snapshot_id and last.play_id==submitted.play_id,
        "missing matching submission and settlement") then
      bind("settled",nil,submitted.play,nil,last)
      record(last.actual_score==active.live_score,"wrong settled play")
      record(last.legality~="mismatch","wrong blind legality")
      record(last.submission~="mismatch" or (active.name=="case_1_duplicate_sort_ids_two_pair" and submitted.prediction.within_play_limit==false),"submitted order or membership changed")
      local delta = last.actual_money
      if active.live_money then record(delta == active.live_money, "unexpected cash "..delta) end
      if active.joint then
        local found = false
        for _, pair in ipairs(submitted.prediction.wild_outcomes or {}) do
          if pair[1] == active.live_score and pair[2] == delta then found = true end
        end
        record(found and last.joint=="observed", "live score and cash are outside joint Wild support")
      end
      if active.expect and active.expect.money_floor == 0 and active.expect.money_ceiling == 0 then
        record(delta == 0, "expected zero live money delta")
      end
      log("LIVE_MONEY " .. active.name .. " actual_delta=" .. tostring(delta)
        .. " predicted_range=[" .. tostring(submitted.prediction.money_floor)
        .. "," .. tostring(submitted.prediction.money_ceiling) .. "]")
    end
  end
  record(d.mismatch == 0, "live verifier recorded " .. d.mismatch .. " exact mismatch(es)")
  record(log_size("verify_hand.jsonl") == 0, "scoring identity mismatch in verify_hand.jsonl")
  local mismatch_bytes = log_size("verify.jsonl")
  local approximate_bytes = log_size("verify_approximate.jsonl")
  record(mismatch_bytes == (active.verify_mismatch_bytes or 0), "an exact mismatch was written to verify.jsonl")
  record(approximate_bytes == (active.verify_approximate_bytes or 0), "a modeled estimate missed the observed outcome")
  local result = active_failed and "FAIL" or "PASS"
  if active_failed then cases_failed = cases_failed + 1 else cases_passed = cases_passed + 1 end
  log(string.format(
    "%s %s match=%d mismatch=%d approximate=%d rng_observed=%s",
    result, active.name, d.match, d.mismatch, d.approximate, tostring(rng_observed_by_case)
  ))
  active = nil
  active_failed = false
  active_flags = {}
  secured_card = nil
  PHASE = "setup"
  timer, stuck = 0, 0
  rng_observed_by_case = false
end

local function finalize(reason)
  if completed then return end
  completed = true
  local counts = current_counts()
  local passed = cases_failed == 0 and reason == "complete"
  local summary = string.format(
    "COMPLETE reason=%s cases=%d passed=%d failed=%d assertions_failed=%d match=%d mismatch=%d approximate=%d rng_observed_plays=%d runs=%d",
    tostring(reason), #CASES, cases_passed, cases_failed, assertion_failures,
    counts.match, counts.mismatch, counts.approximate, rng_observed_plays, run_count
  )
  log(summary)
  love.filesystem.write(DIR .. "/complete", (passed and "PASS\n" or "FAIL\n") .. summary .. "\n")
  if original_rng then pseudorandom=original_rng end
  if fixture_game then fixture_game.brs_everything_glass=original_glass end
  if original_hand then original_hand.config.card_limit = original_limit end
  restore_poly_trace()
  if restore_events then restore_events() end
  restore_reshuffled_test_hooks()
  if original_verify_write then MQOL.verify._write = original_verify_write end
  MQOL.verify.trace, MQOL.verify.audit_estimates, MQOL.verify.on_submit = false, nil, nil
  if original_verify_after_score then MQOL.verify.after_score = original_verify_after_score end
  if original_live_update then MQOL.live.update = original_live_update end
  if saved_mode then MQOL.settings.set_mode(saved_mode) end
  if saved_assist ~= nil then MQOL.settings.set_assist(saved_assist) end
  if saved_gamespeed ~= nil and G and G.SETTINGS then G.SETTINGS.GAMESPEED = saved_gamespeed end
  PHASE = "complete"
end

local function begin_case()
  case_index = case_index + 1
  active = CASES[case_index]
  if not active then return finalize("complete") end
  active_failed = false
  active.prediction = nil
  active.poly_calls_before = poly_calls
  counts_before = current_counts()
  active.verify_mismatch_bytes = log_size("verify.jsonl")
  active.verify_approximate_bytes = log_size("verify_approximate.jsonl")
  local ok, err = pcall(set_case_state, active)
  if not ok then
    record(false, "setup error: " .. tostring(err))
    cases_failed = cases_failed + 1
    active = nil
    PHASE = "setup"
    return
  end
  rng_observed_by_case = false
  if active.search then
    PHASE = "search_wait"
    timer = 0
  else
    score_selected(active)
    if active.prediction_only then
      log("PREDICTION_ONLY " .. active.name .. " (intentionally not submitted to live-score verifier)")
      PHASE = "prediction_done"
    else
      PHASE = "setup_done"
    end
    timer = 0
  end
end

local function select_and_play()
  active.balance_before_play = G.GAME.dollars or 0
  rng_calls = 0
  rng_check_pending = true
  rng_saw_play_state = false
  G.FUNCS.play_cards_from_highlighted()
  saw_play_state = false
  PHASE = "playing"
  timer, stuck = 0, 0
  log("PLAY " .. active.name)
end

local function start_run()
  run_count = run_count + 1
  log("RUN_START count=" .. run_count .. " seed=MQOL_FULL_REGRESSION")
  G.FUNCS.start_run(nil, { stake = 1, seed = "MQOL_FULL_REGRESSION" })
  PHASE = "waiting_hand"
  timer, stuck = 0, 0
end

-- An immediate event gives draws already on the game queue a turn. A nested
-- refill can outlive that event, so require a quiet interval as well.
local function broken_ready(dt)
  local waiting
  if G.STATE ~= G.STATES.SELECTING_HAND then waiting = "state"
  elseif SMODS.draw_queued or (SMODS.cards_to_draw or 0) ~= 0 then waiting = "draw"
  elseif not G.hand or #G.hand.cards == 0 or #G.play.cards > 0 then waiting = "areas"
  elseif G.CONTROLLER and G.CONTROLLER.locked then waiting = "controller"
  elseif MQOL.verify.pending() then waiting = "verification"
  end
  if waiting then
    barrier = nil
  else
    if not barrier or barrier.phase ~= PHASE or barrier.movement ~= movement then
      local ticket = {phase=PHASE, movement=movement, quiet=0}
      barrier = ticket
      G.E_MANAGER:add_event(Event({trigger="immediate", func=function()
        ticket.reached = true
        return true
      end}))
    end
    if barrier.reached then barrier.quiet = barrier.quiet + dt end
    waiting = not barrier.reached and "queue" or barrier.quiet < SETUP_DELAY and "settling" or "ready"
  end
  local status = string.format("phase=%s case=%s state=%s wait=%s hand=%d play=%d queued=%s drawing=%s",
    PHASE, active and active.name or "-", tostring(G.STATE), waiting,
    G.hand and #G.hand.cards or 0, G.play and #G.play.cards or 0,
    tostring(SMODS.draw_queued), tostring(SMODS.cards_to_draw))
  if status ~= last_wait then log("MOVEMENT " .. status); last_wait = status end
  return waiting == "ready"
end

local function same_cards(actual, expected)
  if #actual ~= #expected then return false end
  local remaining = {}
  for _, card in ipairs(expected) do remaining[card] = true end
  for _, card in ipairs(actual) do
    if not remaining[card] then return false end
    remaining[card] = nil
  end
  return next(remaining) == nil
end

local function step(dt)
  if completed then return end
  timer, stuck = timer + dt, stuck + dt

  if rng_check_pending then
    if G.STATE == G.STATES.HAND_PLAYED then
      rng_saw_play_state = true
    elseif rng_saw_play_state then
      local changed = rng_calls>0
      if changed then rng_observed_plays = rng_observed_plays + 1; rng_observed_by_case = true end
      log("RNG_CHECK case=" .. tostring(active and active.name) .. " forwarded_calls=" .. tostring(rng_calls))
      rng_calls, rng_check_pending, rng_saw_play_state = 0, false, false
    end
  end

  if G.STATE ~= last_state then
    last_state = G.STATE
    if broken and active then log("STATE " .. active.name .. " phase=" .. PHASE .. " state=" .. tostring(G.STATE)) end
    timer = 0
  end

  if love.filesystem.getInfo("MortemQOLPlus/hold") then return end
  if stuck > STUCK_LIMIT then
    log("FATAL stuck_timeout phase=" .. tostring(PHASE) .. " state=" .. tostring(G.STATE))
    finalize("stuck_timeout")
    return
  end

  if PHASE == "boot" then
    if G.STATE == G.STATES.MENU and timer > 4 then
      G.SETTINGS.profile = 3
      G:load_profile(3)
      reset_logs()
      if not MQOL.bridge.available() then finalize("native_engine_unavailable"); return end
      local ok, err = pcall(install_reshuffled_test_hooks)
      if not ok then log("FATAL " .. tostring(err)); finalize("reshuffled_api_unavailable"); return end
      install_poly_trace()
      saved_mode, saved_assist = MQOL.settings.mode(), MQOL.settings.assist()
      MQOL.settings.set_assist(true)
      MQOL.settings.set_mode("classic")
      BASE_HANDS = copy_table(G.GAME and G.GAME.hands or {})
      log("PREFLIGHT native=ready reshuffled_api=ready flags=deterministic_overlay mode=classic")
      start_run()
    end
    return
  end

  if G.STATE == G.STATES.GAME_OVER then
    log("FATAL unexpected_game_over case=" .. tostring(active and active.name)
      .. " deck=" .. tostring(G.deck and #G.deck.cards)
      .. " hand=" .. tostring(G.hand and #G.hand.cards)
      .. " discard=" .. tostring(G.discard and #G.discard.cards)
      .. " hands_left=" .. tostring(G.GAME and G.GAME.current_round and G.GAME.current_round.hands_left))
    finalize("unexpected_game_over")
    return
  end
  if G.STATE == G.STATES.SHOP then
    if timer > 0.8 then G.FUNCS.toggle_shop(); timer = 0 end
    return
  end
  if G.STATE == G.STATES.BLIND_SELECT then
    if timer > 0.8 then
      local opts = G.blind_select_opts
      local box = opts and opts[string.lower(G.GAME.blind_on_deck or "small")]
      local button = box and box:get_UIE_by_ID("select_blind_button")
      if button then G.FUNCS.select_blind(button); timer = 0 end
    end
    return
  end
  if broken and (PHASE == "waiting_hand" or PHASE == "setup" or PHASE == "setup_done"
      or (PHASE == "playing" and G.STATE == G.STATES.SELECTING_HAND and saw_play_state)) then
    if not broken_ready(dt) then return end
  end
  if G.STATE ~= G.STATES.SELECTING_HAND then
    if PHASE == "playing" and (not broken or G.STATE == G.STATES.HAND_PLAYED or active.live_score ~= nil) then
      saw_play_state = true
    end
    return
  end

  if PHASE == "waiting_hand" then
    BASE_HANDS = copy_table(G.GAME.hands or {})
    PHASE = "setup"
  elseif PHASE == "playing" then
    if not saw_play_state then return end
    finish_case()
    return
  end

  if PHASE == "setup" then
    begin_case()
    return
  end
  if PHASE == "search_wait" then
    local state = MQOL.live.state()
    if state.status == "ready" then
      local selected = validate_search_and_select(active)
      if selected then
        active.search = false
        PHASE = "setup_done"
        timer = 0
      else
        cases_failed = cases_failed + 1
        active = nil
        active_failed = false
        active_flags = {}
        secured_card = nil
        PHASE = "setup"
        timer, stuck = 0, 0
      end
    elseif state.status == "unavailable" then
      record(false, "live search became unavailable")
      -- A search case cannot be played safely without its intended recommendation.
      cases_failed = cases_failed + 1
      active = nil
      PHASE = "setup"
    elseif timer > SEARCH_TIMEOUT then
      record(false, "timed out waiting for live search result")
      cases_failed = cases_failed + 1
      active = nil
      PHASE = "setup"
    end
    return
  end
  if PHASE == "prediction_done" then
    finish_case()
    return
  end
  if PHASE == "setup_done" then
    if timer < SETUP_DELAY then return end
    if broken then
      local selected = {}
      for i, index in ipairs(active.play) do selected[i] = active.watch_cards[index] end
      if not same_cards(G.hand.cards, active.watch_cards) or not same_cards(G.hand.highlighted, selected) then
        record(false, "fixture hand or selection changed before submission")
        cases_failed = cases_failed + 1
        return finalize("fixture_changed")
      end
      log("SUBMIT " .. active.name)
    end
    select_and_play()
  end
end

local previous_update = love.update
function love.update(dt)
  previous_update(dt)
  local ok, err = pcall(step, dt)
  if not ok then
    log("FATAL " .. tostring(err))
    finalize("script_error")
  end
  if not completed and G and G.SETTINGS then
    if saved_gamespeed == nil then saved_gamespeed = G.SETTINGS.GAMESPEED end
    G.SETTINGS.GAMESPEED = 16
  end
end
