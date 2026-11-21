lovr = require("lovr")

local lovr = lovr

function lovr.arg(arg)
    local options = {
        _help = { short = "-h", long = "--help", help = "Show help and exit" },
        _version = { short = "-v", long = "--version", help = "Show version and exit" },
        console = { long = "--console", help = "Attach Windows console" },
        debug = { long = "--debug", help = "Enable debugging checks and logging" },
        simulator = { long = "--simulator", help = "Force headset simulator" },
        watch = { short = "-w", long = "--watch", help = "Watch files and restart on change" },
        engine = { short = "-e", long = "--engine", help = "Path override to engine folder" },
        game = { short = "-g", long = "--game", help = "Path to game folder/archive" },
        define = { short = "-d", long = "--define", help = "Define a variable with <Name>=<Value>" },
        gpu = { long = "--gpu", help = "Set target GPU to use for Astral. Must be a number above 0" },
    }

    local shift

    for i, argument in ipairs(arg) do
        if argument:match("^%-") then
            for name, option in pairs(options) do
                local ShortLen = option.short and option.short:len()
                local LongLen = option.long and option.long:len()

                local IsShort = ShortLen and argument:sub(1, ShortLen) == option.short
                local IsLong = LongLen and argument:sub(1, LongLen) == option.long

                if IsShort or IsLong then
                    local Value = argument:sub((IsShort and ShortLen or LongLen) + 1)

                    if name == "define" then
                        arg[name] = arg[name] or {}

                        local v1, v2, eq
                        v1, eq = unpack(string.split(Value, "="))
                        v1, v2 = unpack(string.split(v1, "."))

                        if v2 then
                            arg[name][v1] = arg[name][v1] or {}
                            arg[name][v1][v2] = eq
                        else
                            arg[name][v1] = eq
                        end
                    else
                        if Value:sub(1, 1) == "=" then
                            Value = Value:sub(2)
                        end
                        arg[name] = Value ~= "" and Value or true
                    end
                    break
                end
            end
        else
            shift = i
        end
    end

    shift = shift or (#arg + 1)

    if arg.console or arg._help or arg._version then
        local ok, system = pcall(require, "lovr.system")
        if ok and system then
            system.openConsole()
        end
    end

    if arg._help then
        local message = {}

        local list = {}
        for name, option in pairs(options) do
            option.name = name
            table.insert(list, option)
        end

        table.sort(list, function(a, b)
            return a.name < b.name
        end)

        for i, option in ipairs(list) do
            if option.short and option.long then
                table.insert(message, ("  %s, %s\t\t%s"):format(option.short, option.long, option.help))
            else
                table.insert(message, ("  %s\t\t%s"):format(option.long or option.short, option.help))
            end
        end

        table.insert(message, 1, "usage: lovr [options] [<source>]\n")
        table.insert(message, 2, "options:")
        table.insert(message, "\n<source> can be a Lua file, a folder, or a zip archive")
        print(table.concat(message, "\n"))
        os.exit(0)
    end

    if arg._version then
        if select("#", lovr.getVersion()) >= 5 then
            print(("ASTRAL %d.%d.%d (%s) %s"):format(lovr.getVersion()))
        else
            print(("ASTRAL %d.%d.%d (%s)"):format(lovr.getVersion()))
        end
        os.exit(0)
    end

    return function(conf)
        if arg.debug then
            conf.graphics.debug = true
            conf.headset.debug = true
        end

        if arg.simulator then
            conf.headset.connect = false
            conf.headset.start = false
        end

        if arg.watch then
            lovr.filesystem.watch()
        end
    end
end

local conf = {
    version = "0.0.1",
    identity = "default",
    saveprecedence = true,
    modules = {
        audio = true,
        data = true,
        event = true,
        graphics = true,
        headset = true,
        math = true,
        physics = true,
        system = true,
        task = true,
        thread = true,
        timer = true,
    },
    audio = {
        debug = false,
        start = true,
        reverb = {
            type = "none",
            rays = 4096,
            bounces = 16,
            duration = 2,
            rate = 0.1,
        },
    },
    graphics = {
        debug = false,
        vsync = true,
        stencil = false,
        antialias = true,
        hdr = false,
        shadercache = true,
    },
    headset = {
        connect = true,
        start = true,
        debug = false,
        seated = false,
        mask = true,
        stencil = false,
        antialias = true,
        supersample = false,
        submitdepth = true,
        overlay = false,
        controllerskeleton = "controller",
        extensions = nil,
    },
    math = {
        globals = true,
    },
    thread = {
        workers = -1,
    },
    window = {
        width = 720,
        height = 800,
        fullscreen = false,
        resizable = false,
        title = "Astral",
        icon = nil,
    },
}

local function quit_callback()
  return 0
end

local ENG_VIRT = "@Engine"
local SRC_VIRT = "@Src" -- game folder

function lovr.boot()
    lovr.filesystem = require("lovr.filesystem")
    local fs = lovr.filesystem

    -- See if there's a ZIP archive fused to the executable, and set up the fused CLI if it exists

    local fused = fs.isFused()
    local cli = lovr.arg and lovr.arg(arg)

    local wd = fs.getWorkingDirectory()
    local exe = fs.getExecutableFolder()

    local EnginePath = exe.."Engine"
    local GamePath = exe.."Src"

    if arg.engine then
      EnginePath = fs.isAbsolute(arg.engine)
    end
    if arg.game or arg[1] then
      local Path = arg.game or arg[1]
      GamePath = fs.isAbsolute(Path) and Path or wd.."/"..Path
    end

    -- first try mounting as a .zip

    if fused and fs.mount(fs.getExecutablePath(),"/") then
      print("MOUNTED")
      print("ANNOY FLARE, CODE INCOMPLETE!")
    else
      local Eng, Err1 = fs.mount(EnginePath, ENG_VIRT)
      local Game, Err2 = fs.mount(GamePath, SRC_VIRT)

      if not Eng then
        print("FAILED TO MOUNT ENGINE:", Err1)
      end
      if not Game then
        print("FAILED TO MOUNT GAME SOURCE:", Err2)
      end

      if not Game or not Eng then return quit_callback end

      -- NTS: @Engine/Global/../ doesnt work, virtual filesystem doesnt resolve ../ operators nor ./
      -- NTS 2: a stupid amount of / work perfectly fine

      if not fs.isFile(ENG_VIRT.."/main.lua") then
        print("No main.lua file inside engine folder/archive at:",EngineFolder)
        return quit_callback
      end
      if not fs.isFile(ENG_VIRT.."/pre.lua") then
        print("No pre.lua file inside engine folder/archive at:",EngineFolder)
        return quit_callback
      end

    end

    -- load pre.lua

    local ok, err = pcall(fs.load(ENG_VIRT.."/pre.lua"))
    if ok and lovr.conf then
        ok, err = pcall(lovr.conf, conf)
    end

    if not ok then
      print("Error loading pre.lua file:\n"..err)
      return quit_callback
    end

    lovr._setConf(conf)

    if fused and conf and conf.identity then
        conf.identity = "ASTR/" .. conf.identity
        -- lovr is weird, bundled files get saved to share/<identity> not share/astr/<identity>, so im forcing it to be the same here
    end

    lovr.filesystem.setIdentity(conf.identity, conf.saveprecedence)

    -- CLI gets a chance to use/modify conf and handle arguments

    if ok and cli then
        ok, err = pcall(cli, conf)
    end

    -- Boot!

    for module in pairs(conf.modules) do
        if conf.modules[module] then
            local loaded, result = pcall(require, "lovr." .. module)
            if not loaded then
                lovr.log(string.format("Could not load module %q: %s", module, result), "warn")
            else
                lovr[module] = result
            end
        end
    end

    if lovr.identitySet then
        lovr.identitySet()
        lovr.identitySet = nil
    end
    if lovr.conf then
        lovr.conf = nil
    end
    lovr.boot = nil

    if lovr.headset and conf.headset.connect then
        local ok, message = lovr.headset.connect()
        if not ok and conf.headset.debug then
            lovr.log(
                string.format("Could not connect to headset, falling back to simulator (%s)", message),
                "warn",
                "XR"
            )
        end
    end

    if lovr.graphics then
        lovr.graphics.initialize()
    end

    if lovr.headset and conf.headset.start then
        lovr.headset.start()
    end

    if not ok and err then
        error(err)
        return quit_callback
    end

    local SearchAt ="@Engine/main.lua"

    require(SearchAt)

    return lovr.run()
end

function lovr.run()
    if lovr.timer then
        lovr.timer.step()
    end
    if lovr.load then
      lovr.load()
    end
    return function()
        if lovr.headset then
            lovr.headset.pollEvents()
        end
        if lovr.system then
            lovr.system.pollEvents()
        end
        if lovr.event then
            for name, a, b, c, d in lovr.event.poll() do
                if name == "restart" then
                    return "restart", lovr.restart and lovr.restart()
                elseif name == "quit" and (not lovr.quit or not lovr.quit(a)) then
                    return a or 0
                elseif name ~= "quit" and lovr.handlers[name] then
                    lovr.handlers[name](a, b, c, d)
                end
            end
        end
        local dt = 0
        if lovr.timer then
            dt = lovr.timer.step()
        end
        if lovr.headset then
            dt = lovr.headset.update()
            if not lovr.headset.isActive() then
                lovr.simulate(dt)
            end
        end
        if lovr.update then
            lovr.update(dt)
        end
        if lovr.graphics then
            local window = lovr.graphics.getWindowPass()
            local headset = lovr.headset and lovr.headset.getPass()
            if headset and lovr.draw and lovr.draw(headset) then
                headset = nil
            end
            if window and lovr.mirror and lovr.mirror(window) then
                window = nil
            end
            if headset or window then
                lovr.graphics.submit(headset, window)
            end
            if lovr.headset then
                lovr.headset.submit()
            end
            lovr.graphics.present()
        elseif lovr.headset then
            lovr.headset.submit()
        end
        if lovr.math then
            lovr.math.drain()
        end
    end
end

function lovr.mirror(pass)
    if lovr.headset then
        local texture = lovr.headset.isActive() and lovr.headset.getTexture()
        if texture then
            pass:fill(texture)
        else
            return true
        end
    else
        return lovr.draw and lovr.draw(pass)
    end
end

local function formatTraceback(s)
    return s:gsub("\n[^\n]+$", ""):gsub("\t", ""):gsub("stack traceback:", "\nStack:\n")
end

function lovr.errhand(message)
    message = "Error:\n\n" .. tostring(message) .. formatTraceback(debug and debug.traceback("", 4) or "")

    print(message)

    if not lovr.graphics or not lovr.graphics.isInitialized() then
        return function()
            return 1
        end
    end

    if lovr.audio then
        lovr.audio.stop()
    end

    if not lovr.headset or lovr.headset.getPassthrough() == "opaque" then
        lovr.graphics.setBackgroundColor(0.11, 0.10, 0.14)
    else
        lovr.graphics.setBackgroundColor(0, 0, 0, 0)
    end

    if lovr.headset then
        lovr.headset.setLayers()
    end

    local font = lovr.graphics.getDefaultFont()

    return function()
        lovr.system.pollEvents()

        for name, a in lovr.event.poll() do
            if name == "quit" then
                return a or 1
            elseif name == "restart" then
                return "restart", lovr.restart and lovr.restart()
            elseif name == "keypressed" and a == "f5" then
                lovr.event.restart()
            elseif name == "filechanged" then
                lovr.event.restart()
            elseif name == "keypressed" and a == "escape" then
                lovr.event.quit()
            end
        end

        if lovr.headset and lovr.headset.isActive() then
            lovr.headset.update()
            local pass = lovr.headset.getPass()
            if pass then
                font:setPixelDensity()

                local scale = 0.35
                local font = lovr.graphics.getDefaultFont()
                local wrap = 0.7 * font:getPixelDensity()
                local lines = font:getLines(message, wrap)
                local maxWidth = 0
                for i, line in ipairs(lines) do
                    maxWidth = math.max(maxWidth, font:getWidth(line))
                end
                local width = maxWidth * scale
                local height = 0.8 + #lines * font:getHeight() * scale
                local x = -width / 2
                local y = math.min(height / 2, 10)
                local z = -10

                pass:setColor(0.95, 0.95, 0.95)
                pass:text(message, x, y, z, scale, 0, 0, 0, 0, wrap, "left", "top")

                lovr.graphics.submit(pass)
                lovr.headset.submit()
            end
        end

        if lovr.system.isWindowOpen() then
            local pass = lovr.graphics.getWindowPass()
            if pass then
                local w, h = lovr.system.getWindowDimensions()
                pass:setProjection(1, lovr.math.mat4():orthographic(w, h))
                font:setPixelDensity(1)

                local scale = 0.6
                local wrap = w * 0.8 / scale
                local lines = font:getLines(message, wrap)
                local maxWidth = 0
                for i, line in ipairs(lines) do
                    maxWidth = math.max(maxWidth, font:getWidth(line))
                end
                local width = maxWidth * scale
                local x = w / 2 - width / 2

                pass:setColor(0.95, 0.95, 0.95)
                pass:text(message, x, h / 2, 0, scale, 0, 0, 0, 0, wrap, "left", "middle")

                lovr.graphics.submit(pass)
                lovr.graphics.present()
            end
        end

        lovr.math.drain()
    end
end

function lovr.threaderror(thread, err)
    error("Thread error\n\n" .. err, 0)
end

function lovr.filechanged(path, action, oldpath)
    if not path:match("^%.") then
        lovr.event.restart()
    end
end

function lovr.log(message, level, tag)
    message = message:gsub("\n$", "")
    level = level:gsub("\n$", "")
    tag = tag and tag:gsub("\n$", "") or ""
    print(("[LOVR %s][%s]:%s"):format(level, tag, message))
end

lovr.handlers = setmetatable({}, { __index = lovr })

return coroutine.create(function()
    local function onerror(...)
        onerror = function(...)
            local traceback = debug and debug.traceback("", 1) or ""
            traceback = traceback:gsub("\n[^\n]+$", ""):gsub("\t", ""):gsub("stack traceback:", "\nStack:\n")
            print("Error:\n\n" .. tostring(...) .. traceback)
            return function()
                return 1
            end
        end

        if not lovr.errhand and lovr.filesystem.isFile("errhand.lua") then
            pcall(require, "errhand")
        end

        local ok, result = pcall(lovr.errhand or onerror, ...)

        if ok then
            return result or function()
                return 1
            end
        else
            return onerror(result)
        end
    end

    local thread = select(2, xpcall(lovr.boot, onerror))

    while true do
        local ok, result, cookie = xpcall(thread, onerror)
        if not ok then
            thread = result
        elseif result then
            return result, cookie
        end
        coroutine.yield()
    end
end)
