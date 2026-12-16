-- DEV ONLY. Use this instead of tests/ingame/autoplay.lua for the targeted overnight replay.
-- The fixture module must also be present at tests/ingame/overnight_replay_cases.lua
-- inside the installed dev copy of MortemQOLPlus.
--
-- This script starts profile 3 and plays each captured mismatch scenario once. It uses the
-- normal MortemQOLPlus verify hooks, but writes isolated logs under:
--   MortemQOLPlus/overnight-replay/

local ok_cases, load_cases = pcall(SMODS.load_file, "tests/ingame/overnight_replay_cases.lua")
assert(ok_cases and load_cases, "missing tests/ingame/overnight_replay_cases.lua")
local CASES = load_cases()
assert(type(CASES) == "table" and #CASES > 0, "overnight replay fixtures are empty")

local DIR = "MortemQOLPlus/overnight-replay"
local TARGET = 1e300
local SETUP_DELAY = 0.8
local STUCK_LIMIT = 90

local phase = "boot"
local timer, stuck = 0, 0
local last_state = nil
local case_index = 0
local active = nil
local counts_before = nil
local saw_play_state = false
local completed = false

local EDITIONS = {
  e_foil = { foil = true },
  e_holo = { holo = true },
  e_polychrome = { polychrome = true },
}

local function log(message)
  love.filesystem.createDirectory(DIR)
  love.filesystem.append(DIR .. "/autoplay.log", tostring(message) .. "\n")
end

local function copy_table(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for key, item in pairs(value) do out[key] = copy_table(item) end
  return out
end

local function reset_logs()
  love.filesystem.createDirectory(DIR)
  love.filesystem.write(DIR .. "/autoplay.log", "")
  love.filesystem.write(DIR .. "/verify.jsonl", "")
  love.filesystem.write(DIR .. "/verify_approximate.jsonl", "")
  -- Route the normal verifier's mismatch files into this test's isolated folder.
  MQOL.verify._write = function(file, contents)
    local path = DIR .. "/" .. file
    local info = love.filesystem.getInfo(path)
    if info and info.size and info.size > 5 * 1024 * 1024 then return end
    love.filesystem.append(path, contents)
  end
  log("start cases=" .. #CASES .. " seed=MQOL_OVERNIGHT_REPLAY")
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
  local joker = SMODS.add_card({
    key = spec.key,
    set = "Joker",
    area = G.jokers,
    edition = "e_base",
  })
  assert(joker, "failed to create Joker " .. tostring(spec.key))
  for key, value in pairs(spec.ab or {}) do
    joker.ability[key] = copy_table(value)
  end
  if spec.ed then
    joker:set_edition(copy_table(EDITIONS[spec.ed]), true, true)
  end
  return joker
end

local function clear_jokers()
  for i = #G.jokers.cards, 1, -1 do
    G.jokers.cards[i]:remove()
  end
  G.jokers.config.card_limit = 8
end

local function clear_hand()
  G.hand:unhighlight_all()
  for i = #G.hand.cards, 1, -1 do
    G.hand.cards[i]:remove()
  end
end

local function create_card(spec)
  local front = assert(G.P_CARDS[spec.front], "missing card front " .. tostring(spec.front))
  local card = create_playing_card({
    front = front,
    center = G.P_CENTERS.c_base,
  }, G.hand, true, true)

  -- Deliberately reproduce sort_id collisions from the old capture. New snapshots must use
  -- stable calculator handles, even when both upstream numbers collide.
  card.sort_id = spec.legacy_sort_id or card.sort_id

  if spec.enh then
    card:set_ability(assert(G.P_CENTERS[spec.enh], "missing enhancement " .. spec.enh), nil, true)
  end
  if spec.ed then
    card:set_edition(copy_table(assert(EDITIONS[spec.ed], "unknown edition " .. spec.ed)), true, true)
  end
  if spec.seal then card:set_seal(spec.seal, true, true) end

  card.ability.perma_bonus = spec.perma_bonus or 0
  card.ability.perma_mult = spec.perma_mult or 0
  card.ability.perma_x_mult = spec.perma_x_mult or 0
  card.ability.perma_x_chips = spec.perma_x_chips or 0
  card.debuff = spec.debuff == true
  return card
end

local function set_hand_levels(spec)
  for name, values in pairs(spec.levels or {}) do
    local level = G.GAME.hands[name] or {
      level = 1, chips = 0, mult = 1, l_chips = 0, l_mult = 0,
      played = 0, played_this_round = 0, visible = true,
    }
    G.GAME.hands[name] = level
    level.level = 1
    level.chips = values.chips
    level.mult = values.mult
    level.l_chips = values.l_chips
    level.l_mult = values.l_mult
    level.played = values.played or 0
    level.played_this_round = values.played_round or 0
    level.visible = true
  end
end

local function setup_case(spec)
  clear_jokers()
  clear_hand()

  G.GAME.dollars = spec.dollars
  G.GAME.hands_played = spec.hands_played or 0
  G.GAME.brs_halve_base_chips = false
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

  G.GAME.blind:set_blind(assert(G.P_BLINDS[spec.blind], "missing blind " .. spec.blind), nil, true)
  G.GAME.blind.chips = TARGET

  for _, joker_spec in ipairs(spec.jokers) do add_joker(joker_spec) end

  G.hand.config.card_limit = math.max(#spec.cards, 8)
  G.hand.config.highlighted_limit = spec.play_limit or 5
  G.GAME.starting_params = G.GAME.starting_params or {}
  G.GAME.starting_params.play_limit = spec.play_limit or 5

  local created = {}
  for _, card_spec in ipairs(spec.cards) do
    created[#created + 1] = create_card(card_spec)
  end

  -- Apply the live boss-blind debuffs, then explicitly preserve the exact debuff flags in
  -- the captured hand fixture. This keeps the replay stable across blind initialization timing.
  for _, card in ipairs(created) do G.GAME.blind:debuff_card(card) end
  for i, card_spec in ipairs(spec.cards) do
    created[i].debuff = card_spec.debuff == true
  end

  local selected = {}
  for _, index in ipairs(spec.play) do
    local card = assert(G.hand.cards[index], spec.name .. ": missing selected hand index " .. index)
    selected[#selected + 1] = card
  end
  G.hand:unhighlight_all()
  -- Assign directly so case 1 can reproduce the historical six-entry selection even though
  -- the recorded game snapshot advertised a five-card limit.
  G.hand.highlighted = selected
  for _, card in ipairs(selected) do card:highlight(true) end

  local snapshot = MQOL.snapshot.build()
  local runtime_ids, sort_ids = {}, {}
  local duplicate_runtime_ids, duplicate_sort_ids = 0, 0
  for _, card in ipairs(snapshot.hand) do
    if runtime_ids[card.id] then duplicate_runtime_ids = duplicate_runtime_ids + 1 end
    runtime_ids[card.id] = true
  end
  for _, card in ipairs(G.hand.cards) do
    local id = card.sort_id
    if sort_ids[id] then duplicate_sort_ids = duplicate_sort_ids + 1 end
    sort_ids[id] = true
  end

  local selected_ids = MQOL.snapshot.selected_ids()
  local selected_unique = {}
  for _, id in ipairs(selected_ids) do selected_unique[id] = true end
  local selected_unique_count = 0
  for _ in pairs(selected_unique) do selected_unique_count = selected_unique_count + 1 end

  log(string.format(
    "setup %s hand=%d selected=%d selected_ids=%d runtime_id_duplicates=%d legacy_sort_id_collisions=%d limit=%d blind=%s",
    spec.name, #G.hand.cards, #selected, #selected_ids, duplicate_runtime_ids,
    duplicate_sort_ids, G.hand.config.highlighted_limit, spec.blind
  ))
  if duplicate_runtime_ids > 0 then
    log("FAIL " .. spec.name .. " snapshot still contains duplicate card IDs")
  end
  if #selected_ids ~= #selected or selected_unique_count ~= #selected then
    log("FAIL " .. spec.name .. " selected card IDs are not one-to-one")
  end
end

local function begin_case()
  case_index = case_index + 1
  active = CASES[case_index]
  if not active then
    completed = true
    phase = "complete"
    local c = current_counts()
    log(string.format(
      "COMPLETE cases=%d match=%d mismatch=%d approximate=%d",
      #CASES, c.match, c.mismatch, c.approximate
    ))
    love.filesystem.write(DIR .. "/complete", "1")
    return
  end

  setup_case(active)
  counts_before = current_counts()
  saw_play_state = false
  phase = "setup_done"
  timer = 0
end

local function finish_case()
  local after = current_counts()
  local d = count_delta(after, counts_before)
  log(string.format(
    "result %s match=%d mismatch=%d approximate=%d legacy_actual=%s legacy_prediction=%s",
    active.name, d.match, d.mismatch, d.approximate,
    tostring(active.legacy_actual), tostring(active.legacy_prediction)
  ))
  active = nil
  phase = "setup"
  timer = 0
end

local function select_and_play()
  counts_before = current_counts()
  G.FUNCS.play_cards_from_highlighted()
  saw_play_state = false
  phase = "playing"
  timer = 0
  stuck = 0
  log("play " .. active.name)
end

local function start_run()
  G.FUNCS.start_run(nil, { stake = 1, seed = "MQOL_OVERNIGHT_REPLAY" })
  phase = "waiting_hand"
  timer = 0
  stuck = 0
end

local function step(dt)
  if completed then return end

  timer = timer + dt
  stuck = stuck + dt

  if G.STATE ~= last_state then
    last_state = G.STATE
    timer = 0
  end

  if love.filesystem.getInfo("MortemQOLPlus/hold") then return end

  if stuck > STUCK_LIMIT then
    log("FAIL stuck_timeout phase=" .. tostring(phase) .. " state=" .. tostring(G.STATE))
    completed = true
    phase = "complete"
    love.filesystem.write(DIR .. "/complete", "stuck")
    return
  end

  if phase == "boot" then
    if G.STATE == G.STATES.MENU and timer > 4 then
      G.SETTINGS.profile = 3
      G:load_profile(3)
      reset_logs()
      if not MQOL.bridge.available() then
        log("FAIL native engine unavailable")
        completed = true
        phase = "complete"
        return
      end
      MQOL.settings.set_assist(true)
      if MQOL.settings.mode() ~= "win" then MQOL.settings.set_mode("win") end
      -- The replay uses direct deterministic plays, not live best-play search. Keep verifier
      -- ticking (for settled money) while disabling background search to avoid noise/work.
      MQOL.live.update = function()
        if MQOL.verify then MQOL.verify.tick() end
      end
      start_run()
    end
    return
  end

  if G.STATE == G.STATES.GAME_OVER then
    log("FAIL unexpected_game_over case=" .. tostring(active and active.name))
    completed = true
    phase = "complete"
    love.filesystem.write(DIR .. "/complete", "game_over")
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

  if G.STATE ~= G.STATES.SELECTING_HAND then
    if phase == "playing" then saw_play_state = true end
    return
  end

  if phase == "waiting_hand" then
    phase = "setup"
  elseif phase == "playing" then
    if not saw_play_state then return end
    finish_case()
    return
  end

  if phase == "setup" then
    begin_case()
    return
  end

  if phase == "setup_done" then
    if timer < SETUP_DELAY then return end
    select_and_play()
  end
end

local previous_update = love.update
function love.update(dt)
  previous_update(dt)
  local ok, err = pcall(step, dt)
  if not ok then
    log("FATAL " .. tostring(err))
    completed = true
    phase = "complete"
    pcall(function() love.filesystem.write(DIR .. "/complete", "error") end)
  end
  if G and G.SETTINGS then G.SETTINGS.GAMESPEED = 16 end
end
