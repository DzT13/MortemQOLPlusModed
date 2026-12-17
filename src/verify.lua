-- Compares each real play with its prediction and logs anything that disagrees.
local M = {}

local TOLERANCE = 1e-9
local DIR = "MortemQOLPlus"
-- Stop appending to a log once it passes this size.
local MAX_LOG_BYTES = 5 * 1024 * 1024

local counts = { match = 0, mismatch = 0, approximate = 0 }
local pending = nil
-- A scored play waiting for its money to settle, which happens after the game's delayed events.
local money_pending = nil

function M._write(file, text)
  love.filesystem.createDirectory(DIR)
  local path = DIR .. "/" .. file
  local info = love.filesystem.getInfo and love.filesystem.getInfo(path)
  if info and info.size and info.size > MAX_LOG_BYTES then return end
  love.filesystem.append(path, text)
end

local function is_infinite(x)
  return x == "naneinf" or (type(x) == "number" and (x ~= x or x == math.huge or x == -math.huge))
end

local function compare_values(prediction, actual)
  if prediction.expected == "naneinf" then
    return is_infinite(actual) and "match" or "mismatch"
  end
  if is_infinite(actual) then return "mismatch" end
  if prediction.legal == false then
    return actual == 0 and "match" or "mismatch"
  end
  if prediction.has_chance then
    local ceiling = prediction.ceiling == "naneinf" and math.huge or prediction.ceiling
    local slack = TOLERANCE * math.max(math.abs(ceiling == math.huge and actual or ceiling), 1)
    return (actual >= prediction.floor - slack and actual <= ceiling + slack) and "match" or "mismatch"
  end
  local slack = TOLERANCE * math.max(math.abs(prediction.expected), 1)
  return math.abs(actual - prediction.expected) <= slack and "match" or "mismatch"
end

local dimensions = {legality={}, submission={}, hand={}, scoring_cards={}, score={}, money={}, joint={}, errors=0}
local sequence = 0
local settled
function M.last_settled() return settled end
local function count(dimension, result)
  local counter = dimensions[dimension]
  counter[result] = (counter[result] or 0) + 1
  return result
end

function M.diagnostics() return dimensions end
function M.pending() return pending ~= nil or money_pending ~= nil end

local function guard(fn)
  local ok, err = pcall(fn)
  if not ok then
    dimensions.errors = dimensions.errors + 1
    dimensions.last_error = tostring(err)
  end
end

local function hidden(p)
  for _, tag in ipairs(p.approximate or {}) do
    if tag == "hidden_card" or tag == "hidden_joker" then return true end
  end
  return false
end

local function unbounded(p, dim)
  if (p.confidence or {})[dim] == "unsupported" then return true end
  if hidden(p) then return true end
  for _, tag in ipairs(p.approximate or {}) do
    if tag == "wild_budget" or tag == "reshuffled_gold_sticker"
      or (tag == "reshuffled_polychrome_runtime_mult" and dim == "score")
      or (tag == "reshuffled_infected_dissolve_money" and dim == "money")
      or tag == "reshuffled_extra_enhancement"
      or (tag:match("^unknown_") and not (tag=="unknown_secured_vampire_count" and dim=="money")) then return true end
  end
  return false
end

local function uncertain(prediction, dimension)
  local confidence = prediction.confidence and prediction.confidence[dimension]
  if confidence == "deterministic" or confidence == "verified_range" then return false end
  if confidence == "unsupported" or confidence == "estimate" then return true end
  for _, reason in ipairs(prediction.approximate or {}) do
    local independent = (dimension == "score" and reason == "reshuffled_infected_dissolve_money")
      or (dimension == "money" and reason == "reshuffled_polychrome_runtime_mult")
    if not independent then return true end
  end
  return false
end

function M.compare(prediction, actual)
  if uncertain(prediction, "score") then return "approximate" end
  return compare_values(prediction, actual)
end

local function compare_money_values(prediction, actual)
  local floor, ceiling = prediction.money_floor, prediction.money_ceiling
  if type(floor) ~= "number" or type(ceiling) ~= "number" then return "match" end
  local slack = TOLERANCE * math.max(math.abs(floor), math.abs(ceiling), 1)
  return (actual >= floor - slack and actual <= ceiling + slack) and "match" or "mismatch"
end

function M.compare_money(prediction, actual)
  if uncertain(prediction, "money") then return "approximate" end
  return compare_money_values(prediction, actual)
end

function M.counts()
  return counts
end

-- Call just before the game plays the highlighted cards.
function M.before_play()
  if pending then count("score","unobserved") end
  if money_pending then count("money","unobserved") end
  pending, money_pending = nil, nil
  guard(function()
    if not MQOL.settings.assist() or not MQOL.bridge.available() then return end
    local snapshot = MQOL.snapshot.build()
    local play = MQOL.snapshot.selected_ids()
    if #play == 0 then return end
    local status, json = MQOL.bridge.score(MQOL.json.encode({ snapshot = snapshot, play = play }))
    if status == 1 and json then
      sequence = sequence + 1
      pending = {
        play_id = (M.session or "local") .. "-" .. sequence,
        snapshot_id = (M.session or "local") .. "-" .. sequence .. "/submitted",
        snapshot = snapshot,
        play = play,
        prediction = MQOL.json.decode(json),
        balance = G.GAME.dollars,
      }
      if M.on_submit then M.on_submit(pending) end
    end
  end)
end

-- Observe the game's own scoring list. Never recompute it with gameplay callbacks.
function M.observe(context)
  if not pending or not context or not (context.initial_scoring_step or context.debuffed_hand) then return end
  pending.actual_legal = not context.debuffed_hand
  if context.full_hand then
    pending.actual_play = {}
    for i,card in ipairs(context.full_hand) do pending.actual_play[i]=MQOL.snapshot.id(card) end
  end
  pending.actual_hand = context.scoring_name
  pending.actual_scored = {}
  for i, card in ipairs(context.scoring_hand or {}) do
    pending.actual_scored[i] = MQOL.snapshot.id(card)
  end
end

local function write(entry, file, dimension, reason)
  entry.dimension, entry.reason = dimension, reason
  M._write(file, MQOL.json.encode(entry) .. "\n")
end

local function numeric(entry, dim, actual)
  local p = entry.prediction
  local compare = dim == "score" and compare_values or compare_money_values
  local result = (dim == "score" and M.compare or M.compare_money)(p, actual)
  counts[result] = counts[result] + 1
  local missed = compare(p, actual) == "mismatch"
  local reason, file = result, nil
  if result == "mismatch" then
    file = "verify.jsonl"
    if (p.confidence or {})[dim] == "verified_range" then reason = "range_violation" end
  elseif result == "approximate" then
    if unbounded(p, dim) then
      reason = hidden(p) and "hidden_information" or "unsupported"
      if M.audit_estimates then
        local estimate = dim=="score" and p.expected or p.money_expected
        if missed or (type(estimate)=="number" and compare_values({expected=estimate},actual)=="mismatch") then
          file = "unsupported.jsonl"
        end
      end
    elseif missed then
      reason, file = "estimate_miss", "verify_approximate.jsonl"
    else
      reason = "probabilistic_observation"
    end
  end
  entry[dim .. "_result"] = count(dim, reason)
  if file or M.trace then write(entry, file or "observations.jsonl", dim, reason) end
end

local function identity(entry, name, actual, predicted)
  if not actual or not predicted then return count(name, "unobserved") end
  if hidden(entry.prediction) then return count(name, "hidden_information") end
  return count(name, actual == predicted and "match" or "mismatch")
end

function M.after_score(actual)
  local entry = pending
  pending = nil
  if not entry then return end
  money_pending = entry
  entry.actual = actual
  if type(actual)=="number" then entry.raw_score=string.format("%.17g",actual) end
  guard(function()
    local p = entry.prediction
    local selected, valid = {}, #entry.play <= (entry.snapshot.reshuffled.max_played_cards or 5)
    for _,id in ipairs(entry.play) do selected[id]=true end
    for _,c in ipairs(entry.snapshot.hand) do
      if c.forced and not selected[c.id] then valid=false end
    end
    local submitted = not valid and "mismatch" or not entry.actual_play and "unobserved"
      or MQOL.json.encode(entry.play)==MQOL.json.encode(entry.actual_play) and "match" or "mismatch"
    entry.submission=count("submission", submitted)
    local legal = entry.actual_legal==nil or p.legal==nil
    entry.legality=count("legality", legal and "unobserved"
      or (p.confidence or {}).legality=="unsupported" and "unsupported"
      or entry.actual_legal==p.legal and "match" or "mismatch")
    if entry.submission=="mismatch" or entry.legality=="mismatch" then
      write(entry,"verify_legality.jsonl","legality","selection_or_blind")
    end
    entry.hand_result = identity(entry, "hand", entry.actual_hand, p.hand)
    entry.scoring_cards_result = identity(entry, "scoring_cards",
      entry.actual_scored and MQOL.json.encode(entry.actual_scored),
      p.scored and MQOL.json.encode(p.scored))
    if entry.hand_result == "mismatch" or entry.scoring_cards_result == "mismatch" then
      write(entry, "verify_hand.jsonl", "identity", entry.hand_result == "mismatch"
        and "wrong_hand" or "wrong_scoring_order_or_membership")
    end
  end)
  guard(function() numeric(entry, "score", actual) end)
end

local function joint(entry)
  local p = entry.prediction
  if not p.wild_probabilities or #p.wild_probabilities == 0
    or unbounded(p, "score") or unbounded(p, "money") then return "unobserved" end
  for _, pair in ipairs(p.wild_outcomes) do
    if compare_values({expected=pair[1]},entry.actual_score) == "match"
      and compare_values({expected=pair[2]},entry.actual_money) == "match" then
      return count("joint","observed")
    end
  end
  write(entry, "verify_approximate.jsonl", "joint", count("joint","joint_estimate_miss"))
  return "joint_estimate_miss"
end

-- Only these two transitions precede end-of-round payouts.
function M.tick()
  local entry = money_pending
  if not entry or G.STATE == G.STATES.HAND_PLAYED then return end
  money_pending = nil
  if G.STAGE ~= G.STAGES.RUN or
    (G.STATE ~= G.STATES.DRAW_TO_HAND and G.STATE ~= G.STATES.NEW_ROUND) then
    count("money","unobserved")
    return
  end
  guard(function()
    entry.actual_score, entry.actual = entry.actual, nil
    entry.actual_money = G.GAME.dollars - entry.balance
    numeric(entry, "money", entry.actual_money)
    entry.joint=joint(entry)
    settled = {play_id=entry.play_id,snapshot_id=entry.snapshot_id,actual_money=entry.actual_money,
      actual_score=entry.actual_score,raw_score=entry.raw_score,legality=entry.legality,submission=entry.submission,joint=entry.joint,
      hand=entry.actual_hand,actual_scored=entry.actual_scored,actual_legal=entry.actual_legal,score=entry.score_result,money=entry.money_result,
      hand_result=entry.hand_result,scoring_cards=entry.scoring_cards_result}
  end)
end

return M
