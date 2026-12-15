local ffi = require("ffi")
local M = {}

-- Use a disposable directory and copy in binary mode on both platforms.
function M.stage(dir)
  local tmp = os.tmpname()
  os.remove(tmp)
  local windows = ffi.os == "Windows"
  local sub = windows and "windows" or "macos"
  local name = windows and "mortemqol_engine.dll" or "libmortemqol_engine.dylib"
  if ffi.os == "Linux" then sub, name = "linux", "libmortemqol_engine.so" end
  if windows then tmp = tmp:gsub("/", "\\") end
  local dest = tmp .. (windows and "\\native\\" or "/native/") .. sub
  local cmd = windows and ('mkdir "%s"'):format(dest) or ('mkdir -p "%s"'):format(dest)
  assert(os.execute(cmd) == 0, "could not create test native directory")
  local input = assert(io.open(dir .. "/" .. name, "rb"))
  local bytes = assert(input:read("*a"))
  input:close()
  local output = assert(io.open(dest .. "/" .. name, "wb"))
  assert(output:write(bytes))
  assert(output:close())
  return tmp
end

function M.cleanup(tmp)
  -- Windows may retain the loaded DLL until LuaJIT exits.
  local cmd = ffi.os == "Windows" and ('rmdir /s /q "%s" >nul 2>&1'):format(tmp)
    or ('rm -rf "%s"'):format(tmp)
  os.execute(cmd)
end

return M
