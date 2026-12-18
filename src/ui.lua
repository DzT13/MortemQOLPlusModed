-- The calculator panel, joker and card badges, quick mode bar, Select buttons, and config tab.

local M = {}

local PANEL_WIDTH = 4.2
local panel = nil
local was_dragging = false
local drag_start_x = nil
local drag_start_y = nil
local badge_signature = nil
local badged = {}
local layout_shown = nil

-- Text the panel's nodes read every frame.
local text = {
	hand = "",
	score = "",
	range = "",
	percent = "",
	tactic = "",
	selection = "",
	gain = "",
	status = "",
	money = "",
	warning = "",
}

local function line(key, scale, colour)
	return {
		n = G.UIT.R,
		config = { align = "cm", minh = 0.05 + scale },
		nodes = { { n = G.UIT.T, config = { ref_table = text, ref_value = key, scale = scale, colour = colour, shadow = true } } },
	}
end

local function mode_button(label, btn_name, active, active_colour)
	return {
		n = G.UIT.C,
		config = {
			align = "cm",
			button = btn_name,
			colour = active and active_colour or G.C.L_BLACK,
			r = 0.08,
			padding = 0.05,
			minw = 1.24,
			hover = true,
			shadow = true,
		},
		nodes = {
			{
				n = G.UIT.T,
				config = {
					text = label,
					scale = 0.26,
					colour = active and G.C.UI.TEXT_LIGHT or G.C.GREY,
					shadow = true,
				},
			},
		},
	}
end

local function mode_bar(mode)
	return {
		n = G.UIT.R,
		config = { align = "cm", padding = 0.03 },
		nodes = {
			mode_button(MQOL.i18n.t("mode.win"), "mqol_mode_win", mode == "win", G.C.BLUE),
			{ n = G.UIT.C, config = { minw = 0.06 } },
			mode_button(MQOL.i18n.t("mode.money"), "mqol_mode_money", mode == "money", G.C.MONEY),
			{ n = G.UIT.C, config = { minw = 0.06 } },
			mode_button(MQOL.i18n.t("mode.classic"), "mqol_mode_classic", mode == "classic", G.C.PURPLE),
		},
	}
end

local function action_buttons(has_discard)
	if has_discard then
		return {
			n = G.UIT.R,
			config = { align = "cm", padding = 0.05 },
			nodes = {
				{
					n = G.UIT.C,
					config = { align = "cm", button = "mqol_select", colour = G.C.BLUE, r = 0.1, padding = 0.07, minw = 1.65, hover = true, shadow = true },
					nodes = { { n = G.UIT.T, config = { text = MQOL.i18n.t("ui.select_play"), scale = 0.31, colour = G.C.UI.TEXT_LIGHT, shadow = true } } },
				},
				{ n = G.UIT.C, config = { minw = 0.1 } },
				{
					n = G.UIT.C,
					config = { align = "cm", button = "mqol_select_discard", colour = G.C.RED, r = 0.1, padding = 0.07, minw = 1.85, hover = true, shadow = true },
					nodes = { { n = G.UIT.T, config = { text = MQOL.i18n.t("ui.select_discard"), scale = 0.31, colour = G.C.UI.TEXT_LIGHT, shadow = true } } },
				},
			},
		}
	end

	return {
		n = G.UIT.R,
		config = { align = "cm", padding = 0.05 },
		nodes = {
			{
				n = G.UIT.C,
				config = { align = "cm", button = "mqol_select", colour = G.C.RED, r = 0.1, padding = 0.08, minw = 1.8, hover = true, shadow = true },
				nodes = { { n = G.UIT.T, config = { text = MQOL.i18n.t("ui.select_play"), scale = 0.34, colour = G.C.UI.TEXT_LIGHT, shadow = true } } },
			},
		},
	}
end

local function panel_definition(reasons, mode, has_discard)
	local status_config = { align = "cm", minh = 0.26 }
	if reasons then
		status_config.tooltip = { title = MQOL.i18n.t("panel.approximate_title"), text = reasons }
	end
	local rows = {}
	local function add(row) rows[#rows + 1] = row end

	add(mode_bar(mode))
	if mode == "money" then add(line("money", 0.44, G.C.MONEY)) end
	add(line("hand", 0.34, G.C.UI.TEXT_LIGHT))
	add(line("score", mode == "money" and 0.34 or 0.48, G.C.GOLD))
	add(line("range", 0.28, G.C.UI.TEXT_LIGHT))
	if mode ~= "money" then add(line("percent", 0.28, G.C.UI.TEXT_LIGHT)) end
	if mode ~= "classic" then
		add(line("tactic", 0.28, { 0.45, 0.85, 1, 1 }))
	end
	add(line("selection", 0.28, G.C.UI.TEXT_LIGHT))
	add(line("gain", 0.28, G.C.GREEN))
	if mode ~= "classic" then
		add(line("warning", 0.27, G.C.RED))
	end
	add({
		n = G.UIT.R,
		config = status_config,
		nodes = { { n = G.UIT.T, config = { ref_table = text, ref_value = "status", scale = 0.28, colour = G.C.ORANGE, shadow = true } } },
	})
	add(action_buttons(has_discard))

	return {
		n = G.UIT.ROOT,
		config = { align = "cm", colour = G.C.BLACK, r = 0.1, padding = 0.08, emboss = 0.05, minw = PANEL_WIDTH },
		nodes = {
			{ n = G.UIT.C, config = { align = "cm", minw = PANEL_WIDTH }, nodes = rows },
		},
	}
end

local function clamp_position(x, y, w, h)
	local room = G.ROOM and G.ROOM.T or { w = 20, h = 11.5 }
	local min_x, min_y = 0.1, 0.1
	local max_x = math.max(min_x, room.w - (w or PANEL_WIDTH) - 0.1)
	local max_y = math.max(min_y, room.h - (h or 3.5) - 0.1)
	return math.min(math.max(x, min_x), max_x), math.min(math.max(y, min_y), max_y)
end

local function default_position(panel_h)
	-- The empty space under the consumable slots, kept clear above G.deck.
	local area = G.consumeables and G.consumeables.T or { x = 15.4, y = 0.2, h = 2.8 }
	local x = area.x
	local y = area.y + area.h + 0.15
	if G.deck and G.deck.T and panel_h then
		local max_y = G.deck.T.y - panel_h - 0.1
		if max_y > 0.2 and y > max_y then
			y = max_y
		end
	end
	return x, y
end

local function destroy_panel()
	if panel then panel:remove() end
	panel = nil
	layout_shown = nil
	was_dragging = false
	drag_start_x = nil
	drag_start_y = nil
end

local function create_panel(reasons, mode, has_discard)
	destroy_panel()
	local config = MQOL.mod.config
	-- instance_type = "POPUP" keeps the panel and Select buttons drawn above G.deck and clickable.
	panel = UIBox({
		definition = panel_definition(reasons, mode, has_discard),
		config = { align = "cm", offset = { x = 0, y = 0 }, instance_type = "POPUP" },
	})
	local def_x, def_y = default_position(panel.T.h)
	local x = config.panel_x or def_x
	local y = config.panel_y or def_y
	-- Reset previously corrupted saved Y positions that overlap the deck area.
	if G.deck and G.deck.T and x + panel.T.w > G.deck.T.x and y + panel.T.h > G.deck.T.y then
		y = def_y
		config.panel_y = nil
	end
	x, y = clamp_position(x, y, panel.T.w, panel.T.h)
	panel:hard_set_T(x, y, panel.T.w, panel.T.h)
	panel.states.drag.can = true
	panel.states.collide.can = true
end

local function clear_badges()
	for card, box in pairs(badged) do
		box:remove()
		if card.children then card.children.mqol_badge = nil end
	end
	badged = {}
	badge_signature = nil
end

local function add_badge(card, label, colour)
	local box = UIBox({
		definition = {
			n = G.UIT.ROOT,
			config = { align = "cm", colour = colour, r = 0.1, padding = 0.04, minw = 0.3 },
			nodes = { { n = G.UIT.T, config = { text = tostring(label), scale = 0.35, colour = G.C.UI.TEXT_LIGHT, shadow = true } } },
		},
		config = { align = "tm", major = card, bond = "Weak", offset = { x = 0, y = 0.05 }, parent = card },
	})
	box.states.collide.can = false
	card.children.mqol_badge = box
	badged[card] = box
end

local function by_id(cards, id)
	for _, card in ipairs(cards or {}) do
		if MQOL.snapshot.id(card) == id then return card end
	end
	return nil
end

local function refresh_badges(state, mode)
	local result = state.result
	local jokers = MQOL.panel_text.show_joker_badges(result, mode) and result.joker_order or nil
	local play_cards = result and result.card_order_matters and result.best and result.best.play or nil
	local discard_cards = (mode ~= "classic" and state.discard and state.discard.cards) or nil

	local signature = table.concat(jokers or {}, ",")
		.. "|" .. table.concat(play_cards or {}, ",")
		.. "|" .. table.concat(discard_cards or {}, ",")
	if signature == badge_signature then return end

	clear_badges()
	badge_signature = signature

	for position, id in ipairs(jokers or {}) do
		local card = by_id(G.jokers and G.jokers.cards, id)
		if card then add_badge(card, position, G.C.BLUE) end
	end

	local marked_discard = {}
	for _, id in ipairs(discard_cards or {}) do
		marked_discard[id] = true
		local card = by_id(G.hand and G.hand.cards, id)
		if card then add_badge(card, "X", G.C.RED) end
	end

	for position, id in ipairs(play_cards or {}) do
		if not marked_discard[id] then
			local card = by_id(G.hand and G.hand.cards, id)
			if card then add_badge(card, position, G.C.PURPLE) end
		end
	end
end

local function set_text(state, mode)
	local mismatches = MQOL.verify and MQOL.verify.counts().mismatch or 0
	local lines = MQOL.panel_text.build(state, mode, mismatches)
	for key, value in pairs(lines) do text[key] = value end
end

local function reasons_for(result)
	local tags = result and result.approximate
	if not tags or #tags == 0 then return nil end
	local out = {}
	for i, tag in ipairs(tags) do out[i] = MQOL.format.reason(tag) end
	return out
end

local function remember_position()
	if not panel then return end
	local dragging = panel.states.drag.is
	if dragging and not was_dragging then
		drag_start_x = panel.T.x
		drag_start_y = panel.T.y
	elseif was_dragging and not dragging then
		local moved = drag_start_x and (math.abs(panel.T.x - drag_start_x) > 0.15 or math.abs(panel.T.y - drag_start_y) > 0.15)
		if moved then
			local cx, cy = clamp_position(panel.T.x, panel.T.y, panel.T.w, panel.T.h)
			panel:hard_set_T(cx, cy, panel.T.w, panel.T.h)
			MQOL.mod.config.panel_x = cx
			MQOL.mod.config.panel_y = cy
			if SMODS.save_mod_config then SMODS.save_mod_config(MQOL.mod) end
		elseif drag_start_x and drag_start_y then
			panel:hard_set_T(drag_start_x, drag_start_y, panel.T.w, panel.T.h)
		end
		drag_start_x = nil
		drag_start_y = nil
	end
	was_dragging = dragging
end

function M.refresh()
	
	if panel and panel.REMOVED then
		panel = nil
		layout_shown = nil
		was_dragging = false
	end
	local state = MQOL.live.state()
	local enabled = MQOL.settings.assist()
	local mode = MQOL.settings.mode()
	local selecting = G.STAGE == G.STAGES.RUN and G.HUD ~= nil and G.STATE == G.STATES.SELECTING_HAND
	local overlay_open = G.OVERLAY_MENU ~= nil
	if not enabled or not selecting or overlay_open or state.status == "idle" then
		destroy_panel()
		clear_badges()
		return
	end


	local reasons = reasons_for(state.result)
	local has_discard = (mode ~= "classic" and state.discard ~= nil and state.discard.cards ~= nil and #state.discard.cards > 0)
	local layout_key = MQOL.i18n.language() .. "|" .. mode .. "|" .. tostring(has_discard) .. "|" .. (reasons and table.concat(reasons, "|") or "")
	if not panel or layout_key ~= layout_shown then
		create_panel(reasons, mode, has_discard)
		layout_shown = layout_key
	end

	set_text(state, mode)
	refresh_badges(state, mode)
	remember_position()
end

function M.init(mod)
	MQOL.mod = mod
	G.FUNCS.mqol_select = function()
		MQOL.live.select_best()
	end
	G.FUNCS.mqol_select_discard = function()
		MQOL.live.select_discard()
	end
	G.FUNCS.mqol_mode_win = function()
		MQOL.settings.set_mode("win")
	end
	G.FUNCS.mqol_mode_money = function()
		MQOL.settings.set_mode("money")
	end
	G.FUNCS.mqol_mode_classic = function()
		MQOL.settings.set_mode("classic")
	end
end

return M
