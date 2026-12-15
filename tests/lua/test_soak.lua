-- Mock the events either side of HAND_PLAYED. Never run the game or touch a profile.
local fake=dofile("tests/lua/fake_game.lua")
local files,clock,options={},0,{}
local getenv=os.getenv
os.getenv=function(name) return options[name] end
local fs={}
function fs.getInfo(k) return files[k] end
function fs.createDirectory(k) files[k]=true; return true end
function fs.write(k,v) files[k]=v; return true end
function fs.append(k,v) files[k]=(files[k] or "")..v; return true end
love={filesystem=fs,timer={getTime=function() return clock end},
  math={newRandomGenerator=function() return {random=function(_,a,b) return b or a or 0.99 end} end}}
local module=dofile("tests/ingame/soak_session.lua")
SMODS={load_file=loadfile,Mods={},add_card=function() end}
local first=module.open()
assert(first.data.target.hands==1000)
options.MQOL_HANDS,options.MQOL_SECONDS,options.MQOL_RUNS="0","5","2"
local timed=module.open()
assert(timed.data.session~=first.data.session)
files["MortemQOLPlus/hold"]=true
assert(timed.hold())
clock=70
files["MortemQOLPlus/hold"]=nil
assert(not timed.hold() and not timed.stop(false))
timed.data.runs=2
assert(timed.stop(true)=="runs" and not timed.stop(false))
clock=75
assert(timed.stop(false)=="time")
local sample={hand={{id=1,forced=true},{id=2,hidden=true}},reshuffled={max_played_cards=2}}
assert(not module.legal(sample,{2}) and not module.legal(sample,{1,1}))
assert(not module.legal(sample,{1,2},true) and module.legal(sample,{1,2},false))

local function test(maximum)
  options={MQOL_HANDS="1",MQOL_SEED="42"}
  G=fake.new()
  G.STATES.MENU=9
  G.STATE=9
  G.SETTINGS={profile=1,GAMESPEED=1}
  G.load_profile=function(_,profile) assert(profile==3) end
  G.P_CENTERS={b_black={key="b_black"}}
  G.P_BLINDS={bl_small={}}
  G.GAME.blind.set_blind=function() end
  G.GAME.blind.debuff_card=function() end
  G.GAME.starting_params={play_limit=maximum,discard_limit=6}
  G.hand.config={highlighted_limit=7}
  G.jokers.config={}
  for i=4,8 do G.hand.cards[i]=fake.card(i,i,"Spades") end
  Back=function(c) return {effect={center=c}} end
  local old=function() return {} end
  BRS={WIN_BONUSES={},get_unlocked_win_bonuses=old,get_unlocked_effect_flags=old}
  MQOL={settings=dofile("src/settings.lua"),json=dofile("src/json.lua"),
    snapshot=dofile("src/snapshot.lua"),verify=dofile("src/verify.lua"),
    live={state=function() return {status="ready",result={best={play={1}},search_optimality="heuristic"}} end},
    bridge={available=function() return true end,search_start=function() return 1 end,
      search_poll=function() return 1,"{}" end,
      score=function() return 1,'{"expected":7,"money_floor":3,"money_ceiling":3,"hand":"High Card","scored":[1]}' end}}
  MQOL.settings.init({})
  local rng=function(x) return x,9 end
  pseudorandom=rng
  G.FUNCS={start_run=function(_,args)
    assert(G.SETTINGS.profile==3 and args.stake==8)
    G.STATE=G.STATES.SELECTING_HAND
    G.GAME.stake=args.stake
    G.GAME.selected_back=G.GAME.viewed_back
  end,play_cards_from_highlighted=function()
    assert(#G.hand.highlighted==maximum)
    MQOL.verify.before_play()
    G.STATE=G.STATES.HAND_PLAYED
  end}
  love.update=function() MQOL.verify.tick() end
  dofile("tests/ingame/autoplay.lua")
  for _=1,12 do
    love.update(1.1)
    if G.STATE==G.STATES.HAND_PLAYED then break end
  end
  local dir="MortemQOLPlus/soak/"..MQOL.verify.session.."/"
  assert(G.STATE==G.STATES.HAND_PLAYED and MQOL.verify.pending())
  MQOL.bridge.search_start()
  clock=clock+0.25
  MQOL.bridge.search_poll()
  local a,b=pseudorandom(4)
  assert(a==4 and b==9)
  MQOL.verify.observe({initial_scoring_step=true,scoring_name="High Card",scoring_hand={G.hand.cards[1]}})
  MQOL.verify.after_score(7)
  love.update(1)
  assert(not files[dir.."COMPLETE"])
  G.GAME.dollars=G.GAME.dollars+3
  G.STATE=G.STATES.NEW_ROUND
  love.update(1)
  assert(files[dir.."COMPLETE"]=="hands\n", files[dir.."summary.json"])
  local t=MQOL.json.decode(files[dir.."summary.json"])
  assert(t.hands==1 and t.comparisons.match==2 and t.diagnostics.money.match==1)
  assert(t.random_calls==1 and t.random_call_plays==1 and t.search.peak_ms==250)
  assert(t.coverage["cards."..maximum]==1 and t.coverage["discard_limit.6"]==1)
  assert(pseudorandom==rng and BRS.get_unlocked_win_bonuses==old and G.SETTINGS.GAMESPEED==1)
end
test(6)
test(7)
os.getenv=getenv
print("test_soak: ok")
