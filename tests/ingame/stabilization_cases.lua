-- Reduced controls for the three b938a9e scoring-entry failures. Force the
-- real blind to recheck the first card both before and during movement.
local function control(name, blind, cards, play, jokers, score, money)
  return {name=name,blind=blind,cards=cards,play=play,jokers=jokers,
    flags={glass_never_break=true},force_blind_redebuff_indices={1},
    levels={["High Card"]={chips=5,mult=1}},play_limit=5,
    expect={hand="High Card",score=score,legal=true,scored={1}},
    live_expected=score,live_money=money}
end
return {
  control("window_unscored_steel","bl_window",{
    {front="D_J",enh="m_bonus",ed="e_polychrome"},
    {front="H_4",enh="m_steel",border="brs_secured"},
    {front="C_3",enh="m_steel"}},{1,2,3},
    {{key="j_ramen",ab={x_mult=2}},{key="j_steel_joker",ab={steel_tally=2,extra=0.2}},
      {key="j_matador",ab={extra=8}}},12,8),
  control("plant_foil_held_steel","bl_plant",{
    {front="C_K",enh="m_steel",ed="e_foil"},{front="S_5",enh="m_steel"}},{1},{},7.5,0),
  -- Fix the +12 Mult contribution independently of the test deck size.
  control("plant_poly_joker_editions","bl_plant",{
    {front="D_K",enh="m_lucky",ed="e_polychrome"}},{1},
    {{key="j_mail",ed="e_holo"},{key="j_joker",ab={mult=12},ed="e_foil"}},1265,0)
}
