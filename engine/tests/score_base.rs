mod common;
use common::{score, snap, snap_json, to_snapshot};
use serde_json::json;

fn close(a: f64, b: f64) {
    assert!((a - b).abs() < 1e-9, "{a} != {b}");
}

fn exact(v: &serde_json::Value, play: &[usize], want: f64) {
    let r = score(&to_snapshot(v), play);
    close(r.floor, want);
    close(r.expected, want);
    close(r.ceiling, want);
    assert!(!r.has_chance);
}

fn reshuffled_hand_exact(
    codes: &str,
    hand_name: &str,
    max_played_cards: usize,
    base_chips: f64,
    base_mult: f64,
    played_card_chips: f64,
    expected_score: f64,
) {
    let mut v = snap_json(codes);
    v["reshuffled"] = json!({
        "enabled": true,
        "max_played_cards": max_played_cards
    });
    v["levels"][hand_name] = json!({
        "level": 1,
        "chips": base_chips,
        "mult": base_mult,
        "l_chips": 0,
        "l_mult": 0,
        "played": 0,
        "played_round": 0,
        "visible": true
    });

    let snapshot = to_snapshot(&v);
    let play: Vec<usize> = (0..snapshot.hand.len()).collect();
    let r = score(&snapshot, &play);

    assert_eq!(r.hand, hand_name);
    assert_eq!(r.scored.len(), snapshot.hand.len());
    assert_eq!(r.scored, snapshot.hand.iter().map(|c| c.id).collect::<Vec<_>>());
    close(r.floor, expected_score);
    close(r.expected, expected_score);
    close(r.ceiling, expected_score);
    assert!(!r.has_chance);
    assert!(r.approximate.is_empty());
    close(expected_score, (base_chips + played_card_chips) * base_mult);
}

#[test]
fn pair_of_aces_level_1() {
    let r = score(&snap("AS AH KD"), &[0, 1]);
    assert_eq!(r.hand, "Pair");
    assert_eq!(r.scored, vec![1, 2]);
    assert!(r.legal);
    close(r.expected, 64.0);
}

#[test]
fn unscored_kicker_adds_nothing() {
    close(score(&snap("AS AH KD"), &[0, 1, 2]).expected, 64.0);
}

#[test]
fn high_card_lucky_range() {
    let mut v = snap_json("AS");
    v["hand"][0]["enh"] = json!("m_lucky");
    let r = score(&to_snapshot(&v), &[0]);
    close(r.floor, 16.0);
    close(r.expected, 80.0);
    close(r.ceiling, 336.0);
    assert!(r.has_chance);
}

#[test]
fn bonus_and_mult_enhancements() {
    let mut v = snap_json("AS");
    v["hand"][0]["enh"] = json!("m_bonus");
    exact(&v, &[0], 46.0);
    v["hand"][0]["enh"] = json!("m_mult");
    exact(&v, &[0], 80.0);
}

#[test]
fn stone_card_gives_50_and_no_rank_chips() {
    let mut v = snap_json("AS");
    v["hand"][0]["enh"] = json!("m_stone");
    exact(&v, &[0], 55.0);
}

#[test]
fn glass_card_x2() {
    let mut v = snap_json("AS");
    v["hand"][0]["enh"] = json!("m_glass");
    exact(&v, &[0], 32.0);
}

#[test]
fn red_seal_retriggers() {
    let mut v = snap_json("AS");
    v["hand"][0]["seal"] = json!("Red");
    exact(&v, &[0], 27.0);
}

#[test]
fn foil_adds_50_chips() {
    let mut v = snap_json("AS");
    v["hand"][0]["ed"] = json!("e_foil");
    exact(&v, &[0], 66.0);
}

#[test]
fn holo_adds_10_mult() {
    let mut v = snap_json("AS");
    v["hand"][0]["ed"] = json!("e_holo");
    exact(&v, &[0], 176.0);
}

#[test]
fn reshuffled_playing_polychrome_exponent_is_approximate_when_mult_differs() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {"edition_poly_emult": 2.0}
    });
    v["hand"][0]["enh"] = json!("m_mult");
    v["hand"][0]["ed"] = json!("e_polychrome");
    let r = score(&to_snapshot(&v), &[0]);
    close(r.floor, 120.0);
    close(r.expected, 120.0);
    close(r.ceiling, 400.0);
    assert!(r.has_chance);
    assert!(r.approximate.contains(&"reshuffled_polychrome_runtime_mult".to_string()));
}

#[test]
fn reshuffled_joker_polychrome_exponent_is_approximate_when_mult_differs() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {"edition_poly_emult": 2.0}
    });
    v["jokers"] = json!([{
        "id": 100, "key": "j_joker", "rarity": 1, "sell": 2,
        "ab": {"mult": 4}, "ed": "e_polychrome"
    }]);
    let r = score(&to_snapshot(&v), &[0]);
    close(r.floor, 120.0);
    close(r.expected, 120.0);
    close(r.ceiling, 400.0);
    assert!(r.has_chance);
    assert!(r.approximate.contains(&"reshuffled_polychrome_runtime_mult".to_string()));
}

#[test]
fn reshuffled_polychrome_exponent_only_marks_scored_editions_approximate() {
    let mut v = snap_json("AS KH");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {"edition_poly_emult": 2.0}
    });
    v["hand"][1]["ed"] = json!("e_polychrome");
    let r = score(&to_snapshot(&v), &[0]);
    close(r.expected, 16.0);
    assert!(!r.has_chance);
    assert!(!r.approximate.contains(&"reshuffled_polychrome_runtime_mult".to_string()));
}

#[test]
fn extra_enhancement_is_not_reported_as_exact() {
    let mut v = snap_json("AS");
    v["hand"][0]["extra_enhancement"] = json!(true);
    let r = score(&to_snapshot(&v), &[0]);
    assert!(r.approximate.contains(&"reshuffled_extra_enhancement".to_string()));
}

#[test]
fn infected_border_with_dissolve_reward_marks_money_approximate() {
    let mut v = snap_json("AS KH");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {"destroy_dollars": 8.0}
    });
    v["hand"][0]["border"] = json!("brs_infected");
    let scored = score(&to_snapshot(&v), &[0]);
    assert!(scored.approximate.contains(&"reshuffled_infected_dissolve_money".to_string()));
    // An infected card may dissolve only after scoring, not as an automatic
    // unconditional play payout.
    close(scored.money_expected, 0.0);

    let held = score(&to_snapshot(&v), &[1]);
    assert!(!held.approximate.contains(&"reshuffled_infected_dissolve_money".to_string()));
}

#[test]
fn infected_border_without_destroy_reward_does_not_affect_scoring_exactness() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true});
    v["hand"][0]["border"] = json!("brs_infected");
    let r = score(&to_snapshot(&v), &[0]);
    assert!(!r.approximate.contains(&"reshuffled_infected_dissolve_money".to_string()));
    close(r.expected, 16.0);
}

#[test]
fn polychrome_x1_5() {
    let mut v = snap_json("AS");
    v["hand"][0]["ed"] = json!("e_polychrome");
    exact(&v, &[0], 24.0);
}

#[test]
fn perma_bonus_adds_chips() {
    let mut v = snap_json("AS");
    v["hand"][0]["perma"] = json!({"bonus": 5});
    exact(&v, &[0], 21.0);
}

#[test]
fn flint_halves_base() {
    let mut v = snap_json("AS AH");
    v["blind"]["key"] = json!("bl_flint");
    exact(&v, &[0, 1], 27.0);
}

#[test]
fn flint_disabled_is_normal() {
    let mut v = snap_json("AS AH");
    v["blind"]["key"] = json!("bl_flint");
    v["blind"]["disabled"] = json!(true);
    exact(&v, &[0, 1], 64.0);
}

#[test]
fn plasma_balances() {
    let mut v = snap_json("AS AH");
    v["deck"]["back"] = json!("b_plasma");
    exact(&v, &[0, 1], 289.0);
}

#[test]
fn psychic_illegal_under_5() {
    let mut v = snap_json("AS");
    v["blind"]["key"] = json!("bl_psychic");
    let r = score(&to_snapshot(&v), &[0]);
    assert!(!r.legal);
    close(r.floor, 0.0);
    close(r.expected, 0.0);
    close(r.ceiling, 0.0);
}

#[test]
fn psychic_allows_5_cards() {
    let mut v = snap_json("AS AH 2D 3D 7C");
    v["blind"]["key"] = json!("bl_psychic");
    assert!(score(&to_snapshot(&v), &[0, 1, 2, 3, 4]).legal);
}

#[test]
fn psychic_vanilla_keeps_at_least_five_card_rule() {
    let mut v = snap_json("AS AH 2D 3D 7C 8C");
    v["blind"]["key"] = json!("bl_psychic");

    // Without Reshuffled, vanilla's h_size_ge rule has no upper bound.
    assert!(score(&to_snapshot(&v), &[0, 1, 2, 3, 4, 5]).legal);
}

#[test]
fn psychic_reshuffled_requires_exactly_five_cards() {
    let mut v = snap_json("AS AH 2D 3D 7C 8C");
    v["blind"]["key"] = json!("bl_psychic");
    v["reshuffled"] = json!({
        "enabled": true,
        "max_played_cards": 6
    });

    let snapshot = to_snapshot(&v);
    assert!(!score(&snapshot, &[0, 1, 2, 3]).legal);
    assert!(score(&snapshot, &[0, 1, 2, 3, 4]).legal);
    assert!(!score(&snapshot, &[0, 1, 2, 3, 4, 5]).legal);
}

#[test]
fn eye_rejects_repeat_hand() {
    let mut v = snap_json("AS AH");
    v["blind"]["key"] = json!("bl_eye");
    v["levels"]["Pair"]["played_round"] = json!(1);
    assert!(!score(&to_snapshot(&v), &[0, 1]).legal);
    v["levels"]["Pair"]["played_round"] = json!(0);
    assert!(score(&to_snapshot(&v), &[0, 1]).legal);
}

#[test]
fn mouth_rejects_other_hand() {
    let mut v = snap_json("AS AH");
    v["blind"]["key"] = json!("bl_mouth");
    v["levels"]["Flush"]["played_round"] = json!(1);
    assert!(!score(&to_snapshot(&v), &[0, 1]).legal);
    v["levels"]["Flush"]["played_round"] = json!(0);
    v["levels"]["Pair"]["played_round"] = json!(1);
    assert!(score(&to_snapshot(&v), &[0, 1]).legal);
}

#[test]
fn arm_lowers_level_first() {
    let mut v = snap_json("AS AH");
    v["blind"]["key"] = json!("bl_arm");
    v["levels"]["Pair"] = json!({"level":2,"chips":25,"mult":3,"l_chips":15,"l_mult":1});
    exact(&v, &[0, 1], 64.0);
}

#[test]
fn arm_keeps_level_1() {
    let mut v = snap_json("AS AH");
    v["blind"]["key"] = json!("bl_arm");
    exact(&v, &[0, 1], 64.0);
}

#[test]
fn debuffed_card_adds_nothing() {
    let mut v = snap_json("AS");
    v["hand"][0]["debuff"] = json!(true);
    exact(&v, &[0], 5.0);
}

#[test]
fn steel_held_x1_5() {
    let mut v = snap_json("AS KH");
    v["hand"][1]["enh"] = json!("m_steel");
    exact(&v, &[0], 24.0);
}

#[test]
fn red_seal_retriggers_held_steel() {
    let mut v = snap_json("AS KH");
    v["hand"][1]["enh"] = json!("m_steel");
    v["hand"][1]["seal"] = json!("Red");
    exact(&v, &[0], 36.0);
}

#[test]
fn debuffed_held_steel_does_nothing() {
    let mut v = snap_json("AS KH");
    v["hand"][1]["enh"] = json!("m_steel");
    v["hand"][1]["debuff"] = json!(true);
    exact(&v, &[0], 16.0);
}

#[test]
fn blue_seal_gold_no_score_effect() {
    let mut v = snap_json("AS");
    v["hand"][0]["seal"] = json!("Blue");
    exact(&v, &[0], 16.0);
    v["hand"][0]["seal"] = json!("Gold");
    exact(&v, &[0], 16.0);
}

#[test]
fn observatory_x1_5_for_matching_planet() {
    let mut v = snap_json("AS");
    v["vouchers"] = json!(["v_observatory"]);
    v["consumables"] = json!([{"key": "c_pluto"}]);
    exact(&v, &[0], 24.0);
    v["consumables"] = json!([{"key": "c_mercury"}]);
    exact(&v, &[0], 16.0);
}

#[test]
fn infinite_score_serializes_naneinf() {
    let mut v = snap_json("AS");
    v["levels"]["High Card"]["chips"] = json!(1e308);
    v["levels"]["High Card"]["mult"] = json!(1e308);
    let r = score(&to_snapshot(&v), &[0]);
    assert!(r.expected.is_infinite());
    let out = r.to_json();
    assert_eq!(out["expected"], json!("naneinf"));
}

#[test]
fn nan_serializes_naneinf() {
    assert_eq!(mortemqol_engine::score::to_json_number(f64::NAN), json!("naneinf"));
    assert_eq!(mortemqol_engine::score::to_json_number(2.5), json!(2.5));
}

#[test]
fn hidden_held_card_flags_approximate() {
    let mut v = snap_json("AS KH");
    v["hand"][1] = json!({"id": 2, "hidden": true});
    let r = score(&to_snapshot(&v), &[0]);
    assert!(r.approximate.contains(&"hidden_card".to_string()));
    close(r.expected, 16.0);
}

#[test]
fn lobby_flag_approximate() {
    let mut v = snap_json("AS");
    v["lobby"] = json!(true);
    assert!(score(&to_snapshot(&v), &[0]).approximate.contains(&"lobby".to_string()));
}

#[test]
fn hook_flag_approximate() {
    let mut v = snap_json("AS");
    v["blind"]["key"] = json!("bl_hook");
    assert!(score(&to_snapshot(&v), &[0]).approximate.contains(&"hook".to_string()));
}

#[test]
fn unknown_enhancement_flags_approximate() {
    let mut v = snap_json("AS");
    v["hand"][0]["enh"] = json!("m_modded");
    let r = score(&to_snapshot(&v), &[0]);
    assert!(r.approximate.contains(&"unknown_enhancement:m_modded".to_string()));
    close(r.expected, 16.0);
}

#[test]
fn unknown_edition_and_seal_flag_approximate() {
    let mut v = snap_json("AS");
    v["hand"][0]["ed"] = json!("e_modded");
    v["hand"][0]["seal"] = json!("Modded");
    let r = score(&to_snapshot(&v), &[0]);
    assert!(r.approximate.contains(&"unknown_edition:e_modded".to_string()));
    assert!(r.approximate.contains(&"unknown_seal:Modded".to_string()));
}

#[test]
fn clean_snapshot_is_not_approximate() {
    assert!(score(&snap("AS AH"), &[0, 1]).approximate.is_empty());
}

#[test]
fn ffi_score_round_trip() {
    let v = json!({"snapshot": snap_json("AS AH KD"), "play": [1, 2]});
    let result = mortemqol_engine::score::score_request(v.to_string().as_bytes()).unwrap();
    let out: serde_json::Value = serde_json::from_slice(&result).unwrap();
    assert_eq!(out["hand"], json!("Pair"));
    assert_eq!(out["expected"], json!(64.0));
    assert_eq!(out["scored"], json!([1, 2]));
}

#[test]
fn ffi_score_unknown_card_id_is_error() {
    let v = json!({"snapshot": snap_json("AS"), "play": [99]});
    assert!(mortemqol_engine::score::score_request(v.to_string().as_bytes()).is_err());
}

#[test]
fn reshuffled_wild_card_has_conservative_score_and_money_bounds() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true, "effects": {"wild_pick": 1}});
    v["hand"][0]["enh"] = json!("m_wild");
    let r = score(&to_snapshot(&v), &[0]);

    // Four mutually exclusive results for one pick.
    close(r.floor, 16.0);
    close(r.ceiling, 176.0);
    close(r.expected, (176.0 + 40.0 + 66.0 + 16.0) / 4.0);
    close(r.money_expected, 0.75);
    close(r.money_floor, 0.0);
    close(r.money_ceiling, 3.0);
    assert!(r.has_chance);
    assert!(r.approximate.contains(&"reshuffled_wild_card".to_string()));
}

#[test]
fn vanilla_wild_card_keeps_vanilla_scoring() {
    let mut v = snap_json("AS");
    v["hand"][0]["enh"] = json!("m_wild");
    exact(&v, &[0], 16.0);
}

#[test]
fn reshuffled_held_wild_card_does_not_mark_play_approximate() {
    let mut v = snap_json("AS KH");
    v["reshuffled"] = json!({"enabled": true});
    v["hand"][1]["enh"] = json!("m_wild");
    let r = score(&to_snapshot(&v), &[0]);

    assert!(!r.approximate.contains(&"reshuffled_wild_card".to_string()));
    assert!(!r.has_chance);
    close(r.floor, 16.0);
    close(r.expected, 16.0);
    close(r.ceiling, 16.0);
}

#[test]
fn reshuffled_unscored_wild_kicker_does_not_mark_play_approximate() {
    let mut v = snap_json("AS KH");
    v["reshuffled"] = json!({"enabled": true});
    v["hand"][1]["enh"] = json!("m_wild");
    let r = score(&to_snapshot(&v), &[0, 1]);

    // The Ace is the High Card; the King kicker does not enter the scoring subset.
    assert!(!r.approximate.contains(&"reshuffled_wild_card".to_string()));
    assert!(!r.has_chance);
    close(r.floor, 16.0);
    close(r.expected, 16.0);
    close(r.ceiling, 16.0);
}

#[test]
fn debuffed_gold_sticker_joker_does_not_mark_play_approximate() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true});
    v["jokers"] = json!([{
        "id": 100, "key": "j_joker", "rarity": 1, "sell": 2,
        "ab": {"mult": 4}, "stake": "gold", "debuff": true
    }]);
    let r = score(&to_snapshot(&v), &[0]);

    assert!(!r.approximate.contains(&"reshuffled_gold_sticker".to_string()));
}

#[test]
fn vampire_reapplies_plant_face_debuff_after_stripping_stone_card() {
    let mut v = snap_json("KD JC 5H 3H 2D");
    v["reshuffled"] = json!({"enabled": true});
    v["blind"] = json!({
        "key": "bl_plant",
        "disabled": false,
        "target": 1e300,
        "debuff": {"is_face": "face"}
    });
    v["hand"][0]["enh"] = json!("m_stone");
    v["hand"][0]["value"] = json!("King");
    v["hand"][0]["nominal"] = json!(10);
    v["hand"][1]["debuff"] = json!(true);
    v["hand"][1]["value"] = json!("Jack");
    v["hand"][1]["nominal"] = json!(10);
    v["jokers"] = json!([
        {"id": 100, "key": "j_vampire", "rarity": 2, "ab": {"extra": 0.1, "x_mult": 1}},
        {"id": 101, "key": "j_photograph", "rarity": 1, "ed": "e_holo", "ab": {"extra": 2}},
        {"id": 102, "key": "j_matador", "rarity": 2, "ab": {"extra": 8, "mult": 1}},
        {"id": 103, "key": "j_fibonacci", "rarity": 2, "ab": {"extra": 8, "mult": 10}},
        {"id": 104, "key": "j_green_joker", "rarity": 1, "ab": {"extra": {"hand_add": 1, "discard_sub": 1}, "mult": 0}}
    ]);

    let r = score(&to_snapshot(&v), &[0, 1, 2, 3, 4]);
    assert_eq!(r.hand, "High Card");
    assert_eq!(r.scored, vec![1, 2]);
    close(r.floor, 60.5);
    close(r.expected, 60.5);
    close(r.ceiling, 60.5);
    close(r.money_floor, 8.0);
    close(r.money_expected, 8.0);
    close(r.money_ceiling, 8.0);
    assert!(!r.has_chance);
}

#[test]
fn vampire_stripping_reshuffled_wild_avoids_false_approximation() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true, "effects": {"wild_pick": 1}});
    v["hand"][0]["enh"] = json!("m_wild");
    v["jokers"] = json!([{
        "id": 100, "key": "j_vampire", "rarity": 3, "sell": 4,
        "ab": {"extra": 0.1}
    }]);
    let r = score(&to_snapshot(&v), &[0]);

    // Vampire strips the played enhancement in context.before, before Wild Card
    // can return its random scoring bonus.
    assert!(!r.approximate.contains(&"reshuffled_wild_card".to_string()));
    assert!(!r.has_chance);
    close(r.floor, 17.6);
    close(r.expected, 17.6);
    close(r.ceiling, 17.6);
}

#[test]
fn reshuffled_wild_cash_settles_after_bull() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true, "effects": {"wild_pick": 1}});
    v["hand"][0]["enh"] = json!("m_wild");
    v["jokers"] = json!([{
        "id": 100, "key": "j_bull", "rarity": 2, "sell": 2,
        "ab": {"extra": 2}
    }]);
    let r = score(&to_snapshot(&v), &[0]);

    // Baseline Bull uses $4: 5 base + 11 rank + 8 Bull chips = 24.
    // The cash branch settles after Bull has read its balance.
    close(r.floor, 24.0);
    close(r.ceiling, 264.0);
    close(r.expected, (264.0 + 60.0 + 74.0 + 24.0) / 4.0);
    assert!(r.wild_outcomes.iter().any(|v| v.money == 3.0 && v.score == 24.0));
    close(r.money_floor, 0.0);
    close(r.money_ceiling, 3.0);
    assert!(r.has_chance);
}

#[test]
fn reshuffled_three_pair_uses_its_base_values() {
    reshuffled_hand_exact("AS AH KS KH QS QH", "Three Pair", 6, 35.0, 3.0, 62.0, 291.0);
}

#[test]
fn reshuffled_fuller_house_uses_its_base_values() {
    reshuffled_hand_exact("AS AH AD KS KH KD", "Fuller House", 6, 200.0, 20.0, 63.0, 5260.0);
}

#[test]
fn reshuffled_fullest_house_uses_its_base_values() {
    reshuffled_hand_exact("AS AH AD AC KS KH KD", "Fullest House", 7, 250.0, 25.0, 74.0, 8100.0);
}

#[test]
fn reshuffled_six_of_a_kind_uses_its_base_values() {
    reshuffled_hand_exact("AS AH AD AC AS AH", "Six of a Kind", 6, 220.0, 23.0, 66.0, 6578.0);
}

#[test]
fn reshuffled_straighter_uses_its_base_values() {
    reshuffled_hand_exact("9S 10H JC QD KH AC", "Straighter", 6, 275.0, 28.0, 60.0, 9380.0);
}

#[test]
fn reshuffled_seven_of_a_kind_uses_its_base_values() {
    reshuffled_hand_exact("AS AH AD AC AS AH AD", "Seven of a Kind", 7, 290.0, 30.0, 77.0, 11010.0);
}

#[test]
fn reshuffled_flush_six_uses_its_base_values() {
    reshuffled_hand_exact("AS AS AS AS AS AS", "Flush Six", 6, 275.0, 28.0, 66.0, 9548.0);
}

#[test]
fn reshuffled_flush_seven_uses_its_base_values() {
    reshuffled_hand_exact("AS AS AS AS AS AS AS", "Flush Seven", 7, 350.0, 35.0, 77.0, 14945.0);
}

#[test]
fn reshuffled_straightest_uses_its_base_values() {
    reshuffled_hand_exact("8S 9H 10C JD QH KC AS", "Straightest", 7, 400.0, 40.0, 68.0, 18720.0);
}

#[test]
fn reshuffled_stone_card_uses_x_chips_instead_of_vanilla_flat_chips() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true});
    v["hand"][0]["enh"] = json!("m_stone");
    exact(&v, &[0], 10.0);
}

#[test]
fn reshuffled_stone_joker_multiplies_chips() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true});
    v["hand"][0]["enh"] = json!("m_stone");
    v["jokers"] = json!([{
        "id": 100, "key": "j_stone", "rarity": 1, "sell": 2,
        "ab": {"extra": 0.1, "stone_tally": 10}
    }]);
    exact(&v, &[0], 20.0);
}

#[test]
fn reshuffled_steel_xmult_can_differ_from_vanilla() {
    let mut v = snap_json("AS KH");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {"steel_xmult": 2.0}
    });
    v["hand"][1]["enh"] = json!("m_steel");
    exact(&v, &[0], 32.0);
}

#[test]
fn reshuffled_foil_can_multiply_chips() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {"edition_foil_xchips": 2.0}
    });
    v["hand"][0]["ed"] = json!("e_foil");
    exact(&v, &[0], 32.0);
}

#[test]
fn reshuffled_base_deck_modifiers_change_only_the_base_hand_values() {
    let mut v = snap_json("AS AH");
    v["reshuffled"] = json!({
        "enabled": true,
        "halve_base_chips": true
    });
    exact(&v, &[0, 1], 54.0);
}

#[test]
fn reshuffled_scoring_stickers_apply_to_jokers() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true});
    v["jokers"] = json!([{
        "id": 100, "key": "j_joker", "rarity": 1, "sell": 2,
        "ab": {"mult": 0}, "stake": "white"
    }]);
    exact(&v, &[0], 21.0);
}

#[test]
fn reshuffled_stone_permanent_x_chips_stack_multiplicatively() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled": true});
    v["hand"][0]["enh"] = json!("m_stone");
    v["hand"][0]["perma"] = json!({"x_chips": 0.5});
    exact(&v, &[0], 15.0);
}

#[test]
fn reshuffled_glass_shatter_does_not_pay_dissolve_reward() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {
            "glass_xmult": 2.0,
            "glass_odds": 4.0,
            "destroy_dollars": 8.0
        }
    });
    v["hand"][0]["enh"] = json!("m_glass");

    let r = score(&to_snapshot(&v), &[0]);
    close(r.floor, 32.0);
    close(r.expected, 32.0);
    close(r.ceiling, 32.0);
    close(r.money_floor, 0.0);
    close(r.money_expected, 0.0);
    close(r.money_ceiling, 0.0);
    assert!(!r.has_chance);
}

#[test]
fn reshuffled_glass_never_break_does_not_pay_dissolve_reward() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {
            "glass_xmult": 2.0,
            "glass_odds": 4.0,
            "glass_never_break": true,
            "destroy_dollars": 8.0
        }
    });
    v["hand"][0]["enh"] = json!("m_glass");

    let r = score(&to_snapshot(&v), &[0]);
    close(r.floor, 32.0);
    close(r.expected, 32.0);
    close(r.ceiling, 32.0);
    close(r.money_floor, 0.0);
    close(r.money_expected, 0.0);
    close(r.money_ceiling, 0.0);
    assert!(!r.has_chance);
}

#[test]
fn reshuffled_secured_glass_does_not_pay_dissolve_reward() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {
            "glass_xmult": 2.0,
            "glass_odds": 4.0,
            "destroy_dollars": 8.0
        }
    });
    v["hand"][0]["enh"] = json!("m_glass");
    v["hand"][0]["secured"] = json!(true);

    let r = score(&to_snapshot(&v), &[0]);
    close(r.money_floor, 0.0);
    close(r.money_expected, 0.0);
    close(r.money_ceiling, 0.0);
    assert!(!r.has_chance);
}

#[test]
fn reshuffled_glass_shatter_with_oops_all_6s_has_no_dissolve_reward() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {
            "glass_xmult": 2.0,
            "glass_odds": 4.0,
            "destroy_dollars": 8.0
        }
    });
    v["hand"][0]["enh"] = json!("m_glass");
    v["jokers"] = json!([
        { "id": 100, "key": "j_oops", "ab": {}, "sell": 2, "rarity": 1 }
    ]);

    let r = score(&to_snapshot(&v), &[0]);
    close(r.money_floor, 0.0);
    close(r.money_expected, 0.0);
    close(r.money_ceiling, 0.0);
    assert!(!r.has_chance);
}

#[test]
fn reshuffled_glass_shatter_retriggers_do_not_pay_dissolve_reward() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": {
            "glass_xmult": 2.0,
            "glass_odds": 4.0,
            "destroy_dollars": 8.0,
            "retrigger_glass": true
        }
    });
    v["hand"][0]["enh"] = json!("m_glass");

    let r = score(&to_snapshot(&v), &[0]);
    close(r.money_floor, 0.0);
    close(r.money_expected, 0.0);
    close(r.money_ceiling, 0.0);
    assert!(!r.has_chance);
}

#[test]
fn reshuffled_steel_no_debuff_blocks_blind_reapplication() {
    let mut v = snap_json("KS");
    v["reshuffled"] = json!({
        "enabled": true,
        "effects": { "steel_no_debuff": true }
    });
    v["blind"] = json!({
        "key": "bl_plant",
        "disabled": false,
        "debuff": { "is_face": "face" }
    });
    v["hand"][0]["enh"] = json!("m_steel");
    v["hand"][0]["value"] = json!("King");
    v["hand"][0]["nominal"] = json!(10.0);

    let snapshot = to_snapshot(&v);
    let card = snapshot.hand[0].clone();
    let rules = mortemqol_engine::jokers::rules(&snapshot);
    assert!(!mortemqol_engine::blinds::debuffs_after_ability_change(&snapshot, &card, &rules));

    v["reshuffled"]["effects"]["steel_no_debuff"] = json!(false);
    let snapshot = to_snapshot(&v);
    let card = snapshot.hand[0].clone();
    let rules = mortemqol_engine::jokers::rules(&snapshot);
    assert!(mortemqol_engine::blinds::debuffs_after_ability_change(&snapshot, &card, &rules));
}

#[test]
fn gold_replays_owner_not_edition_or_target_sticker() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true});
    v["jokers"] = json!([
        {"id":100,"key":"j_blueprint","ab":{}},
        {"id":101,"key":"j_joker","stake":"gold","ed":"e_polychrome","ab":{"mult":4}}
    ]);
    let r = score(&to_snapshot(&v), &[0]);
    close(r.expected, 16.0 * 13.0 * 1.5);
    assert!(r.approximate.iter().any(|a| a == "reshuffled_gold_sticker"));
    v["jokers"][0]["stake"] = json!("gold");
    close(score(&to_snapshot(&v), &[0]).expected, 16.0 * 17.0 * 1.5);
}

#[test]
fn gold_replays_repetition_provider_and_individual_money() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true});
    v["hand"][0]["enh"] = json!("m_gold");
    v["jokers"] = json!([
        {"id":100,"key":"j_hanging_chad","stake":"gold","ab":{"extra":2}},
        {"id":101,"key":"j_ticket","stake":"gold","ab":{"extra":4}}
    ]);
    let r = score(&to_snapshot(&v), &[0]);
    close(r.expected, 60.0);
    close(r.money_expected, 40.0);
}

#[test]
fn two_wild_picks_and_red_seal_use_distinct_subsets_per_evaluation() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true,"effects":{"wild_pick":2}});
    v["hand"][0]["enh"] = json!("m_wild");
    let r = score(&to_snapshot(&v), &[0]);
    close(r.expected, (440.0 + 726.0 + 176.0 + 165.0 + 40.0 + 66.0) / 6.0);
    close(r.floor, 40.0);
    close(r.ceiling, 726.0);
    close(r.money_expected, 1.5);
    v["hand"][0]["seal"] = json!("Red");
    let r = score(&to_snapshot(&v), &[0]);
    assert_eq!(r.wild_outcomes.len(), 36);
    close(r.money_expected, 3.0);
    close(r.money_ceiling, 6.0);
}

#[test]
fn infected_forecast_excludes_secured_and_does_not_pay_glass() {
    let mut v = snap_json("AS AH AD");
    v["reshuffled"] = json!({"enabled":true,"effects":{"destroy_dollars":7}});
    v["hand"][0]["border"] = json!("brs_infected");
    v["hand"][1]["secured"] = json!(true);
    v["hand"][2]["enh"] = json!("m_glass");
    let req = json!({"snapshot":v,"play":[1,2,3]});
    let bytes = mortemqol_engine::score::score_request(req.to_string().as_bytes()).unwrap();
    let result: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
    assert_eq!(result["transitions"][0]["event"]["targets"], json!([3]));
    assert_eq!(result["money_expected"], 0.0);
    assert_eq!(result["confidence"]["score"], "deterministic");
    assert_eq!(result["confidence"]["money"], "unsupported");
}

#[test]
fn red_sticker_precedes_post_joker_polychrome() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true});
    v["jokers"] =
        json!([{"id":100,"key":"j_joker","stake":"red","ed":"e_polychrome","ab":{"mult":4}}]);
    exact(&v, &[0], 144.0);
}

#[test]
fn two_wild_cards_have_joint_score_cash_outcomes() {
    let mut v = snap_json("AS AH");
    v["reshuffled"] = json!({"enabled":true});
    for c in v["hand"].as_array_mut().unwrap() {
        c["enh"] = json!("m_wild");
    }
    let r = score(&to_snapshot(&v), &[0, 1]);
    assert_eq!(r.wild_outcomes.len(), 16);
    assert_eq!(r.wild_outcomes.iter().filter(|p| p.money == 6.0).count(), 1);
    close(r.money_expected, 1.5);
    close(r.money_ceiling, 6.0);
}

#[test]
fn live_bonus_values_scale_without_scaling_permanent_chips() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true,"effects":{"bonus_card":2}});
    v["hand"][0]["enh"] = json!("m_bonus");
    v["hand"][0]["enhancement_data"] = json!({"bonus":35});
    v["hand"][0]["perma"] = json!({"bonus":7});
    exact(&v, &[0], 93.0);
}

#[test]
fn wild_budget_is_explicit_for_three_red_seals() {
    let mut v = snap_json("AS AH AD");
    v["reshuffled"] = json!({"enabled":true,"effects":{"wild_pick":2}});
    for c in v["hand"].as_array_mut().unwrap() {
        c["enh"] = json!("m_wild");
        c["seal"] = json!("Red");
    }
    let r = score(&to_snapshot(&v), &[0, 1, 2]);
    assert!(r.approximate.iter().any(|t| t == "wild_budget"));
    assert_eq!(r.wild_outcomes.len(), 256);
    assert!(r.wild_probabilities.is_empty());
    assert_eq!(r.confidence()["score"], "unsupported");
}

#[test]
fn gold_held_king_replays_baron() {
    let mut v = snap_json("AS KH");
    v["reshuffled"] = json!({"enabled":true});
    v["jokers"] = json!([{"id":100,"key":"j_baron","stake":"gold","ab":{"extra":1.5}}]);
    close(score(&to_snapshot(&v), &[0]).expected, 36.0);
}

#[test]
fn blackboard_checks_held_natural_colour_when_wild_is_debuffed() {
    let mut v = snap_json("AS 2H");
    v["reshuffled"] = json!({"enabled":true});
    v["jokers"] = json!([common::j("j_blackboard", json!({}))]);
    v["hand"][1]["enh"] = json!("m_wild");
    exact(&v, &[0], 48.);
    v["hand"][1]["debuff"] = json!(true);
    exact(&v, &[0], 16.);
    v["hand"][1]["suit"] = json!("Clubs");
    exact(&v, &[0], 48.);
    v["hand"][1]["enh"] = json!("m_stone");
    exact(&v, &[0], 16.);
}

#[test]
fn scoring_suit_effects_skip_debuffed_wild() {
    for key in [
        "j_ancient",
        "j_idol",
        "j_rough_gem",
        "j_arrowhead",
        "j_onyx_agate",
        "j_bloodstone",
        "j_greedy_joker",
        "j_lusty_joker",
        "j_wrathful_joker",
        "j_gluttenous_joker",
    ] {
        let mut v = snap_json("AS");
        v["reshuffled"] = json!({"enabled":true});
        v["round"]["idol"] = json!({"suit":"Hearts","rank":14});
        v["round"]["ancient_suit"] = json!("Hearts");
        v["hand"][0]["enh"] = json!("m_wild");
        v["jokers"] = json!([common::j(key, json!({"extra":{"suit":"Hearts"}}))]);
        let r = score(&to_snapshot(&v), &[0]);
        assert!(r.expected > 74.5 || r.money_expected > 0.75, "{key}");
        v["hand"][0]["debuff"] = json!(true);
        exact(&v, &[0], 5.);
        close(score(&to_snapshot(&v), &[0]).money_expected, 0.);
    }
}

#[test]
fn scoring_suit_tallies_distinguish_natural_and_wild_debuffs() {
    let mut v = snap_json("AC AD AH AS");
    v["reshuffled"] = json!({"enabled":true});
    v["hand"][0]["debuff"] = json!(true);
    v["jokers"] = json!([common::j("j_flower_pot", json!({}))]);
    exact(&v, &[0, 1, 2, 3], 93. * 7. * 3.);
    v["hand"][0]["enh"] = json!("m_wild");
    exact(&v, &[0, 1, 2, 3], 93. * 7.);
    v["jokers"] = json!([common::j("j_seeing_double", json!({}))]);
    exact(&v, &[0, 1], 42.);
    v["hand"][0]["debuff"] = json!(false);
    let r = score(&to_snapshot(&v), &[0, 1]);
    close(r.floor, 128.);
}

#[test]
fn wild_and_space_have_conditional_path_weights_and_search_mean() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true,"effects":{"wild_pick":2}});
    v["hand"][0]["enh"] = json!("m_wild");
    v["jokers"] = json!([common::j("j_space", json!({"extra":4}))]);
    let s = to_snapshot(&v);
    let r = score(&s, &[0]);
    assert_eq!(r.wild_probabilities.len(), 12);
    for (i, &w) in r.wild_probabilities.iter().enumerate() {
        close(w, if i < 6 { 0.75 / 6. } else { 0.25 / 6. });
    }
    let fast = mortemqol_engine::score::score_expected(&s, &[0], &[0]);
    close(r.expected, fast.score);
    close(r.money_expected, fast.money);
    close(
        r.expected,
        r.wild_outcomes.iter().zip(r.wild_probabilities).map(|(v, w)| v.score * w).sum(),
    );
}

#[test]
fn gold_before_state_and_copy_ownership() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true});
    v["jokers"] = json!([{"id":1,"key":"j_blueprint","stake":"gold"},
        {"id":2,"key":"j_green_joker","stake":"gold","ab":{"mult":0,"extra":{"hand_add":1}}}]);
    let r = score(&to_snapshot(&v), &[0]);
    // Two uncopied mutations, four main evaluations reading +2 each.
    close(r.expected, 16. * 9.);
    assert!(r.approximate.iter().any(|tag| tag == "reshuffled_gold_sticker"));
    v["jokers"][1] = json!({"id":2,"key":"j_todo_list","ab":{"to_do_poker_hand":"High Card"}});
    close(score(&to_snapshot(&v), &[0]).money_expected, 12.);
    v["jokers"][1] = json!({"id":2,"key":"j_hanging_chad","ab":{"extra":2}});
    close(score(&to_snapshot(&v), &[0]).expected, 5. + 7. * 11.);
}

#[test]
fn gold_space_retries_only_after_levelup() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true});
    v["jokers"] = json!([{"id":2,"key":"j_space","stake":"gold","ab":{"extra":4}}]);
    let r = score(&to_snapshot(&v), &[0]);
    close(r.expected, 0.75 * 16. + 0.1875 * 52. + 0.0625 * 108.);
    close(r.ceiling, 108.);
}

#[test]
fn warm_effective_enhancements_preserve_order_and_single_edition() {
    let mut v = snap_json("AS");
    v["reshuffled"] = json!({"enabled":true});
    v["hand"][0]["ed"] = json!("e_holo");
    v["hand"][0]["enhancements"] = json!(["m_mult", "m_glass"]);
    let r = score(&to_snapshot(&v), &[0]);
    close(r.expected, (5. + 3. * 11.) * (1. + 10. + 4.) * 2.);
    assert_eq!(r.confidence()["score"], "unsupported");
    v["hand"][0]["enhancements"] = json!(["m_glass", "m_mult"]);
    close(score(&to_snapshot(&v), &[0]).expected, 38. * 26.);
    v["hand"][0]["enhancement_cache_missing"] = json!(true);
    close(score(&to_snapshot(&v), &[0]).expected, 16. * 11.);
}

#[test]
fn effective_wild_stone_has_suit_but_no_rank() {
    use mortemqol_engine::hand::{flush_matches, rank_of, Rules};
    let mut v = snap_json("AS AH");
    v["hand"][0]["enh"] = json!("m_stone");
    v["hand"][0]["enhancements"] = json!(["m_wild", "m_stone"]);
    let s = to_snapshot(&v);
    assert!(flush_matches(&s.hand[0], "Hearts", &Rules::default()));
    assert_eq!(rank_of(&s.hand[0]), None);
    let r = score(&s, &[0, 1]);
    assert_eq!(r.hand, "High Card");
    assert_eq!(r.scored, vec![1, 2]);
}

#[test]
fn known_live_version_does_not_disable_unknown_version_guard() {
    let mut v = snap_json("AS");
    for version in ["0.3.1", "0.3.2", "future"] {
        v["reshuffled"] = json!({"enabled":true,"runtime":{"version":version}});
        let r = score(&to_snapshot(&v), &[0]);
        assert_eq!(
            r.approximate.contains(&format!("unknown_reshuffled_version:{version}")),
            version != "0.3.2"
        );
        assert_eq!(
            r.confidence()["score"],
            if version == "0.3.2" { "deterministic" } else { "unsupported" }
        );
    }
}

#[test]
fn poly_collects_once_per_card_repetition_and_joker_owner() {
    let mut v = snap_json("AS AH");
    v["reshuffled"] = json!({"enabled":true,"effects":{"edition_poly_emult":2}});
    for c in v["hand"].as_array_mut().unwrap() {
        c["ed"] = json!("e_polychrome");
        c["enh"] = json!("m_mult");
    }
    // Pair starts at 2. Collect at 2 then 8, add +4 and the delta each time.
    close(score(&to_snapshot(&v), &[0, 1]).expected, 32. * 68.);
    v["hand"][0]["edition_x_mult"] = json!(1.25);
    v["jokers"] = json!([{"id":90,"key":"j_selzer","ab":{"extra":10}}]);
    let g = 5. * 1.25;
    close(score(&to_snapshot(&v), &[0]).expected, 27. * (g * g + 4.));
    v["jokers"] = json!([{"id":90,"key":"j_blueprint","stake":"gold"},
        {"id":91,"key":"j_joker","ab":{"mult":4},"stake":"gold","ed":"e_polychrome"}]);
    // Two copied +4 effects, then the owner's two +4 effects and one edition.
    close(score(&to_snapshot(&v), &[0]).expected, 16. * ((g + 8.) * (g + 8.) + 8.));
}
