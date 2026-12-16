-- Tactical brain: analyzes deck rules, boss blinds, multi-hand pace, deck-out risk,
-- and Money-mode defeat protection.

local M = {}

local function T(key, ...)
	return MQOL.i18n.t(key, ...)
end

local DECK_PROFILES = {
	b_plasma = { plasma = true, label = "Plasmatica" },
	b_green = { green_eco = true, label = "Verde" },
	b_checkered = { two_suits = true, label = "Cuadros" },
	b_black = { tight_hands = true, label = "Negra" },
	b_abandoned = { no_faces = true, label = "Abandonada" },
	b_nebula = { telescope = true, label = "Nebulosa" },
	b_painted = { big_hand = true, label = "Pintada" },
	b_erratic = { erratic = true, label = "Erratica" },
}

local BOSS_RULES = {
	bl_needle = { one_hand = true },
	bl_mouth = { single_hand_type = true },
	bl_eye = { no_repeat_hands = true },
	bl_psychic = { must_five = true },
	bl_ox = { ox_penalty = true },
	bl_tooth = { tooth_penalty = true },
	bl_arm = { arm_downgrade = true },
	bl_hook = { extra_burn = 2 },
	bl_serpent = { fixed_draw = 3 },
	bl_water = { no_discards = true },
	bl_window = { debuff_suit = "Diamonds" },
	bl_head = { debuff_suit = "Hearts" },
	bl_club = { debuff_suit = "Clubs" },
	bl_goad = { debuff_suit = "Spades" },
	bl_plant = { debuff_faces = true },
	bl_pillar = {},
	bl_final_leaf = {},
	bl_final_vessel = {},
	bl_final_bell = {},
	bl_final_heart = {},
	bl_final_acorn = {},
	bl_flint = {},
	bl_manacle = {},
	bl_wall = {},
	bl_wheel = {},
	bl_house = {},
	bl_mark = {},
	bl_fish = {},
}

-- Safe numeric helpers resilient to "naneinf" or big-number tables.
function M.is_infinite(x)
	if x == "naneinf" or x == "inf" or x == "-inf" then return true end
	if type(x) == "number" then
		return x ~= x or x == math.huge or x == -math.huge
	end
	if type(x) == "table" and x.is_infinite == true then
		return true
	end
	return false
end

function M.to_number(x, fallback)
	fallback = fallback or 0
	if type(x) == "number" then
		if x ~= x then return fallback end
		return x
	end
	if M.is_infinite(x) then
		return math.huge
	end
	if type(x) == "table" then
		local ok, val = pcall(function() return tonumber(tostring(x)) end)
		if ok and type(val) == "number" and val == val then
			return val
		end
	end
	return fallback
end

local function inspect_boss(snapshot)
	local blind = snapshot and snapshot.blind or {}
	local key = blind.key or ""
	if blind.disabled or key == "" then
		return { active = false, key = key }
	end

	local base = BOSS_RULES[key] or {}
	local info = {
		active = true,
		key = key,
		one_hand = base.one_hand == true,
		single_hand_type = base.single_hand_type == true,
		no_repeat_hands = base.no_repeat_hands == true,
		must_five = base.must_five == true,
		ox_penalty = base.ox_penalty == true,
		tooth_penalty = base.tooth_penalty == true,
		arm_downgrade = base.arm_downgrade == true,
		extra_burn = base.extra_burn or 0,
		fixed_draw = base.fixed_draw,
		no_discards = base.no_discards == true,
		debuff_suit = base.debuff_suit,
		debuff_faces = base.debuff_faces == true,
		note = MQOL.i18n.has("boss." .. key) and MQOL.i18n.t("boss." .. key) or nil,
		locked_hand = nil,
		forbidden_hands = {},
	}

	local levels = snapshot and snapshot.levels or {}
	if info.single_hand_type or info.no_repeat_hands then
		for hand_name, data in pairs(levels) do
			if type(data) == "table" and (data.played_round or 0) > 0 then
				if info.single_hand_type then
					-- The Mouth: the first type played this round is the only one allowed.
					if not info.locked_hand then info.locked_hand = hand_name end
				else
					-- The Eye: every type already played this round is forbidden.
					info.forbidden_hands[hand_name] = true
				end
			end
		end
	end

	return info
end

local function safe_score_from(result)
	local best = result and result.best
	if not best or result.blocked then
		return 0, 0, 0
	end
	local floor = M.to_number(best.floor, 0)
	local expected = M.to_number(best.expected, 0)
	local ceiling = M.to_number(best.ceiling, expected)

	-- The search result has no has_chance flag (only a single score does), so derive it:
	-- when floor and ceiling differ, the outcome depends on chance.
	local has_chance = result.has_chance
	if has_chance == nil then
		has_chance = floor ~= ceiling
	end

	local approx = result.approximate and #result.approximate > 0 and (best.confidence or {}).score ~= "deterministic"
	local safe = floor
	if approx then
		if floor > 0 then
			safe = math.min(expected * 0.9, math.max(floor, expected * 0.8))
		else
			safe = expected * 0.8
		end
	elseif safe <= 0 and expected > 0 and not has_chance then
		safe = expected
	end

	return safe, expected, ceiling
end

-- Conditional components if the recommended play ends this round.
-- Use the live interest amount (Reshuffled has already scaled it).
function M.economy(snapshot, best)
  local rules = snapshot.reshuffled or {}
  if not rules.enabled then return nil end
  local r = rules.runtime or {}
  local flags = r.flags or {}
  local played, stickers, gold, mimes = {}, 0, 0, 0
  for _, id in ipairs(best and best.play or {}) do played[id] = true end
  for _, j in ipairs(snapshot.jokers or {}) do
    if not j.debuff and not j.hidden then
      if j.key=="j_mime" then
        local extra=(j.ab or {}).extra
        mimes=mimes+(type(extra)=="number" and extra or 1)*(j.stake=="gold" and 2 or 1)
      end
      stickers = stickers + (({green=1, purple=3})[j.stake] or 0)
    end
  end
  for _, c in ipairs(snapshot.hand or {}) do
    local effective=c.enh=="m_gold"
    if not c.enhancement_cache_missing then
      for _,key in ipairs(c.enhancements or {}) do if key=="m_gold" then effective=true end end
    end
    if not played[c.id] and not c.debuff and not c.hidden and effective then
      local base=c.enh=="m_gold" and (c.enhancement_data or {}).h_dollars or 3
      gold = gold + base * (1+mimes+(c.seal=="Red" and 1 or 0)) * (flags.gold_card or 1)
        * (flags.retrigger_gold and 2 or 1)
    end
  end
  local per = math.max(1, r.interest_per or 5)
  local balance = (snapshot.round or {}).dollars or 0
  local intervals = math.max(0, math.floor(math.min(balance, r.interest_cap or 25) / per))
  -- The tax queues ease_dollars after end_round. Keep a reserve without
  -- counting unsettled round income or treating event ordering as certain.
  local reserve = r.lose_at_zero and (1 + (r.tax and (r.ante or 1) or 0)) or 0
  local downside = math.min(0, M.to_number(best and best.money_floor,0))
  return { reserve=reserve, survival_risk=reserve>0 and balance+downside<reserve,
    confidence = "estimate", held_gold = gold, stickers = stickers,
    interest_at_current_balance = r.no_interest and 0 or intervals * (r.interest_amount or 1),
    round_tax = r.tax and -(r.ante or 1) or 0, lose_at_zero = r.lose_at_zero,
    discard_per_card = flags.discard_dollars or 0, infinite_ante = r.infinite_ante }
end

function M.evaluate(snapshot, result, mode)
	snapshot = snapshot or {}
	mode = mode or MQOL.settings.mode()

	local round = snapshot.round or {}
	local blind = snapshot.blind or {}
	local deck = snapshot.deck or {}
	local deck_profile = (snapshot.reshuffled or {}).enabled and {} or DECK_PROFILES[deck.back or ""] or {}
	local boss = inspect_boss(snapshot)

	local target = M.to_number(blind.target, 0)
	local current_chips = M.to_number(round.chips, 0)
	local remaining = 0
	if target == math.huge and current_chips < math.huge then
		remaining = math.huge
	else
		remaining = math.max(0, target - current_chips)
	end

	local raw_hands = math.max(1, round.hands_left or 1)
	local effective_hands = boss.one_hand and 1 or raw_hands
	local discards_left = boss.no_discards and 0 or math.max(0, round.discards_left or 0)
	local deck_remaining = math.max(0, deck.remaining or 0)

	local safe_score, expected_score, ceiling_score = safe_score_from(result)
	local best = result and result.best
	local has_best = best ~= nil and not result.blocked

	local confidence = best and (best.confidence or {}).score
  local certified = confidence=="deterministic" or confidence=="verified_range"
    or (not confidence and best and best.floor==best.ceiling and #(result.approximate or {})==0)
  local wins_guaranteed = has_best and certified and M.to_number(best.floor,0)>=remaining
	local wins_expected = has_best and (expected_score >= remaining)

	local required_per_hand = remaining / effective_hands
	local on_pace = has_best and (expected_score >= required_per_hand)

	local hands_needed = 999
	if expected_score == math.huge or remaining <= 0 then
		hands_needed = 1
	elseif expected_score > 0 then
		hands_needed = math.ceil(remaining / expected_score)
	end

	-- Deck exhaustion risk check.
	local cards_per_turn = (best and best.play and #best.play or 5) + boss.extra_burn
	if boss.fixed_draw then cards_per_turn = boss.fixed_draw end
	local limit = (snapshot.reshuffled or {}).max_played_cards or 5
  local low_deck = (deck_remaining <= limit) and (effective_hands > 1) and not wins_guaranteed
	local block_discard_for_deck = (deck_remaining < limit) or (deck_remaining <= cards_per_turn and effective_hands > 1)

	-- Seguro Anti-Derrota in Money mode.
	local safe_money_triggered = false
	local effective_objective = (mode == "money") and "money" or "score"
	if mode == "money" and MQOL.settings.safe_money_enabled() then
		local last_hand_danger = (effective_hands <= 1) and not wins_guaranteed
		local behind_schedule = (hands_needed > effective_hands) and not wins_guaranteed
		local empty_deck_danger = (deck_remaining == 0) and not wins_guaranteed
		if last_hand_danger or behind_schedule or empty_deck_danger then
			safe_money_triggered = true
			effective_objective = "score"
		end
	end

	-- Green Deck opportunity cost warning in Money mode.
	local green_skip_farm = false
	if mode == "money" and deck_profile.green_eco and not safe_money_triggered then
		local money_exp = best and M.to_number(best.money_expected, 0) or 0
		if not wins_guaranteed and money_exp <= 2 then
			green_skip_farm = true
		end
	end

	-- Allow economy/value discards (e.g., Faceless Joker, Purple Seal) when safely ahead.
	local allow_eco_discard = (discards_left > 0)
		and not block_discard_for_deck
		and not safe_money_triggered
		and not green_skip_farm
		and (mode == "money" or wins_guaranteed or hands_needed < effective_hands)

	-- Determine primary tactical recommendation.
	local action = "play_pace"
	local summary = ""
	local should_discard = false

	if safe_money_triggered then
		action = "safe_win"
		if effective_hands <= 1 then
			summary = T("plan.safe_last")
		else
			summary = T("plan.safe_pace")
		end
	elseif wins_guaranteed then
		if mode == "money" and not green_skip_farm then
			action = "money_farm"
			summary = T("plan.safe_gold")
		else
			action = "win_now"
			summary = T("plan.win_one")
		end
	elseif wins_expected and effective_hands <= 1 then
		action = "win_now"
		summary = T("plan.win_expected")
	elseif mode == "money" and not green_skip_farm and hands_needed < effective_hands then
		action = "money_farm"
		summary = T("plan.margin", hands_needed)
	elseif not on_pace and discards_left > 0 and not block_discard_for_deck then
		action = "discard"
		should_discard = true
		if effective_hands == 1 then
			summary = T("plan.short_discard")
		else
			summary = T("plan.pace_discard", effective_hands)
		end
	elseif not on_pace and discards_left == 0 then
		action = "survive"
		if effective_hands == 1 then
			summary = T("plan.last_no_discards")
		else
			summary = T("plan.no_discards", effective_hands)
		end
	else
		action = "play_pace"
		if hands_needed <= effective_hands then
			summary = T(hands_needed == 1 and "plan.on_pace_one" or "plan.on_pace_many", hands_needed)
		else
			summary = T("plan.best_hand", effective_hands)
		end
	end

	-- Append critical boss or deck warnings if space allows.
	local warning = ""
	local economy = M.economy(snapshot, best)
	if economy and economy.survival_risk then
		warning = T("plan.warn_tax", economy.reserve)
	elseif boss.active and boss.ox_penalty and best and best.hand == round.most_played and (round.dollars or 0) > 4 then
		warning = T("plan.warn_ox")
	elseif boss.active and boss.tooth_penalty and mode == "money" then
		warning = T("plan.warn_tooth")
	elseif low_deck then
		warning = T("plan.warn_deck_low", deck_remaining)
	elseif boss.active and boss.note and not wins_guaranteed then
		warning = boss.note
	end

	return {
		economy = economy,
		mode = mode,
		action = action,
		summary = summary,
		warning = warning,
		remaining = remaining,
		required_per_hand = required_per_hand,
		effective_hands = effective_hands,
		discards_left = discards_left,
		deck_remaining = deck_remaining,
		low_deck = low_deck,
		block_discard_for_deck = block_discard_for_deck,
		safe_score = safe_score,
		expected_score = expected_score,
		wins_guaranteed = wins_guaranteed,
		wins_expected = wins_expected,
		on_pace = on_pace,
		hands_needed = hands_needed,
		should_discard = should_discard,
		allow_eco_discard = allow_eco_discard,
		safe_money_triggered = safe_money_triggered,
		effective_objective = effective_objective,
		deck_profile = deck_profile,
		boss = boss,
	}
end

return M