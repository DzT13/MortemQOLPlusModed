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

-- Hidden/unknown effects and unsupported Joker retriggers have no meaningful
-- finite score bounds. Their baseline is approximate, not a promised range.
local function has_unbounded_effect(prediction)
  for _, tag in ipairs(prediction.approximate or {}) do
    if tag == "wild_budget" or tag == "hidden_joker" or tag == "hidden_card" or tag == "reshuffled_gold_sticker"
      or tag == "reshuffled_polychrome_runtime_mult"
      or tag == "reshuffled_extra_enhancement"
      or tag == "reshuffled_infected_dissolve_money"
      or tag:match("^unknown_") then
      return true
    end
  end
  return false
end

local function uncertain(prediction, dimension)
  local confidence = prediction.confidence and prediction.confidence[dimension]
  if confidence == "deterministic" or confidence == "verified_range" then return false end
  if confidence == "unsupported" then return true end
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
  pending = nil
  money_pending = nil
  pcall(function()
    if not MQOL.settings.assist() or not MQOL.bridge.available() then return end
    local snapshot = MQOL.snapshot.build()
    local play = MQOL.snapshot.selected_ids()
    if #play == 0 then return end
    local status, json = MQOL.bridge.score(MQOL.json.encode({ snapshot = snapshot, play = play }))
    if status == 1 and json then
      pending = {
        snapshot = snapshot,
        play = play,
        prediction = MQOL.json.decode(json),
        balance = G.GAME.dollars,
      }
    end
  end)
end

-- Observe the game's own scoring list. Never recompute it with gameplay callbacks.
function M.observe(context)
  if not pending or not context or not context.initial_scoring_step then return end
  pending.actual_hand = context.scoring_name
  pending.actual_scored = {}
  for i, card in ipairs(context.scoring_hand or {}) do
    pending.actual_scored[i] = card.ID or card.sort_id
  end
end

local function classification(pred, dimension, outcome)
  local confidence = (pred.confidence or {})[dimension]
  if confidence == "verified_range" and outcome == "mismatch" then return "range_violation" end
  if confidence == "unsupported" then return "unsupported" end
  if outcome == "match" and confidence == "estimate" then return "probabilistic_observation" end
  return outcome
end

-- Call with the game's final score for the play.
function M.after_score(actual)
  local entry = pending
  pending = nil
  if not entry then return end
  money_pending = entry
  pcall(function()
    local outcome = M.compare(entry.prediction, actual)
    entry.actual = actual
    entry.score_result = classification(entry.prediction, "score", outcome)
    if entry.actual_hand and entry.prediction.hand then
      entry.hand_matches = entry.actual_hand == entry.prediction.hand
        and MQOL.json.encode(entry.actual_scored) == MQOL.json.encode(entry.prediction.scored or {})
    end
    counts[outcome] = counts[outcome] + 1
    local wrong = outcome == "mismatch"
      or (outcome == "approximate" and not has_unbounded_effect(entry.prediction)
        and compare_values(entry.prediction, actual) == "mismatch")
    if wrong or entry.hand_matches == false or M.trace then
      local line = entry
      local file = outcome == "mismatch" and "verify.jsonl" or "verify_approximate.jsonl"
      if not wrong then file = entry.hand_matches == false and "verify_hand.jsonl" or "observations.jsonl" end
      M._write(file, MQOL.json.encode(line) .. "\n")
    end
  end)
end

-- Call every frame. Compares money when the hand finishes normally, which is after its money
-- events and before end-of-round payouts. Any other way out, such as quitting mid-hand, drops
-- unpaid money and can replace the game, so that comparison is discarded.
function M.tick()
  local entry = money_pending
  if not entry or G.STATE == G.STATES.HAND_PLAYED then return end
  money_pending = nil
  local finished = G.STAGE == G.STAGES.RUN
    and (G.STATE == G.STATES.DRAW_TO_HAND or G.STATE == G.STATES.NEW_ROUND)
  if not finished then return end
  pcall(function()
    local actual = G.GAME.dollars - entry.balance
    local outcome = M.compare_money(entry.prediction, actual)
    counts[outcome] = counts[outcome] + 1
    local wrong = outcome == "mismatch"
      or (outcome == "approximate" and not has_unbounded_effect(entry.prediction)
        and compare_money_values(entry.prediction, actual) == "mismatch")
    if wrong or M.trace then
      entry.actual_score, entry.actual = entry.actual, nil
      entry.actual_money = actual
      entry.money_result = classification(entry.prediction, "money", outcome)
      local line = entry
      local file = outcome == "mismatch" and "verify.jsonl" or "verify_approximate.jsonl"
      if not wrong then file = "observations.jsonl" end
      M._write(file, MQOL.json.encode(line) .. "\n")
    end
  end)
end

return M
