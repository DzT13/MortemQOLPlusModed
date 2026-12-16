local fake=dofile("tests/lua/fake_game.lua")
G=fake.new()
MQOL={settings=dofile("src/settings.lua"),json=dofile("src/json.lua"),snapshot=dofile("src/snapshot.lua")}
local m=MQOL.snapshot
local a,b=G.hand.cards[1],G.hand.cards[2]
b.ID,b.sort_id,b.base=a.ID,a.sort_id,a.base
local s=m.build()
assert(s.hand[1].id~=s.hand[2].id,"different objects collided")
local a_id,b_id=s.hand[1].id,s.hand[2].id
G.hand.cards={b,a}
G.hand.highlighted={a}
a.ID=77
assert(m.build().hand[1].id==b_id and m.selected_ids()[1]==a_id)
G.hand.cards={a,a,b}
assert(not pcall(m.build) and not pcall(m.selected_ids))
G.hand.cards={b,a}
G.hand.highlighted={a,a}
assert(not pcall(m.selected_ids))
G.hand.highlighted={}
for n=6,7 do
  local seen={}
  G.hand.cards={}
  for i=1,n do G.hand.cards[i]=fake.card(1,7,"Diamonds") end
  G.hand.highlighted=G.hand.cards
  for _,id in ipairs(m.selected_ids()) do
    assert(not seen[id] and id~=a_id and id~=b_id)
    seen[id]=true
  end
  assert(#m.selected_ids()==n)
end
print("test_identity: ok")
MQOL.live=dofile("src/live.lua")
G.hand.highlighted={}
G.hand.unhighlight_all=function(self) self.highlighted={} end
G.hand.add_to_highlighted=function(self,c) self.highlighted[#self.highlighted+1]=c end
local result={best={play={}}}
MQOL.live.state().result=result
for i=1,7 do result.best.play[i]=m.id(G.hand.cards[i]) end
assert(MQOL.live.select_best() and #G.hand.highlighted==7)
local previous=G.hand.highlighted
G.hand.cards[8]=G.hand.cards[3]
assert(not MQOL.live.select_best() and G.hand.highlighted==previous)
G.hand.cards[8]=nil
G.hand.cards[3]=fake.card(1,7,"Diamonds")
G.hand.highlighted={}
assert(not MQOL.live.select_best()) -- reloaded lookalike cannot satisfy the old play
