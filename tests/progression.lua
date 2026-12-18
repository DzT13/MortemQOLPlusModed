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
-- Only the host methods are stubs. The guards and order come from both
-- upstream set_ability wrappers and the upstream CardArea.emplace wrapper.
function CardArea:emplace(c)
  c.area=self
  return "inserted"
end
function Card:set_ability(center,initial,delay)
  assert(self.area and not initial and delay)
  self.config.center,self.config.center_key=center,center.key
  self.ability.set,self.ability.x_mult=center.set,2
  self.debuff=self.base.suit==G.GAME.blind.debuff.suit
end
SMODS={current_mod={},version="26.1002.0",Mods={balatro_reshuffled={version="0.3.2"}},
  Sticker=function(s) sticker=s end, Enhancement={take_ownership=function(_,k,v) enh[k]=v end},
  Edition={take_ownership=function(_,k,v) ed[k]=v end},
  has_enhancement=function(c,k) return c.config.center.key==k or c.extra==k end,
  pseudorandom_probability=function(_,key,n,d) prob={key,n,d}; return roll end}
local jokers,planets,borders,spectrals={},{},{},{}
SMODS.change_booster_limit=function(n) G.GAME.packs=(G.GAME.packs or 0)+n end
SMODS.change_voucher_limit=function(n) G.GAME.vouchers=(G.GAME.vouchers or 0)+n end
SMODS.Atlas,SMODS.Tag,SMODS.DrawStep=function() end,function() end,function() end
SMODS.Planet=function(def) planets[def.key]=def end
SMODS.Joker={take_ownership=function(_,k,v) jokers[k]=v end}
SMODS.Consumable=setmetatable({take_ownership=function(_,k,v) spectrals[k]=v end},
  {__call=function(_,def) borders[def.key]=def end})
function level_up_hand(_,k,_,amount)
  local h=G.GAME.hands[k]
  h.level=h.level+amount
end
function copy_card(c)
  local copy=copy_table(c)
  copy.add_to_deck,copy.start_materialize=function() end,function() end
  return copy
end
load("deck_modifier_data")
fresh()
for _,m in ipairs({"sticker_effects","item_rarity","deck_run_rules","win_bonus_effects","base_values",
  "new_planets","joker_tweaks","win_bonus_extras","spectral_no_negatives","secret_borders","secret_content","glass_joker_visual","secret_deck_mechanics"}) do load(m) end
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
    test="tests/progression.lua",live="d96dc1d baseline only",candidate_live="pending"})
end
local function cross_profile()
  local flags=encode(BRS.get_unlocked_effect_flags())
  for _,e in ipairs(BRS.WIN_BONUSES) do
    run(e.deck,G.P_STAKES[e.stake].order)
    local r=check()
    assert(encode(r.runtime.flags)==flags,"active deck affected global rewards")
    local f=r.runtime.flags
    assert((G.GAME.packs or 0)==(f.extra_pack_slot and 1 or 0))
    assert((G.GAME.vouchers or 0)==(f.extra_boss_voucher and 1 or 0))
    assert(G.GAME.interest_amount==f.interest_mult)
  end
end
assert(#BRS.get_unlocked_win_bonuses()==0)
for _,e in ipairs(BRS.WIN_BONUSES) do matrix(e) end

local function movement(options)
  run("b_brs_broken",1)
  G.GAME.blind.debuff={suit="Spades"}
  G.GAME.brs_lock_card_mods=options.lock
  G.GAME.brs_allow_secured_mod=options.bypass and 1
  G.P_CENTERS.m_glass={set="Enhanced",key="m_glass"}
  if options.missing then G.P_CENTERS.m_glass=nil end
  local c=G.hand.cards[1]
  setmetatable(c,{__index=Card})
  local key=options.key or "m_stone"
  local set=options.set or "Enhanced"
  c.ability={set=set,brs_border=options.border,perma_bonus=4}
  c.config={center={key=key,set=set},center_key=key}
  c.seal,c.extra="Gold",options.extra
  if c.extra then
    SMODS.optional_features={quantum_enhancements=true}
    SMODS.enh_cache={data={[c]={[key]=true,[c.extra]=true}}}
  end
  local s=MQOL.snapshot.build()
  local ok,data=MQOL.bridge.score(encode({snapshot=s,play={s.hand[1].id}}))
  assert(ok==1,data)
  local p=MQOL.json.decode(data)
  local entry=p.scoring_entry[1]
  assert(c.config.center.key==key and not c.area and entry.id==MQOL.snapshot.id(c))
  assert(CardArea.emplace(G.play,c)=="inserted")
  local actual=c.config.center.set=="Enhanced" and c.config.center.key or nil
  assert(entry.enh==actual and entry.debuff==c.debuff and c.seal=="Gold" and c.ability.perma_bonus==4)
  if options.convert then
    assert(actual=="m_glass" and c.ability.x_mult==BRS.get_unlocked_effect_flags().glass_xmult)
    assert(c.debuff and p.money_expected==0)
  else assert(c.config.center.key==key) end
  SMODS.optional_features,SMODS.enh_cache=nil,nil
end
for _,k in ipairs({"m_bonus","m_mult","m_lucky","m_stone","m_steel","m_gold","m_wild"}) do
  movement({key=k,convert=true})
end
movement({key="m_glass"})
movement({key="c_base",set="Default",lock=true,convert=true})
movement({border="brs_secured"})
movement({border="brs_secured",bypass=true,convert=true})
movement({border="brs_infected",convert=true})
movement({lock=true})
movement({extra="m_glass"})
movement({missing=true})
movement({set="Tarot"})
local suit={ability={set="Joker",effect="Suit Mult"}}
BRS.make_joker_glass(suit)
assert(suit.ability.brs_glass and suit.ability.effect=="Glass Card")
print("16 upstream play-entry guards and Glass Joker overlay passed")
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
cross_profile()
profile.all_unlocked=true
run("b_blue",6)
local f=BRS.get_unlocked_effect_flags()
assert(#BRS.get_unlocked_win_bonuses()==96 and f.mult_card==4 and f.wild_pick==2 and #f.start_jokers==3)
assert(f.destroy_dollars==10 and f.unlocked_tags.tag_brs_spiritual and f.unlocked_spectrals.c_brs_ward)
assert(G.GAME.interest_amount==2 and G.GAME.starting_params.play_limit==7)
effects()
cross_profile()
profile.brs.disabled_upgrades["b_brs_death|stake_gold"]=true
run("b_red",8)
assert(#BRS.get_unlocked_win_bonuses()==95 and not BRS.get_unlocked_effect_flags().jokers_respawn)
effects()
cross_profile()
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
-- Compare Planet targets and one-level propagation with the registered callbacks.
local tactics=dofile("src/consumables.lua")
local compared=0
for _,def in pairs(planets) do
  local hand=def.config.hand_type
  G.GAME.hands=setmetatable({}, {__index=function(t,k)
    rawset(t,k,{level=1,mult=1,chips=5,l_mult=1,l_chips=10})
    return t[k]
  end})
  local s=MQOL.snapshot.build()
  level_up_hand({ability={set="Planet"}},hand,false,1)
  for k in pairs(G.GAME.hands) do s.levels[k]={level=1,mult=1,chips=5,l_mult=1,l_chips=10} end
  local item={key="c_brs_"..def.key,hand_type=hand}
  s.consumables={item}
  local sim=tactics.planet(s,item,1,{1})
  for k,v in pairs(G.GAME.hands) do assert(sim.snapshot.levels[k].level==v.level,k) end
  compared=compared+1
end
assert(compared==9)
assert(jokers.j_hiker.config.extra==2 and not SMODS.showman("j_joker"))
local j=fake.joker(75,"j_stone",{stone_tally=3,extra=0.1})
assert(jokers.j_stone:calculate(j,{joker_main=true}).x_chips==1.3)
run("b_brs_steel",1)
local c=G.hand.cards[1]
c.juice_up=function() end
c.ability.brs_border="brs_secured"
assert(BRS.steel_mod_change_blocked(c,"border","brs_infected"))
assert(not BRS.steel_mod_change_blocked(c,"seal","Gold"))
c.seal="Gold"
assert(BRS.steel_mod_change_blocked(c,"seal","Red"))
function delay() end
function play_sound() end
function card_eval_status_text() end
function playing_card_joker_effects() end
G.C.SECONDARY_SET={}
local events={}
G.E_MANAGER.add_event=function(_,e) events[#events+1]=e.func end
local function drain()
  for _,fn in ipairs(events) do fn() end
  events={}
end
local count=0
for k,v in pairs(borders) do
  c.ability.brs_border="brs_secured"
  G.hand.highlighted={c}
  assert(v:can_use(c))
  local s=MQOL.snapshot.build()
  local sim=tactics.border_snapshot(s,"c_brs_"..k,s.hand[1].id)
  v:use(c)
  drain()
  assert(BRS.get_border(c)==sim.hand[1].border and #G.hand.highlighted==0)
  assert(G.GAME.brs_lock_card_mods and not BRS.secured_mod_allowed())
  count=count+1
end
assert(count==4)
-- Synthetic copy_card deliberately inherits both numeric identity hints.
c.ability.brs_border="brs_mirrored"
G.deck.config={card_limit=1}
G.deck.emplace=function(_,copy) assert(copy~=c) end
G.play.cards={c}
local ctx={after=true,full_hand={c}}
BRS.Borders.brs_mirrored:calculate(c,ctx)
drain()
local copy=assert(G.playing_cards[1])
assert(copy.ID==c.ID and copy.sort_id==c.sort_id and not BRS.get_border(copy))
assert(MQOL.snapshot.id(c)~=MQOL.snapshot.id(copy))
c.ability.brs_border="brs_repeating"
assert(BRS.Borders.brs_repeating:calculate(c,ctx))
assert(c.ability.brs_return_to_hand)
c.ability.brs_border="brs_secured"
assert(Card.shatter(c)==false)
-- Negative-free Immolate calls ease_dollars with its visible ability amount.
local paid
function ease_dollars(amount) paid=amount end
local immolate={ability={extra={dollars=17,destroy=5}},juice_up=function() end}
spectrals.immolate:use(immolate)
assert(paid==17 and #events==1)
G.jokers.config={card_limit=1}
G.jokers.cards={j}
assert(not spectrals.ankh:can_use({}) and not spectrals.wraith:can_use({}))
G.jokers.config.card_limit=2
assert(spectrals.ankh:can_use({}) and spectrals.wraith:can_use({}))
assert(not spectrals.hex:can_use({}) and spectrals.ectoplasm:can_use({eligible_editionless_jokers={j}}))
print("Nine Planets, four border Spectrals, Mirrored copy, Repeating, Secured and modified Spectral controls passed")
G.consumeables.cards={{config={center={key="c_immolate"}},ability=immolate.ability},
  {config={center={key="c_ankh"}},ability={}}}
local preview=tactics.spectral_effects(MQOL.snapshot.build())
assert(preview[1].dollars==paid and not preview[1].downside and preview[2].eligible)
profile.brs.disabled_upgrades["b_ghost|stake_purple"]=true
preview=tactics.spectral_effects(MQOL.snapshot.build())
assert(preview[1].destroy_up_to==5 and preview[2].downside=="destroy_other_jokers")
load("persistent_deck")
run("b_red",1)
G.GAME.hands.Pair.s_chips,G.GAME.hands.Pair.s_mult=10,2
G.GAME.seeded=true
local control={pb=13,b="brs_repeating"}
profile.brs.decks={b_red={cards={control,control},hands={Pair={level=3}}}}
G.deck=nil
function card_from_control()
  local x=fake.card(336831,7,"Diamonds")
  x.remove=function() end
  table.insert(G.playing_cards,x)
end
assert(BRS.is_persistent_progress_locked())
local old
for _=1,2 do
  BRS.load_persistent_deck_into_run()
  G.hand.cards=G.playing_cards
  local snap=MQOL.snapshot.build()
  local a,b=unpack(snap.hand)
  assert(a.id~=b.id and a.id~=old and a.perma.bonus==13 and b.border=="brs_repeating")
  assert(snap.levels.Pair.level==3 and snap.levels.Pair.chips==40 and snap.levels.Pair.mult==4)
  old=a.id
end
print("Persistent reconstruction, duplicate numeric hints and restored levels passed")
native.cleanup(tmp)
local data=table.concat(rows,"\n").."\n"
local path="docs/progression.jsonl"
if arg[3]=="--write" then
  local out=assert(io.open(path,"wb")); out:write(data); out:close()
else
  local input=assert(io.open(path,"rb")); assert(input:read("*a"):gsub("\r\n","\n")==data); input:close()
end
print("96 rule rows, 96 isolated rewards, mixed/full/disabled profiles and eight sticker callbacks passed")
