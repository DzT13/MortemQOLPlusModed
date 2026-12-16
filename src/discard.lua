-- Discard evaluator: computes economy/synergy discards (e.g. Faceless Joker, Purple Seal),
-- joker-aware card retention/play value, and exact hypergeometric draw odds.

local M = {}



local function T(key, ...)
	return MQOL.i18n.t(key, ...)
end

-- Label tables that follow the current language. An unknown name gives nil, as a plain table would.
local function labels(prefix)
	return setmetatable({}, {
		__index = function(_, name)
			local key = prefix .. tostring(name)
			if MQOL.i18n.has(key) then return MQOL.i18n.t(key) end
			return nil
		end,
	})
end

local HAND_LABELS = labels("hand.")
local SUIT_LABELS = labels("suit.")

-- Exact hypergeometric probability P(X = k) drawing n from N containing K successes.
local function hypergeom_pmf(N, K, n, k)
	if k < 0 or k > n or k > K or (n - k) > (N - K) then
		return 0
	end
	local prob = 1.0
	for i = 0, k - 1 do
		prob = prob * (K - i) / (N - i)
	end
	for i = 0, (n - k) - 1 do
		prob = prob * (N - K - i) / (N - k - i)
	end
	for i = 1, k do
		prob = prob * (n - i + 1) / i
	end
	return prob
end

-- Probability of drawing at least `needed` outs in `n` draws from `N` cards with `K` outs.
local function hypergeom_at_least(N, K, n, needed)
	if needed <= 0 then return 1.0 end
	if N <= 0 or K <= 0 or n <= 0 or K < needed or n < needed then return 0.0 end
	n = math.min(n, N)
	local p_less = 0.0
	for k = 0, needed - 1 do
		p_less = p_less + hypergeom_pmf(N, K, n, k)
	end
	return math.max(0.0, math.min(1.0, 1.0 - p_less))
end

local function has_joker(jokers, key)
	for _, j in ipairs(jokers or {}) do
		if not j.hidden and not j.debuff and j.key == key then
			return j
		end
	end
	return nil
end

local function inspect_jokers(jokers, round)
	local faceless_joker = has_joker(jokers, "j_faceless")
	local faceless_dollars = 5
	if faceless_joker and type(faceless_joker.ab) == "table" then
		if type(faceless_joker.ab.extra) == "table" and type(faceless_joker.ab.extra.dollars) == "number" then
			faceless_dollars = faceless_joker.ab.extra.dollars
		elseif type(faceless_joker.ab.dollars) == "number" then
			faceless_dollars = faceless_joker.ab.dollars
		end
	end

	local ancient_joker = has_joker(jokers, "j_ancient")
	local ancient_suit = nil
	if ancient_joker then
		if round and type(round.ancient_suit) == "string" and round.ancient_suit ~= "" then
			ancient_suit = round.ancient_suit
		elseif type(ancient_joker.ab) == "table" and ancient_joker.ab.suit then
			ancient_suit = ancient_joker.ab.suit
		end
	end

	local castle_joker = has_joker(jokers, "j_castle")
	local castle_suit = nil
	if castle_joker then
		if round and type(round.castle_suit) == "string" and round.castle_suit ~= "" then
			castle_suit = round.castle_suit
		elseif type(castle_joker.ab) == "table" and castle_joker.ab.suit then
			castle_suit = castle_joker.ab.suit
		end
	end

	local mail_joker = has_joker(jokers, "j_mail")
	local mail_dollars = 5
	if mail_joker and type(mail_joker.ab) == "table" and type(mail_joker.ab.extra) == "number" then
		mail_dollars = mail_joker.ab.extra
	end
	local mail_rank = nil
	if mail_joker and round and type(round.mail_rank) == "number" and round.mail_rank > 0 then
		mail_rank = round.mail_rank
	end

	local trading_joker = has_joker(jokers, "j_trading")
	local trading_dollars = 3
	if trading_joker and type(trading_joker.ab) == "table" and type(trading_joker.ab.extra) == "number" then
		trading_dollars = trading_joker.ab.extra
	end

	local mime_count = 0
	for _, j in ipairs(jokers or {}) do
		if not j.hidden and not j.debuff and j.key == "j_mime" then
			mime_count = mime_count + 1
		end
	end

	local yorick_joker = has_joker(jokers, "j_yorick")
	local yorick_near = false
	if yorick_joker and type(yorick_joker.ab) == "table" and type(yorick_joker.ab.yorick_discards) == "number" then
		yorick_near = yorick_joker.ab.yorick_discards <= 5
	end

	return {
		four_fingers = has_joker(jokers, "j_four_fingers") ~= nil,
		shortcut = has_joker(jokers, "j_shortcut") ~= nil,
		smeared = has_joker(jokers, "j_smeared") ~= nil,
		baron = has_joker(jokers, "j_baron") ~= nil,
		shoot_moon = has_joker(jokers, "j_shoot_the_moon") ~= nil,
		green_joker = has_joker(jokers, "j_green_joker") ~= nil,
		ramen = has_joker(jokers, "j_ramen") ~= nil,
		hit_road = has_joker(jokers, "j_hit_the_road") ~= nil,
		faceless = faceless_joker ~= nil,
		faceless_dollars = faceless_dollars,
		mail = mail_joker ~= nil,
		mail_rank = mail_rank,
		mail_dollars = mail_dollars,
		trading = trading_joker ~= nil,
		trading_dollars = trading_dollars,
		discards_used = round and round.discards_used or 0,
		mime_count = mime_count,
		banner = has_joker(jokers, "j_banner") ~= nil,
		mystic_summit = has_joker(jokers, "j_mystic_summit") ~= nil,
		yorick_near = yorick_near,
		pareidolia = has_joker(jokers, "j_pareidolia") ~= nil,
		burnt = has_joker(jokers, "j_burnt") ~= nil,

		-- Hand-type jokers
		duo = has_joker(jokers, "j_duo") ~= nil,
		trio = has_joker(jokers, "j_trio") ~= nil,
		family = has_joker(jokers, "j_family") ~= nil,
		order = has_joker(jokers, "j_order") ~= nil,
		tribe = has_joker(jokers, "j_tribe") ~= nil,
		card_sharp = has_joker(jokers, "j_card_sharp") ~= nil,
		obelisk = has_joker(jokers, "j_obelisk") ~= nil,
		runner = has_joker(jokers, "j_runner") ~= nil,
		trousers = has_joker(jokers, "j_trousers") ~= nil,

		-- Face card synergies
		sock_and_buskin = has_joker(jokers, "j_sock_and_buskin") ~= nil,
		scary_face = has_joker(jokers, "j_scary_face") ~= nil,
		smiley = has_joker(jokers, "j_smiley") ~= nil,
		photograph = has_joker(jokers, "j_photograph") ~= nil,
		triboulet = has_joker(jokers, "j_triboulet") ~= nil,
		business = has_joker(jokers, "j_business") ~= nil,
		reserved_parking = has_joker(jokers, "j_reserved_parking") ~= nil,
		midas_mask = has_joker(jokers, "j_midas_mask") ~= nil,

		-- Rank synergies
		odd_todd = has_joker(jokers, "j_odd_todd") ~= nil,
		even_steven = has_joker(jokers, "j_even_steven") ~= nil,
		fibonacci = has_joker(jokers, "j_fibonacci") ~= nil,
		scholar = has_joker(jokers, "j_scholar") ~= nil,
		walkie_talkie = has_joker(jokers, "j_walkie_talkie") ~= nil,
		wee = has_joker(jokers, "j_wee") ~= nil,
		hack = has_joker(jokers, "j_hack") ~= nil,

		-- Suit synergies
		idol = has_joker(jokers, "j_idol") ~= nil,
		bloodstone = has_joker(jokers, "j_bloodstone") ~= nil,
		lusty = has_joker(jokers, "j_lusty_joker") ~= nil,
		arrowhead = has_joker(jokers, "j_arrowhead") ~= nil,
		wrathful = has_joker(jokers, "j_wrathful_joker") ~= nil,
		onyx_agate = has_joker(jokers, "j_onyx_agate") ~= nil,
		gluttonous = has_joker(jokers, "j_gluttenous_joker") ~= nil,
		rough_gem = has_joker(jokers, "j_rough_gem") ~= nil,
		greedy = has_joker(jokers, "j_greedy_joker") ~= nil,
		ancient_suit = ancient_suit,
		castle_suit = castle_suit,
	}
end

local HAND_CONTAINS = {
	["Pair"]            = { Pair = true },
	["Two Pair"]        = { Pair = true, ["Two Pair"] = true },
	["Three of a Kind"] = { Pair = true, ["Three of a Kind"] = true },
	["Straight"]        = { Straight = true },
	["Flush"]           = { Flush = true },
	["Full House"]      = { Pair = true, ["Two Pair"] = true, ["Three of a Kind"] = true, ["Full House"] = true },
	["Four of a Kind"]  = { Pair = true, ["Three of a Kind"] = true, ["Four of a Kind"] = true },
	["Straight Flush"]  = { Straight = true, Flush = true, ["Straight Flush"] = true },
	["Five of a Kind"]  = { Pair = true, ["Three of a Kind"] = true, ["Four of a Kind"] = true, ["Five of a Kind"] = true },
	["Flush House"]     = { Pair = true, ["Two Pair"] = true, ["Three of a Kind"] = true, Flush = true, ["Full House"] = true, ["Flush House"] = true },
	["Flush Five"]      = { Pair = true, ["Three of a Kind"] = true, ["Four of a Kind"] = true, Flush = true, ["Five of a Kind"] = true, ["Flush Five"] = true },
}

local PLANET_HAND = {
	c_pluto = "High Card", c_mercury = "Pair", c_uranus = "Two Pair",
	c_venus = "Three of a Kind", c_saturn = "Straight", c_jupiter = "Flush",
	c_earth = "Full House", c_mars = "Four of a Kind", c_neptune = "Straight Flush",
	c_planet_x = "Five of a Kind", c_ceres = "Flush House", c_eris = "Flush Five",
}

local function has_voucher(vouchers, key)
	for _, v in ipairs(vouchers or {}) do
		if v == key then return true end
	end
	return false
end

local function hand_power(levels, name, jflags, consumables, vouchers)
	local info = levels and levels[name]
	if not info then return 10 end
	-- The game's chips and mult already include the hand's level.
	local chips = MQOL.planner.to_number(info.chips, 10)
	local mult = MQOL.planner.to_number(info.mult, 1)
	if chips == math.huge or mult == math.huge then
		return 1e12
	end
	local base = math.max(10, chips * mult)
	if not jflags then return base end

	local c = HAND_CONTAINS[name] or {}
	local scale = 1.0
	if jflags.duo and c["Pair"] then scale = scale * 2.0 end
	if jflags.trio and c["Three of a Kind"] then scale = scale * 3.0 end
	if jflags.family and c["Four of a Kind"] then scale = scale * 4.0 end
	if jflags.order and c["Straight"] then scale = scale * 3.0 end
	if jflags.tribe and c["Flush"] then scale = scale * 2.0 end
	if jflags.card_sharp and (info.played_round or 0) > 0 then scale = scale * 3.0 end
	if jflags.runner and c["Straight"] then scale = scale * 1.15 end
	if jflags.trousers and (c["Two Pair"] or c["Full House"]) then scale = scale * 1.15 end

	if has_voucher(vouchers, "v_observatory") then
		for _, item in ipairs(consumables or {}) do
			if PLANET_HAND[item and item.key] == name then
				scale = scale * 1.5
			end
		end
	end

	if jflags.obelisk then
		local this_played = (info.played or 0) + 1
		local outplayed = false
		for k, l in pairs(levels or {}) do
			if k ~= name and l.visible and (l.played or 0) >= this_played then
				outplayed = true
				break
			end
		end
		if not outplayed then
			scale = scale * 0.25
		end
	end

	return base * scale
end

local function hand_level(levels, name)
	local info = levels and levels[name]
	if not info then return 1 end
	return MQOL.planner.to_number(info.level, 1)
end

local function is_hand_allowed(boss, name)
	if not boss or not boss.active then return true end
	if boss.locked_hand and boss.locked_hand ~= name then
		return false
	end
	if boss.forbidden_hands and boss.forbidden_hands[name] then
		return false
	end
	return true
end

local function suit_bucket(card, smeared)
	if card.enh == "m_wild" and not card.debuff then return "WILD" end
	local s = card.suit or ""
	if smeared then
		if s == "Hearts" or s == "Diamonds" then return "Red" end
		if s == "Spades" or s == "Clubs" then return "Black" end
	end
	return s
end

local function is_face_card(card, jflags)
	if card.hidden then return false end
	if jflags and jflags.pareidolia then return true end
	return card.rank == 11 or card.rank == 12 or card.rank == 13
end

local function is_card_debuffed(card, boss, jflags)
	if not card then return false end
	if card.debuff then return true end
	if not boss or not boss.active then return false end
	if boss.debuff_suit and card.enh ~= "m_stone" then
		if card.enh == "m_wild" then return true end
		if card.suit == boss.debuff_suit then return true end
		if jflags and jflags.smeared then
			local b_card = suit_bucket(card, true)
			local b_boss = (boss.debuff_suit == "Hearts" or boss.debuff_suit == "Diamonds") and "Red" or "Black"
			if b_card == b_boss then return true end
		end
	end
	if boss.debuff_faces and is_face_card(card, jflags) then
		return true
	end
	return false
end

local function matches_suit(card, target_suit, smeared)
	if card.hidden or card.enh == "m_stone" then return false end
	if not card.debuff and card.enh == "m_wild" then return true end
	if smeared then
		local b_card = suit_bucket(card, true)
		local b_target = (target_suit == "Hearts" or target_suit == "Diamonds") and "Red" or "Black"
		return b_card == b_target
	end
	return card.suit == target_suit
end

-- Scoring synergy bonus of playing a single card with active jokers/enhancements.
local function card_play_bonus(card, jflags, round, boss)
	if not card or card.hidden or is_card_debuffed(card, boss, jflags) then
		return 0.0
	end

	local bonus = 0.0
	local rank = card.rank or 0
	local is_face = is_face_card(card, jflags)
	local triggers = 1.0

	if is_face and jflags.sock_and_buskin then
		triggers = triggers + 1.0
		bonus = bonus + 1.2
	end
	if rank >= 2 and rank <= 5 and jflags.hack then
		triggers = triggers + 1.0
		bonus = bonus + 0.8
	end
	if card.seal == "Red" then
		triggers = triggers + 1.0
		bonus = bonus + 0.8
	end

	-- Card enhancements & editions
	if card.enh == "m_glass" then
		bonus = bonus + 2.5 * triggers
	elseif card.enh == "m_lucky" or card.enh == "m_mult" or card.enh == "m_bonus" then
		bonus = bonus + 0.7 * triggers
	end

	if card.ed == "e_polychrome" then
		bonus = bonus + 2.2
	elseif card.ed == "e_holo" or card.ed == "e_foil" then
		bonus = bonus + 1.0
	end

	if card.perma then
		if (card.perma.bonus or 0) > 0 or (card.perma.mult or 0) > 0 or (card.perma.x_mult or 1) > 1 then
			bonus = bonus + 0.8 * triggers
		end
	end

	-- Face jokers
	if is_face then
		if jflags.triboulet and (rank == 12 or rank == 13) then bonus = bonus + 2.5 * triggers end
		if jflags.photograph then bonus = bonus + 1.6 * triggers end
		if jflags.scary_face then bonus = bonus + 0.9 * triggers end
		if jflags.smiley then bonus = bonus + 0.9 * triggers end
		if jflags.business then bonus = bonus + 0.5 * triggers end
		if jflags.midas_mask then bonus = bonus + 0.5 end
	end

	-- Rank jokers
	if jflags.odd_todd and (rank == 14 or rank == 9 or rank == 7 or rank == 5 or rank == 3) then
		bonus = bonus + 0.85 * triggers
	end
	if jflags.even_steven and (rank == 10 or rank == 8 or rank == 6 or rank == 4 or rank == 2) then
		bonus = bonus + 0.85 * triggers
	end
	if jflags.fibonacci and (rank == 14 or rank == 2 or rank == 3 or rank == 5 or rank == 8) then
		bonus = bonus + 1.1 * triggers
	end
	if jflags.scholar and rank == 14 then
		bonus = bonus + 1.0 * triggers
	end
	if jflags.walkie_talkie and (rank == 10 or rank == 4) then
		bonus = bonus + 0.75 * triggers
	end
	if jflags.wee and rank == 2 then
		bonus = bonus + 1.2 * triggers
	end

	-- Suit jokers
	if (jflags.bloodstone or jflags.lusty) and matches_suit(card, "Hearts", jflags.smeared) then
		bonus = bonus + (jflags.bloodstone and 1.4 or 0.7) * triggers
	end
	if (jflags.arrowhead or jflags.wrathful) and matches_suit(card, "Spades", jflags.smeared) then
		bonus = bonus + (jflags.arrowhead and 1.1 or 0.7) * triggers
	end
	if (jflags.onyx_agate or jflags.gluttonous) and matches_suit(card, "Clubs", jflags.smeared) then
		bonus = bonus + (jflags.onyx_agate and 1.1 or 0.7) * triggers
	end
	if (jflags.rough_gem or jflags.greedy) and matches_suit(card, "Diamonds", jflags.smeared) then
		bonus = bonus + (jflags.rough_gem and 0.9 or 0.7) * triggers
	end
	if jflags.ancient_suit and matches_suit(card, jflags.ancient_suit, jflags.smeared) then
		bonus = bonus + 1.8 * triggers
	end

	local idol = round and round.idol
	if jflags.idol and idol and idol.rank == rank and matches_suit(card, idol.suit, jflags.smeared) then
		bonus = bonus + 2.2 * triggers
	end

	return bonus
end

-- Score how reluctant we are to discard a card (higher = keep in hand).
local function hold_retention_score(card, jflags, round, boss)
  card=card.visible or card
	if card.hidden then return 0.5 end
	if card.forced then return -10.0 end
	if is_card_debuffed(card, boss, jflags) then return -3.5 end

	local score = 0.0

	local held_reps = 1 + (jflags.mime_count or 0)
	if card.seal == "Purple" then
		score = score - 4.5
	elseif card.seal == "Blue" then
		score = score + 3.5 * held_reps
	elseif card.seal == "Red" then
		score = score + 1.8
	elseif card.seal == "Gold" then
		score = score + 1.2 * held_reps
	end

	if card.enh == "m_steel" then
		score = score + 4.0 * held_reps
	elseif card.enh == "m_gold" then
		score = score + 2.8 * held_reps
	elseif card.enh == "m_glass" or card.enh == "m_lucky" or card.enh == "m_mult" or card.enh == "m_bonus" then
		score = score + 1.0
	end

	if card.ed then
		score = score + 1.5
	end

	if jflags.baron and card.rank == 13 then
		score = score + 3.5 * held_reps
	end
	if jflags.shoot_moon and card.rank == 12 then
		score = score + 2.5 * held_reps
	end
	if jflags.reserved_parking and is_face_card(card, jflags) then
		score = score + 1.5 * held_reps
	end
	if jflags.mail and jflags.mail_rank and card.rank == jflags.mail_rank then
		score = score - 2.5
	end
	if jflags.hit_road and card.rank == 11 then
		score = score - 2.0
	end
	if jflags.faceless and is_face_card(card, jflags) then
		score = score - 1.0
	end
	if not card.debuff and jflags.castle_suit and matches_suit(card, jflags.castle_suit, jflags.smeared) then
		score = score - 1.2
	end

	-- Protect active play-synergy cards (e.g. Sock & Buskin face cards, Odd Todd, etc.)
	score = score + card_play_bonus(card, jflags, round, boss) * 1.15
	score = score + (card.rank or 0) * 0.05
	return score
end

-- Estimate the effective power of the player's current best made hand.
local function current_hand_effective_power(hand, result, levels, jflags, round, boss, consumables, vouchers)
	local best = result and result.best
	if not best or result.blocked or not best.hand then
		return 0
	end
	local base = hand_power(levels, best.hand, jflags, consumables, vouchers)
	local by_id = {}
	for _, c in ipairs(hand or {}) do
		by_id[c.id] = c
	end
	local synergy = 0.0
	for _, id in ipairs(best.play or {}) do
		local c = by_id[id]
		if c then
			synergy = synergy + card_play_bonus(c, jflags, round, boss)
		end
	end
	return base * (1.0 + synergy * 0.14)
end

-- Evaluate economy/synergy discards (Mail-In Rebate, Faceless Joker, Trading Card, Purple Seals, Burnt Joker) when safely ahead.
local function eval_economy_discard(hand, jflags, round, plan, max_disc, boss)
	if not plan or not plan.allow_eco_discard then return nil end

	local best_money_eco = nil
	local function consider_money(cand)
		if cand and (not best_money_eco or (cand.money_gain or 0) > (best_money_eco.money_gain or 0)) then
			best_money_eco = cand
		end
	end

	-- 1. Mail-In Rebate: +$5 per discarded card matching round.mail_rank.
	if jflags.mail and jflags.mail_rank and max_disc >= 1 then
		local matches = {}
		for idx, card in ipairs(hand) do
			if not card.hidden and not is_card_debuffed(card, boss, jflags)
				and card.enh ~= "m_stone" and card.rank == jflags.mail_rank then
				local kv = hold_retention_score(card, jflags, round, boss)
				if kv < 3.5 then
					matches[#matches + 1] = { id = card.id, idx = idx, keep_val = kv }
				end
			end
		end
		if #matches >= 1 then
			table.sort(matches, function(a, b)
				if a.keep_val ~= b.keep_val then return a.keep_val < b.keep_val end
				return a.idx < b.idx
			end)
			local count = math.min(#matches, max_disc)
			local chosen = {}
			for i = 1, count do chosen[i] = matches[i] end
			table.sort(chosen, function(a, b) return a.idx < b.idx end)
			local ids = {}
			for i = 1, count do ids[i] = chosen[i].id end
			local gain = count * (jflags.mail_dollars or 5)
			consider_money({
				cards = ids,
				target_hand = "j_mail",
				target_label = T("discard.mail_label"),
				probability = 1.0,
				outs = count,
				draw_count = count,
				money_gain = gain,
				reason = T("discard.mail_reason", count, gain),
			})
		end
	end

	-- 2. Faceless Joker: discard 3 face cards for +$5 (or configured dollars).
	if jflags.faceless and max_disc >= 3 then
		local faces = {}
		for idx, card in ipairs(hand) do
			if is_face_card(card, jflags) then
				faces[#faces + 1] = {
					id = card.id,
					idx = idx,
					keep_val = hold_retention_score(card, jflags, round, boss),
				}
			end
		end

		if #faces >= 3 then
			table.sort(faces, function(a, b)
				if a.keep_val ~= b.keep_val then return a.keep_val < b.keep_val end
				return a.idx < b.idx
			end)

			local chosen = {}
			for i = 1, 3 do
				if faces[i].keep_val >= 3.5 then
					chosen = nil
					break
				end
				chosen[#chosen + 1] = faces[i]
			end

			if chosen and #chosen == 3 then
				table.sort(chosen, function(a, b) return a.idx < b.idx end)
				local ids = { chosen[1].id, chosen[2].id, chosen[3].id }
				local dollars = jflags.faceless_dollars or 5
				consider_money({
					cards = ids,
					target_hand = "j_faceless",
					target_label = T("discard.faceless_label"),
					probability = 1.0,
					outs = 3,
					draw_count = 3,
					money_gain = dollars,
					reason = T("discard.faceless_reason", dollars),
				})
			end
		end
	end

	-- 3. Trading Card: first discard of the round, exactly 1 weak/debuffed card -> +$3 & destroy.
	if jflags.trading and (jflags.discards_used or 0) == 0 and max_disc >= 1 then
		local worst = nil
		for idx, card in ipairs(hand) do
			if not card.hidden then
				local kv = hold_retention_score(card, jflags, round, boss)
				if kv < 0.5 and (not worst or kv < worst.keep_val) then
					worst = { id = card.id, idx = idx, keep_val = kv }
				end
			end
		end
		if worst then
			local dollars = jflags.trading_dollars or 3
			consider_money({
				cards = { worst.id },
				target_hand = "j_trading",
				target_label = T("discard.trading_label"),
				probability = 1.0,
				outs = 1,
				draw_count = 1,
				money_gain = dollars,
				reason = T("discard.trading_reason", dollars),
			})
		end
	end

	if best_money_eco then
		return best_money_eco
	end

	-- 4. Purple Seals in Money mode when safely ahead of pace.
	if plan.mode == "money" and (plan.hands_needed or 99) < (plan.effective_hands or 1) then
		local purples = {}
		for idx, card in ipairs(hand) do
			if not card.hidden and not is_card_debuffed(card, boss, jflags)
				and card.seal == "Purple" and card.enh ~= "m_steel" and card.enh ~= "m_gold" then
				purples[#purples + 1] = { id = card.id, idx = idx }
			end
		end
		if #purples >= 1 then
			local limit = math.min(#purples, max_disc)
			local ids = {}
			for i = 1, limit do ids[#ids + 1] = purples[i].id end
			return {
				cards = ids,
				target_hand = "purple_seal",
				target_label = T("discard.purple_label"),
				probability = 1.0,
				outs = limit,
				draw_count = limit,
				reason = T("discard.purple_reason", limit),
			}
		end
	end

	-- 5. Burnt Joker: first discard of the round, discard a low-retention Pair to upgrade its level.
	if jflags.burnt and (jflags.discards_used or 0) == 0 and max_disc >= 2 then
		local by_rank = {}
		for idx, card in ipairs(hand) do
			if not card.hidden and card.enh ~= "m_stone" and card.rank >= 2 and card.rank <= 14 then
				local kv = hold_retention_score(card, jflags, round, boss)
				if kv < 3.5 then
					by_rank[card.rank] = by_rank[card.rank] or {}
					by_rank[card.rank][#by_rank[card.rank] + 1] = { id = card.id, idx = idx, kv = kv }
				end
			end
		end
		local best_pair = nil
		for _, grp in pairs(by_rank) do
			if #grp >= 2 then
				table.sort(grp, function(a, b) return a.kv < b.kv end)
				local cost = grp[1].kv + grp[2].kv
				if not best_pair or cost < best_pair.cost then
					best_pair = { c1 = grp[1], c2 = grp[2], cost = cost }
				end
			end
		end
		if best_pair then
			local ids = best_pair.c1.idx < best_pair.c2.idx
				and { best_pair.c1.id, best_pair.c2.id }
				or { best_pair.c2.id, best_pair.c1.id }
			return {
				cards = ids,
				target_hand = "j_burnt",
				target_label = T("discard.burnt_label"),
				probability = 1.0,
				outs = 2,
				draw_count = 2,
				reason = T("discard.burnt_reason", HAND_LABELS["Pair"]),
			}
		end
	end

	return nil
end

-- Pick up to `max_count` cards not in `keep_set` with lowest retention score.
local function select_trash_cards(hand, keep_set, max_count, jflags, round, boss)
	local candidates = {}
	for idx, card in ipairs(hand) do
		if not keep_set[card.id] then
			candidates[#candidates + 1] = {
				id = card.id,
				idx = idx,
				card = card,
				keep_val = hold_retention_score(card, jflags, round, boss),
			}
		end
	end

	table.sort(candidates, function(a, b)
		if a.keep_val ~= b.keep_val then
			return a.keep_val < b.keep_val
		end
		return a.idx < b.idx
	end)

	local limit = math.min(max_count, #candidates)
	if jflags.ramen and limit > 3 then
		local trimmed = 3
		for i = 4, limit do
			if candidates[i].keep_val < -1.5 then
				trimmed = i
			else
				break
			end
		end
		limit = trimmed
	end

	local chosen_by_idx = {}
	for i = 1, limit do
		chosen_by_idx[#chosen_by_idx + 1] = candidates[i]
	end
	table.sort(chosen_by_idx, function(a, b) return a.idx < b.idx end)

	local ids = {}
	local retention_cost = 0
	for _, item in ipairs(chosen_by_idx) do
		ids[#ids + 1] = item.id
		if item.keep_val > 0 then
			retention_cost = retention_cost + item.keep_val
		end
	end
	return ids, retention_cost
end

local function eval_flush_candidates(hand, deck_contents, deck_total, levels, boss, jflags, round, max_disc, cur_power, consumables, vouchers)
	local candidates = {}
	if not is_hand_allowed(boss, "Flush") then return candidates end

	local req = jflags.four_fingers and 4 or 5
	local suits = jflags.smeared and { "Red", "Black" } or { "Spades", "Hearts", "Clubs", "Diamonds" }
	local power = hand_power(levels, "Flush", jflags, consumables, vouchers)
	local flush_lvl = hand_level(levels, "Flush")

	for _, target_suit in ipairs(suits) do
		local boss_debuffs_target = false
		if boss and boss.active and boss.debuff_suit then
			if boss.debuff_suit == target_suit then
				boss_debuffs_target = true
			elseif jflags.smeared then
				if target_suit == "Red" and (boss.debuff_suit == "Hearts" or boss.debuff_suit == "Diamonds") then
					boss_debuffs_target = true
				elseif target_suit == "Black" and (boss.debuff_suit == "Spades" or boss.debuff_suit == "Clubs") then
					boss_debuffs_target = true
				end
			end
		end

		local suit_cards = {}
		local active_held = 0
		for _, card in ipairs(hand) do
			if not card.hidden and card.enh ~= "m_stone" then
				local b = suit_bucket(card, jflags.smeared)
				if b == target_suit or b == "WILD" then
					local deb = is_card_debuffed(card, boss, jflags)
					if not deb then active_held = active_held + 1 end
					suit_cards[#suit_cards + 1] = {
						card = card,
						syn = card_play_bonus(card, jflags, round, boss),
						deb = deb,
					}
				end
			end
		end

		table.sort(suit_cards, function(a, b)
			if a.deb ~= b.deb then return not a.deb end
			if a.syn ~= b.syn then return a.syn > b.syn end
			return (a.card.rank or 0) > (b.card.rank or 0)
		end)

		local held_count = #suit_cards
		local allow_target = (not boss_debuffs_target and active_held > 0) or (flush_lvl >= 4)

		-- Case A: Already have a made Flush with extra cards (e.g. 5 Spades with Four Fingers).
		-- Keep the top `req` cards (guaranteed Flush!) and discard the rest to fish for an upgrade.
		if allow_target and held_count > req then
			local keep_set = {}
			local kept_syn = 0.0
			for i = 1, req do
				keep_set[suit_cards[i].card.id] = true
				kept_syn = kept_syn + suit_cards[i].syn
			end

			local outs = 0
			for _, grp in ipairs(deck_contents) do
				if grp.enh ~= "m_stone" then
					local b = suit_bucket(grp, jflags.smeared)
					if (b == target_suit or b == "WILD") and not is_card_debuffed(grp, boss, jflags) then
						outs = outs + (grp.count or 0)
					end
				end
			end

			local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
			local draw_n = boss.fixed_draw or #ids
			local prob = hypergeom_at_least(deck_total, outs, draw_n, 1)
			local effective_power = power * (1.0 + kept_syn * 0.14)

			if prob >= 0.25 and #ids > 0 then
				candidates[#candidates + 1] = {
					cards = ids,
					target_hand = "Flush",
					target_label = T("discard.improve", HAND_LABELS["Flush"], SUIT_LABELS[target_suit] or target_suit),
					probability = prob,
					outs = outs,
					draw_count = draw_n,
					is_upgrade = true,
					ev = effective_power * (0.95 + 0.25 * prob) - ret_cost * (power * 0.02),
				}
			end
		end

		-- Case B: Missing 1 to 3 cards to complete Flush.
		local missing = req - held_count
		if allow_target and held_count >= 2 and missing >= 1 and missing <= 3 then
			local keep_set = {}
			local kept_syn = 0.0
			for _, item in ipairs(suit_cards) do
				keep_set[item.card.id] = true
				kept_syn = kept_syn + item.syn
			end

			local outs = 0
			for _, grp in ipairs(deck_contents) do
				if grp.enh ~= "m_stone" then
					local b = suit_bucket(grp, jflags.smeared)
					if b == target_suit or b == "WILD" then
						if boss_debuffs_target or not is_card_debuffed(grp, boss, jflags) then
							outs = outs + (grp.count or 0)
						end
					end
				end
			end

			local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
			local draw_n = boss.fixed_draw or #ids
			local prob = hypergeom_at_least(deck_total, outs, draw_n, missing)

			local active_ratio = (active_held + 1) / (held_count + 1)
			local debuff_scale = boss_debuffs_target and 0.25 or (0.35 + 0.65 * active_ratio)
			local effective_power = power * debuff_scale * (1.0 + kept_syn * 0.14)

			-- Do not abandon an already-made stronger hand (e.g. a better Flush) for a weaker draw.
			local beats_current = (cur_power <= 0) or (effective_power > cur_power * 1.05 and prob * effective_power >= cur_power * 0.65)
			if beats_current and prob >= 0.14 and #ids > 0 then
				candidates[#candidates + 1] = {
					cards = ids,
					target_hand = "Flush",
					target_label = T("discard.hand_suit", HAND_LABELS["Flush"], SUIT_LABELS[target_suit] or target_suit),
					probability = prob,
					outs = outs,
					draw_count = draw_n,
					ev = prob * effective_power - ret_cost * (power * 0.04),
				}
			end
		end
	end

	return candidates
end

local function straight_windows(req, shortcut)
	local windows = {}
	local step_max = shortcut and 2 or 1

	local function build(current, last_rank)
		if #current == req then
			windows[#windows + 1] = current
			return
		end
		for step = 1, step_max do
			local nxt = last_rank + step
			if nxt <= 14 then
				local copy = { unpack(current) }
				copy[#copy + 1] = nxt
				build(copy, nxt)
			end
		end
	end

	build({ 14 }, 1)
	for start = 2, 14 - (req - 1) do
		build({ start }, start)
	end
	return windows
end

local function eval_straight_candidates(hand, deck_contents, deck_total, levels, boss, jflags, round, max_disc, cur_power, consumables, vouchers)
	local candidates = {}
	if not is_hand_allowed(boss, "Straight") then return candidates end

	local req = jflags.four_fingers and 4 or 5
	local power = hand_power(levels, "Straight", jflags, consumables, vouchers)
	local windows = straight_windows(req, jflags.shortcut)

	local best_by_rank = {}
	for _, card in ipairs(hand) do
		if not card.hidden and card.enh ~= "m_stone" and card.rank >= 2 and card.rank <= 14 then
			local prev = best_by_rank[card.rank]
			if not prev or hold_retention_score(card, jflags, round, boss) > hold_retention_score(prev, jflags, round, boss) then
				best_by_rank[card.rank] = card
			end
		end
	end

	local deck_by_rank = {}
	for _, grp in ipairs(deck_contents) do
		if grp.enh ~= "m_stone" and grp.rank >= 2 and grp.rank <= 14 then
			deck_by_rank[grp.rank] = (deck_by_rank[grp.rank] or 0) + (grp.count or 0)
		end
	end

	for _, win in ipairs(windows) do
		local keep_set = {}
		local missing_ranks = {}
		local debuffed_in_win = 0
		local kept_syn = 0.0
		for _, r in ipairs(win) do
			if best_by_rank[r] then
				keep_set[best_by_rank[r].id] = true
				kept_syn = kept_syn + card_play_bonus(best_by_rank[r], jflags, round, boss)
				if is_card_debuffed(best_by_rank[r], boss, jflags) then
					debuffed_in_win = debuffed_in_win + 1
				end
			else
				missing_ranks[#missing_ranks + 1] = r
			end
		end

		local missing = #missing_ranks
		if missing >= 1 and missing <= 2 then
			local outs = 0
			local min_rank_outs = 999
			for _, r in ipairs(missing_ranks) do
				local c = deck_by_rank[r] or 0
				outs = outs + c
				if c < min_rank_outs then min_rank_outs = c end
			end

			if min_rank_outs > 0 then
				local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
				local draw_n = boss.fixed_draw or #ids
				local prob = 0
				if missing == 1 then
					prob = hypergeom_at_least(deck_total, outs, draw_n, 1)
				else
					local r1 = deck_by_rank[missing_ranks[1]] or 0
					local r2 = deck_by_rank[missing_ranks[2]] or 0
					local p1 = hypergeom_at_least(deck_total, r1, draw_n, 1)
					local p2 = hypergeom_at_least(deck_total, r2, draw_n, 1)
					prob = p1 * p2 * 0.85
				end

				local effective_power = power * math.max(0.25, 1.0 - 0.22 * debuffed_in_win) * (1.0 + kept_syn * 0.14)
				local beats_current = (cur_power <= 0) or (effective_power > cur_power * 1.05 and prob * effective_power >= cur_power * 0.65)

				if beats_current and prob >= 0.14 and #ids > 0 then
					candidates[#candidates + 1] = {
						cards = ids,
						target_hand = "Straight",
						target_label = HAND_LABELS["Straight"],
						probability = prob,
						outs = outs,
						draw_count = draw_n,
						ev = prob * effective_power - ret_cost * (power * 0.04),
					}
				end
			end
		end
	end

	return candidates
end

local function eval_rank_candidates(hand, deck_contents, deck_total, levels, boss, jflags, round, max_disc, cur_power, consumables, vouchers)
	local candidates = {}

	local by_rank = {}
	for _, card in ipairs(hand) do
		if not card.hidden and card.enh ~= "m_stone" and card.rank >= 2 and card.rank <= 14 then
			by_rank[card.rank] = by_rank[card.rank] or {}
			by_rank[card.rank][#by_rank[card.rank] + 1] = card
		end
	end

	local deck_by_rank = {}
	for _, grp in ipairs(deck_contents) do
		if grp.enh ~= "m_stone" and grp.rank >= 2 and grp.rank <= 14 then
			deck_by_rank[grp.rank] = (deck_by_rank[grp.rank] or 0) + (grp.count or 0)
		end
	end

	local groups = {}
	for r, cards in pairs(by_rank) do
		table.sort(cards, function(a, b)
			return hold_retention_score(a, jflags, round, boss) > hold_retention_score(b, jflags, round, boss)
		end)
		local active_c = 0
		local syn_sum = 0.0
		for _, c in ipairs(cards) do
			if not is_card_debuffed(c, boss, jflags) then
				active_c = active_c + 1
				syn_sum = syn_sum + card_play_bonus(c, jflags, round, boss)
			end
		end
		groups[#groups + 1] = {
			rank = r,
			cards = cards,
			count = #cards,
			active_count = active_c,
			syn_sum = syn_sum,
			outs = deck_by_rank[r] or 0,
		}
	end
	table.sort(groups, function(a, b)
		if a.active_count ~= b.active_count then return a.active_count > b.active_count end
		if a.syn_sum ~= b.syn_sum then return a.syn_sum > b.syn_sum end
		if a.count ~= b.count then return a.count > b.count end
		return a.rank > b.rank
	end)

	if #groups == 0 then return candidates end

	local g1 = groups[1]
	local g2 = groups[2]

	local function group_power(base_name, group_list)
		local deb = 0
		local syn = 0.0
		for _, g in ipairs(group_list) do
			deb = deb + (g.count - g.active_count)
			syn = syn + g.syn_sum
		end
		local deb_scale = math.max(0.25, 1.0 - 0.25 * deb)
		return hand_power(levels, base_name, jflags, consumables, vouchers) * deb_scale * (1.0 + syn * 0.14)
	end

	local function allow_draw(eff_power, prob)
		if cur_power <= 0 then return true end
		return eff_power > cur_power * 1.05 and (prob * eff_power >= cur_power * 0.65)
	end

	if g1.count == 4 and g1.outs >= 1 and is_hand_allowed(boss, "Five of a Kind") then
		local keep_set = {}
		for _, c in ipairs(g1.cards) do keep_set[c.id] = true end
		local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
		local draw_n = boss.fixed_draw or #ids
		local prob = hypergeom_at_least(deck_total, g1.outs, draw_n, 1)
		local power = group_power("Five of a Kind", { g1 })
		if allow_draw(power, prob) and prob >= 0.10 and #ids > 0 then
			candidates[#candidates + 1] = {
				cards = ids,
				target_hand = "Five of a Kind",
				target_label = HAND_LABELS["Five of a Kind"],
				probability = prob,
				outs = g1.outs,
				draw_count = draw_n,
				ev = prob * power - ret_cost * (power * 0.04),
			}
		end
	end

	if g1.count == 3 then
		local keep_set = {}
		for _, c in ipairs(g1.cards) do keep_set[c.id] = true end
		local kicker_outs = 0
		if g2 and g2.count >= 1 then
			keep_set[g2.cards[1].id] = true
			kicker_outs = g2.outs
		end
		local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
		local draw_n = boss.fixed_draw or #ids

		if g1.outs >= 1 and is_hand_allowed(boss, "Four of a Kind") then
			local prob = hypergeom_at_least(deck_total, g1.outs, draw_n, 1)
			local power = group_power("Four of a Kind", { g1 })
			if allow_draw(power, prob) and prob >= 0.10 and #ids > 0 then
				candidates[#candidates + 1] = {
					cards = ids,
					target_hand = "Four of a Kind",
					target_label = HAND_LABELS["Four of a Kind"],
					probability = prob,
					outs = g1.outs,
					draw_count = draw_n,
					ev = prob * power - ret_cost * (power * 0.04),
				}
			end
		end

		if kicker_outs >= 1 and is_hand_allowed(boss, "Full House") then
			local total_outs = g1.outs + kicker_outs
			local prob = hypergeom_at_least(deck_total, total_outs, draw_n, 1)
			local power = group_power("Full House", g2 and { g1, g2 } or { g1 })
			if allow_draw(power, prob) and prob >= 0.18 and #ids > 0 then
				candidates[#candidates + 1] = {
					cards = ids,
					target_hand = "Full House",
					target_label = HAND_LABELS["Full House"],
					probability = prob,
					outs = total_outs,
					draw_count = draw_n,
					ev = prob * power - ret_cost * (power * 0.04),
				}
			end
		end
	end

	if g1.count == 2 and g2 and g2.count == 2 and is_hand_allowed(boss, "Full House") then
		local keep_set = {}
		for _, c in ipairs(g1.cards) do keep_set[c.id] = true end
		for _, c in ipairs(g2.cards) do keep_set[c.id] = true end
		local outs = g1.outs + g2.outs
		local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
		local draw_n = boss.fixed_draw or #ids
		local prob = hypergeom_at_least(deck_total, outs, draw_n, 1)
		local power = group_power("Full House", { g1, g2 })
		if allow_draw(power, prob) and prob >= 0.15 and #ids > 0 then
			candidates[#candidates + 1] = {
				cards = ids,
				target_hand = "Full House",
				target_label = HAND_LABELS["Full House"],
				probability = prob,
				outs = outs,
				draw_count = draw_n,
				ev = prob * power - ret_cost * (power * 0.04),
			}
		end
	end

	if g1.count == 2 and (not g2 or g2.count == 1) then
		local keep_set = {}
		for _, c in ipairs(g1.cards) do keep_set[c.id] = true end
		local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
		local draw_n = boss.fixed_draw or #ids

		if g1.outs >= 1 and is_hand_allowed(boss, "Three of a Kind") then
			local prob = hypergeom_at_least(deck_total, g1.outs, draw_n, 1)
			local power = group_power("Three of a Kind", { g1 })
			if allow_draw(power, prob) and prob >= 0.16 and #ids > 0 then
				candidates[#candidates + 1] = {
					cards = ids,
					target_hand = "Three of a Kind",
					target_label = HAND_LABELS["Three of a Kind"],
					probability = prob,
					outs = g1.outs,
					draw_count = draw_n,
					ev = prob * power - ret_cost * (power * 0.04),
				}
			end
		end
	end

	if g1.count == 1 and is_hand_allowed(boss, "Pair") then
		local keep_set = {}
		keep_set[g1.cards[1].id] = true
		if g2 then keep_set[g2.cards[1].id] = true end
		local outs = g1.outs + (g2 and g2.outs or 0)
		local ids, ret_cost = select_trash_cards(hand, keep_set, max_disc, jflags, round, boss)
		local draw_n = boss.fixed_draw or #ids
		local prob = hypergeom_at_least(deck_total, outs, draw_n, 1)
		local power = group_power("Pair", g2 and { g1, g2 } or { g1 })
		if allow_draw(power, prob) and prob >= 0.25 and #ids > 0 then
			candidates[#candidates + 1] = {
				cards = ids,
				target_hand = "Pair",
				target_label = HAND_LABELS["Pair"],
				probability = prob,
				outs = outs,
				draw_count = draw_n,
				ev = prob * power - ret_cost * (power * 0.04),
			}
		end
	end

	return candidates
end

function M.evaluate(snapshot, result, plan)
	if not MQOL.settings.discard_enabled() then return nil end
	if not snapshot or not plan then return nil end
	if not plan.should_discard and not plan.allow_eco_discard then return nil end

	local hand = snapshot.hand or {}
	local deck = snapshot.deck or {}
	local deck_total = math.max(0, deck.remaining or 0)
	local deck_contents = deck.contents or {}

	if #hand == 0 or deck_total == 0 or (plan.discards_left or 0) <= 0 then
		return nil
	end

	local rules = snapshot.reshuffled or {}
  local flags = (rules.runtime or {}).flags or {}
  local payout = flags.discard_dollars or 0
  local max_disc = math.min(rules.max_discard or 5, deck_total, #hand)
	if max_disc <= 0 then return nil end

	local jflags = inspect_jokers(snapshot.jokers, snapshot.round)
	local round = snapshot.round or {}
	local boss = plan.boss or {}

	-- Priority: guaranteed economy/synergy discards (e.g. Faceless Joker +$5) when safely ahead.
	local eco = eval_economy_discard(hand, jflags, round, plan, max_disc, boss)
	if eco and #eco.cards <= max_disc then
    eco.discard_reward = #eco.cards * payout
    eco.money_gain = (eco.money_gain or 0) + eco.discard_reward
    return eco
	end

	if not plan.should_discard then
		return nil
	end

  if MQOL.snapshot and MQOL.snapshot.entry_views then
    local played,draws=MQOL.snapshot.entry_views(snapshot)
    if played then hand,deck_contents=played,draws end
  end
	local levels = snapshot.levels or {}
	local consumables = snapshot.consumables or {}
	local vouchers = snapshot.vouchers or {}
	local cur_power = current_hand_effective_power(hand, result, levels, jflags, round, boss, consumables, vouchers)

	local all_candidates = {}
	local function add_all(list)
		for _, item in ipairs(list) do
			all_candidates[#all_candidates + 1] = item
		end
	end

	add_all(eval_flush_candidates(hand, deck_contents, deck_total, levels, boss, jflags, round, max_disc, cur_power, consumables, vouchers))
	add_all(eval_straight_candidates(hand, deck_contents, deck_total, levels, boss, jflags, round, max_disc, cur_power, consumables, vouchers))
	add_all(eval_rank_candidates(hand, deck_contents, deck_total, levels, boss, jflags, round, max_disc, cur_power, consumables, vouchers))

	if rules.enabled and rules.max_played_cards and rules.max_played_cards >= 6
      and MQOL.bridge and MQOL.bridge.available() then
    local status, data = MQOL.bridge.score(MQOL.json.encode({snapshot=snapshot,play={hand[1].id},extended_draws=true}))
    if status == 1 and data then
      for _, c in ipairs(MQOL.json.decode(data)) do
        c.ev = c.probability * hand_power(levels, c.target_hand, jflags, consumables, vouchers)
        all_candidates[#all_candidates+1] = c
      end
    end
  end
  for i = #all_candidates, 1, -1 do
    if #all_candidates[i].cards > max_disc then table.remove(all_candidates, i) end
  end
  if #all_candidates == 0 then
		return nil
	end

	local ev_mult = 1.0
	if jflags.green_joker then ev_mult = ev_mult * 0.85 end
	if jflags.banner and (plan.discards_left or 0) > 0 then ev_mult = ev_mult * 0.88 end
	if jflags.mystic_summit and (plan.discards_left or 0) == 1 then ev_mult = ev_mult * 1.12 end
	if jflags.yorick_near then ev_mult = ev_mult * 1.08 end
	if ev_mult ~= 1.0 then
		for _, c in ipairs(all_candidates) do
			c.ev = c.ev * ev_mult
		end
	end

	table.sort(all_candidates, function(a, b)
		if a.ev ~= b.ev then return a.ev > b.ev end
		return a.probability > b.probability
	end)

	local best = all_candidates[1]
	if not best or not best.cards or #best.cards == 0 then
		return nil
	end

	local pct = math.floor(best.probability * 100 + 0.5)
	return {
		cards = best.cards,
    discard_reward = payout * #best.cards,
		target_hand = best.target_hand,
		target_label = best.target_label,
		probability = best.probability,
		outs = best.outs,
		draw_count = best.draw_count,
		confidence = best.confidence,
        winning_combinations = best.winning_combinations,
        reason = best.draw_count==2 and best.winning_combinations and T("discard.pairs", best.target_label, pct, best.winning_combinations)
          or T("discard.seek", best.target_label, pct, best.outs),
	}
end

return M