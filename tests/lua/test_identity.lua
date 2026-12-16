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
