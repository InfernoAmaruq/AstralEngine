---@class Component

local SignalLib = AstralEngine.Plugins.SignalLib
local Component = {}

Component.Components = {}
Component.SetComponents = {}
Component.FastFetch = {}

local DEADMT = {
    __index = function(_, k)
        return k == "IsDead" or error("ILLEGAL ACCESS: ATTEMPT TO ACCESS DEAD COMPONENT")
    end,
}

local MTCACHE = setmetatable({}, { __mode = "v" })

Component.ComponentAdded = SignalLib.new(true)
Component.ComponentRemoved = SignalLib.new(true)

local BaseVTable = require("ComponentBase")
Component.BaseVTable = BaseVTable

function Component.NewComponent(Name, Userdata, New, Destroy)
    assert(not Component.Components[Name], "Component already exists: " .. Name)
    Component.Components[Name] = {
        Storage = {},
        Name = Name,
        Userdata = Userdata,
        New = AstralEngine.Assert(New, "Components must have a constructor!", "COMPONENT"),
        Destroy = Destroy,
    }

    local FastFetch = Userdata and Userdata.FastFetch
    if FastFetch then
        for _, Obj in pairs(FastFetch) do
            Component.FastFetch[Obj] = Name
        end
    end
end

function Component.GetName(Comp)
    return getmetatable(Comp).__CName
end

function Component.GetComponents(e)
    if kind(e) == "astrobj" then
        e = e.Id
    end

    return Component.SetComponents[e] or {}
end

---@param e AnyEntity
---@param ... string names
---@return (Component|boolean)?
function Component.GetComponent(e, ...)
    local S = select("#", ...)
    local Comp = Component.SetComponents[kind(e) == "astrobj" and e.Id or e]
    if not Comp then
        return nil
    end
    if S == 1 then
        return Comp[(select(1, ...))]
    else
        local VAL = { ... }
        for i in pairs(Comp) do
            if table.find(VAL, i) then
                return true
            end
        end
    end
    return nil
end

local function ToString(c)
    return debug.getmetatable(c).__CName
end

---@param e AnyEntity
---@param id string Component name
---@param Input table?
---@param ShouldSink boolean? Skip dependency resolution
---@return Component?
function Component.AddComponent(e, id, Input, ShouldSink)
    if kind(e) == "astrobj" then
        e = e.Id
    end
    Component.SetComponents[e] = Component.SetComponents[e] or {}

    local D
    local t = Component.Components[id]

    AstralEngine.Assert(t, "No component " .. id .. " found!", "COMPONENT")

    -- check if can set

    if not ShouldSink then
        -- hard dep check

        local HardDependency = t.Userdata and t.Userdata.HardDependency
        if HardDependency then
            for Name in pairs(HardDependency) do
                AstralEngine.Assert(
                    Component.SetComponents[e][Name],
                    "CANNOT CREATE COMPONENT " .. id .. " HARD DEPENDENCY CHECK FAILED ON COMPONENT: " .. Name,
                    "COMPONENT"
                )
            end
        end

        -- exclusion check

        local Exclusion = t.Userdata and t.Userdata.HardExclusion
        if Exclusion then
            for Name in pairs(Exclusion) do
                AstralEngine.Assert(
                    not Component.SetComponents[e][Name],
                    "CANNOT CREATE COMPONENT " .. id .. " HARD EXCLUSION CHECK FAILED ON COMPONENT: " .. Name,
                    "COMPONENT"
                )
            end
        end
    end

    -- we do not do a soft dependency check here. It is used only when constructing!

    -- set

    D = t.New(Input or {}, e, ShouldSink)

    local MT = getmetatable(D)
    rawset(D, ".CONTEXT", _G.CONTEXTGEN or 0)
    if MT then
        MT.__type = "Component"
        MT.__tostring = ToString
        MT.__CName = id
        setmetatable(D, MT)
    else
        local Cached = MTCACHE[id]
        if not Cached then
            Cached = { __type = "Component", __tostring = ToString, __CName = id }
            MTCACHE[id] = Cached
        end
        setmetatable(D, Cached)
    end

    Component.Components[id].Storage[e] = D
    Component.SetComponents[e][id] = D

    local Ent = GetService("Entity").GetEntityFromId(e)
    Component.ComponentAdded:FireRTC(Ent, id, D)
    Ent.ComponentAdded:FireRTC(id, D)

    rawset(D, "IsNull", false)

    return D
end

local function KillComponent(e, id, Force)
    if kind(e) == "astrobj" then
        e = e.Id
    end

    local Comp = Component.Components[id]

    if not Component.SetComponents[e] or not Comp then
        return
    end

    local CompInst = Component.SetComponents[e][id]

    if not CompInst then
        return
    end

    if not Force then
        for Name, UserComp in pairs(Component.SetComponents[e]) do
            if v ~= UserComp then
                local UCMeta = Component.Components[Name].Userdata
                if UCMeta and UCMeta.HardDependency and UCMeta.HardDependency[id] then
                    AstralEngine.Error(
                        "CANNOT REMOVE COMPONENT " .. id .. " BECAUSE COMPONENT " .. Name .. " DEPENDS ON IT!",
                        "COMPONENT",
                        2
                    )
                end
            end
        end
    end

    if not Force then
        local Ent = GetService("Entity").GetEntityFromId(e)
        Component.ComponentRemoved:FireRTC(Ent, id, Component.SetComponents[e][id])
        Ent.ComponentRemoving:FireRTC(id, Component.SetComponents[e][id])
    end

    rawset(CompInst, "IsNull", true)

    if Comp.Destroy then
        Comp.Destroy(CompInst, e, Force)
    end

    setmetatable(CompInst, nil)

    for i in pairs(CompInst) do
        CompInst[i] = nil
    end

    CompInst.IsNull = true

    setmetatable(CompInst, DEADMT)

    Component.Components[id].Storage[e] = nil
    Component.SetComponents[e][id] = nil
end

local ComponentsToKill = {}

---@param e AnyEntity
---@param id string
---@param Force boolean? force destruction, ignoring dependency checks
function Component.RemoveComponent(e, id, Force)
    ComponentsToKill[e] = ComponentsToKill[e] or {}
    ComponentsToKill[e][id] = Force or false
end

function Component.__DrainDestructionList()
    for Entity, List in pairs(ComponentsToKill) do
        for Comp, Force in pairs(List) do
            KillComponent(Entity, Comp, Force)
        end
        ComponentsToKill[Entity] = nil
    end
end

Component.GetComponentStorage = function(Name)
    return Component.Components[Name].Storage
end

---@param ... string component names
---@return Entity[]
Component.GetAllWithComponent = function(...)
    local Ret = {}

    local n = select("#", ...)
    for i = 1, n do
        local Comp = select(i, ...)
        local Storage = AstralEngine.Assert(
            Component.Components[Comp].Storage,
            "INVALID COMPONENT NAME AT GetAllWithComponent, NAME: " .. Comp .. " AT INDEX: " .. i,
            "COMPONENT"
        )

        for EntId in pairs(Storage) do
            local EntRef = GetService("Entity").GetEntityFromId(EntId)
            table.insert(Ret, EntRef)
        end
    end

    return Ret
end

function Component.__RemoveAllComponents(EntityHandle)
    local Id = EntityHandle.Id

    if not Component.SetComponents[Id] then
        -- no components, return
        return
    end

    for CId in pairs(Component.SetComponents[Id]) do
        Component.RemoveComponent(Id, CId, true)
    end
end

local FinalProcessing = {}

function Component.__RunPostPass()
    Component.__RunPostPass = nil
    for _, v in pairs(FinalProcessing) do
        v()
    end
    FinalProcessing = nil
end

function Component.LoadComponents()
    Component.LoadComponents = nil

    for _, Folder in ipairs({"@Engine/Engine/Services/World/ComponentHandler/Components", "@Src/Assets/Components"}) do
      for _, f in ipairs(lovr.filesystem.getDirectoryItems(Folder)) do
        if f:match("%.lua$") then
            AstralEngine.Log("LOAD COMPONENT FILE: " .. f, "info", "COMPONENT")

            local File = loadfile(Folder.."/"..f)

            if File then
                local S, Res = pcall(File)

                if not S or not Res then
                    AstralEngine.Log(
                        "FAILED TO LOAD COMPONENT: " .. f .. " - " .. (Res or "COMPONENT RETURNED NIL"),
                        "warn",
                        "COMPONENT"
                    )
                    goto continue
                else
                    File = Res
                end

                Component.NewComponent(File.Name, File.Userdata, File.New, File.Destroy)
                table.insert(FinalProcessing, File.FinalProcessing)
            else
                AstralEngine.Log("FAILED TO LOAD COMPONENT: " .. f, "warn", "COMPONENT")
            end
        end

        ::continue::
      end
    end

    local ANSI = AstralEngine.Plugins.ANSIColor

    if AstralEngine.Config.Astral.Debug then
        for i in pairs(Component.Components) do
            AstralEngine.Log(
                "LOADED COMP: " .. ANSI.Magenta .. ANSI.Underscore .. i .. ANSI.Clear,
                "success",
                "COMPONENT"
            )
        end
    end
end

return Component
