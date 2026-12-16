local fake=dofile("tests/lua/fake_game.lua")
local trace=dofile("tests/ingame/trace.lua")
G=fake.new()
MQOL={snapshot=dofile("src/snapshot.lua")}
local calls,events,hits=0,{},{}
local a=G.hand.cards[1]
function draw_card() calls=calls+1; return 1,nil,3 end
local old=draw_card
CardArea={emplace=function(area,c) table.insert(area.cards,c) end}
G.E_MANAGER={add_event=function() end}
BRS={Borders={brs_mirrored={calculate=function() G.E_MANAGER:add_event({}) end}}}
Card={calculate_enhancement=function() return {dollars=3} end}
SMODS={calculate_individual_effect=function() mult=7.5 end}
function copy_card(c) return fake.card(c.ID,14,"Spades") end
local restore=trace.install(function(k,v) events[k]=v end,function(k) hits[k]=true end,true)
local x,y,z=draw_card(G.play,G.hand,nil,nil,nil,a)
assert(calls==1 and x==1 and not y and z==3 and events.schedule.card.hand==1)
CardArea.emplace(G.hand,a)
assert(events.emplace.after.hand==2 and not MQOL.snapshot.validate())
copy_card(a)
assert(events.copy.source.object~=events.copy.result.object)
Card.calculate_enhancement(a,{main_scoring=true})
assert(events.calculate_enhancement.values.dollars==3 and hits["calculate_enhancement.c_base"])
mult=5
SMODS.calculate_individual_effect({},a,"x_mult",1.5)
assert(events.apply.before.mult==5 and events.apply.after.mult==7.5)
BRS.Borders.brs_mirrored:calculate(a,{after=true})
assert(hits["border.brs_mirrored"])
restore()
assert(draw_card==old)
print("test_trace: ok")
