-- Reads what the player can see into plain tables. Writes nothing to the game, never reads
-- deck order, and masks anything face down.
local M = {}

local SCHEMA = 1
local MAX_DEPTH = 5

-- Copies ability values, dropping functions, userdata and cycles.
local function sanitize(value, seen, depth)
  local kind = type(value)
  if kind == "number" or kind == "string" or kind == "boolean" then return value end
  if kind ~= "table" or seen[value] or depth > MAX_DEPTH then return nil end
  seen[value] = true
  local out = {}
  for k, v in pairs(value) do
    if type(k) == "string" or type(k) == "number" then
      local clean = sanitize(v, seen, depth + 1)
      if clean ~= nil then out[k] = clean end
    end
  end
  seen[value] = nil
  return out
end

-- Other mods can put anything in these fields.
local function number_or(value, default)
  return type(value) == "number" and value or default
end

local function edition_key(card)
  return card.edition and card.edition.key or nil
end

-- Reshuffled can protect individual cards from destruction with a secured border/seal.
local function is_secured(card)
  local brs = rawget(_G, "BRS")
  if type(brs) ~= "table" or type(brs.is_secured) ~= "function" then return false end
  local ok, secured = pcall(brs.is_secured, card)
  return ok and secured == true
end

-- One namespace for an entire game instance, including in-flight predictions.
-- Keep old log numbers where possible. Never recycle a slot after GC or load.
local owner, handles, reserved, next_copy
function M.id(card)
  if owner ~= G then
    owner, handles, reserved, next_copy = G, setmetatable({}, {__mode="k"}), {}, -1
  end
  if handles[card] then return handles[card] end
  local id = card.ID or card.sort_id
  if type(id) ~= "number" or id < 0 or id >= 2^53 or id % 1 ~= 0 or reserved[id] then
    id, next_copy = next_copy, next_copy - 1
  else
    reserved[id] = true
  end
  handles[card] = id
  return id
end

function M.validate()
  local seen, selected = {}, {}
  for _, card in ipairs(G.hand and G.hand.cards or {}) do
    if seen[card] then return false, "repeated hand object " .. M.id(card) end
    seen[card] = true
  end
  for _, card in ipairs(G.hand and G.hand.highlighted or {}) do
    if not seen[card] or selected[card] then return false, "ambiguous highlighted object " .. M.id(card) end
    selected[card] = true
  end
  for _, card in ipairs(G.jokers and G.jokers.cards or {}) do
    if seen[card] then return false, "repeated joker object " .. M.id(card) end
    seen[card] = true
  end
  return true
end

local function hand_card(card)
  local id = M.id(card)
  if card.facing == "back" then
    return { id = id, hidden = true }
  end
  local center = card.config and card.config.center
  local ability = card.ability or {}
  -- get_enhancements runs calculate_context on a miss. Only inspect a warm cache.
  local primary = center and center.set == "Enhanced" and center.key or nil
  local enhancements = {}
  if primary then enhancements[1] = primary end
  local cache = SMODS and SMODS.enh_cache and SMODS.enh_cache.data
  local quantum = SMODS and SMODS.optional_features and SMODS.optional_features.quantum_enhancements
  local cached = quantum and not G.OVERLAY_MENU and cache and rawget(cache, card)
  -- A warm entry for another primary is stale. Never invoke scoring callbacks to refill it.
  if cached and primary and not cached[primary] then cached=nil end
  for key, active in pairs(cached or {}) do
    if active and key ~= primary and key ~= "c_base" then enhancements[#enhancements+1] = key end
  end
  -- Match SMODS.calculate_quantum_enhancements without evaluating callbacks.
  table.sort(enhancements, function(a,b)
    local centers = G.P_CENTERS or {}
    local x,y = (centers[a] or {}).order or math.huge, (centers[b] or {}).order or math.huge
    if x == y then return a < b end
    return x < y
  end)
  local missing = quantum and not cached
  local perma_x = number_or(ability.perma_x_mult, 0)
  local perma_x_chips = not ability.extra_enhancement and number_or(ability.perma_x_chips, 0) or 0
  return {
    id = id,
    rank = card.base and card.base.id or 0,
    suit = card.base and card.base.suit or "",
    value = card.base and card.base.value or nil,
    nominal = number_or(card.base and card.base.nominal, 0),
    played_this_ante = ability.played_this_ante and true or false,
    enh = center and center.set == "Enhanced" and center.key or nil,
    entry_blocked = (ability.set ~= "Default" and ability.set ~= "Enhanced")
      or (G.GAME.brs_lock_card_mods and card.config and card.config.center_key
        and card.config.center_key ~= "c_base" and card.config.center_key ~= "m_glass") or nil,
    enhancements = enhancements,
    enhancement_cache_missing = missing or false,
    enhancement_data = { bonus = ability.bonus, mult = ability.mult, h_dollars = ability.h_dollars,
      x_mult = ability.x_mult, h_x_mult = ability.h_x_mult },
    extra_enhancement = #enhancements > (primary and 1 or 0) or ability.extra_enhancement ~= nil and ability.extra_enhancement ~= false,
    -- Infected borders can dissolve after scoring and trigger destroy_dollars.
    border = type(ability.brs_border) == "string" and ability.brs_border or nil,
    ed = edition_key(card),
    edition_x_mult = card.edition and number_or(card.edition.x_mult, nil),
    seal = card.seal,
    secured = is_secured(card),
    perma = {
      bonus = number_or(ability.perma_bonus, 0),
      mult = number_or(ability.perma_mult, 0),
      x_mult = perma_x > 0 and perma_x or 1,
      x_chips = perma_x_chips,
    },
    debuff = card.debuff and true or false,
    forced = ability.forced_selection and true or false,
    hidden = false,
  }
end

local function joker_card(card)
  if card.facing == "back" then
    return { id = M.id(card), hidden = true }
  end
  local center = card.config and card.config.center or {}
  return {
    id = M.id(card),
    key = center.key,
    rarity = center.rarity,
    ed = edition_key(card),
    edition_x_mult = card.edition and number_or(card.edition.x_mult, nil),
    debuff = card.debuff and true or false,
    hidden = false,
    sell = card.sell_cost or 0,
    ab = sanitize(card.ability or {}, {}, 1),
    stake = card.ability and card.ability.brs_stake or nil,
  }
end

local function map(cards, fn)
  local out = {}
  for i, card in ipairs(cards or {}) do out[i] = fn(card) end
  return out
end

local function levels()
  local out = {}
  for name, h in pairs(G.GAME.hands or {}) do
    out[name] = {
      level = h.level,
      chips = h.chips,
      mult = h.mult,
      l_chips = h.l_chips,
      l_mult = h.l_mult,
      played = h.played or 0,
      played_round = h.played_this_round or 0,
      visible = h.visible and true or false,
    }
  end
  return out
end

local function vouchers()
  local out = {}
  for key, used in pairs(G.GAME.used_vouchers or {}) do
    if used then out[#out + 1] = key end
  end
  table.sort(out)
  return out
end

local function sort_text(value)
  return value or ""
end

-- Counts the remaining deck into groups, which is what the game's deck view shows. Grouping and
-- sorting mean no order survives. Nothing else may read individual deck cards.
local function deck_contents()
  local groups, by_key = {}, {}
  for _, card in ipairs(G.deck and G.deck.cards or {}) do
    local center = card.config and card.config.center
    local rank = number_or(card.base and card.base.id, 0)
    local suit = card.base and card.base.suit or ""
    local enh = center and center.set == "Enhanced" and center.key or nil
    local ed = edition_key(card)
    local seal = card.seal
    local secured = G.GAME.brs_everything_glass and card.facing ~= "back" and is_secured(card) or nil
    local key = table.concat({ rank, suit, sort_text(enh), sort_text(ed), sort_text(seal), tostring(secured) }, "|")
    local group = by_key[key]
    if not group then
      group = { rank = rank, suit = suit, enh = enh, ed = ed, seal = seal, secured = secured, count = 0 }
      by_key[key] = group
      groups[#groups + 1] = group
    end
    group.count = group.count + 1
  end
  table.sort(groups, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.suit ~= b.suit then return a.suit < b.suit end
    if sort_text(a.enh) ~= sort_text(b.enh) then return sort_text(a.enh) < sort_text(b.enh) end
    if sort_text(a.ed) ~= sort_text(b.ed) then return sort_text(a.ed) < sort_text(b.ed) end
    if a.seal == b.seal then return not a.secured and b.secured or false end
    return sort_text(a.seal) < sort_text(b.seal)
  end)
  return groups
end

local function in_lobby()
  return (PVP and PVP.LOBBY and PVP.LOBBY.code ~= nil) and true or false
end

-- Reshuffled publishes the live scoring rules through BRS and SMODS. If it is absent,
-- emit a disabled profile so old Vanilla saves and other mods retain their original behavior.
local function reshuffled_data(game)
  local brs = rawget(_G, "BRS")
  if type(brs) == "table" and type(brs.get_unlocked_effect_flags) ~= "function" then
    return { enabled = true, invalid_rules = true }
  end
  if type(brs) ~= "table" then
    return { enabled = false, max_played_cards = 5 }
  end

  local flags = {}
  -- Upstream profile_brs initializes missing profile data. Never call it in that state.
  local profile = G.PROFILES and G.SETTINGS and G.PROFILES[G.SETTINGS.profile]
  local ok, value
  if not profile or profile.brs then ok, value = pcall(brs.get_unlocked_effect_flags) end
  if ok and type(value) == "table" then flags = value end

  local malformed = not ok or type(value) ~= "table"
  for _,key in ipairs({"mult_card","bonus_card","gold_card","stone_card","stone_flat","steel_xmult",
    "glass_xmult","glass_odds","destroy_dollars","discard_dollars","wild_pick","edition_foil_xchips",
    "edition_holo_xmult","edition_poly_emult","interest_mult"}) do
    if flags[key] ~= nil and type(flags[key]) ~= "number" then malformed = true end
  end
  for _,key in ipairs({"retrigger_bonus","retrigger_mult","retrigger_stone","retrigger_glass","retrigger_steel",
    "retrigger_lucky","retrigger_gold","lucky_twice","steel_no_debuff","steel_when_played","glass_never_break",
    "double_base_chips","double_base_mult","planet_subhands"}) do
    if flags[key] ~= nil and type(flags[key]) ~= "boolean" then malformed = true end
  end
  local wrap_around = false
  local smods = rawget(_G, "SMODS")
  if type(smods) == "table" and type(smods.wrap_around_straight) == "function" then
    local wrap_ok, result = pcall(smods.wrap_around_straight)
    malformed = malformed or not wrap_ok or type(result) ~= "boolean"
    wrap_around = wrap_ok and result == true
  end

  local starting = game.starting_params or {}
  local highlight = number_or(G.hand and G.hand.config and G.hand.config.highlighted_limit,
    number_or(starting.play_limit, 5))
  local play = number_or(starting.play_limit, highlight)
  local discard = number_or(starting.discard_limit, highlight)
  local mod = smods and smods.Mods and smods.Mods.balatro_reshuffled
  return {
    enabled = true,
    rules_version = 1,
    invalid_rules = malformed or play < 1 or discard < 0 or highlight < 1
      or (starting.play_limit ~= nil and type(starting.play_limit) ~= "number")
      or (starting.discard_limit ~= nil and type(starting.discard_limit) ~= "number"),
    runtime = {
      version = mod and mod.version, smods = smods and smods.version, game = G.VERSION,
      flags = sanitize(flags, {}, 0), stake = game.stake, hand_order = sanitize(G.handlist, {}, 0),
      joker_limit = G.jokers and G.jokers.config and G.jokers.config.card_limit,
      blind_mult = starting.ante_scaling, added_rarity = game.brs_added_rarity,
      deck_rarity = game.brs_deck_item_rarity, shop_cost_mult = game.brs_shop_cost_mult,
      shop_ban = game.brs_ban_shop, only_packs = game.brs_only_packs,
      playing_only = game.brs_shop_playing_cards_only == true,
      infinite_ante = game.brs_inf_win_ante == true,
      win_ante = game.win_ante ~= math.huge and game.win_ante or nil,
      interest_per = game.brs_interest_per, interest_cap = game.interest_cap,
      interest_amount = game.interest_amount,
      no_interest = game.brs_no_interest or (game.modifiers and game.modifiers.no_interest),
      tax = game.brs_ante_dollar_tax, lose_at_zero = game.brs_lose_at_zero,
      everything_glass = not not game.brs_everything_glass,
      glass_center = not not (G.P_CENTERS and G.P_CENTERS.m_glass),
      secured_bypass = (game.brs_allow_secured_mod or 0) > 0,
      suit_order = smods and smods.Suit and sanitize(smods.Suit.obj_buffer, {}, 0),
      glass_jokers = game.brs_everything_glass, glass_odds = game.brs_glass_joker_odds,
      remove_each_round = game.brs_remove_card_each_round, deck_cap = game.brs_max_deck_size,
      normal = game.probabilities and game.probabilities.normal,
      ante = game.round_resets and game.round_resets.ante,
      lock = game.brs_lock_card_mods == true,
    },
    wrap_around = wrap_around,
    highlight_limit = highlight,
    max_played_cards = math.min(highlight, play),
    max_discard = math.min(highlight, discard),
    halve_base_chips = game.brs_halve_base_chips == true,
    halve_base_mult = game.brs_halve_base_mult == true,
    double_base_chips = flags.double_base_chips == true,
    double_base_mult = flags.double_base_mult == true,
    effects = {
      stone_card = number_or(flags.stone_card, 2),
      stone_flat = number_or(flags.stone_flat, 0),
      glass_xmult = number_or(flags.glass_xmult, 2),
      glass_odds = number_or(flags.glass_odds, 4),
      glass_never_break = flags.glass_never_break == true,
      destroy_dollars = number_or(flags.destroy_dollars, 0),
      steel_xmult = number_or(flags.steel_xmult, 1.5),
      steel_when_played = flags.steel_when_played == true,
      steel_no_debuff = flags.steel_no_debuff == true,
      mult_card = number_or(flags.mult_card, 1),
      bonus_card = number_or(flags.bonus_card, 1),
      edition_foil_xchips = flags.edition_foil_xchips,
      edition_holo_xmult = flags.edition_holo_xmult,
      edition_poly_emult = flags.edition_poly_emult,
      lucky_twice = flags.lucky_twice == true,
      wild_pick = number_or(flags.wild_pick, 1),
      retrigger_bonus = flags.retrigger_bonus == true,
      retrigger_mult = flags.retrigger_mult == true,
      retrigger_stone = flags.retrigger_stone == true,
      retrigger_glass = flags.retrigger_glass == true,
      retrigger_steel = flags.retrigger_steel == true,
      retrigger_lucky = flags.retrigger_lucky == true,
      planet_subhands = flags.planet_subhands == true,
    },
  }
end

function M.build()
  assert(M.validate())
  local game = G.GAME
  local round = game.current_round or {}
  local idol = round.idol_card or {}
  local ancient = round.ancient_card or {}
  local castle = round.castle_card or {}
  local mail = round.mail_card or {}
  local usage = game.consumeable_usage_total or {}
  local blind = game.blind or {}
  local blind_config = blind.config and blind.config.blind or {}
  local back = game.selected_back and game.selected_back.effect and game.selected_back.effect.center or {}
  return {
    schema = SCHEMA,
    hand = map(G.hand and G.hand.cards, hand_card),
    jokers = map(G.jokers and G.jokers.cards, joker_card),
    levels = levels(),
    blind = {
      key = blind_config.key or "",
      disabled = blind.disabled and true or false,
      target = blind.chips or 0,
      -- Card:set_ability rechecks the active blind after effects such as Vampire
      -- remove an enhancement. Preserve the visible blind debuff rules for that replay.
      debuff = sanitize(blind.debuff or {}, {}, 1),
    },
    round = {
      hands_left = round.hands_left or 0,
      discards_left = round.discards_left or 0,
      dollars = game.dollars or 0,
      chips = game.chips or 0,
      idol = { rank = idol.id or 0, suit = idol.suit or "" },
      ancient_suit = ancient.suit or "",
      castle_suit = castle.suit or "",
      mail_rank = mail.id or 0,
      discards_used = round.discards_used or 0,
      hands_played = game.hands_played or 0,
      round_hands = round.hands_played or 0,
      tarot_used = usage.tarot or 0,
      most_played = round.most_played_poker_hand or "",
    },
    deck = {
      back = back.key or "",
      -- Lengths only. These counts are visible to the player, and no card is read.
      remaining = G.deck and #G.deck.cards or 0,
      total = G.playing_cards and #G.playing_cards or 0,
      starting = game.starting_deck_size or 0,
      contents = deck_contents(),
    },
    vouchers = vouchers(),
    consumables = map(G.consumeables and G.consumeables.cards, function(card)
      if card.facing == "back" then return { key = "" } end
      local ability = card.ability or {}
      return { key = card.config and card.config.center and card.config.center.key or "",
        hand_type = ability.set == "Planet" and ability.hand_type or nil,
        dollars = type(ability.extra)=="table" and number_or(ability.extra.dollars,nil) or nil,
        destroy = type(ability.extra)=="table" and number_or(ability.extra.destroy,nil) or nil,
        edition_target = type(card.eligible_editionless_jokers)=="table" and next(card.eligible_editionless_jokers)~=nil,
        selection_limit = ability.max_highlighted }
    end),
    lobby = in_lobby(),
    options = MQOL.settings.options(),
    reshuffled = reshuffled_data(game),
  }
end

-- Highlighted card ids, in the order they sit in hand, which is the order they would play.
function M.selected_ids()
  assert(M.validate())
  local chosen = {}
  for _, card in ipairs(G.hand and G.hand.highlighted or {}) do chosen[card] = true end
  local ids = {}
  for _, card in ipairs(G.hand and G.hand.cards or {}) do
    if chosen[card] then ids[#ids + 1] = M.id(card) end
  end
  return ids
end

-- Short-lived views for tactical candidate selection only. Simulations
-- edit the visible snapshot first, then Rust projects the chosen subset.
function M.entry_views(snapshot)
  local rules=snapshot.reshuffled or {}
  local rt=rules.runtime or {}
  if not rules.enabled or not (rt.everything_glass or (rt.everything_glass==nil and rt.glass_jokers)) then return end
  if not MQOL.bridge or not MQOL.bridge.available() then return end
  local code,data=MQOL.bridge.score(MQOL.json.encode({snapshot=snapshot,play={},entry_views=true}))
  if code~=1 then return end
  local result=MQOL.json.decode(data)
  local function overlay(visible,views)
    local out={}
    for i,c in ipairs(visible) do
      local view=views[i]
      if not c.hidden and view and view.enh and view.enh~=c.enh then
        out[i]=setmetatable({enh=view.enh,debuff=view.debuff,visible=c},{__index=c})
      else out[i]=c end
    end
    return out
  end
  return overlay(snapshot.hand,result.hand),overlay((snapshot.deck or {}).contents or {},result.draws)
end

return M
