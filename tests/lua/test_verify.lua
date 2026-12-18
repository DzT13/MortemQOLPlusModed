-- Usage: luajit tests/lua/test_verify.lua
local fake = dofile("tests/lua/fake_game.lua")

local function setup(score_json, status)
  G = fake.new()
  MQOL = {}
  MQOL.settings = dofile("src/settings.lua")
  MQOL.json = dofile("src/json.lua")
  MQOL.snapshot = dofile("src/snapshot.lua")
  MQOL.bridge = {
    available = function() return true end,
    score = function() return status or 1, score_json end,
  }
  MQOL.verify = dofile("src/verify.lua")
  local written = {}
  MQOL.verify._write = function(file, text) written[#written + 1] = { file = file, text = text } end
  return written
end

local function pred(extra)
  local p = { floor = 64, expected = 64, ceiling = 64, legal = true, has_chance = false, approximate = {} }
  for k, v in pairs(extra or {}) do p[k] = v end
  return p
end

local tests = {}

local function money_pred(extra)
  local p = pred({ money_floor = 3, money_expected = 3, money_ceiling = 3 })
  for k, v in pairs(extra or {}) do p[k] = v end
  return p
end

local MONEY_JSON = '{"floor":64,"expected":64,"ceiling":64,"legal":true,"has_chance":false,"approximate":[],"money_floor":3,"money_expected":3,"money_ceiling":3}'

local function play_and_score(json)
  local written = setup(json or MONEY_JSON)
  G.GAME.dollars = 10
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  G.STATE = G.STATES.HAND_PLAYED
  MQOL.verify.after_score(64)
  return written
end

function tests.money_exact_match()
  setup()
  assert(MQOL.verify.compare_money(money_pred(), 3) == "match")
  assert(MQOL.verify.compare_money(money_pred(), 3 + 1e-12) == "match")
end

function tests.money_exact_mismatch()
  setup()
  assert(MQOL.verify.compare_money(money_pred(), 4) == "mismatch")
end

function tests.money_range_match()
  setup()
  local p = money_pred({ money_floor = 0, money_expected = 1.3, money_ceiling = 20 })
  assert(MQOL.verify.compare_money(p, 0) == "match")
  assert(MQOL.verify.compare_money(p, 20) == "match")
end

function tests.money_outside_range_mismatches()
  setup()
  local p = money_pred({ money_floor = 0, money_expected = 1.3, money_ceiling = 20 })
  assert(MQOL.verify.compare_money(p, 21) == "mismatch")
  assert(MQOL.verify.compare_money(p, -1) == "mismatch")
end

function tests.money_approximate_never_mismatches()
  setup()
  assert(MQOL.verify.compare_money(money_pred({ approximate = { "lobby" } }), 99) == "approximate")
end

function tests.tick_waits_for_hand_played_to_end()
  play_and_score()
  local before = MQOL.verify.counts().match
  G.GAME.dollars = 13
  MQOL.verify.tick()
  assert(MQOL.verify.counts().match == before, "compared too early")
  G.STATE = G.STATES.DRAW_TO_HAND
  MQOL.verify.tick()
  assert(MQOL.verify.counts().match == before + 1)
  MQOL.verify.tick()
  assert(MQOL.verify.counts().match == before + 1, "compared twice")
end

function tests.money_mismatch_writes_line_with_actual_money()
  local written = play_and_score()
  G.GAME.dollars = 99
  G.STATE = G.STATES.NEW_ROUND
  MQOL.verify.tick()
  assert(#written == 1 and written[1].file == "verify.jsonl")
  local line = MQOL.json.decode(written[1].text)
  assert(line.actual_money == 89 and line.prediction.money_expected == 3 and line.actual == nil)
  assert(MQOL.verify.counts().mismatch == 1)
end

function tests.new_play_discards_uncompared_money()
  play_and_score()
  local before = MQOL.verify.counts().match
  MQOL.verify.before_play()
  G.STATE = G.STATES.DRAW_TO_HAND
  G.GAME.dollars = 500
  MQOL.verify.tick()
  assert(MQOL.verify.counts().mismatch == 0, "compared a stale balance")
  assert(MQOL.verify.counts().match == before)
end

function tests.quit_mid_hand_discards_money_comparison()
  local written = play_and_score()
  -- Game:delete_run sets the state to -1, drops unpaid money, and a new game starts.
  G.STATE = -1
  G.GAME = { dollars = 4 }
  MQOL.verify.tick()
  G.STATE = G.STATES.DRAW_TO_HAND
  MQOL.verify.tick()
  assert(MQOL.verify.counts().mismatch == 0, "false mismatch after quitting")
  assert(#written == 0)
end

function tests.leaving_the_run_discards_money_comparison()
  play_and_score()
  G.STAGE = G.STAGES.MAIN_MENU
  G.STATE = G.STATES.DRAW_TO_HAND
  G.GAME = { dollars = 4 }
  MQOL.verify.tick()
  assert(MQOL.verify.counts().mismatch == 0)
end

function tests.round_end_state_still_compares()
  play_and_score()
  G.GAME.dollars = 13
  G.STATE = G.STATES.NEW_ROUND
  MQOL.verify.tick()
  assert(MQOL.verify.counts().match == 2)
end

function tests.assist_off_records_nothing()
  setup(MONEY_JSON)
  MQOL.settings.init({ assist = false })
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(1)
  assert(MQOL.verify.counts().mismatch == 0 and MQOL.verify.counts().match == 0)
end

function tests.tick_finishes_a_play_when_assist_goes_off()
  play_and_score()
  local before = MQOL.verify.counts().match
  MQOL.settings.init({ assist = false })
  G.GAME.dollars = 13
  G.STATE = G.STATES.DRAW_TO_HAND
  MQOL.verify.tick()
  assert(MQOL.verify.counts().match == before + 1)
end

function tests.tick_error_does_not_raise()
  play_and_score()
  G.GAME = nil
  G.STATE = G.STATES.SELECTING_HAND
  MQOL.verify.tick()
end

function tests.exact_match_within_1e_9()
  setup()
  assert(MQOL.verify.compare(pred(), 64) == "match")
  assert(MQOL.verify.compare(pred(), 64 * (1 + 1e-10)) == "match")
end

function tests.exact_mismatch_outside_1e_9()
  setup()
  assert(MQOL.verify.compare(pred(), 64.01) == "mismatch")
  assert(MQOL.verify.compare(pred(), 0) == "mismatch")
end

function tests.chance_inside_range_matches()
  setup()
  local p = pred({ floor = 16, expected = 80, ceiling = 336, has_chance = true })
  assert(MQOL.verify.compare(p, 16) == "match")
  assert(MQOL.verify.compare(p, 336) == "match")
  assert(MQOL.verify.compare(p, 100) == "match")
end

function tests.chance_outside_range_mismatches()
  setup()
  local p = pred({ floor = 16, expected = 80, ceiling = 336, has_chance = true })
  assert(MQOL.verify.compare(p, 15) == "mismatch")
  assert(MQOL.verify.compare(p, 337) == "mismatch")
end

function tests.approximate_never_counts_as_mismatch()
  setup()
  assert(MQOL.verify.compare(pred({ approximate = { "lobby" } }), 1) == "approximate")
end

function tests.illegal_prediction_and_zero_actual_match()
  setup()
  local p = pred({ floor = 0, expected = 0, ceiling = 0, legal = false })
  assert(MQOL.verify.compare(p, 0) == "match")
  assert(MQOL.verify.compare(p, 5) == "mismatch")
end

function tests.naneinf_prediction_with_infinite_actual_matches()
  setup()
  local p = pred({ floor = "naneinf", expected = "naneinf", ceiling = "naneinf" })
  assert(MQOL.verify.compare(p, math.huge) == "match")
  assert(MQOL.verify.compare(p, 0 / 0) == "match")
  assert(MQOL.verify.compare(p, 100) == "mismatch")
end

function tests.finite_prediction_with_infinite_actual_mismatches()
  setup()
  assert(MQOL.verify.compare(pred(), math.huge) == "mismatch")
end

function tests.mismatch_writes_replayable_line()
  local written = setup('{"floor":64,"expected":64,"ceiling":64,"legal":true,"has_chance":false,"approximate":[]}')
  G.hand.highlighted = { G.hand.cards[1], G.hand.cards[2] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(99)
  assert(#written == 1 and written[1].file == "verify.jsonl")
  local line = MQOL.json.decode(written[1].text)
  assert(line.actual == 99 and line.prediction.expected == 64)
  assert(line.play[1] == 1 and line.play[2] == 2)
  assert(line.snapshot.schema == 1)
  assert(written[1].text:sub(-1) == "\n")
  assert(MQOL.verify.counts().mismatch == 1)
end

function tests.match_writes_nothing_and_counts()
  local written = setup('{"floor":64,"expected":64,"ceiling":64,"legal":true,"has_chance":false,"approximate":[]}')
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(64)
  assert(#written == 0)
  assert(MQOL.verify.counts().match == 1)
end

function tests.approximate_difference_logged_separately()
  local written = setup('{"floor":64,"expected":64,"ceiling":64,"legal":true,"has_chance":false,"approximate":["lobby"]}')
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(70)
  assert(#written == 1 and written[1].file == "verify_approximate.jsonl")
  assert(MQOL.verify.counts().approximate == 1 and MQOL.verify.counts().mismatch == 0)
end

function tests.hidden_joker_does_not_emit_false_out_of_bounds_warning()
  local written = setup('{"floor":16,"expected":16,"ceiling":16,"legal":true,"has_chance":false,"approximate":["hidden_joker"]}')
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(144)
  assert(#written == 0)
  assert(MQOL.verify.counts().approximate == 1)
  assert(MQOL.verify.counts().mismatch == 0)
end

function tests.hidden_joker_money_does_not_emit_false_bound_warning()
  local written = play_and_score('{"floor":64,"expected":64,"ceiling":64,"legal":true,"has_chance":false,"approximate":["hidden_joker"],"money_floor":0,"money_expected":0,"money_ceiling":0}')
  G.GAME.dollars = 50
  G.STATE = G.STATES.DRAW_TO_HAND
  MQOL.verify.tick()
  assert(#written == 0)
  assert(MQOL.verify.counts().approximate == 2)
end

function tests.unknown_polychrome_callback_mult_does_not_create_false_range_violations()
  local written = setup('{"floor":120,"expected":120,"ceiling":400,"legal":true,"has_chance":true,"approximate":["reshuffled_polychrome_runtime_mult"],"money_floor":0,"money_expected":0,"money_ceiling":0}')
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(900)
  assert(#written == 0, "candidate path envelope is not a certified bound")
  assert(MQOL.verify.counts().approximate == 1)
end

function tests.infected_delayed_money_does_not_create_false_range_violations()
  local written = play_and_score('{"floor":64,"expected":64,"ceiling":64,"legal":true,"has_chance":false,"approximate":["reshuffled_infected_dissolve_money"],"money_floor":0,"money_expected":0,"money_ceiling":0}')
  G.GAME.dollars = 18
  G.STATE = G.STATES.DRAW_TO_HAND
  MQOL.verify.tick()
  assert(#written == 0)
  assert(MQOL.verify.counts().match == 1 and MQOL.verify.counts().approximate == 1)
end

function tests.delayed_money_cannot_hide_score_errors()
  local written = setup('{"floor":64,"expected":64,"ceiling":64,"legal":true,"approximate":["reshuffled_infected_dissolve_money"],"confidence":{"score":"deterministic","money":"unsupported"}}')
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.observe({initial_scoring_step=true,scoring_name="High Card",scoring_hand=G.hand.highlighted})
  MQOL.verify.after_score(65)
  assert(#written==1 and written[1].file=="verify.jsonl")
  local row = MQOL.json.decode(written[1].text)
  assert(row.actual_hand=="High Card" and row.score_result=="mismatch" and #row.actual_scored==1)
  assert(MQOL.verify.compare_money(money_pred({approximate={"reshuffled_polychrome_runtime_mult"}}),4)=="mismatch")
end

function tests.extra_enhancement_unknown_outcome_is_not_treated_as_bounded()
  local written = setup('{"floor":16,"expected":16,"ceiling":16,"legal":true,"has_chance":false,"approximate":["reshuffled_extra_enhancement"]}')
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(1000)
  assert(#written == 0 and MQOL.verify.counts().approximate == 1)
end

function tests.after_score_without_prediction_is_ignored()
  setup()
  MQOL.verify.after_score(5)
  assert(MQOL.verify.counts().match == 0 and MQOL.verify.counts().mismatch == 0)
end

function tests.prediction_is_used_only_once()
  setup('{"floor":64,"expected":64,"ceiling":64,"legal":true,"has_chance":false,"approximate":[]}')
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(64)
  MQOL.verify.after_score(64)
  assert(MQOL.verify.counts().match == 1)
end

function tests.verify_error_does_not_raise()
  setup()
  MQOL.snapshot.build = function() error("broken") end
  MQOL.verify.before_play()
  MQOL.verify.after_score(5)
  assert(MQOL.verify.counts().mismatch == 0)
end

function tests.engine_error_skips_comparison()
  setup("boom", -1)
  G.hand.highlighted = { G.hand.cards[1] }
  MQOL.verify.before_play()
  MQOL.verify.after_score(5)
  assert(MQOL.verify.counts().mismatch == 0)
end

function tests.independent_identity_and_money()
  local written=setup('{"hand":"Flush","scored":[2,1],"floor":1,"ceiling":99,"expected":50,"has_chance":true,"money_floor":0,"money_ceiling":0,"confidence":{"score":"estimate","money":"deterministic"}}')
  G.hand.highlighted={G.hand.cards[1],G.hand.cards[2]}
  MQOL.verify.before_play()
  MQOL.verify.observe({initial_scoring_step=true,scoring_name="Pair",scoring_hand=G.hand.highlighted})
  MQOL.verify.after_score(55)
  assert(MQOL.verify.pending())
  G.STATE=G.STATES.NEW_ROUND
  G.GAME.dollars=G.GAME.dollars+3
  MQOL.verify.tick()
  local d=MQOL.verify.diagnostics()
  assert(d.hand.mismatch==1 and d.scoring_cards.mismatch==1)
  assert(d.score.probabilistic_observation==1 and d.money.mismatch==1)
  assert(written[1].file=="verify_hand.jsonl" and written[2].file=="verify.jsonl")
  assert(MQOL.json.decode(written[1].text).play_id==MQOL.json.decode(written[2].text).play_id)
  assert(not MQOL.verify.pending())
end

function tests.card_order_and_numeric_failures_both_logged()
  local written=setup('{"hand":"Pair","scored":[2,1],"expected":42}')
  G.hand.highlighted={G.hand.cards[1],G.hand.cards[2]}
  MQOL.verify.before_play()
  MQOL.verify.observe({initial_scoring_step=true,scoring_name="Pair",scoring_hand=G.hand.highlighted})
  MQOL.verify.after_score(50)
  local d=MQOL.verify.diagnostics()
  assert(d.hand.match==1 and d.scoring_cards.mismatch==1 and d.score.mismatch==1)
  assert(#written==2)
end

function tests.joint_estimate_miss_with_both_marginals_inside()
  local written=play_and_score('{"has_chance":true,"floor":64,"expected":72,"ceiling":80,"money_floor":0,"money_ceiling":3,"wild_outcomes":[[64,3],[80,0]],"wild_probabilities":[0.5,0.5],"confidence":{"score":"estimate","money":"estimate"}}')
  G.STATE=G.STATES.DRAW_TO_HAND
  MQOL.verify.tick()
  assert(#written==1 and MQOL.json.decode(written[1].text).reason=="joint_estimate_miss")
end

function tests.hidden_identity_is_separate()
  local written=setup('{"hand":"Pair","scored":[1],"expected":1,"approximate":["hidden_card"]}')
  G.hand.highlighted={G.hand.cards[1]}
  MQOL.verify.before_play()
  MQOL.verify.observe({initial_scoring_step=true,scoring_name="Straight",scoring_hand={}})
  MQOL.verify.after_score(100)
  assert(#written==0 and MQOL.verify.diagnostics().hand.hidden_information==1)
end

local failed = 0
function tests.submit_binding_survives_order_change()
  setup(MONEY_JSON)
  local a,b=G.hand.cards[1],G.hand.cards[2]
  G.hand.highlighted={a,b}
  local setup_ids=MQOL.snapshot.selected_ids()
  G.hand.cards={b,a}
  local submission
  MQOL.verify.on_submit=function(e) submission=e end
  MQOL.verify.before_play()
  assert(submission.play[1]==setup_ids[2])
  MQOL.verify.observe({initial_scoring_step=true,full_hand={b,a},scoring_hand={b,a}})
  MQOL.verify.after_score(64)
  G.STATE=G.STATES.NEW_ROUND
  G.GAME.dollars=G.GAME.dollars+3
  MQOL.verify.tick()
  local last=MQOL.verify.last_settled()
  assert(last.snapshot_id==submission.snapshot_id and last.actual_money==3)
  assert(last.submission=="match" and last.legality=="match")
end

function tests.legality_independent_of_zero_score()
  setup('{"expected":0,"legal":true}')
  G.hand.highlighted={G.hand.cards[1]}
  MQOL.verify.before_play()
  MQOL.verify.observe({debuffed_hand=true,full_hand={G.hand.cards[2]}})
  MQOL.verify.after_score(0)
  local d=MQOL.verify.diagnostics()
  assert(d.legality.mismatch==1 and d.submission.mismatch==1 and d.score.match==1)
end
local names = {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
  local ok, err = pcall(tests[name])
  if not ok then failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
assert(failed == 0, failed .. " failed")
print("test_verify: ok (" .. #names .. ")")
