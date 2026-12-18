-- Additive cases. Keep the original 53 fixtures independently runnable.
local function gold(key, ab, ed)
  return { key=key, ab=ab, stake="gold", ed=ed }
end
local cases = {}
local function add(name, cards, jokers, score, flags, money)
  local play = {}
  for i=1,#cards do play[i]=i end
  cases[#cases+1] = { name=name, blind="bl_small", play_limit=math.max(5,#cards),
    cards=cards, play=play, jokers=jokers, flags=flags, expect={score=score, legal=true},
    live_expected=score, live_money=money }
end
add("gold_main_poly", {{front="S_A"}}, {gold("j_joker",{mult=4},"e_polychrome")}, 216)
add("gold_blueprint", {{front="S_A"}}, {gold("j_blueprint",{}),{key="j_joker",ab={mult=4}}},208)
add("gold_target", {{front="S_A"}}, {{key="j_blueprint"}, gold("j_joker",{mult=4})},208)
add("gold_ticket_chad", {{front="S_A",enh="m_gold"}}, {gold("j_ticket",{extra=4}),gold("j_hanging_chad",{extra=2})},60,nil,40)
add("red_before_poly", {{front="S_A"}}, {{key="j_joker",stake="red",ed="e_polychrome",ab={mult=4}}},144)
add("gold_wee_state", {{front="S_2"}}, {gold("j_wee",{extra={chips=0,chip_mod=8}})},39)
add("ace_low_six", {{front="S_A"},{front="H_2"},{front="D_3"},{front="C_4"},{front="S_5"},{front="H_6"}}, {}, (275+31)*28)
cases[#cases].expect.hand="Straighter"
-- Local deterministic generator never reads or advances game randomness.
local seed=2731
for i=1,12 do
  seed=(seed*48271)%2147483647
  local c={front="S_A",enh="m_wild",seal=seed%2==0 and "Red" or nil}
  local cards={c}
  if seed%3==0 then cards[2]={front="H_A",enh="m_wild"} end
  add("wild_joint_"..i,cards,{},nil,{wild_pick=1+math.floor(seed/7)%2})
  cases[#cases].joint=true
end
-- Keep the unscored-Wild control with the same pair and a low Wild kicker.
cases[#cases+1] = {
  name = "search_scopes_wild_approximation_to_scored_cards", blind="bl_small", play_limit=5, search=true,
  flags={wild_pick=1}, cards={{front="S_A"},{front="H_A"},{front="C_2",enh="m_wild"}},
  expect={best_hand="Pair",best_count=2,best_score=64,no_approximate_tag="reshuffled_wild_card",hand="Pair",score=64,legal=true},
}
return cases
