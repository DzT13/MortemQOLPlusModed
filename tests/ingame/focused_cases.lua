-- Reduced live controls. The unchanged full snapshots are in engine/tests/soak_032.jsonl.
local function c(front,enh,ed,seal)
  return {front=front,enh=enh,ed=ed,seal=seal}
end
local function j(key,extra,ed)
  return {key=key,ab={extra=extra},ed=ed}
end
local function debuffed(front)
  return {front=front,enh="m_wild",debuff=true}
end
local cases={
  {name="head_natural_pair",blind="bl_head",halve_base_mult=true,
    cards={c("D_A"),c("D_9"),c("D_5"),debuffed("C_2"),c("D_2","m_bonus")},
    force_blind_redebuff_indices={4},play={1,2,3,4,5},jokers={},
    expect={hand="Pair",score=42,scored={4,5}},live_expected=42,live_money=0},
  {name="goad_blackboard",blind="bl_goad",halve_base_mult=true,
    cards={c("S_K","m_stone"),debuffed("H_4"),c("C_2")},play={1},
    jokers={j("j_blackboard",3),j("j_seeing_double",2),j("j_obelisk",0.2)},
    force_blind_redebuff_indices={2},expect={hand="High Card",score=10,scored={1}},
    live_expected=10,live_money=0},
  {name="eye_bootstraps_wild",blind="bl_eye",dollars=33,halve_base_mult=true,
    cards={c("S_J","m_wild","e_polychrome"),c("S_8",nil,"e_foil"),c("H_5"),c("H_2","m_steel")},
    play={1,2,3,4},jokers={j("j_burglar",3),j("j_photograph",2),j("j_obelisk",0.2),
      j("j_cloud_9",1),j("j_bootstraps",{dollars=5,mult=2}),j("j_castle",{chip_mod=3,chips=19})},
    levels={["High Card"]={chips=5,mult=1,played=3}},
    expect={hand="High Card",floor_exact=510,scored={1}},joint=true},
  {name="space_rough_gem_bull",blind="bl_small",dollars=24,halve_base_mult=true,
    cards={c("H_K","m_wild",nil,"Blue"),c("C_9"),c("C_7"),c("C_3",nil,nil,"Red"),c("C_2")},
    play={1,2,3,4,5},jokers={j("j_half",{mult=20,size=3}),j("j_abstract",3),j("j_rough_gem",1),
      j("j_bull",2),j("j_gift",1),j("j_space",4)},
    levels={Flush={chips=35,mult=4,l_chips=10,l_mult=2}},
    expect={hand="Flush",floor_exact=2380,scored={1,2,3,4,5}},joint=true},
  {name="ox_seltzer_gold_seal_bull",blind="bl_ox",dollars=34,halve_base_mult=true,
    cards={c("S_T","m_stone"),c("H_8"),c("H_7",nil,"e_holo","Blue"),c("D_4","m_wild",nil,"Gold"),
      {front="H_2",enh="m_wild",perma_bonus=5}},play={1,2,3,4,5},
    jokers={j("j_banner",30),j("j_selzer",10),j("j_bull",2),j("j_smiley",5,"e_polychrome"),
      j("j_four_fingers",nil,"e_foil")},expect={hand="Flush",floor_exact=10626,scored={1,2,3,4,5}},joint=true},
  {name="gold_before_green_copy",cards={c("S_A")},play={1},
    jokers={{key="j_blueprint",stake="gold"},{key="j_green_joker",stake="gold",ab={mult=0,extra={hand_add=1,discard_sub=1}}}},
    expect={score=144},live_expected=144},
  {name="gold_before_todo",cards={c("S_A")},play={1},
    jokers={{key="j_todo_list",stake="gold",ab={to_do_poker_hand="High Card",extra={dollars=4}}}},
    expect={score=16},live_expected=16,live_money=8},
  {name="polychrome_red_seal",cards={c("S_A","m_mult","e_polychrome","Red")},play={1},
    flags={edition_poly_emult=1.5},jokers={},expect={score=662.5690894739807},live_expected=662.5690894739807},
  {name="polychrome_held_steel",cards={c("S_A","m_mult"),c("H_K","m_steel","e_polychrome")},
    play={1},flags={edition_poly_emult=1.5},jokers={},expect={score=120},live_expected=120},
  {name="polychrome_gold_owner",cards={c("S_A")},play={1},flags={edition_poly_emult=1.5},
    jokers={{key="j_joker",ab={mult=4},stake="gold",ed="e_polychrome"}},expect={score=216},live_expected=216},
}
for _,spec in ipairs(cases) do
  spec.play_limit=5
  spec.blind=spec.blind or "bl_small"
end
return cases
