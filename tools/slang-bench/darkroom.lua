-- drives the darkroom for darkroom.sh: opens one image, zooms to 100%,
-- pans BENCH_PANS times and zooms back to fit. Then, at fit, it sets
-- BENCH_EDITS new values each on exposure, denoise (profiled) strength and
-- diffuse sharpness, where the edit enables those modules, and
-- undoes the last BENCH_EDITS of those changes. Every step is logged as
-- "bench step <name>" so that darkroom.sh can pair it with the pipe runs
-- that follow it in the -d pipe log. Lua has no event for the end of the
-- full pipe, so each step waits BENCH_WAIT_MS; darkroom.sh flags a step
-- whose pipe was still running when the next step began.
local dt = require "darktable"

local file = os.getenv("BENCH_IMG")
local pans = tonumber(os.getenv("BENCH_PANS") or "8")
local wait = tonumber(os.getenv("BENCH_WAIT_MS") or "4000")
local edits = tonumber(os.getenv("BENCH_EDITS") or "4")

local function step(name, action, effect, value)
  dt.print_log("bench step " .. name)
  if action then dt.gui.action(action, "", effect or "", value or 1.0) end
  dt.control.sleep(wait)
end

-- whether the edit enables the module: the last entry for it in the
-- sidecar's history decides
local function module_used(module)
  local f = io.open(file .. ".xmp")
  if not f then return false end
  local xmp = f:read("a")
  f:close()
  local used = false
  for entry in xmp:gmatch("<rdf:li(.-)/?>") do
    if entry:find('darktable:operation="' .. module .. '"', 1, true) then
      used = entry:find('darktable:enabled="1"', 1, true) ~= nil
    end
  end
  return used
end

-- the edit comes with the image, as its sidecar
local img = dt.database.import(file)
if not img then
  dt.print_log("bench error: the image did not import")
  return
end

dt.gui.selection({ img })
dt.print_log("bench step open")
dt.gui.current_view(dt.gui.views.darkroom)
dt.control.sleep(2 * wait)

-- after the first 100% view, every pan shows a new part of the image, as
-- the darkroom keeps what it has shown and going back costs nothing
step("zoom100", "views/darkroom/zoom close-up")
local dir = "up"
for k = 1, pans do
  if k % 4 == 0 then
    step("pan", "views/darkroom/move/vertical", "down")
    dir = dir == "up" and "down" or "up"
  else
    step("pan", "views/darkroom/move/horizontal", dir)
  end
end
step("fit", "views/darkroom/zoom close-up")

-- each value is new, so no step finds its result in the pipe cache. A
-- module the edit doesn't enable is left alone: a new value would enable it
local function slider(name, module, path, from, to)
  if not module_used(module) then return end
  dt.gui.action("iop/" .. module, "focus", "on", 1.0)
  dt.control.sleep(wait)
  for k = 1, edits do
    step(name, "iop/" .. module .. "/" .. path, "set", from + (to - from) * k / edits)
  end
end
slider("exposure", "exposure", "exposure", 0.9, 0.7)
slider("denoise", "denoiseprofile", "strength", 1.2, 0.8)
slider("diffuse", "diffuse", "sharpness", 0.1, 0.3)
for k = 1, edits do step("undo", "views/darkroom/undo") end

-- darkroom.sh ends darktable: quitting from this thread would wait for it
dt.print_log("bench done")
