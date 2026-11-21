_G.__BOOT = {}
_G.AstralEngine = {
    System = {},
    Signals = {},
    [".Internal"] = {},
}

lovr.filesystem.load("@Engine/Lib/Loader.lua")()

-- make some IO fixes
require("Lib/Log.lua")

-- parse config
local ok, ConfigFile = pcall(require, "@Src/config")

if ok then
    ConfigFile = ConfigFile or {}
else
    ConfigFile = {}
end

local ConfigTable
local CoreConfig = require("coreconf")

local function RecursiveAssign(t1, t2)
    if not t1 or not t2 then return end
    for i, v in pairs(t2) do
        if t1[i] == nil then
            t1[i] = v
        elseif type(v) == "table" then
            RecursiveAssign(t1[i], v)
        end
    end
end

if ConfigFile then
    ConfigTable = ConfigFile
else
    ConfigTable = CoreConfig
end

RecursiveAssign(ConfigTable, CoreConfig)

AstralEngine.Window = {}

AstralEngine.Config = ConfigTable

function lovr.conf(t)
    -- set lovr config from AstralConfig

    local WindowData = AstralEngine.Config.Game.Window

    t.graphics.vsync = WindowData and WindowData.Vsync or false

    t.modules.headset = AstralEngine.Config.Astral.Modules.Headset or false

    t.graphics.antialias = WindowData and WindowData.AntiAliasing
    t.graphics.selectGPU = function(GpuData)
        local GpuId = 1

        if arg.gpu then
            local id = tonumber(arg.gpu)
            local Device = GpuData[id]

            assert(Device, "NO VALID GPU DEVICE PROVIDED WITH --gpu PARAMETER. GOT: " .. id .. " raw: " .. arg.gpu)

            return id
        else
            for idx, SubTable in pairs(GpuData) do
                if SubTable.discrete then
                    GpuId = idx
                    break
                end
            end
        end

        return GpuId
    end

    t.window = nil

    t.identity = AstralEngine.Config.Game.Identity
    t.saveprecedence = AstralEngine.Config.Game.SavePrecedence

    t.threads = AstralEngine.Config.Astral.Threads
    if t.threads then
        t.threads.workers = AstralEngine.Config.Astral.Threads.Workers
    end
end

-- set astral config, not lovr config
_G.CONF = {
    DEBUG = AstralEngine.Config.Astral.Debug,
    LOGCRASH = AstralEngine.Config.Astral.LogCrash,

    PHYSRATE = AstralEngine.Config.Astral.Tick.PhysicsRate,
    RENDERRATE = AstralEngine.Config.Astral.Tick.FrameRate,
    CPURATE = AstralEngine.Config.Astral.Tick.CPU,
    EVENTRATE = AstralEngine.Config.Astral.Tick.EventRate,
    GCRATE = AstralEngine.Config.Astral.Tick.GC,
    GCPAUSE = AstralEngine.Config.Astral.Tick.GCPause,
    GCSTEPMUL = AstralEngine.Config.Astral.Tick.GCStepMul,
}

lovr.identitySet = function()
    -- initiate the globals and compiler

    require("Global")
    require("Compile")

    for n, v in pairs(ConfigTable.Define) do
        for _, f in pairs(v) do
            meta.setdefined(n, f, not (f:sub(1, 1) == "!"))
        end
    end

    -- SETTING UP GLOBALS
    if meta.getdefined("System", "UNIX") then
        package.clibtag = ".so"
    elseif meta.getdefined("System", "WIN") then
        package.clibtag = ".dll"
    end -- if its none of those, Require sets it manually

    _G.__BOOT = nil
end

return CONF
