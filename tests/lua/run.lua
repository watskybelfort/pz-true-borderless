--[[ ============================================================
     TrueBorderless - Lua tests

     No framework, no game and no enforcer required.  The mod is loaded
     against small stubs for the handful of engine globals it touches,
     and the pure decisions (what the settings mean, which monitor is
     the target, what the toggle key saves) are checked directly.

     Run from the repository root:

         lua tests/lua/run.lua

     Exit code is 0 when every test passes.
     ============================================================ ]]

-- ----------------------------------------------------------------------
-- A tiny harness
-- ----------------------------------------------------------------------
local tests = {}

local function test(name, fn)
    tests[#tests + 1] = { name = name, fn = fn }
end

local function eq(actual, expected, what)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s",
            what or "value", tostring(expected), tostring(actual)), 2)
    end
end

local function truthy(value, what)
    if not value then error(what or "expected a truthy value", 2) end
end

local function contains(haystack, needle, what)
    if type(haystack) ~= "string" or not haystack:find(needle, 1, true) then
        error(string.format("%s: %q not found in %q",
            what or "content", needle, tostring(haystack)), 2)
    end
end

-- ----------------------------------------------------------------------
-- Engine stubs
--
-- Files live in memory.  readIni/writeIni only need a reader that hands
-- back lines and a writer that appends strings, so this is enough to
-- exercise the real parsing and saving code.
-- ----------------------------------------------------------------------
local files = {}
local nowMs = 100000
local core = { width = 2560, height = 1440, fullScreen = false, borderless = true }

function getTimestampMs() return nowMs end

function getFileReader(name)
    local data = files[name]
    if data == nil then return nil end
    local pos = 1
    return {
        readLine = function()
            if pos > #data then return nil end
            local nl = data:find("\n", pos, true)
            local line
            if nl then
                line = data:sub(pos, nl - 1)
                pos = nl + 1
            else
                line = data:sub(pos)
                pos = #data + 1
            end
            return (line:gsub("\r$", ""))
        end,
        close = function() end,
    }
end

function getFileWriter(name, append)
    if not append or files[name] == nil then files[name] = "" end
    return {
        write = function(_, s) files[name] = files[name] .. s end,
        close = function() end,
    }
end

function getCore()
    return {
        getScreenWidth = function() return core.width end,
        getScreenHeight = function() return core.height end,
        isFullScreen = function() return core.fullScreen end,
        getOptionBorderlessWindow = function() return core.borderless end,
        setOptionBorderlessWindow = function() end,
        setResolutionAndFullScreen = function() end,
        saveOptions = function() end,
        getKey = function() return nil end,
    }
end

local events = {
    OnGameBoot = {},
    OnGameStart = {},
    OnMainMenuEnter = {},
    OnKeyPressed = {},
}

local function event(name)
    return { Add = function(fn) events[name][#events[name] + 1] = fn end }
end

Events = {
    OnGameBoot = event("OnGameBoot"),
    OnGameStart = event("OnGameStart"),
    OnMainMenuEnter = event("OnMainMenuEnter"),
    OnKeyPressed = event("OnKeyPressed"),
}

keyBinding = {}
Keyboard = { KEY_F10 = 282 }

-- ----------------------------------------------------------------------
-- Load the mod in the same order the game does (alphabetical, which is
-- why Core sorts first).
-- ----------------------------------------------------------------------
local script = arg and arg[0] or "tests/lua/run.lua"
local dir = script:match("^(.*)[/\\]tests[/\\]lua[/\\]run%.lua$")
local root = (dir == nil or dir == "") and "." or dir
local base = root .. "/mod/42/media/lua/client/TrueBorderless/"

local realPrint = print
print = function() end
dofile(base .. "TrueBorderless_Core.lua")
dofile(base .. "TrueBorderless_Display.lua")
dofile(base .. "TrueBorderless_Options.lua")
dofile(base .. "TrueBorderless_Start.lua")
print = realPrint

local TB = TrueBorderless

local function setFile(name, text)
    files[name] = text
end

-- ----------------------------------------------------------------------
-- Settings
-- ----------------------------------------------------------------------
test("toBool accepts the spellings a player can type", function()
    eq(TB.toBool("yes", false), true, "yes")
    eq(TB.toBool("ON", false), true, "ON")
    eq(TB.toBool("1", false), true, "1")
    eq(TB.toBool("off", true), false, "off")
    eq(TB.toBool("No", true), false, "No")
    eq(TB.toBool("0", true), false, "0")
    eq(TB.toBool("maybe", true), true, "unknown keeps the default")
    eq(TB.toBool(nil, false), false, "nil keeps the default")
    eq(TB.toBool(true, false), true, "boolean passes through")
end)

test("toInt floors numbers and keeps the default on garbage", function()
    eq(TB.toInt("42", 0), 42, "integer string")
    eq(TB.toInt("3.9", 0), 3, "fraction is floored")
    eq(TB.toInt("-5", 0), -5, "negative")
    eq(TB.toInt("x", 7), 7, "garbage")
    eq(TB.toInt(nil, 7), 7, "nil")
end)

test("a first run leaves a prefs file with the defaults", function()
    files = {}
    local cfg = TB.loadPrefs()
    eq(cfg.enabled, true, "enabled")
    eq(cfg.mode, "native", "mode")
    eq(cfg.overscan, 1, "overscan")
    eq(cfg.monitor, "auto", "monitor")
    truthy(files[TB.FILE_PREFS], "prefs file was written")
    contains(files[TB.FILE_PREFS], "mode=native", "saved mode")
end)

test("loadPrefs rejects bad values and clamps the ranges", function()
    files = {}
    setFile(TB.FILE_PREFS, table.concat({
        "; values a player may have edited by hand",
        "enabled = no",
        "mode = GARBAGE",
        "monitor =   ",
        "overscan = 99",
        "topmost = yes",
        "reassertOnFocus = 0",
        "logLevel = nope",
    }, "\r\n"))

    local cfg = TB.loadPrefs()
    eq(cfg.enabled, false, "enabled")
    eq(cfg.mode, "native", "unknown mode falls back to native")
    eq(cfg.monitor, "auto", "blank monitor falls back to auto")
    eq(cfg.overscan, 16, "overscan is capped at 16")
    eq(cfg.topmost, true, "topmost")
    eq(cfg.reassertOnFocus, false, "reassertOnFocus")
    eq(cfg.logLevel, 2, "bad log level keeps the default")
end)

test("overscan below zero is clamped to zero", function()
    files = {}
    setFile(TB.FILE_PREFS, "overscan=-4\n")
    eq(TB.loadPrefs().overscan, 0, "overscan")
end)

-- ----------------------------------------------------------------------
-- Choosing a target
-- ----------------------------------------------------------------------
local MONITORS = table.concat({
    "count=2",
    "current=2",
    "1.name=LEFT",
    "1.primary=false",
    "1.x=-1920",
    "1.y=0",
    "1.w=1920",
    "1.h=1080",
    "2.name=MAIN",
    "2.primary=true",
    "2.x=0",
    "2.y=0",
    "2.w=2560",
    "2.h=1440",
}, "\n")

test("publishedTarget uses the rectangle the enforcer wrote", function()
    files = {}
    setFile(TB.FILE_MONITORS, table.concat({
        "target.w=2562",
        "target.h=1442",
        "target.x=-1",
        "target.y=-1",
        "target.overscan=1",
        "target.monitor=MAIN",
    }, "\n"))

    local t = TB.Display.publishedTarget()
    truthy(t, "target")
    eq(t.w, 2562, "w")
    eq(t.h, 1442, "h")
    eq(t.x, -1, "x")
    eq(t.y, -1, "y")
    eq(t.overscan, 1, "overscan")
    eq(t.name, "MAIN", "name")
end)

test("pickTarget follows auto, primary, index and device name", function()
    files = {}
    setFile(TB.FILE_MONITORS, MONITORS)
    TB.resetConfig()

    TB.cfg.monitor = "auto"
    eq(TB.Display.pickTarget().name, "MAIN", "auto follows the current monitor")

    TB.cfg.monitor = "primary"
    eq(TB.Display.pickTarget().name, "MAIN", "primary")

    TB.cfg.monitor = "1"
    eq(TB.Display.pickTarget().name, "LEFT", "1-based index")

    TB.cfg.monitor = "LEFT"
    eq(TB.Display.pickTarget().name, "LEFT", "device name")

    TB.cfg.monitor = "9"
    TB.cfg.logLevel = 0
    eq(TB.Display.pickTarget().name, "MAIN", "unknown index falls back to primary")
end)

test("without a published layout, the engine's own size is the target", function()
    files = {}
    TB.resetConfig()
    core.width, core.height = 2560, 1440
    TB.cfg.monitor = "auto"

    local t = TB.Display.pickTarget()
    truthy(t, "target")
    eq(t.name, "primary (engine)", "name")
    eq(t.w, 2560, "w")
    eq(t.h, 1440, "h")
end)

test("enforcerSeen ignores a heartbeat older than the limit", function()
    files = {}
    setFile(TB.FILE_MONITORS, "ts=1000\ncount=1\n1.w=800\n1.h=600\n")

    nowMs = 1000 + 29999
    eq((TB.Display.enforcerSeen()), true, "just inside the window")

    nowMs = 1000 + 30000
    eq((TB.Display.enforcerSeen()), false, "at the limit")

    nowMs = 400000
    eq((TB.Display.enforcerSeen()), false, "long stale")

    setFile(TB.FILE_MONITORS, "count=1\n1.w=800\n1.h=600\n")
    eq((TB.Display.enforcerSeen()), false, "no timestamp is not alive")
end)

-- ----------------------------------------------------------------------
-- The toggle key
-- ----------------------------------------------------------------------
test("toggling off saves enabled=false, not just the pixels", function()
    files = {}
    TB.resetConfig()
    TB.cfg.enabled = true
    TB.cfg.mode = "true"
    TB.Display.applied = { mode = "true" }

    local restored = false
    local realRestore = TB.Display.restore
    TB.Display.restore = function() restored = true; return true end

    TB.toggle()

    TB.Display.restore = realRestore
    TB.Display.applied = nil

    eq(TB.cfg.enabled, false, "cfg.enabled")
    eq(TB.cfg.mode, "true", "mode is untouched")
    truthy(restored, "restore was called")
    truthy(files[TB.FILE_PREFS], "prefs were saved")
    contains(files[TB.FILE_PREFS], "enabled=false", "saved enabled")
end)

test("toggling on revives a mode the player had set to off", function()
    files = {}
    TB.resetConfig()
    TB.cfg.enabled = false
    TB.cfg.mode = "off"
    TB.Display.applied = nil

    local forced = nil
    local realApply = TB.Display.apply
    TB.Display.apply = function(force) forced = force; return true end

    TB.toggle()

    TB.Display.apply = realApply

    eq(TB.cfg.enabled, true, "cfg.enabled")
    eq(TB.cfg.mode, "native", "off is replaced by the default mode")
    eq(forced, true, "apply is forced so the change is not suppressed")
    contains(files[TB.FILE_PREFS], "enabled=true", "saved enabled")
    contains(files[TB.FILE_PREFS], "mode=native", "saved mode")
end)

-- ----------------------------------------------------------------------
-- Options panel
-- ----------------------------------------------------------------------
test("the options panel starts from the saved settings, not the defaults", function()
    files = {}
    setFile(TB.FILE_PREFS, table.concat({
        "enabled=false",
        "mode=off",
        "topmost=true",
        "reassertOnFocus=false",
        "logLevel=3",
    }, "\n"))

    local tickboxes, combos = {}, {}
    PZAPI = {
        ModOptions = {
            create = function()
                return {
                    addTitle = function() end,
                    addDescription = function() end,
                    addSeparator = function() end,
                    addButton = function() end,
                    addTickBox = function(_, id, _, default)
                        tickboxes[id] = default
                    end,
                    addComboBox = function(_, id)
                        local combo = { selected = nil }
                        combo.addItem = function(self, label, selected)
                            if selected then self.selected = label end
                        end
                        combos[id] = combo
                        return combo
                    end,
                }
            end,
        },
    }

    -- Run the real boot hooks: the options builder is one of them, and
    -- the other is the mod's own boot path, which the stubs can survive.
    local savedPrint = print
    print = function() end
    for _, hook in ipairs(events.OnGameBoot) do hook() end
    print = savedPrint

    eq(tickboxes.enabled, false, "enabled tickbox")
    eq(tickboxes.topmost, true, "topmost tickbox")
    eq(tickboxes.reassertOnFocus, false, "reassert tickbox")
    eq(combos.mode.selected, "Off", "mode combo")
    eq(combos.logLevel.selected, "Debug", "log level combo")
end)

-- ----------------------------------------------------------------------
local failed = 0
for _, t in ipairs(tests) do
    local ok, err = pcall(t.fn)
    if ok then
        print("ok   " .. t.name)
    else
        failed = failed + 1
        print("FAIL " .. t.name)
        print("     " .. tostring(err))
    end
end

print(string.format("%d/%d tests passed", #tests - failed, #tests))
os.exit(failed == 0 and 0 or 1)
