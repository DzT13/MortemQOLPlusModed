-- Cards are installed before enabling the movement rule. Use controlled
-- starting levels so this exercises movement independently of a saved profile.
local cases={}
local function card(front,enh,seal,ed)
  return {front=front,enh=enh,seal=seal,ed=ed}
end
local function add(name,cards,score,options)
  local s=options or {}
  local hand=s.hand or "High Card"
  s.name,s.cards,s.jokers=name,cards,s.jokers or {}
  s.flags=s.flags or {}
  s.flags.glass_never_break=true
  s.play_limit=s.play_limit or math.max(5,#cards)
  if not s.play then s.play={}; for i=1,#cards do s.play[i]=i end end
  s.levels={[hand]={chips=s.chips or 5,mult=s.mult or 1}}
  s.expect={hand=hand,score=score,legal=s.blocked~=true,scored=s.scored}
  s.live_expected,s.live_money=score,s.money or 0
  cases[#cases+1]=s
end
for _,key in ipairs({"bonus","mult","wild","stone","steel","gold","lucky","glass"}) do
  add("enter_"..key,{card("S_A","m_"..key)},32,
    {flags={retrigger_bonus=true,retrigger_mult=true,retrigger_steel=true,retrigger_lucky=true,
      steel_when_played=true,bonus_card=4,mult_card=4,lucky_twice=true}})
end
add("default",{card("S_A")},32)
add("stone_membership",{card("H_A","m_mult"),card("D_A"),card("C_6","m_stone")},256,
  {hand="Pair",scored={1,2},chips=10,mult=2})
add("wild_loses_flush",{card("H_A"),card("H_J"),card("H_7"),card("H_5"),card("S_3","m_wild")},32,{scored={1}})
add("red_upgrade",{card("S_A","m_bonus","Red")},19456,{flags={glass_xmult=8,retrigger_glass=true}})
add("gold_foil",{card("S_A","m_gold","Gold","e_foil")},132,{money=3})
add("polychrome_entry",{card("S_A","m_lucky",nil,"e_polychrome")},48)
add("permanent",{ {front="S_A",enh="m_mult",perma_bonus=4,perma_mult=2} },120)
add("held_steel",{card("S_A","m_steel"),card("H_K","m_steel")},48,
  {play={1},flags={steel_when_played=true}})
add("secured",{ {front="S_A",enh="m_bonus",border="brs_secured"} },46)
add("infected",{ {front="S_A",enh="m_gold",border="brs_infected"} },32)
add("steel_loses_immunity",{card("S_A","m_steel")},5,
  {blind="bl_goad",flags={steel_no_debuff=true},force_blind_redebuff_indices={1}})
add("wild_clears_debuff",{card("H_A","m_wild")},32,{blind="bl_goad",force_blind_redebuff_indices={1}})
add("psychic_zero",{card("C_A","m_bonus")},0,{blind="bl_psychic",blocked=true})
add("three_pair",{card("H_A"),card("C_A"),card("D_K"),card("H_K"),card("S_9"),card("C_9","m_stone")},4480,
  {hand="Three Pair",chips=10,scored={1,2,3,4,5,6}})
add("straightest_large",{card("H_9"),card("C_8"),card("D_7","m_wild"),card("H_6","m_mult"),
  card("S_5","m_steel"),card("C_4","m_stone"),card("D_3","m_bonus")},94*8^14,
  {hand="Straightest",chips=10,flags={glass_xmult=8,retrigger_glass=true},scored={1,2,3,4,5,6,7}})
for _,glass in ipairs({false,true}) do
  add(glass and "glass_suit_mult" or "normal_suit_mult",{card("H_A","m_bonus")},glass and 32 or 80,
    {jokers={{key="j_lusty_joker",glass=glass}}})
end
return cases
