-- Offline fixture check. This tests the diagnostic oracles through FFI.
local native=dofile("tests/lua/native_test.lua")
local tmp=native.stage(assert(arg[1]))
MQOL={json=dofile("src/json.lua"),bridge=dofile("src/bridge.lua"),snapshot=dofile("src/snapshot.lua")}
assert(MQOL.bridge.load(tmp))
local cases=dofile("tests/ingame/broken_cases.lua")
for _,c in ipairs(dofile("tests/ingame/stabilization_cases.lua")) do cases[#cases+1]=c end
local function predict(s,play)
  local code,raw=MQOL.bridge.score(MQOL.json.encode({snapshot=s,play=play}))
  assert(code==1,raw)
  return MQOL.json.decode(raw)
end
for _,case in ipairs(cases) do
  local s={schema=1,hand={},jokers={},levels=case.levels,blind={key=case.blind or "bl_small"},
    reshuffled={enabled=true,max_played_cards=case.play_limit,effects=case.flags,runtime={everything_glass=true}}}
  if case.blind=="bl_goad" then s.blind.debuff={suit="Spades"} end
  if case.blind=="bl_plant" then s.blind.debuff={is_face="face"} end
  if case.blind=="bl_window" then s.blind.debuff={suit="Diamonds"} end
  for i,c in ipairs(case.cards) do
    local suit,rank=c.front:match("(%w)_(%w)")
    s.hand[i]={id=i,suit=({S="Spades",D="Diamonds",C="Clubs",H="Hearts"})[suit],
      rank=tonumber(rank) or ({A=14,K=13,J=11})[rank],enh=c.enh,ed=c.ed,seal=c.seal,
      secured=c.border=="brs_secured",border=c.border,perma={bonus=c.perma_bonus,mult=c.perma_mult},
      debuff=(c.enh=="m_wild" and case.blind=="bl_goad") or
        (i==1 and (case.blind=="bl_plant" or case.blind=="bl_window"))}
  end
  for i,j in ipairs(case.jokers) do
    s.jokers[i]={id=100+i,key=j.key,ed=j.ed,ab=j.ab or {brs_glass=j.glass,effect=j.glass and "Glass Card" or "Suit Mult",
      extra={suit="Hearts",s_mult=3}}}
  end
  local p=predict(s,case.play)
  assert(p.hand==case.expect.hand and p.legal==case.expect.legal and p.expected==case.expect.score
    and p.money_expected==case.live_money,case.name.." "..MQOL.json.encode(p))
  if case.scored then assert(MQOL.json.encode(p.scored)==MQOL.json.encode(case.scored)) end
  for _,event in ipairs(p.transitions) do assert(event.phase~="destroy_card") end
end
local s={schema=1,hand={{id=1,enh="m_steel",rank=14,suit="Hearts"},{id=2,hidden=true}},
  deck={contents={{rank=7,enh="m_stone"},{rank=6,enh="m_wild",secured=true}}},
  reshuffled={enabled=true,runtime={everything_glass=true}}}
local hand,draws=MQOL.snapshot.entry_views(s)
assert(hand[1].enh=="m_glass" and hand[1].visible.enh=="m_steel" and hand[2].hidden and not hand[2].enh)
assert(draws[1].enh=="m_glass" and draws[2].enh=="m_wild" and s.deck.contents[1].enh=="m_stone")
native.cleanup(tmp)
print(#cases.." Broken scoring oracles and tactical views passed")
