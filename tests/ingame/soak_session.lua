-- Test-only instrumentation. Nothing in src/ loads this module.
local M = {}
local decks={"b_red","b_blue","b_yellow","b_black","b_nebula","b_magic","b_ghost","b_abandoned",
  "b_brs_broken","b_brs_steel","b_brs_bloody","b_brs_death"}
local profiles={baseline=true,mixed=true,all=true,secret=true,stickers=true,borders=true,extended=true,mixed_effects=true}

local fs, now = love.filesystem, love.timer.getTime
local function number(name, default)
  local value = tonumber(os.getenv("MQOL_"..name) or "") or default
  assert(value >= 0 and value == math.floor(value), "invalid MQOL_"..name)
  return value
end

local function measure(t, ms)
  t.samples = (t.samples or 0)+1
  t.total_ms = (t.total_ms or 0)+ms
  t.peak_ms = math.max(t.peak_ms or 0, ms)
end

function M.open()
  local hands = number("HANDS",1000)
  local config = {hands=hands, runs=number("RUNS",0), seconds=number("SECONDS",0)}
  config.profile=os.getenv("MQOL_PROFILE") or "mixed"
  assert(profiles[config.profile],"unknown MQOL_PROFILE")
  config.matrix=number("MATRIX",0)==1
  config.deck=os.getenv("MQOL_DECK")
  if config.deck then
    local valid=false
    for _,key in ipairs(decks) do if key==config.deck then valid=true end end
    assert(valid,"invalid MQOL_DECK")
  end
  if os.getenv("MQOL_STAKE") then
    config.stake=number("STAKE",0)
    assert(config.stake>=1 and config.stake<=8,"invalid MQOL_STAKE")
  end
  assert(not config.matrix or not (config.deck or config.stake),"clear MQOL_DECK and MQOL_STAKE for the matrix")
  config.slow_ms=number("SLOW_MS",1000)
  config.trace=number("TRACE",0)==1
  if config.matrix then hands,config.hands=96,96 end
  assert(hands+config.runs+config.seconds>0, "set at least one stop condition")
  local seed = number("SEED",os.time())
  local root = "MortemQOLPlus/soak/"..os.date("!%Y%m%d-%H%M%S").."-"..seed
  local dir, i = root, 1
  while fs.getInfo(dir) do i=i+1; dir=root.."-"..i end
  assert(fs.createDirectory(dir))
  local build = SMODS.load_file("tests/ingame/soak_build.lua")
  local t = {seed=seed, session=dir:match("[^/]+$"), target=config, build=build and build() or {},
    frames={}, search={}, coverage={}, activated={}, combinations={}, errors=0, random_calls=0, random_call_plays=0,
    hands=0, runs=0, game_over_restarts=0, forced_restarts=0, stuck_recoveries=0, jokers={}}
  local s = {data=t, rng=love.math.newRandomGenerator(seed)}
  local started, paused, pause_time = now(), nil, 0
  local trace=assert(SMODS.load_file("tests/ingame/trace.lua"))()
  local restore, inflight, calls, search_time, search_start, requested, search_request
  local function events(event,row)
    row.event,row.run,row.index=event,t.runs,t.hands+1
    row.play_id=inflight and inflight.play_id
    s.row("events.jsonl",row)
  end
  function s.append(file, text) assert(fs.append(dir.."/"..file,text)) end
  function s.row(file, value) s.append(file,MQOL.json.encode(value).."\n") end
  function s.log(text) s.append("autoplay.log",text.."\n") end
  function s.hit(key) t.coverage[key]=(t.coverage[key] or 0)+1 end
  function s.frame(dt) measure(t.frames,dt*1000) end
  function s.hold()
    if fs.getInfo("MortemQOLPlus/hold") then paused=paused or now(); return true end
    if paused then pause_time=pause_time+now()-paused; paused=nil end
    return false
  end
  function s.elapsed() return (paused or now())-started-pause_time end
  function s.stop(next_run)
    if config.matrix and t.hands>=96 then return "matrix" end
    if hands>0 and t.hands>=hands then return "hands" end
    if config.seconds>0 and s.elapsed()>=config.seconds then return "time" end
    if next_run and config.runs>0 and t.runs>=config.runs then return "runs" end
  end
  function s.install()
    assert(G.SETTINGS.profile==3 and MQOL.bridge.available(), "profile 3 and native engine required")
    assert(BRS and BRS.WIN_BONUSES and BRS.get_unlocked_win_bonuses, "missing Reshuffled")
    t.mods={}
    for id,mod in pairs(SMODS.Mods or {}) do
      if mod.can_load~=false then t.mods[id]=tostring(mod.version or "unknown") end
    end
    t.game,t.smods=G.VERSION,SMODS.version
    local old_rng, old_bonuses = pseudorandom, BRS.get_unlocked_win_bonuses
    local start, poll = MQOL.bridge.search_start, MQOL.bridge.search_poll
    local old_write, old_session, old_audit = MQOL.verify._write, MQOL.verify.session, MQOL.verify.audit_estimates
    local old_mode, old_assist, old_speed=MQOL.settings.mode(), MQOL.settings.assist(), G.SETTINGS.GAMESPEED
    local old_submit=MQOL.verify.on_submit
    local restore_trace=trace.install(events,function(key)
      t.activated[key]=(t.activated[key] or 0)+1
    end,config.trace)
    MQOL.verify.on_submit=function(entry)
      if not inflight then return end
      inflight.play_id=entry.play_id
      inflight.snapshot_id=entry.snapshot_id
      s.row("submitted.jsonl",entry)
    end
    restore=function()
      restore_trace()
      MQOL.verify.on_submit=old_submit
      pseudorandom, BRS.get_unlocked_win_bonuses=old_rng,old_bonuses
      MQOL.bridge.search_start,MQOL.bridge.search_poll=start,poll
      MQOL.verify._write,MQOL.verify.session,MQOL.verify.audit_estimates=old_write,old_session,old_audit
      G.SETTINGS.GAMESPEED=old_speed
      MQOL.settings.set_mode(old_mode)
      MQOL.settings.set_assist(old_assist)
    end
    MQOL.verify._write,MQOL.verify.session,MQOL.verify.audit_estimates=s.append,t.session,true
    -- Count forwarded calls, including repeated keys. Never inspect arguments,
    -- return values, pseudoseeds or the shared random state.
    pseudorandom=function(...)
      if inflight then calls=calls+1 end
      return old_rng(...)
    end
    local search_id
    MQOL.bridge.search_start=function(...)
      search_start, search_time, search_request=now(),nil,select(1,...)
      search_id=start(...)
      return search_id
    end
    MQOL.bridge.search_poll=function(...)
      local code,data=poll(...)
      if code==1 and search_start and search_id==select(1,...) then
        search_time=(now()-search_start)*1000
        measure(t.search,search_time)
        local id=t.session.."/poll/"..t.search.samples
        s.row("timings.jsonl",{id=id,ms=search_time,search_id=tostring(search_id),run=t.runs,index=t.hands+1})
        if search_time>=config.slow_ms and search_request then
          s.row("slow.jsonl",{id=id,ms=search_time,search_id=tostring(search_id),
            run=t.runs,index=t.hands+1,request=MQOL.json.decode(search_request),
            result=data and MQOL.json.decode(data)})
        end
        search_start=nil
      end
      return code,data
    end
    s.checkpoint()
  end

  -- No changes to saved unlocks. Use upstream aggregation for every overlay.
  function s.run()
    assert(G.SETTINGS.profile==3)
    t.runs=t.runs+1
    local upgrades, keys={},{}
    for _,e in ipairs(BRS.WIN_BONUSES) do
      local enabled=config.profile=="all" or config.profile=="extended" and (e.base or {}).played_hand_size
        or (config.profile=="mixed" or config.profile=="mixed_effects" or config.profile=="secret")
          and s.rng:random()<0.5
      if enabled then
        upgrades[#upgrades+1]=e
        keys[#keys+1]=BRS.win_bonus_toggle_key(e)
      end
    end
    BRS.get_unlocked_win_bonuses=function() return upgrades end
    local index=config.matrix and math.floor(t.hands/8)+1 or s.rng:random(config.profile=="secret" and 9 or 1,#decks)
    local deck=config.deck or decks[index]
    local run={run=t.runs,deck=deck,stake=config.stake or config.matrix and t.hands%8+1 or s.rng:random(1,8),
      seed="MQOL"..s.rng:random(1000,9999),upgrades=keys,profile=config.profile}
    requested=run
    s.row("runs.jsonl",run)
    local center=assert(G.P_CENTERS[deck])
    G.GAME.viewed_back=Back(center)
    return {stake=run.stake,seed=run.seed,deck_choice=center}
  end

  function s.begin(snapshot,play,selection)
    local r=snapshot.reshuffled
    local state=MQOL.live.state()
    local result=state.result or {}
    local mode=MQOL.settings.mode()
    local best=result.best and result.best.play
    local optimality=result.search_optimality or state.status
    local legal=best and M.legal(snapshot,best,true)
    inflight={run=t.runs,index=t.hands+1,selection=selection,play=play,mode=mode,
      limit=r.max_played_cards,discard_limit=r.max_discard,deck=snapshot.deck.back,stake=r.runtime.stake,
      search_ms=search_time,search_id=tostring(search_id),optimality=optimality,best_legal=legal,blocked=result.blocked,
      order_exact=result.order_exact,safe_money=state.safe_money_fallback_active}
    local combo=inflight.deck.."|"..tostring(inflight.stake)
    inflight.combo=combo
    assert(requested and requested.deck==inflight.deck and requested.stake==inflight.stake,"unexpected actual deck or stake "..combo)
    inflight.upgrades=requested.upgrades
    inflight.flags=r.runtime.flags
    local request=search_request and MQOL.json.decode(search_request) or state.snapshot
    local binding={request=request,result=result,hand=inflight,selected=snapshot,
      snapshot_id=t.session.."-"..inflight.index.."/search"}
    s.row("bindings.jsonl",binding)
    events("selected",{hand=trace.hand(),play=play})
    calls=0
    for _,key in ipairs({"mode."..mode,"cards."..#play,"limit."..r.max_played_cards,
      "discard_limit."..r.max_discard,"search."..optimality,"deck."..snapshot.deck.back,
      "stake."..tostring(r.runtime.stake),"wild_pick."..r.effects.wild_pick,"selection."..selection}) do s.hit(key) end
    if state.safe_money_fallback_active then s.hit("safe_money_fallback") end
    local chosen={}
    for _,id in ipairs(play) do chosen[id]=true end
    for _,c in ipairs(snapshot.hand) do
      local area=chosen[c.id] and "played." or "held."
      if c.border then s.hit(area..c.border) end
      if c.enh then s.hit(area..c.enh) end
      if c.enh=="m_wild" and c.debuff then s.hit(area.."debuffed_wild") end
      if c.extra_enhancement then s.hit(area.."extra_enhancement") end
      if c.ed then s.hit(area..c.ed) end
      if c.seal then s.hit(area..c.seal) end
    end
    for _,j in ipairs(snapshot.jokers) do
      if j.stake then s.hit("sticker."..j.stake) end
      if j.key then t.jokers[j.key]=(t.jokers[j.key] or 0)+1 end
    end
    if legal==false or not best then
      s.hit(best and "illegal_recommendation" or "no_recommendation")
      s.row("search.jsonl",binding)
      assert(legal~=false,"illegal recommendation")
    end
    assert(M.legal(snapshot,play,false),"illegal selected cards")
  end

  function s.settle(last)
    assert(inflight and inflight.play_id==last.play_id and inflight.snapshot_id==last.snapshot_id,
      "unbound settlement")
    inflight.verification=last
    t.combinations[inflight.combo]=(t.combinations[inflight.combo] or 0)+1
    if last.hand then s.hit("hand."..last.hand) end
    assert(inflight and not MQOL.verify.pending())
    t.hands=t.hands+1
    inflight.random_calls=calls
    t.random_calls=t.random_calls+calls
    if calls>0 then t.random_call_plays=t.random_call_plays+1 end
    s.row("plays.jsonl",inflight)
    inflight=nil
    if t.hands%10==0 then s.checkpoint() end
  end
  function s.checkpoint()
    t.active_seconds=s.elapsed()
    t.comparisons,t.diagnostics=MQOL.verify.counts(),MQOL.verify.diagnostics()
    assert(fs.write(dir.."/summary.json",MQOL.json.encode(t).."\n"))
    s.log(string.format("hands=%d runs=%d mismatch=%d calls=%d",t.hands,t.runs,t.comparisons.mismatch,t.random_calls))
  end
  function s.finish(reason,err)
    t.stop_reason=reason
    if config.matrix and reason=="matrix" then
      for _,deck in ipairs(decks) do
        for i=1,8 do assert(t.combinations[deck.."|"..i]==1,"incomplete matrix") end
      end
    end
    if err then
      t.errors=t.errors+1
      t.error=tostring(err)
      s.log("autoplay error "..t.error)
      local ok,snapshot=pcall(MQOL.snapshot.build)
      s.row("error.jsonl",{snapshot=ok and snapshot or nil,error=t.error,hand=inflight,
        objects=trace.hand(),snapshot_error=not ok and tostring(snapshot) or nil,requested=requested})
    end
    if restore then restore(); restore=nil end
    s.checkpoint()
    if not err then assert(fs.write(dir.."/COMPLETE",reason.."\n")) end
  end
  return s
end

function M.legal(snapshot,ids,advice)
  if #ids==0 or #ids>snapshot.reshuffled.max_played_cards then return false end
  local hand,seen={},{}
  for _,c in ipairs(snapshot.hand) do if hand[c.id] then return false end; hand[c.id]=c end
  for _,id in ipairs(ids) do
    if seen[id] or not hand[id] or (advice and hand[id].hidden) then return false end
    seen[id]=true
  end
  for _,c in ipairs(snapshot.hand) do if c.forced and not seen[c.id] then return false end end
  return true
end
return M
