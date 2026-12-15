-- Offline prediction checks only. No LÖVE scoring, events or blind callbacks.
local json, bridge = dofile("src/json.lua"), dofile("src/bridge.lua")
local native = dofile("tests/lua/native_test.lua")
local tmp = native.stage(assert(arg[1]))
assert(bridge.load(tmp))
local ranks = {T=10,J=11,Q=12,K=13,A=14}
local suits = {S="Spades",H="Hearts",D="Diamonds",C="Clubs"}
-- Observed LIVE_SCORE from origin/debug/overnight-logs, regression-replay-v2-Commit-c1e8472.
-- legacy_actual belongs to the original ambiguous sort IDs, not the reconstructed play.
local observed = {
  case_1_duplicate_sort_ids_two_pair=308,
  case_2_duplicate_sort_ids_pair_with_retriggers=202.5,
  case_3_plant_vampire_photograph=60.5,
}
local function run(spec)
  local levels = {}
  for name, base in pairs({["High Card"]={5,1},Pair={10,2},["Two Pair"]={20,2},
    Straighter={275,28},Straightest={400,40},Straight={30,4},Flush={35,4}}) do
    levels[name]={level=1,chips=base[1],mult=base[2]}
  end
  for name,v in pairs(spec.levels or {}) do levels[name]=v end
  local rules = {enabled=true,rules_version=1, max_played_cards=spec.play_limit,
    halve_base_chips=spec.halve_base_chips,halve_base_mult=spec.halve_base_mult,
    effects=spec.flags}
  local snapshot={schema=1, hand={}, jokers={}, levels=levels, reshuffled=rules,
    deck={back="b_red"}, blind={key=spec.blind,target=1e300,
    debuff=spec.blind=="bl_plant" and {is_face="face"} or nil},
    round={dollars=spec.dollars or 10,hands_left=spec.hands_left or 4,discards_left=spec.discards_left or 0,
      hands_played=spec.hands_played or 0,round_hands=spec.round_hands or 0,ancient_suit=spec.ancient_suit or "Spades"}}
  for i,c in ipairs(spec.cards) do
    local suit,rank=c.front:match("^(.)_(.+)$")
    snapshot.hand[i]={id=i,rank=ranks[rank] or tonumber(rank),suit=suits[suit],
      enh=c.enh,ed=c.ed,seal=c.seal,debuff=c.debuff,played_this_ante=c.played_this_ante,
      perma={bonus=c.perma_bonus,mult=c.perma_mult,x_mult=c.perma_x_mult or 1,x_chips=c.perma_x_chips}}
  end
  for _,i in ipairs(spec.secured_card_indices or {}) do snapshot.hand[i].secured=true end
  for i,j in ipairs(spec.jokers or {}) do
    snapshot.jokers[i]={id=100+i,key=j.key,ab=j.ab,ed=j.ed,stake=j.stake,debuff=j.debuff,hidden=j.hidden}
  end
  local play=spec.play
  local e=spec.expect or {}
  if not play then
    local id=assert(bridge.search_start(json.encode(snapshot)))
    local deadline=os.clock()+15
    repeat
      local code,data=bridge.search_poll(id)
      assert(code>=0,data)
      if data then
        local result=json.decode(data)
        if result.done then
          play=result.best.play
          assert(not e.best_count or #play==e.best_count)
          assert(not e.best_hand or result.best.hand==e.best_hand)
          assert(not e.best_score or result.best.expected==e.best_score)
        end
      end
    until play or os.clock()>deadline
    assert(play,"search timeout")
  end
  local status,data=bridge.score(json.encode({snapshot=snapshot,play=play}))
  assert(status==1,data)
  local p=json.decode(data)
  assert(p.within_play_limit == (#play <= spec.play_limit))
  local target=e.score or observed[spec.name]
  if target then assert(math.abs(p.expected-target)<1e-7,tostring(p.expected).." vs "..target) end
  if e.hand then assert(p.hand==e.hand,p.hand) end
  for _,key in ipairs({"legal","money_floor","money_ceiling","has_chance"}) do
    if e[key]~=nil then assert(p[key]==e[key],key) end
  end
  if e.floor_exact then assert(p.floor==e.floor_exact,"floor "..p.floor) end
  if e.ceiling_exact then assert(p.ceiling==e.ceiling_exact) end
  if e.scored then assert(json.encode(e.scored)==json.encode(p.scored),"scoring IDs") end
  if e.approximate_tag then assert(data:find(e.approximate_tag,1,true)) end
  if e.no_approximate_tag then assert(not data:find(e.no_approximate_tag,1,true)) end
  if spec.live_money then assert(p.money_expected==spec.live_money) end
  if spec.joint then assert(#p.wild_outcomes>0) end
end
local total,failed=0,0
for _,file in ipairs({"overnight_replay_cases","regression_cases","parity_cases","focused_cases"}) do
  for _,spec in ipairs(dofile("tests/ingame/"..file..".lua")) do
    local ok,err=pcall(run,spec)
    if not ok then print(spec.name,err); failed=failed+1 end
    total=total+1
  end
end
native.cleanup(tmp)
assert(failed==0,failed.." offline fixture failures")
print("test_parity: "..total.." offline predictions")
