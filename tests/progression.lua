-- luajit tests/progression.lua engine/target/release ../resh [--write]
-- Real 0.3.2 registrations and hooks under minimal game globals. Delayed
-- start events are captured but never executed. No player files or game RNG.
local fake=dofile("tests/lua/fake_game.lua")
local native=dofile("tests/lua/native_test.lua")
local tmp=native.stage(assert(arg[1]))
local root=assert(arg[2]).."/"
local pin="0008ff7b396ad4addabb3624aa3d4aa1fa534627"
local function load(name) dofile(root..name..".lua") end
MQOL={json=dofile("src/json.lua"),bridge=dofile("src/bridge.lua"),settings=dofile("src/settings.lua"),
  snapshot=dofile("src/snapshot.lua"),planner=dofile("src/planner.lua")}
assert(MQOL.bridge.load(tmp))
local encode=MQOL.json.encode
function copy_table(t)
  if type(t)~="table" then return t end
  local out={}
  for k,v in pairs(t) do out[k]=copy_table(v) end
  return out
end
local profile,wins={brs={}},{ }
function get_deck_win_stake(k) return wins[k] or 0 end
function get_starting_params() return {} end
function HEX(x) return x end
function localize() return "" end
function Event(e) return e end
function mod_mult(m) return m end
local queued,sticker,enh,ed={},nil,{},{}
local roll,prob=false
local function fresh()
  G=fake.new()
  G.play={config={}}
  G.hand.config={}
  G.hand.cards={G.hand.cards[1]}
  G.playing_cards={}
  G.GAME.hands["High Card"]={chips=5,mult=1,level=1}
  G.GAME.interest_amount,G.GAME.interest_cap=1,25
  G.GAME.modifiers,G.GAME.round_resets={}, {ante=3}
  G.GAME.dollars=17
  G.SETTINGS,G.PROFILES={profile=3},{[3]=profile}
  G.C,G.P_STAKES,G.FUNCS,G.P_CENTERS={},{},{},{}
  G.E_MANAGER={add_event=function(_,e) queued[#queued+1]=e.delay end}
  queued={}
  for i=1,8 do G.P_STAKES[BRS.stake_key_from_index(i)]={order=i} end
end
Card={get_chip_mult=function(c) return c.ability.mult or 0 end,get_chip_x_mult=function() return 0 end,
  get_end_of_round_effect=function() return {h_dollars=3} end}
CardArea,UIElement,Blind={},{},{modify_hand=function(_,_,_,_,m,c) return m,c,false end}
SMODS={current_mod={},version="26.1002.0",Mods={balatro_reshuffled={version="0.3.2"}},
  Sticker=function(s) sticker=s end, Enhancement={take_ownership=function(_,k,v) enh[k]=v end},
  Edition={take_ownership=function(_,k,v) ed[k]=v end},
  has_enhancement=function(c,k) return c.config.center.key==k end,
  pseudorandom_probability=function(_,key,n,d) prob={key,n,d}; return roll end}
load("deck_modifier_data")
fresh()
for _,m in ipairs({"base_values","item_rarity","deck_run_rules","win_bonus_effects","sticker_effects","secret_deck_mechanics"}) do load(m) end
assert(#BRS.WIN_BONUSES==96)
local function run(deck,i)
  fresh()
  G.GAME.selected_back.effect.center.key=deck
  G.GAME.stake=i
  G.GAME.starting_params=get_starting_params()
  BRS.apply_account_base_values()
  BRS.apply_run_deck_rules()
  return G.GAME
end
local function score(s,expected)
  local ok,raw=MQOL.bridge.score(encode({snapshot=s,play={s.hand[1].id}}))
  assert(ok==1,raw)
  local p=MQOL.json.decode(raw)
  assert(p.legal and p.expected==expected,tostring(p.expected).." vs "..expected)
end
local function check()
  local s=MQOL.snapshot.build()
  local r=s.reshuffled
  assert(r.enabled and not r.invalid_rules)
  assert(r.max_played_cards==BRS.get_account_base_values().played_hand_size and r.max_discard==r.max_played_cards)
  assert(encode(r.runtime.flags)==encode(BRS.get_unlocked_effect_flags()))
  local m,c=Blind:modify_hand(nil,nil,nil,1,5)
  score(s,(c+11)*m)
  assert(MQOL.planner.economy(s).interest_at_current_balance==BRS.interest_payout())
  return r,m,c
end
local deck_lines,lines={},{}
local line=0
for text in io.lines(root.."deck_modifier_data.lua") do
  line=line+1
  local deck,stake=text:match("deck = '([^']+)', stake = '([^']+)'")
  if deck then lines[deck.."|"..stake]=line end
  local key=text:match("^    (b_%w+[%w_]*) = {")
  if key then deck_lines[key]=line end
end
local rows,seen={},{}
local function matrix(e)
  local game=run(e.deck,G.P_STAKES[e.stake].order)
  local deck,stake=BRS.get_deck_rules(),BRS.get_stake_run_rules()
  local key=BRS.win_bonus_toggle_key(e)
  assert(not seen[key] and BRS.get_win_bonus_entry(e.deck,e.stake)==e)
  seen[key]=true
  local r=check()
  local rt,n,p=r.runtime,deck.negative,deck.positive
  assert(rt.blind_mult==stake.blind_mult and rt.added_rarity==stake.added_rarity)
  assert(rt.win_ante==stake.win_ante or rt.infinite_ante and stake.win_ante==math.huge)
  assert(rt.shop_ban==n.ban_shop and rt.only_packs==p.only_packs)
  assert(rt.playing_only==not not n.shop_playing_cards_only and rt.shop_cost_mult==(n.shop_cost_mult or 1))
  assert(rt.interest_per==(p.interest_per or 5) and rt.deck_rarity==(n.item_rarity or 0))
  assert(not p.free_rerolls or game.starting_params.reroll_cost==0)
  assert(rt.glass_jokers==not not n.everything_glass and rt.lock==not not n.lock_card_mods)
  assert(rt.tax==not not n.ante_dollar_tax and rt.lose_at_zero==not not n.lose_at_zero)
  assert(rt.remove_each_round==not not n.remove_card_each_round and rt.deck_cap==p.max_deck_size)
  assert(r.halve_base_mult==not not n.halve_base_mult and r.halve_base_chips==not not n.halve_base_chips)
  assert(BRS.get_item_rarity()==rt.added_rarity+rt.deck_rarity)
  assert(#queued==(p.start_joker and 1 or 0)+(n.everything_glass and 1 or 0))
  local reward=copy_table(e)
  reward.label,reward.loc=nil,nil
  local rules=copy_table(stake)
  if rt.infinite_ante then rules.win_ante="infinite" end
  rows[#rows+1]=encode({source=pin,deck=e.deck,stake=e.stake,negative=n,positive=p,stake_rules=rules,
    reward=reward,deck_line=assert(deck_lines[e.deck]),reward_line=assert(lines[key]),file="deck_modifier_data.lua",
    runtime={shop_ban=rt.shop_ban,only_packs=rt.only_packs,playing_only=rt.playing_only,shop_cost_mult=rt.shop_cost_mult,
      queued_delays=queued,interest_per=rt.interest_per,rarity=BRS.get_item_rarity(),infinite_ante=rt.infinite_ante},
    test="tests/progression.lua",live="pending"})
end
assert(#BRS.get_unlocked_win_bonuses()==0)
for _,e in ipairs(BRS.WIN_BONUSES) do matrix(e) end
local function effects()
  local r,m,chips=check()
  local c=G.hand.cards[1]
  for _,key in ipairs({"mult","bonus","glass","steel","stone"}) do
    c.config.center={key="m_"..key,set="Enhanced"}
    c.ability={effect=key:sub(1,1):upper()..key:sub(2).." Card",set="Enhanced",mult=key=="mult" and 4 or 0,bonus=key=="bonus" and 30 or 0}
    c.base.nominal=11
    local reps=enh[key]:calculate(c,{repetition=true,cardarea=G.play}) and 2 or 1
    local x,y=chips,m
    for _=1,reps do
      x=(x+Card.get_chip_bonus(c))*math.max(1,Card.get_chip_x_bonus(c))
      y=(y+Card.get_chip_mult(c))*math.max(1,Card.get_chip_x_mult(c))
    end
    score(MQOL.snapshot.build(),x*y)
  end
  c.config.center={key="m_gold",set="Enhanced"}
  c.ability={effect="Gold Card",h_dollars=3}
  assert(MQOL.planner.economy(MQOL.snapshot.build()).held_gold==Card.get_end_of_round_effect(c).h_dollars)
  c.config.center={key="c_base",set="Default"}
  for _,key in ipairs({"foil","holo","polychrome"}) do
    c.edition={key="e_"..key,x_mult=1.5,chips=50,mult=10}
    mult=m
    local v=ed[key]:calculate(c,{main_scoring=true,cardarea=G.play})
    score(MQOL.snapshot.build(),(chips+11+(v.chips or 0))*(v.x_chips or 1)*(m+(v.mult or v.mult_mod or 0))*(v.x_mult or 1))
  end
  c.config.center={key="m_lucky",set="Enhanced"}
  SMODS.pseudorandom_probability(c,"lucky",1,5)
  assert(prob[2]==(r.effects.lucky_twice and 2 or 1))
  assert(BRS.glass_can_break()==not r.effects.glass_never_break)
end
profile.all_unlocked=true
for _,entry in ipairs(BRS.WIN_BONUSES) do
  local disabled={}
  for _,e in ipairs(BRS.WIN_BONUSES) do if entry~=e then disabled[BRS.win_bonus_toggle_key(e)]=true end end
  profile.brs.disabled_upgrades=disabled
  run("b_yellow",2)
  assert(#BRS.get_unlocked_win_bonuses()==1 and BRS.get_unlocked_win_bonuses()[1]==entry)
  assert(BRS.get_item_rarity_breakdown().win_bonuses==(entry.item_rarity or 0))
  effects()
end
profile.all_unlocked=false
wins={b_red=4,b_blue=3,b_brs_death=6}
profile.brs.disabled_upgrades={}
run("b_magic",1)
assert(#BRS.get_unlocked_win_bonuses()==13)
effects()
profile.all_unlocked=true
run("b_blue",6)
local f=BRS.get_unlocked_effect_flags()
assert(#BRS.get_unlocked_win_bonuses()==96 and f.mult_card==4 and f.wild_pick==2 and #f.start_jokers==3)
assert(f.destroy_dollars==10 and f.unlocked_tags.tag_brs_spiritual and f.unlocked_spectrals.c_brs_ward)
assert(G.GAME.interest_amount==2 and G.GAME.starting_params.play_limit==7)
effects()
profile.brs.disabled_upgrades["b_brs_death|stake_gold"]=true
run("b_red",8)
assert(#BRS.get_unlocked_win_bonuses()==95 and not BRS.get_unlocked_effect_flags().jokers_respawn)
effects()
for stake,v in pairs({white={"chips",5},red={"mult",1},green={"dollars",1},purple={"dollars",3},
  blue={"x_chips",1.1},orange={"x_mult",1.1},black={},gold={}}) do
  local j=fake.joker(42,"j_joker",{brs_stake=stake})
  function j:set_edition(k) assert(k=="e_negative"); self.edition={negative=true} end
  assert(not sticker:calculate(j,{end_of_round=true,blueprint=true}))
  if stake=="gold" then
    assert(sticker:calculate(j,{retrigger_joker_check=true,other_card=j}).repetitions==1)
    assert(not sticker:calculate(j,{retrigger_joker_check=true,other_card={}}))
  elseif stake=="black" then
    assert(not sticker:calculate(j,{end_of_round=true}) and prob[3]==25)
    roll=true
    assert(sticker:calculate(j,{end_of_round=true}) and j.edition.negative)
    assert(not sticker:calculate(j,{end_of_round=true}))
  else
    local ctx=v[1]=="dollars" and {end_of_round=true} or {joker_main=true}
    assert(sticker:calculate(j,ctx)[v[1]]==v[2])
  end
end
native.cleanup(tmp)
local data=table.concat(rows,"\n").."\n"
local path="docs/progression.jsonl"
if arg[3]=="--write" then
  local out=assert(io.open(path,"wb")); out:write(data); out:close()
else
  local input=assert(io.open(path,"rb")); assert(input:read("*a"):gsub("\r\n","\n")==data); input:close()
end
print("96 rule rows, 96 isolated rewards, mixed/full/disabled profiles and eight sticker callbacks passed")
