local bit = bit

-- RunService logic

local Data = {}

Data.__BoundToStep = {}
Data.__UsedNames = {}

Data.UnbindFromStep = function(Name)
    if not Data.__UsedNames[Name] then
        return
    end

    Data.__BoundToStep[Data.__UsedNames[Name]][Name] = nil
    Data.__UsedNames[Name] = nil
end

Data.__RawUnbind = function(Name)
    if not Data.__UsedNames[Name] then
        return
    end

    Data.__BoundToStep[Data.__UsedNames[Name]][Name] = nil
end

local EnumName = "StepPriority"
_G["Enum"]({
    CPUUpdate = 250,
    RenderSceneSolid = 600,
    RenderSceneTransparent = 700,
    RenderSceneComposite = 750,
    RenderPost = 800,
    RenderSubmit = 950,
    RenderMirror = 970,
    Physics = 1250,
}, EnumName, { CanAppend = true })

Data.__TEMPBIND = function(n, Priority, F)
    Priority = type(Priority) == "number" and Priority or Priority.Value
    assert(math.floor(Priority) == Priority, Priority .. " NOT AN INT")
    Data.__BoundToStep[Priority] = Data.__BoundToStep[Priority] or {}
    Data.__BoundToStep[Priority][n] = F
end

Data.__UNBIND_TEMP = function(F, P)
    for Idx, Func in pairs(Data.__BoundToStep[P]) do
        if F == Func then
            Data.__BoundToStep[P][Idx] = nil
        end
    end
end

Data.BindToStep = function(Name, Priority, F)
    Priority = type(Priority) == "number" and Priority or Priority.Value
    assert(math.floor(Priority) == Priority, Priority .. " NOT AN INT")

    local IsUsed = Data.__UsedNames[Name]
    if IsUsed then
        error("RS bind of " .. Name .. " already in use")
    end

    Data.__BoundToStep[Priority] = Data.__BoundToStep[Priority] or {}

    local T = Data.__BoundToStep[Priority]

    Data.__UsedNames[Name] = Priority

    T[Name] = F
end

local Native = require("RunServiceNative") -- calling the so/dll

Native.Init(Data)
Data.__TICK = Native.Tick

GetService.AddService("RunService", Data)

return Data
