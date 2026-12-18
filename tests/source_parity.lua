-- LuaJIT tests/source_parity.lua <release dir> <Reshuffled root> <Steamodded root>
-- Execute pinned source functions using controlled inputs. No game RNG.
local json, bridge = dofile("src/json.lua"), dofile("src/bridge.lua")
local native = dofile("tests/lua/native_test.lua")
local tmp = native.stage(assert(arg[1]))
assert(bridge.load(tmp))
local wild, picks, rolls
G={GAME={hands={},round_resets={ante=1}},play={}}
BRS={get_unlocked_effect_flags=function() return {wild_pick=picks} end}
SMODS={Enhancement={take_ownership=function(_,key,definition)
  assert(key=="wild"); wild=definition.calculate
end}, PokerHands={},PokerHandPart=function() end,
PokerHand=setmetatable({take_ownership=function(_,key,def) SMODS.PokerHands[key]=def end},{__call=function(_,def) SMODS.PokerHands[def.key]=def end}),
Ranks={},Rank={obj_buffer={}},shortcut=function()return false end,wrap_around_straight=function()return false end}
function pseudoseed(key) return key end
function pseudorandom() return table.remove(rolls,1) end
dofile(arg[2].."/wild_cards.lua")
dofile(arg[2].."/new_hands.lua")
local f=assert(io.open(arg[3].."/src/overrides.lua"))
local code=f:read("*a"):match("(function get_straight%(hand, min_length, skip, wrap%).-\nend)")
f:close()
assert(loadstring(assert(code)))()
for i=2,14 do
  SMODS.Ranks[i]={id=i,straight_edge=i==14,next={i==14 and 2 or i+1}}
  table.insert(SMODS.Rank.obj_buffer,i)
end
local function predict(hand, levels)
  local ids={}
  for i,c in ipairs(hand) do ids[i]=c.id end
  local status,data=bridge.score(json.encode({snapshot={schema=1,hand=hand,levels=levels,
    reshuffled={enabled=true,max_played_cards=7,effects={wild_pick=picks}}},play=ids}))
  assert(status==1,data)
  return json.decode(data)
end
for n=1,4 do
  picks=n
  local p=predict({{id=1,rank=14,suit="Spades",enh="m_wild"}},{["High Card"]={chips=5,mult=1}})
  local count,sum,cash,seen=0,0,0,{}
  local function visit(prefix)
    if #prefix<n then
      local left=4-#prefix
      for i=1,left do
        prefix[#prefix+1]=(i-0.5)/left
        visit(prefix)
        prefix[#prefix]=nil
      end
      return
    end
    rolls={unpack(prefix)}
    local e=wild(nil,{sort_id=7},{main_scoring=true,cardarea=G.play})
    local score=(16+(e.chips or 0))*(1+(e.mult or 0))*(e.x_mult or 1)
    local money=e.dollars or 0
    local found=false
    for i,v in ipairs(p.wild_outcomes) do
      if v[1]==score and v[2]==money then found=true; seen[i]=true end
    end
    assert(found)
    count,sum,cash=count+1,sum+score,cash+money
  end
  visit({})
  for i=1,#p.wild_outcomes do assert(seen[i]) end
  assert(math.abs(sum/count-p.expected)<1e-8 and math.abs(cash/count-p.money_expected)<1e-8)
  print("Wild",n,count,"ordered branches")
end
for _,name in ipairs({"Straighter","Straightest"}) do
  local def=SMODS.PokerHands[name]
  local n=name=="Straighter" and 6 or 7
  for start=1,15-n do
    local cards,hand={},{}
    for i=1,n do
      local r=start+i-1
      if r==1 then r=14 end
      cards[i]={id=i,get_id=function()return r end}
      hand[i]={id=i,rank=r,suit=i%2==0 and "Spades" or "Hearts"}
    end
    local actual=assert(def.evaluate({},cards)[1])
    local p=predict(hand,{[name]={chips=def.chips,mult=def.mult}})
    assert(p.hand==name and #actual==#p.scored)
    for i,c in ipairs(actual) do assert(c.id==p.scored[i]) end
  end
end
-- Exercise actual upstream evaluators with an explicit Card:is_suit stub.
-- The stub also asserts the use of the flush argument on each invocation.
SMODS.Suit={obj_buffer={"Diamonds","Clubs","Hearts","Spades"}}
local uf=assert(io.open(arg[3].."/src/utils.lua"))
local utils=uf:read("*a")
uf:close()
assert(loadstring(assert(utils:match("(function SMODS.merge_lists%(%.%.%.%).-\nend)"))))()
-- Hand evaluators can return rank order. Run the pinned final scoring
-- pass to recover play order, with no optional modifiers on these cards.
local patch=assert(io.open(arg[3].."/lovely/better_calc.toml"))
local pass=patch:read("*a"):match("(local final_scoring_hand = {}.-scoring_hand = final_scoring_hand)")
patch:close()
local scoring_pass=assert(loadstring("local scoring_hand=...\n"..assert(pass).."\nreturn scoring_hand"))
SMODS.always_scores=function() return false end
SMODS.never_scores=SMODS.always_scores
SMODS.calculate_context=function() end
SMODS.trigger_effects=function() return {} end
function find_joker() return {} end
local families={
  Flush={14,9,7,5,2},["Straight Flush"]={9,8,7,6,5},["Flush House"]={8,8,8,5,5},
  ["Flush Five"]={8,8,8,8,8},["Flush Six"]={8,8,8,8,8,8},["Flush Seven"]={8,8,8,8,8,8,8}}
local count=0
picks=1
for name,ranks in pairs(families) do
  for variant=1,3 do
    local hand,cards={},{}
    for i,rank in ipairs(ranks) do
      local wild=i==#ranks
      local c={id=i,rank=rank,suit=wild and variant~=3 and "Clubs" or "Hearts",
        enh=wild and "m_wild" or nil,debuff=wild and variant~=1}
      hand[i]=c
      cards[i]={id=i,get_id=function() return rank end,is_suit=function(_,suit,bypass,flush)
        assert(bypass==nil and flush==true)
        return c.suit==suit or (wild and not c.debuff)
      end}
    end
    local parts={_flush=get_flush(cards),_3={{cards[1],cards[2],cards[3]}},
      _2={{cards[1],cards[2],cards[3]},{cards[4],cards[5]}},_5={cards},_6={cards},_7={cards}}
    local actual
    if name=="Flush" then actual=parts._flush[1]
    else actual=SMODS.PokerHands[name].evaluate(parts,cards)[1] end
    local p=predict(hand,{[name]={chips=1,mult=1}})
    assert((actual~=nil)==(variant~=2) and (actual~=nil)==(p.hand==name),name.." variant "..variant)
    if actual then
      G.play.cards=cards
      actual=scoring_pass(actual)
      assert(#actual==#p.scored)
      for i,c in ipairs(actual) do assert(c.id==p.scored[i],name.." "..i.." "..c.id.." "..p.scored[i]) end
    end
    count=count+1
  end
end
-- Death 772. Four Wilds tie the natural Diamond and Spade for five.
local tied={}
for i,suit in ipairs({"Clubs","Clubs","Spades","Diamonds","Spades","Diamonds"}) do
  tied[i]={id=i,is_suit=function(_,target) return i~=3 and i~=6 or suit==target end}
end
G.play.cards=tied
local ordered=scoring_pass(get_flush(tied)[1])
for i,id in ipairs({1,2,4,5,6}) do assert(ordered[i].id==id) end
print(count.." flush-family comparisons and Death 772 tie matched")
native.cleanup(tmp)
print("17 straight sequences matched")

-- Reproduce the nested hand refill with Steamodded's own limit handler.
-- The first event clears draw_queued before the second event checks space.
CardArea = {}
for _,name in ipairs({"SMODS.should_handle_limit","CardArea:handle_card_limit"}) do
  assert(loadstring(assert(utils:match("(function "..name.."%([^)]*%).-\nend)"))))()
end
function check_for_unlock() end
function Event(e) return e end
SMODS.blind_modifies_draw=function() return false end
local function delayed_refill(limit)
  local queue,scheduled={},0
  local hand=setmetatable({cards={},config={type="hand",card_limits={base=8,old_slots=8}},
    count_property=function() return 0 end},{__index=CardArea})
  G={hand=hand,deck={cards={1,2,3,4,5,6,7,8}},GAME={blind={config={blind={key="bl_small"}}}},
    STATES={DRAW_TO_HAND=1,SELECTING_HAND=2},STATE=1,
    E_MANAGER={add_event=function(_,e) queue[#queue+1]=e end},
    FUNCS={draw_from_deck_to_hand=function()
      scheduled=scheduled+hand.config.card_limits.total_slots-#hand.cards
    end}}
  hand:handle_card_limit()
  assert(SMODS.draw_queued and table.remove(queue,1).func())
  assert(not SMODS.draw_queued and #queue==1)
  G.STATE=G.STATES.SELECTING_HAND
  hand.cards={{}}
  hand.config.card_limits.mod=limit-8
  hand:handle_card_limit()
  assert(table.remove(queue,1).func())
  return scheduled
end
assert(delayed_refill(8)==7 and delayed_refill(1)==0)
print("Steamodded nested refill: seven open fixture slots versus zero passed")
