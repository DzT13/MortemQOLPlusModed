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
PokerHand=setmetatable({take_ownership=function() end},{__call=function(_,def) SMODS.PokerHands[def.key]=def end}),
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
native.cleanup(tmp)
print("17 straight sequences matched")
