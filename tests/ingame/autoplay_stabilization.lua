-- DEV ONLY. Run the scoring-entry fixtures.
-- Append this file (not autoplay_regression.lua) to the dev MortemQOL.lua.
local before_focus = rawget(_G, "MQOL_REGRESSION_FOCUS")
local before_dir = rawget(_G, "MQOL_REGRESSION_LOG_DIR")
_G.MQOL_REGRESSION_FOCUS = "stabilization"
_G.MQOL_REGRESSION_LOG_DIR = "MortemQOLPlus/stabilization"
local ok, err = pcall(function()
  assert(SMODS.load_file("tests/ingame/autoplay_regression.lua"))()
end)
_G.MQOL_REGRESSION_FOCUS, _G.MQOL_REGRESSION_LOG_DIR = before_focus, before_dir
assert(ok, err)
