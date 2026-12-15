-- DEV ONLY. Deterministic in-game regression scenarios for the full PR change set.
-- Values intentionally mirror the Rust regression fixtures where an exact expectation exists.

local function level(chips, mult, l_chips, l_mult)
  return {
    level = 1, chips = chips, mult = mult,
    l_chips = l_chips or 0, l_mult = l_mult or 0,
    played = 0, played_round = 0, visible = true,
  }
end

local function cards_from(fronts)
  local cards = {}
  for _, front in ipairs(fronts) do cards[#cards + 1] = { front = front } end
  return cards
end

local function indices(n)
  local out = {}
  for i = 1, n do out[#out + 1] = i end
  return out
end

return {
  -- All nine Reshuffled poker-hand base values. These are the nine custom hands modeled by
  -- engine/src/hand.rs and exercised by engine/tests/score_base.rs.
  {
    name = "hand_three_pair_base_value", blind = "bl_small", play_limit = 6,
    cards = cards_from({ "S_A", "H_A", "S_K", "H_K", "S_Q", "H_Q" }), play = indices(6),
    levels = { ["Three Pair"] = level(35, 3) },
    expect = { hand = "Three Pair", score = 291, legal = true },
  },
  {
    name = "hand_fuller_house_base_value", blind = "bl_small", play_limit = 6,
    cards = cards_from({ "S_A", "H_A", "D_A", "S_K", "H_K", "D_K" }), play = indices(6),
    levels = { ["Fuller House"] = level(200, 20) },
    expect = { hand = "Fuller House", score = 5260, legal = true },
  },
  {
    name = "hand_fullest_house_base_value", blind = "bl_small", play_limit = 7,
    cards = cards_from({ "S_A", "H_A", "D_A", "C_A", "S_K", "H_K", "D_K" }), play = indices(7),
    levels = { ["Fullest House"] = level(250, 25) },
    expect = { hand = "Fullest House", score = 8100, legal = true },
  },
  {
    name = "hand_six_of_a_kind_base_value", blind = "bl_small", play_limit = 6,
    cards = cards_from({ "S_A", "H_A", "D_A", "C_A", "S_A", "H_A" }), play = indices(6),
    levels = { ["Six of a Kind"] = level(220, 23) },
    expect = { hand = "Six of a Kind", score = 6578, legal = true },
  },
  {
    name = "hand_straighter_base_value", blind = "bl_small", play_limit = 6,
    cards = cards_from({ "S_9", "H_T", "C_J", "D_Q", "H_K", "C_A" }), play = indices(6),
    levels = { ["Straighter"] = level(275, 28) },
    expect = { hand = "Straighter", score = 9380, legal = true },
  },
  {
    name = "hand_seven_of_a_kind_base_value", blind = "bl_small", play_limit = 7,
    cards = cards_from({ "S_A", "H_A", "D_A", "C_A", "S_A", "H_A", "D_A" }), play = indices(7),
    levels = { ["Seven of a Kind"] = level(290, 30) },
    expect = { hand = "Seven of a Kind", score = 11010, legal = true },
  },
  {
    name = "hand_flush_six_base_value", blind = "bl_small", play_limit = 6,
    cards = cards_from({ "S_A", "S_A", "S_A", "S_A", "S_A", "S_A" }), play = indices(6),
    levels = { ["Flush Six"] = level(275, 28) },
    expect = { hand = "Flush Six", score = 9548, legal = true },
  },
  {
    name = "hand_flush_seven_base_value", blind = "bl_small", play_limit = 7,
    cards = cards_from({ "S_A", "S_A", "S_A", "S_A", "S_A", "S_A", "S_A" }), play = indices(7),
    levels = { ["Flush Seven"] = level(350, 35) },
    expect = { hand = "Flush Seven", score = 14945, legal = true },
  },
  {
    name = "hand_straightest_base_value", blind = "bl_small", play_limit = 7,
    cards = cards_from({ "S_8", "H_9", "C_T", "D_J", "H_Q", "C_K", "S_A" }), play = indices(7),
    levels = { ["Straightest"] = level(400, 40) },
    expect = { hand = "Straightest", score = 18720, legal = true },
  },

  -- Reshuffled Wild Card bounds, approximation scope, downstream Bull money, and Vampire order.
  {
    name = "wild_card_scoring_bounds", blind = "bl_small", play_limit = 5,
    flags = { wild_pick = 1 },
    cards = { { front = "S_A", enh = "m_wild" } }, play = { 1 },
    expect = {
      hand = "High Card", legal = true, score = 74.5, approximate_tag = "reshuffled_wild_card",
      has_chance = true, floor_exact = 16, ceiling_exact = 176, money_ceiling_min = 3,
    },
  },
  {
    name = "wild_card_money_bound_reaches_bull", blind = "bl_small", play_limit = 5,
    flags = { wild_pick = 1 },
    cards = { { front = "S_A", enh = "m_wild" } }, play = { 1 },
    jokers = { { key = "j_bull", ab = { extra = 2, mult = 0 } } },
    expect = {
      hand = "High Card", legal = true, score = 153.5, approximate_tag = "reshuffled_wild_card",
      floor_exact = 42, ceiling_exact = 396, money_ceiling_min = 3,
    },
  },
  {
    name = "held_wild_card_is_not_approximate", blind = "bl_small", play_limit = 5,
    flags = { wild_pick = 1 },
    cards = { { front = "S_A" }, { front = "H_K", enh = "m_wild" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 16, no_approximate_tag = "reshuffled_wild_card", has_chance = false },
  },
  {
    name = "unscored_wild_kicker_is_not_approximate", blind = "bl_small", play_limit = 5,
    flags = { wild_pick = 1 },
    cards = { { front = "S_A" }, { front = "H_K", enh = "m_wild" } }, play = { 1, 2 },
    expect = { hand = "High Card", legal = true, score = 16, no_approximate_tag = "reshuffled_wild_card", has_chance = false },
  },
  {
    name = "vampire_strips_wild_before_scoring", blind = "bl_small", play_limit = 5,
    flags = { wild_pick = 1 }, watch_index = 1,
    cards = { { front = "S_A", enh = "m_wild" } }, play = { 1 },
    jokers = { { key = "j_vampire", ab = { extra = 0.1, mult = 5 } } },
    expect = {
      hand = "High Card", legal = true, no_approximate_tag = "reshuffled_wild_card",
      has_chance = false, score = 17.6, after = { center = "c_base" },
    },
  },
  {
    name = "active_gold_sticker_is_approximate", blind = "bl_small", play_limit = 5, prediction_only = true,
    cards = { { front = "S_A" } }, play = { 1 },
    jokers = { { key = "j_joker", stake = "gold", ab = { mult = 4 } } },
    expect = { approximate_tag = "reshuffled_gold_sticker" },
  },
  {
    name = "debuffed_gold_sticker_is_not_approximate", blind = "bl_small", play_limit = 5,
    cards = { { front = "S_A" } }, play = { 1 },
    jokers = { { key = "j_joker", stake = "gold", debuff = true, ab = { mult = 4 } } },
    expect = { no_approximate_tag = "reshuffled_gold_sticker" },
  },
  {
    name = "hidden_gold_sticker_is_not_approximate", blind = "bl_small", play_limit = 5,
    cards = { { front = "S_A" } }, play = { 1 },
    jokers = { { key = "j_joker", stake = "gold", hidden = true, ab = { mult = 4 } } },
    expect = { no_approximate_tag = "reshuffled_gold_sticker" },
  },

  -- Glass destruction payout, Oops! All 6s odds, never-break, secured cards and retrigger-once.
  {
    name = "glass_destroy_reward", blind = "bl_small", play_limit = 5, watch_index = 1,
    flags = { glass_xmult = 2, glass_odds = 1, glass_never_break = false, destroy_dollars = 8 },
    cards = { { front = "S_A", enh = "m_glass" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 32, money_floor = 0, money_ceiling = 0, after = { destroyed = true } },
  },
  {
    name = "glass_destroy_reward_with_oops_all_6s", blind = "bl_small", play_limit = 5, watch_index = 1,
    flags = { glass_xmult = 2, glass_odds = 2, glass_never_break = false, destroy_dollars = 8 },
    cards = { { front = "S_A", enh = "m_glass" } }, play = { 1 },
    jokers = { { key = "j_oops" } },
    expect = { hand = "High Card", legal = true, score = 32, money_floor = 0, money_ceiling = 0, after = { destroyed = true } },
  },
  {
    name = "glass_never_break_blocks_reward", blind = "bl_small", play_limit = 5, watch_index = 1,
    flags = { glass_xmult = 2, glass_odds = 1, glass_never_break = true, destroy_dollars = 8 },
    cards = { { front = "S_A", enh = "m_glass" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 32, money_floor = 0, money_ceiling = 0, after = { destroyed = false } },
  },
  {
    name = "secured_glass_blocks_reward", blind = "bl_small", play_limit = 5, watch_index = 1,
    flags = { glass_xmult = 2, glass_odds = 1, glass_never_break = false, destroy_dollars = 8 },
    secured_card_indices = { 1 },
    cards = { { front = "S_A", enh = "m_glass" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 32, money_floor = 0, money_ceiling = 0, secured = true, after = { destroyed = false } },
  },
  {
    name = "glass_reward_only_once_with_retriggers", blind = "bl_small", play_limit = 5, watch_index = 1,
    flags = { glass_xmult = 2, glass_odds = 1, glass_never_break = false, destroy_dollars = 8, retrigger_glass = true },
    cards = { { front = "S_A", enh = "m_glass", seal = "Red" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 304, money_floor = 0, money_ceiling = 0, after = { destroyed = true } },
  },

  -- Second-pass controls: distinguish ordinary Polychrome from the exponent upgrade.
  {
    name = "polychrome_playing_card_baseline", blind = "bl_small", play_limit = 5,
    cards = { { front = "S_A", enh = "m_mult", ed = "e_polychrome" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 120 },
  },
  {
    name = "polychrome_joker_baseline", blind = "bl_small", play_limit = 5,
    cards = { { front = "S_A" } }, play = { 1 },
    jokers = { { key = "j_joker", ed = "e_polychrome", ab = { mult = 4 } } },
    expect = { hand = "High Card", legal = true, score = 120 },
  },
  {
    name = "polychrome_joker_exponent", blind = "bl_small", play_limit = 5,
    flags = { edition_poly_emult = 2 },
    cards = { { front = "S_A" } }, play = { 1 },
    jokers = { { key = "j_joker", ed = "e_polychrome", ab = { mult = 4 } } },
    expect = {
      hand = "High Card", legal = true, score = 120,
      floor_min = 120, ceiling_min = 400, has_chance = true,
      approximate_tag = "reshuffled_polychrome_runtime_mult",
    },
  },
  {
    name = "midas_mask_transforms_undebuffed_king", blind = "bl_small", play_limit = 5, watch_index = 1,
    cards = { { front = "H_K" } }, play = { 1 },
    jokers = { { key = "j_midas_mask" } },
    expect = { legal = true, after = { center = "m_gold", debuff = false } },
  },

  -- The remaining modeled Reshuffled enhancement, edition, deck-base and sticker paths.
  {
    name = "reshuffled_bonus_card_multiplier", blind = "bl_small", play_limit = 5,
    flags = { bonus_card = 2 },
    cards = { { front = "S_A", enh = "m_bonus" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 76 },
  },
  {
    name = "reshuffled_mult_card_multiplier", blind = "bl_small", play_limit = 5,
    flags = { mult_card = 2 },
    cards = { { front = "S_A", enh = "m_mult" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 144 },
  },
  {
    name = "reshuffled_foil_xchips", blind = "bl_small", play_limit = 5,
    flags = { edition_foil_xchips = 2 },
    cards = { { front = "S_A", ed = "e_foil" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 32 },
  },
  {
    name = "reshuffled_holo_xmult", blind = "bl_small", play_limit = 5,
    flags = { edition_holo_xmult = 2 },
    cards = { { front = "S_A", ed = "e_holo" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 32 },
  },
  {
    name = "reshuffled_polychrome_emult", blind = "bl_small", play_limit = 5,
    flags = { edition_poly_emult = 2 },
    cards = { { front = "S_A", enh = "m_mult", ed = "e_polychrome" } }, play = { 1 },
    expect = {
      hand = "High Card", legal = true, score = 120,
      floor_min = 120, ceiling_min = 400, has_chance = true,
      approximate_tag = "reshuffled_polychrome_runtime_mult",
    },
  },
  {
    name = "reshuffled_base_deck_halves_chips", blind = "bl_small", play_limit = 5,
    halve_base_chips = true,
    cards = cards_from({ "S_A", "H_A" }), play = { 1, 2 },
    expect = { hand = "Pair", legal = true, score = 54 },
  },
  {
    name = "reshuffled_white_sticker_applies_to_joker", blind = "bl_small", play_limit = 5,
    cards = { { front = "S_A" } }, play = { 1 },
    jokers = { { key = "j_joker", stake = "white", ab = { mult = 0 } } },
    expect = { hand = "High Card", legal = true, score = 21 },
  },
  {
    name = "reshuffled_stone_permanent_xchips_stack", blind = "bl_small", play_limit = 5,
    cards = { { front = "S_A", enh = "m_stone", perma_x_chips = 0.5 } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 15 },
  },
  {
    name = "reshuffled_stone_joker_multiplies_chips", blind = "bl_small", play_limit = 5,
    cards = { { front = "S_A", enh = "m_stone" } }, play = { 1 },
    jokers = { { key = "j_stone", ab = { extra = 0.1, stone_tally = 10 } } },
    expect = { hand = "High Card", legal = true, score = 20 },
  },

  -- Reshuffled Steel held-card multiplier and blind immunity.
  {
    name = "steel_custom_held_xmult", blind = "bl_small", play_limit = 5,
    flags = { steel_xmult = 2, steel_when_played = false, steel_no_debuff = false },
    cards = { { front = "S_A" }, { front = "H_K", enh = "m_steel" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 32 },
  },
  {
    name = "steel_custom_xmult_when_played", blind = "bl_small", play_limit = 5,
    flags = { steel_xmult = 2, steel_when_played = true },
    cards = { { front = "S_A", enh = "m_steel" } }, play = { 1 },
    expect = { hand = "High Card", legal = true, score = 32 },
  },
  {
    name = "steel_no_debuff_blocks_plant_reapplication", blind = "bl_plant", play_limit = 5, watch_index = 1,
    flags = { steel_xmult = 1.5, steel_no_debuff = true },
    cards = { { front = "H_K", enh = "m_steel" } }, play = { 1 },
    force_blind_redebuff_indices = { 1 },
    expect = { legal = true, score = 15, redebuff_stays_steel_safe = true, after = { debuff = false } },
  },

  -- Reshuffled Psychic requires exactly five, unlike Vanilla's lower-bound-only rule.
  {
    name = "psychic_rejects_four_cards", blind = "bl_psychic", play_limit = 6,
    cards = cards_from({ "S_A", "H_A", "D_2", "C_3", "S_7", "H_8" }), play = { 1, 2, 3, 4 },
    expect = { legal = false, score = 0 },
  },
  {
    name = "psychic_allows_exactly_five_cards", blind = "bl_psychic", play_limit = 6,
    cards = cards_from({ "S_A", "H_A", "D_2", "C_3", "S_7", "H_8" }), play = { 1, 2, 3, 4, 5 },
    expect = { legal = true },
  },
  {
    name = "psychic_rejects_six_cards_in_reshuffled", blind = "bl_psychic", play_limit = 6,
    cards = cards_from({ "S_A", "H_A", "D_2", "C_3", "S_7", "H_8" }), play = { 1, 2, 3, 4, 5, 6 },
    expect = { legal = false, score = 0 },
  },

  -- Exercise the other active-blind rules captured in snapshots and reapplied after set_ability.
  {
    name = "goad_debuff_blocks_vampire", blind = "bl_goad", play_limit = 5,
    watch_index = 1,
    cards = { { front = "S_A", enh = "m_bonus", debuff = true } }, play = { 1 },
    jokers = { { key = "j_vampire", ab = { extra = 0.1, mult = 5 } } },
    expect = { legal = true, score = 5, after = { debuff = true, center = "m_bonus" }, snapshot_suit_metadata = true },
  },
  {
    name = "pillar_debuff_blocks_vampire", blind = "bl_pillar", play_limit = 5,
    watch_index = 1,
    cards = { { front = "S_A", enh = "m_bonus", debuff = true, played_this_ante = true } }, play = { 1 },
    jokers = { { key = "j_vampire", ab = { extra = 0.1, mult = 5 } } },
    expect = { legal = true, score = 5, after = { debuff = true, center = "m_bonus" }, snapshot_pillar_metadata = true },
  },
  {
    name = "final_leaf_debuff_blocks_vampire", blind = "bl_final_leaf", play_limit = 5,
    watch_index = 1,
    cards = { { front = "H_A", enh = "m_bonus", debuff = true } }, play = { 1 },
    jokers = { { key = "j_vampire", ab = { extra = 0.1, mult = 5 } } },
    expect = { legal = true, score = 5, after = { debuff = true, center = "m_bonus" } },
  },
  -- Re-apply card-specific blind debuffs after transformations.
  {
    name = "vampire_strips_stone_king_then_plant_redebuffs", blind = "bl_plant", play_limit = 5,
    watch_index = 1,
    cards = { { front = "D_K", enh = "m_stone", debuff = false } }, play = { 1 },
    jokers = { { key = "j_vampire", ab = { extra = 0.1, mult = 5 } } },
    expect = { legal = true, score = 5.5, after = { debuff = true, center = "c_base" } },
  },
  {
    name = "plant_debuff_blocks_midas_mask", blind = "bl_plant", play_limit = 5,
    watch_index = 1,
    cards = { { front = "H_K", debuff = true, played_this_ante = true } }, play = { 1 },
    jokers = { { key = "j_midas_mask" } },
    expect = { legal = true, score = 5, after = { debuff = true, center = "c_base" }, snapshot_face_metadata = true },
  },

  -- Exercise the real live recommendation path: 6/7-card search, unique runtime IDs, and
  -- approximation tags scoped to the best play rather than every card in the hand.
  {
    name = "search_selects_six_card_straighter", blind = "bl_small", play_limit = 6, search = true,
    cards = cards_from({ "S_9", "H_T", "C_J", "D_Q", "H_K", "C_A" }),
    levels = { ["Straighter"] = level(275, 28, 48, 5) },
    expect = { best_hand = "Straighter", best_count = 6, best_score = 9380, hand = "Straighter", score = 9380, legal = true },
  },
  {
    name = "search_selects_seven_card_straightest", blind = "bl_small", play_limit = 7, search = true,
    cards = cards_from({ "S_8", "H_9", "C_T", "D_J", "H_Q", "C_K", "S_A" }),
    levels = {
      ["Straighter"] = level(275, 28, 48, 5),
      ["Straightest"] = level(400, 40, 85, 7),
    },
    expect = { best_hand = "Straightest", best_count = 7, best_score = 18720, hand = "Straightest", score = 18720, legal = true },
  },
  {
    name = "search_resolves_duplicate_sort_ids_by_runtime_id", blind = "bl_small", play_limit = 5, search = true, require_sort_collision = true,
    cards = {
      { front = "S_A", legacy_sort_id = 77 },
      { front = "H_A", legacy_sort_id = 77 },
      { front = "D_K" },
    },
    expect = { best_hand = "Pair", best_count = 2, best_score = 64, hand = "Pair", score = 64, legal = true, selected_ids_unique = true },
  },
  {
    name = "search_wild_king_beats_level_one_pair", blind = "bl_small", play_limit = 5, search = true,
    flags = { wild_pick = 1 },
    cards = { { front = "S_A" }, { front = "H_A" }, { front = "C_K", enh = "m_wild" } },
    expect = { best_hand = "High Card", best_count = 1, best_score = 70.625, approximate_tag = "reshuffled_wild_card", hand = "High Card", score = 70.625, legal = true },
  },
}
