-- Keeps a search running for the current game state. Mod errors never reach the game.

local M = {}

local REBUILD_INTERVAL = 0.1
local state

function M._reset()
	state = {
		status = "idle",
		result = nil,
		selection = nil,
		plan = nil,
		discard = nil,
		consumable = nil,
		search_id = nil,
		snapshot_json = nil,
		snapshot = nil,
		selection_key = nil,
		plan_key = nil,
		safe_money_fallback_active = false,
		timer = REBUILD_INTERVAL,
		logged = false,
		mode = nil,
	}
end

M._reset()

local function log_once(message)
	if state.logged then return end
	state.logged = true
	if sendWarnMessage then sendWarnMessage(tostring(message), "MortemQOLPlus") end
end

local function selecting_hand()
	return G and G.STATES and G.STATE == G.STATES.SELECTING_HAND and G.hand ~= nil
end

local function clear()
	state.status = "idle"
	state.result = nil
	state.selection = nil
	state.plan = nil
	state.discard = nil
	state.consumable = nil
	state.search_id = nil
	state.snapshot_json = nil
	state.snapshot = nil
	state.selection_key = nil
	state.plan_key = nil
	state.safe_money_fallback_active = false
end

local function refresh_search()
	local snapshot = MQOL.snapshot.build()
	local json = MQOL.json.encode(snapshot)
	state.snapshot = snapshot
	if json == state.snapshot_json then return end
	state.snapshot_json = json
	state.result = nil
	state.plan = nil
	state.discard = nil
	state.consumable = nil
	state.selection_key = nil
	state.plan_key = nil
	state.safe_money_fallback_active = false
	state.search_id = MQOL.bridge.search_start(json)
	state.status = state.search_id and "calculating" or "unavailable"
end

local function refresh_selection()
	local ids = MQOL.snapshot.selected_ids()
	local key = table.concat(ids, ",")
	if key == state.selection_key then return end
	state.selection_key = key
	state.selection = nil
	if #ids == 0 then return end
	local request = MQOL.json.encode({ snapshot = state.snapshot, play = ids })
	local status, json = MQOL.bridge.score(request)
	if status == 1 and json then state.selection = MQOL.json.decode(json) end
end

local function refresh_tactics()
	if state.status ~= "ready" or not state.snapshot then return end

	local mode = MQOL.settings.mode()
	-- In a multiplayer lobby only the calculator runs: no plan, discard or Tarot advice.
	local in_lobby = state.snapshot and state.snapshot.lobby
	if MQOL.settings.is_classic() or in_lobby then
		state.plan = nil
		state.discard = nil
		state.consumable = nil
		state.plan_key = in_lobby and "lobby" or "classic"
		return
	end

	local key = table.concat({
		state.snapshot_json or "",
		mode,
		tostring(MQOL.settings.planner()),
		tostring(MQOL.settings.discard()),
		tostring(MQOL.settings.consumables()),
		tostring(MQOL.settings.safe_money()),
		tostring(state.safe_money_fallback_active),
		MQOL.i18n.language(),
	}, "|")

	if key == state.plan_key then return end
	state.plan_key = key

	local plan = nil
	if MQOL.settings.planner_enabled() then
		plan = MQOL.planner.evaluate(state.snapshot, state.result, mode)
		-- If Seguro Anti-Derrota triggers in Money mode, re-query native engine for max score.
		if plan and plan.safe_money_triggered and not state.safe_money_fallback_active then
			state.safe_money_fallback_active = true
			state.plan_key = nil
			state.snapshot.options = { objective = "score", discards = false, seeded = false }
			local fallback_json = MQOL.json.encode(state.snapshot)
			state.result = nil
			state.search_id = MQOL.bridge.search_start(fallback_json)
			state.status = state.search_id and "calculating" or "unavailable"
			return
		end
		if state.safe_money_fallback_active and plan then
			plan.safe_money_triggered = true
			plan.action = "safe_win"
			if plan.effective_hands <= 1 then
				plan.summary = MQOL.i18n.t("plan.safe_last")
			else
				plan.summary = MQOL.i18n.t("plan.safe_pace")
			end
		end
	end

	if plan then plan.spectrals = MQOL.consumables.spectral_effects(state.snapshot) end
	state.plan = plan
	state.discard = MQOL.discard.evaluate(state.snapshot, state.result, plan)
	state.consumable = MQOL.consumables.evaluate(state.snapshot, state.result, plan)
end

local function poll()
	if not state.search_id then return end
	local status, json = MQOL.bridge.search_poll(state.search_id)
	if status == 0 then
		if json then state.result = MQOL.json.decode(json) end
	elseif status == 1 then
		if json then state.result = MQOL.json.decode(json) end
		state.status = "ready"
		state.search_id = nil
	elseif status == -1 then
		log_once(json or "engine error")
		state.result = nil
		state.status = "unavailable"
		state.search_id = nil
	else
		state.search_id = nil
	end
end

local function step(dt)
	if not MQOL.settings.assist() then
		if state.status ~= "idle" then clear() end
		state.timer = REBUILD_INTERVAL
		return
	end
	if state.mode ~= MQOL.settings.mode() then
		-- Drop the old mode's result now, rather than at the next rebuild.
		state.mode = MQOL.settings.mode()
		clear()
		state.timer = REBUILD_INTERVAL
	end
	if not MQOL.bridge.available() then
		state.status = "unavailable"
		return
	end
	if not selecting_hand() then
		if state.status ~= "idle" then clear() end
		state.timer = REBUILD_INTERVAL
		return
	end
	assert(MQOL.snapshot.validate())
	state.timer = state.timer + dt
	if state.timer >= REBUILD_INTERVAL then
		state.timer = 0
		refresh_search()
		refresh_selection()
	end
	poll()
	-- The advice is heuristic. A failure in it must never take the calculator down with it.
	local advice_ok, advice_err = pcall(refresh_tactics)
	if not advice_ok then
		state.plan, state.discard, state.consumable = nil, nil, nil
		if not state.advice_logged then
			state.advice_logged = true
			if sendWarnMessage then sendWarnMessage("advice error: " .. tostring(advice_err), "MortemQOLPlus") end
		end
	end
end

function M.update(dt)
	if MQOL.verify then MQOL.verify.tick() end
	local ok, err = pcall(step, dt)
	if not ok then
		log_once(err)
		clear()
		state.timer = REBUILD_INTERVAL
		state.status = "unavailable"
	end
end

function M.state()
	return state
end

local function highlight_card_ids(target_ids, limit_key)
	if not target_ids or #target_ids == 0 or not selecting_hand() then return false end
	local params = G.GAME.starting_params or {}
  if #target_ids > math.min(params[limit_key] or math.huge, (G.hand.config or {}).highlighted_limit or math.huge) then return false end
	if not MQOL.snapshot.validate() then return false end
	local cards, objects, chosen = {}, {}, {}
	for _, card in ipairs(G.hand.cards) do objects[MQOL.snapshot.id(card)] = card end
	for i, id in ipairs(target_ids) do
		if chosen[id] or not objects[id] then return false end
		cards[i], chosen[id] = objects[id], true
	end
	for id, card in pairs(objects) do
		if card.ability and card.ability.forced_selection and not chosen[id] then return false end
	end
	G.hand:unhighlight_all()
	local already = {}
	for _, card in ipairs(G.hand.highlighted) do already[card] = true end
	for _, card in ipairs(cards) do
		if not already[card] then G.hand:add_to_highlighted(card) end
	end
	if not MQOL.snapshot.validate() or #G.hand.highlighted~=#cards then return false end
	for _, card in ipairs(G.hand.highlighted) do
		if not chosen[MQOL.snapshot.id(card)] then return false end
	end
	return true
end

-- Highlights the recommended play cards. Never plays a hand.
function M.select_best()
	local best = state.result and state.result.best
	if not best then return false end
	return highlight_card_ids(best.play, "play_limit")
end

-- Highlights the recommended discard cards. Never discards automatically.
function M.select_discard()
	local disc = state.discard
	if not disc then return false end
	return highlight_card_ids(disc.cards, "discard_limit")
end

return M