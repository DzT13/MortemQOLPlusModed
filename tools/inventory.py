"""Rebuild the review index from an unmodified Reshuffled checkout (Python 3.11+)."""
import json
import re
import subprocess
import sys
import tomllib
from pathlib import Path

root = Path(sys.argv[1])
sha = subprocess.check_output(["git", "-C", root, "rev-parse", "HEAD"], text=True).strip()
assert sha == "0008ff7b396ad4addabb3624aa3d4aa1fa534627"
assert not subprocess.check_output(["git", "-C", root, "status", "--porcelain"])
rows = []
seen = set()
outside = set("""blind_deck_tooltip border_tooltips consumable_rarities deck_atmosphere
deck_viewer glass_joker_visual item_drops item_rarity joker_rarities pack_sizes splash_logo
stake_tooltips tag_weights upgrades_tab deck_unlocks content_unlocks""".split())
implemented = "Implemented but not verified"
excluded = "Outside calculator scope, with justification"
unknown = "Unsupported"
approx = "Approximate"
score = "engine/src/score.rs"
tactics = "src/consumables.lua"
plan = "src/planner.lua"
hand = "engine/src/hand.rs"
base = "engine/tests/score_base.rs"
lua = "tests/lua/test_tactics.lua"


def add(key, symbol, phase, activation, fields="", impl=None, test=None, status=unknown,
        rng="unresolved", mutation="unresolved", todo=None, deps="Steamodded, Reshuffled"):
    if (path.stem in outside and symbol!="BRS.apply_glass_joker_visual") or status == excluded:
        status = excluded
        todo = "UI, acquisition or unlock only. Current owned objects are read after changes."
    if not todo:
        todo = ("Trace activation and mutations before supporting this path" if status == unknown
                else "Check callback order and differential replay on candidate DLL")
    # Evidence dimensions are deliberately independent. A source comparison
    # only establishes the controlled cases exercised by the named test.
    source_check = None
    if symbol in {"WIN_BONUSES", "NEW_PLANETS", "make_border_spectral",
                  "BRS.apply_run_deck_rules", "BRS.load_persistent_deck_into_run"}:
        source_check = "tests/progression.lua"
    if path.stem=="sticker_effects" and symbol=="EFFECTS":
        source_check = "tests/progression.lua"
    if path.stem=="wild_cards" and symbol=="EFFECTS":
        source_check = "tests/source_parity.lua"
    if symbol in {"apply_poly_emult","BRS.apply_glass_joker_visual","CardArea:emplace"} and impl:
        source_check = "tests/progression.lua"
    regression = test if test and (test.startswith("engine/tests/") or test.startswith("tests/lua/")) else None
    impact = ("excluded" if status==excluded else "unmodeled" if not impl
              else "scoring or selection" if impl.startswith("engine/") else "effective inputs" if impl=="src/snapshot.lua"
              else "tactics or future state")
    rows.append(dict(path=str(path), line=line, symbol=symbol, commit=sha, effect_key=key,
                     activation=activation, snapshot=fields.split(), context=phase,
                     randomness=rng, dependencies=deps, mutation=mutation, implementation=impl,
                     tests=test, status=status, remaining=todo, search_impact=impact,
                     evidence=dict(source_site=True,implementation=bool(impl),
                                   offline_source_pass=source_check,offline_regression_pass=regression,
                                   candidate_live="pending")))


def flag(key, condition):
    loc, test, phase, status = score, base, "play", implemented
    rng, mutation = "none", "score accumulator"
    if key in {"gold_card","retrigger_gold","interest_mult"}:
        loc, test, phase, status, mutation = plan,lua,"round end",approx,"conditional income"
    elif key == "planet_subhands":
        loc, test, phase, mutation = tactics,lua,"Planet use","direct hand levels"
    elif key == "discard_dollars":
        loc, test, phase, mutation = "src/discard.lua",None,"discard","cash per highlighted card"
    elif key in {"destroy_dollars","destroy_creates_tarot"}:
        phase,status,rng,mutation = "start_dissolve",approx,"depends on cause","cash or Tarot if space"
    elif key in {"glass_odds","glass_never_break"}:
        phase,status,rng,mutation = "after scoring",approx,"break roll","shatter without dissolve income"
    elif key == "edition_poly_emult":
        rng,status,test = "collection-time global modeled",approx,"engine/tests/live_update.rs"
    elif key == "wild_pick":
        rng,status,test = "Uniform subsets. Conditional Space weights. Repeated keys unverified",approx,"engine/tests/soak.rs"
    elif key in {"lucky_twice","retrigger_lucky"}:
        rng,status = "Lucky rolls",approx
    elif key in {"extra_pack_slot","extra_boss_voucher","first_shop_soul","unlocked_tags",
                 "unlocked_spectrals","start_jokers","choose_disabled_boss"}:
        loc,test,phase,status,mutation = None,None,"acquisition",excluded,"pool or shop"
    elif key=="spectral_no_negatives":
        loc,test,phase,status,rng,mutation = tactics,"tests/progression.lua","consumption",approx,"target-dependent","skip downside"
    elif key=="jokers_respawn":
        loc,test,phase,status,rng,mutation = None,None,"consumption or removal",unknown,"varies","card pool"
    add(key, "BRS.get_unlocked_effect_flags",phase,condition,"reshuffled.runtime.flags."+key,
        loc,test,status,rng,mutation)


def scan(module):
    global line, path
    path = module
    if path in seen:
        return
    seen.add(path)
    source = (root/path).read_text()
    line = 1
    add(path.stem, "module", "load", "main.lua load chain", todo="Review individual symbols below")
    current = path.stem
    for line, text in enumerate(source.splitlines(),1):
        if text.lstrip().startswith("--"):
            continue
        match = re.search(r"""(?:take_ownership\(|^\s*key\s*=\s*)['"]([^'"]+)""",text)
        if match:
            current = match[1]
            if path.stem=="new_hands":
                add(current,"evaluate","hand detection","qualifies in hand order","levels hand jokers",hand,base,implemented,"none","scoring indices")
            elif path.stem=="new_planets" and current!="planets":
                add(current,"NEW_PLANETS","use","held Planet","levels consumables",tactics,lua,implemented,"none","level and sublevels")
            elif path.stem=="spectral_no_negatives" and "take_ownership" in text:
                add(current,"take_ownership","consumption","held Spectral","consumables reshuffled.runtime.flags",
                    tactics,"tests/progression.lua",approx,"target-dependent","conditional consumption effects",
                    "No future target, creation or event order predicted")
            elif path.stem=="blind_tweaks":
                add(current,"debuff","hand legality","active Psychic","blind.key blind.disabled",
                    "engine/src/blinds.rs",base,implemented,"none","block unless exactly five")
            elif path.stem=="joker_tweaks" and current in {"j_hiker","j_stone"}:
                add(current,"take_ownership","individual or main","active Joker","jokers.ab",
                    "engine/src/jokers.rs",base,implemented,"none","permanent chips" if current=="j_hiker" else "X Chips from post-entry Stone tally")
            else:
                add(current,"registration","registration",text.strip())
        for m in re.finditer(r"(?:function\s+([\w.:]+)\s*\(|([\w.:]+)\s*=\s*function\s*\()",text):
            name=m[1] or m[2]
            if path.stem=="new_hands" and name in {"get_flush","flush_of_a_kind"}:
                add(name,name,"hand detection","Card:is_suit(suit, nil, true)","hand.suit hand.debuff hand.enhancements jokers",
                    hand,"tests/source_parity.lua",implemented,"none","ordered scoring membership",
                    "Retest debuffed Wild and natural suit on the candidate DLL")
            elif path.stem=="win_bonus_effects" and name=="apply_poly_emult":
                add(name,name,"playing card or post-Joker edition","positive global Mult and nonzero delta",
                    "reshuffled.effects.edition_poly_emult",score,"engine/tests/live_update.rs",approx,
                    "collection-time Mult modeled","add collected delta or multiply by edition X Mult",
                    "Compare held, Red seal and Gold owner callbacks on Windows")
            elif name=="CardArea:emplace" and path.stem=="secret_deck_mechanics":
                add("everything_glass",name,"before poker evaluation","playing area insertion after host emplace",
                    "reshuffled.runtime hand.enhancements hand.secured blind.debuff","engine/src/entry.rs",
                    "engine/tests/live_b93.rs",implemented,"none","new primary, blind recheck and Steel, Stone and enhanced tallies",
                    "Check live center and debuff trace, including conditional extra enhancements")
            elif name=="BRS.apply_glass_joker_visual":
                add("everything_glass",name,"Joker creation","Glass badge overwrites Suit Mult","jokers.ab",
                    "engine/src/jokers.rs","engine/tests/live_d96.rs",implemented,"none","ability.effect",
                    "Compare individual callbacks on ordinary and Glass suit Jokers")
            elif name=="BRS.apply_run_deck_rules":
                add(name,name,"run start","selected deck and stake plus enabled rewards",
                    "deck.back reshuffled.runtime blind.target","src/snapshot.lua","tests/progression.lua",
                    implemented,"none for scalar rules","effective limits, rules, interest and queued start effects",
                    "See docs/progression.jsonl. Shop acquisition and delayed start outcomes excluded")
            elif name=="BRS.load_persistent_deck_into_run":
                add(name,name,"run start","saved deck outside challenge","hand.id hand.border hand.perma levels",
                    "src/snapshot.lua","tests/progression.lua",implemented,"shuffle not predicted",
                    "new handles for reconstructed cards and effective levels")
            elif name=="copy_card" and path.stem=="secret_borders":
                add(name,name,"copy","source with optional destination","hand.id hand.border",
                    "src/snapshot.lua","tests/lua/test_identity.lua",implemented,"none","border and object handle")
            elif name=="sync_played_hand_limits":
                add(name,name,"setup","played hand size changes","reshuffled.max_played_cards reshuffled.max_discard",
                    "src/snapshot.lua","tests/lua/test_snapshot.lua",implemented,"none","selection capacity")
            elif name=="G.FUNCS.discard_cards_from_highlighted":
                add(name,name,"discard","per highlighted card","reshuffled.runtime.flags.discard_dollars",
                    "src/discard.lua",None,approx,"none","cash before original callback")
            elif name=="BRS.interest_payout":
                add(name,name,"cashout","interest enabled","round.dollars reshuffled.runtime.interest_per",
                    plan,lua,approx,"none","cash at current balance")
            elif name=="BRS.try_inf_ante_naninf_win":
                add(name,name,"win","infinite ante after Alter","reshuffled.runtime.infinite_ante",
                    None,None,unknown,"none","win flags and delayed win screen")
            elif name=="SMODS.trigger_effects":
                add(name,name,"effect application","ordered effect tables","jokers.stake jokers.ed",
                    "engine/src/jokers.rs",base,approx,"effect-dependent","accumulator and post_prob")
            else:
                add(name+"@"+str(line),name,"callback",text.strip())
        if path.stem=="wild_cards" and "weight = 1, result =" in text:
            add(text.split("result = ")[1].split("}")[0].strip("{ "), "EFFECTS",
                "main_scoring", "G.play, Wild enhancement", "hand.enh reshuffled.effects.wild_pick",
                score,"tests/source_parity.lua","Verified probability model",
                "uniform without replacement within one evaluation",
                "delayed cash after Bull and Bootstraps" if "dollars" in text else "chips or Mult",
                "Single invocation only. Check repeated keys and settled cash in focused and soak sessions.")
        if path.stem=="secret_content" and "pool_key = 'c_brs_" in text:
            add(text.split("'")[1],"make_border_spectral","use","one highlighted target",
                "hand.id hand.border hand.secured",tactics,lua,implemented,"none","replace border with locks bypassed")
        if path.stem=="deck_modifier_data":
            if 395<=line<=435 and (m:=re.match(r"\s+(\w+)\s*=",text)):
                flag(m[1],"unlocked and enabled win bonus")
            if m:=re.search(r"deck = '(\w+)', stake = '(\w+)'.*?label = '([^']+)'",text):
                add(m[1]+"."+m[2],"WIN_BONUSES","run setup",m[3],"reshuffled.runtime.flags",
                    "src/snapshot.lua","tests/progression.lua",approx,"none","effective flags or base rules",
                    "Account-wide eligibility and isolated reward tested. See docs/progression.jsonl for fields")
        if path.stem=="planet_values" and (m:=re.search(r"\['([^']+)'\] = \{ l_mult",text)):
            add(m[1],"PLANET_LEVELS","level up",text.strip(),"levels",tactics,lua,implemented,"none","level")
        if path.stem=="sticker_effects" and (m:=re.match(r"    (\w+) = \{$",text)) and line<=40:
            key=m[1]
            end=key in ("green","purple","black")
            loc=plan if end else "engine/src/jokers.rs"
            add(key,"EFFECTS","round end" if end else "Joker evaluation","stake sticker on active owner",
                "jokers.stake jokers.ab",None if key=="black" else loc,"tests/progression.lua" if end else base,
                unknown if key=="black" else approx if end or key=="gold" else implemented,
                "1/25" if key=="black" else "depends on Joker","edition" if key=="black" else "income" if end else "context effects",
                "Check Gold before returns, suppression, conditional Space and copied ability state" if key=="gold" else None)
        if path.stem=="secret_borders" and (m:=re.search(r"key = BRS.BORDER\.(\w+),",text)):
            add(m[1],"register_border","after or protection","played card with border",
                "hand.border hand.secured hand.enh hand.ed hand.seal",score,base,approx,
                "none" if m[1]=="secured" else "1/4 modified","conditional card event")
    runtime_keys = {"brs_" + k for k in (
        "inf_win_ante interest_per no_interest ante_dollar_tax lose_at_zero everything_glass "
        "glass_joker_odds remove_card_each_round max_deck_size lock_card_mods added_rarity "
        "deck_item_rarity shop_cost_mult ban_shop only_packs shop_playing_cards_only").split()}
    for key in sorted(set(re.findall(r"G\.GAME\.(brs_\w+)",source))):
        line=source[:source.index("G.GAME."+key)].count("\n")+1
        if key in runtime_keys:
            add(key,"G.GAME."+key,"runtime","run flag present","reshuffled.runtime",
                "src/snapshot.lua","tests/progression.lua",implemented,"none","observed run field",
                "Captures current state only. See deck table for future-state exclusions")
            continue
        add(key,"G.GAME."+key,"runtime","run flag present","reshuffled.runtime",
            todo="Check read and write sites against runtime fields. See audit for mapped subset.")
    for child in re.findall(r"""SMODS\.load_file\(['"]([^'"]+)""",source):
        scan(Path(child))


scan(Path("main.lua"))
for file in sorted((root/"lovely").glob("*.toml")):
    path=file.relative_to(root)
    for i,patch in enumerate(tomllib.loads(file.read_text())["patches"]):
        rule=patch["pattern"]
        line=[n for n,v in enumerate(file.read_text().splitlines(),1) if v=="[[patches]]"][i]
        interest="interest" in rule["pattern"]
        add(f"{path.stem}.{i}",rule["target"],"Lovely injection",rule["pattern"],
            "reshuffled.runtime" if interest else "",plan if interest else None,lua if interest else None,
            approx if interest else excluded,"none" if interest else "not evaluated","interest calculation" if interest else "display or shop")
with open("docs/reshuffled.jsonl","w") as out:
    for row in rows:
        print(json.dumps(row,ensure_ascii=False),file=out)
print(len(seen),"Lua modules,",len(rows),"review entries")
