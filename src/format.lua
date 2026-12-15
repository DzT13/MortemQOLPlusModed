-- Display text for the panel. Numbers follow the game's number_format.
local M = {}

local E_SWITCH = 1e11

local function with_commas(n)
  local text = string.format("%d", n)
  local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

function M.score(x)
  if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then return "naneinf" end
  local sign = x < 0 and "-" or ""
  x = math.abs(x)
  if x >= E_SWITCH then
    local fac = math.floor(math.log10(x))
    local mantissa = tonumber(string.format("%.3f", x / 10 ^ fac))
    if mantissa >= 10 then
      mantissa = mantissa / 10
      fac = fac + 1
    end
    local pattern = fac >= 100 and "%.1fe%i" or fac >= 10 and "%.2fe%i" or "%.3fe%i"
    return sign .. string.format(pattern, mantissa, fac)
  end
  return sign .. with_commas(math.floor(x))
end

-- Text for a chance range, or nil when there is no range to show.
function M.range(floor, ceiling)
  if floor == ceiling then return nil end
  return M.score(floor) .. " - " .. M.score(ceiling)
end

function M.percent(x)
  if type(x) ~= "number" or x ~= x or x == math.huge then return "naneinf" end
  return string.format("%d%%", math.floor(x))
end

-- A change in money: "+$3", "+$4.50", "-$5", "$0".
function M.money(x)
  if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then return "naneinf" end
  if x == 0 then return "$0" end
  local size = math.abs(x)
  local digits = size == math.floor(size) and string.format("%d", size) or string.format("%.2f", size)
  return (x > 0 and "+$" or "-$") .. digits
end

-- True for a number above zero, or the string form of an overflowed value.
function M.positive(x)
  return x == "naneinf" or (type(x) == "number" and x > 0)
end

local REASONS = {
  wild_budget = "reason.wild_budget",
  reshuffled_polychrome_runtime_mult = "reason.reshuffled_polychrome_runtime_mult",
  reshuffled_extra_enhancement = "reason.reshuffled_extra_enhancement",
  reshuffled_infected_dissolve_money = "reason.reshuffled_infected_dissolve_money",
  hidden_card = "reason.hidden_card",
  hidden_joker = "reason.hidden_joker",
  lobby = "reason.lobby",
  hook = "reason.hook",
  reshuffled_wild_card = "reason.reshuffled_wild_card",
  reshuffled_gold_sticker = "reason.reshuffled_gold_sticker",
}

local PREFIXES = {
  { "unknown_joker:", "reason.prefix.joker" },
  { "unknown_enhancement:", "reason.prefix.enhancement" },
  { "unknown_edition:", "reason.prefix.edition" },
  { "unknown_seal:", "reason.prefix.seal" },
}

function M.reason(tag)
  local i18n = MQOL.i18n
  if REASONS[tag] then return i18n.t(REASONS[tag]) end
  for _, entry in ipairs(PREFIXES) do
    if tag:sub(1, #entry[1]) == entry[1] then return i18n.t(entry[2]) .. tag:sub(#entry[1] + 1) end
  end
  return i18n.t("reason.default")
end

-- The engine names hands in English. Unknown names pass through unchanged.
function M.hand_name(name)
  local key = "hand." .. tostring(name)
  if MQOL.i18n.has(key) then return MQOL.i18n.t(key) end
  return name
end

return M
