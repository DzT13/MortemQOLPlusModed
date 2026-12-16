-- Usage: luajit tests/lua/test_end_to_end.lua <dir containing the built library>
-- Runs the real snapshot, JSON, bridge and engine together on a fake game.
package.path = "./?.lua;./tests/lua/?.lua;" .. package.path
local ffi = require("ffi")
local fake = require("fake_game")
G = fake.new()
MQOL = {}
MQOL.settings = dofile("src/settings.lua")
MQOL.i18n = dofile("src/i18n.lua")
MQOL.json = dofile("src/json.lua")
MQOL.snapshot = dofile("src/snapshot.lua")
MQOL.bridge = dofile("src/bridge.lua")
MQOL.planner = dofile("src/planner.lua")
MQOL.discard = dofile("src/discard.lua")
MQOL.consumables = dofile("src/consumables.lua")
MQOL.live = dofile("src/live.lua")

local native_test = dofile("tests/lua/native_test.lua")
local tmp = native_test.stage(assert(arg[1], "library directory required"))
assert(MQOL.bridge.load(tmp))

G.GAME.hands["High Card"] = { level = 1, chips = 5, mult = 1, l_chips = 10, l_mult = 1, played = 0, played_this_round = 0, visible = true }
MQOL.live.update(1)
local deadline = os.clock() + 5
while MQOL.live.state().status == "calculating" and os.clock() < deadline do MQOL.live.update(0.01) end
local st = MQOL.live.state()
assert(st.status == "ready", "status " .. st.status)
assert(st.result.best.hand == "Pair", tostring(st.result.best.hand))
assert(st.result.best.expected == 64, tostring(st.result.best.expected))

G.hand.highlighted = { G.hand.cards[3] }
MQOL.live.update(1)
assert(MQOL.live.state().selection.expected == 8, "3 of clubs scores (5+3)*1")
assert(MQOL.live.select_best())
assert(#G.hand.highlighted == 2 and G.hand.highlighted[1].sort_id == 1)
-- Loaded/copied objects can have identical upstream fields. Exercise the
-- actual worker, order mapping and highlighting, including negative handles.
BRS={get_unlocked_effect_flags=function() return {} end}
for n=6,7 do
  G=fake.new()
  G.hand.config={highlighted_limit=n}
  G.GAME.starting_params={play_limit=n,discard_limit=n}
  G.hand.cards={}
  for i=1,n do G.hand.cards[i]=fake.card(336831,7,"Diamonds") end
  local name=n==6 and "Flush Six" or "Flush Seven"
  G.GAME.hands[name]={chips=350,mult=35,level=1}
  MQOL.live._reset()
  MQOL.live.update(1)
  deadline=os.clock()+8
  while MQOL.live.state().status=="calculating" and os.clock()<deadline do MQOL.live.update(0.01) end
  st=MQOL.live.state()
  assert(st.status=="ready" and st.result.best.hand==name and #st.result.best.play==n)
  assert(MQOL.live.select_best() and #MQOL.snapshot.selected_ids()==n)
  local seen={}
  for _,id in ipairs(st.result.best.play) do assert(not seen[id]); seen[id]=true end
  for _,c in ipairs(G.hand.highlighted) do assert(seen[MQOL.snapshot.id(c)]) end
  G.hand.cards[n+1]=G.hand.cards[1]
  MQOL.live.update(0)
  assert(not st.result and not st.selection and not MQOL.live.select_best())
end
native_test.cleanup(tmp)
print("test_end_to_end: ok")
