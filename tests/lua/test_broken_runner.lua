-- Drive the real Broken runner and trace hooks through the first fixture.
-- The fake host supplies a delayed second draw event like Steamodded's
-- CardArea:handle_card_limit. No simulation of Balatro scoring is claimed.
local fake = dofile("tests/lua/fake_game.lua")
local function run(mode)
  local files, queue, plays = {}, {}, 0
  love = {update=function() end, filesystem={
    createDirectory=function() end,
    getInfo=function(path) return files[path] and {size=#files[path]} end,
    write=function(path, data) files[path]=data; return true end,
    append=function(path, data) files[path]=(files[path] or "")..data; return true end,
  }}
  G = fake.new()
  G.STATES.MENU, G.STATE, G.SETTINGS = 0, 0, {GAMESPEED=4}
  G.load_profile = function() end
  G.play, G.hand.config, G.jokers.config = {cards={}}, {card_limit=8}, {}
  G.CONTROLLER = {}
  G.P_CARDS, G.P_CENTERS, G.P_BLINDS = {S_A={},S_2={}}, {c_base={},m_bonus={}}, {bl_small={}}
  G.GAME.blind.set_blind, G.GAME.blind.debuff_card = function() end, function() end
  G.E_MANAGER = {add_event=function(_,e) queue[#queue+1]=e end}
  Event = function(e) return e end
  Card, CardArea = {}, {}
  function CardArea:emplace(c) self.cards[#self.cards+1]=c; c.area=self end
  function CardArea:remove_card(c)
    for i,v in ipairs(self.cards) do if v==c then return table.remove(self.cards,i) end end
  end
  setmetatable(G.hand,{__index=CardArea})
  setmetatable(G.play,{__index=CardArea})
  for _,c in ipairs(G.hand.cards) do
    c.remove=function(self) G.hand:remove_card(self) end
  end
  function G.hand:handle_card_limit() self.slots=self.config.card_limit end
  function create_playing_card(_, area)
    local c = fake.card(839,14,"Spades")
    c.set_ability=function() c.config.center={key="m_bonus",set="Enhanced"} end
    c.highlight=function() end
    area:emplace(c)
    return c
  end
  BRS = {get_unlocked_effect_flags=function() return {} end}
  SMODS = {load_file=function(path)
    if path:find("soak_build") then return nil end
    if path:find("broken_cases") then return function()
      return {dofile(path)[1]}
    end end
    return loadfile(path)
  end}
  local prediction = {hand="High Card",legal=true,expected=32,floor=32,ceiling=32,
    money_floor=0,money_ceiling=0,scoring_entry={{id=839,enh="m_glass",debuff=false}}}
  local calls, pending, settled = 0, false, nil
  MQOL = {
    json=dofile("src/json.lua"), live={}, snapshot=dofile("src/snapshot.lua"),
    bridge={available=function() return true end,score=function()
      calls=calls+1
      return 1,MQOL.json.encode(prediction)
    end},
    settings={mode=function() return "classic" end, assist=function() return false end,
      set_mode=function() end,set_assist=function() end},
    verify={after_score=function() end,counts=function() return {match=settled and 2 or 0} end,
      pending=function() return pending end,last_settled=function() return settled end},
  }
  MQOL.snapshot.build=function()
    return {hand={{id=839}},reshuffled={enabled=true,effects=BRS.get_unlocked_effect_flags()}}
  end
  G.FUNCS={start_run=function() G.STATE=G.STATES.SELECTING_HAND end,
    play_cards_from_highlighted=function()
      plays=plays+1
      MQOL.verify.on_submit({snapshot_id="snap",play_id="play",play={839},prediction=prediction})
      local c=G.hand:remove_card(G.hand.cards[1])
      c.config.center={key="m_glass",set="Enhanced"}
      G.play:emplace(c)
      G.STATE=G.STATES.HAND_PLAYED
    end}
  dofile("tests/ingame/autoplay_broken.lua")
  local function tick(n)
    for _=1,n do
      local e=table.remove(queue,1)
      if e then assert(e.func()) end
      love.update(0.25)
    end
  end
  local function log(name) return files["MortemQOLPlus/broken/"..name] or "" end
  tick(18)
  SMODS.draw_queued=true
  tick(6)
  assert(calls==0)
  SMODS.draw_queued=nil
  queue[#queue+1]={func=function()
    SMODS.cards_to_draw=7
    return true
  end}
  tick(7)
  assert(calls==0)
  SMODS.cards_to_draw=0
  tick(5)
  assert(calls==1 and plays==0 and #G.hand.cards==1,log("autoplay.log"))
  assert(G.hand.slots-#G.hand.cards==0) -- the deferred refill has no space
  G.CONTROLLER.locked=true
  tick(6)
  assert(plays==0)
  G.CONTROLLER.locked=false
  if mode=="timeout" then
    SMODS.cards_to_draw=7
    tick(490)
    assert(plays==0 and log("complete"):find("FAIL\nCOMPLETE reason=stuck_timeout"))
  elseif mode=="changed" then
    G.hand.cards[1]=fake.card(839,14,"Spades")
    tick(6)
    assert(plays==0 and log("complete"):find("FAIL\nCOMPLETE reason=fixture_changed"))
  else
    tick(7)
    assert(plays==1 and G.STATE==G.STATES.HAND_PLAYED,log("autoplay.log"))
    MQOL.verify.after_score(32)
    G.play.cards={}
    G.hand:emplace(fake.card(840,2,"Hearts"))
    pending=true
    G.STATE=G.STATES.SELECTING_HAND
    tick(6)
    assert(log("complete")=="")
    pending=false
    settled={snapshot_id="snap",play_id="play",actual_score=32,actual_money=0,
      legality="match",submission="match"}
    tick(12)
    assert(plays==1 and log("complete"):find("PASS\nCOMPLETE reason=complete cases=1 passed=1"),log("autoplay.log"))
  end
  assert(G.SETTINGS.GAMESPEED==4)
  assert(G.hand.config.card_limit==8 and not G.GAME.brs_everything_glass)
end
run("settled")
run("changed")
run("timeout")
print("test_broken_runner: ok")
