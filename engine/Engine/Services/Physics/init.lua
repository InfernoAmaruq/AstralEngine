local Entity = GetService("Entity", "Entity")
local Component = GetService("Component","Component")

local bit = bit

local NewWorld = lovr.physics.newWorld

local Physics = {}

local PhysNative = require("PhysNative")

Physics.Shapes = require("Shapes")

local N = 1
Physics.Worlds = {}

function Physics.GetWorldById(Id)
    return Physics.Worlds[Id]
end

function Physics.GetWorldByName(Name)
    for _,v in pairs(Physics.Worlds) do
        if v.Name == Name then return v end
    end
end

local DataList = require("./Data")
for i,v in pairs(DataList) do
    Physics[i] = v
end

local ParamsList = require("./Params")
for i,v in pairs(ParamsList) do
    Physics[i] = v
end

local Meta = loadfile(lovr.filesystem.getCurrentPath().."/../PhysAPI.lua")(Physics)
for i,v in pairs(Meta.Methods) do
    Physics[i] = v
end

-- PHYS CONFIG
local WorldColliders = table.new(1, 0)
local LuaToJoltToSync = table.new(1, 0)

@flag:F_Col = 1;
@flag:F_Trans = 2;
@flag:F_Flags = 3;

local SHOULD_MOVE = tonumber("101100000011",2)

local CALLBACKS = {
    Enter = function(a,b,sa,sb,nx,ny,nz,overlap)
        local PtrA, PtrB = a:getUserData(), b:getUserData()
        local PtrSA, PtrSB = sa:getUserData(), sb:getUserData()
        PtrA.Touched:FireRTC(PtrB.Entity,PtrSA,PtrSB,vec3(nx,ny,nz),overlap)
        PtrB.Touched:FireRTC(PtrA.Entity,PtrSA,PtrSB,vec3(-nx,-ny,-nz),overlap)
    end,
    Exit = function(a,b)
        local PtrA, PtrB = a:getUserData(), b:getUserData()
        PtrA.TouchEnded:FireRTC(PtrB.Entity)
        PtrB.TouchEnded:FireRTC(PtrA.Entity)
    end,
}

local DefaultParameters = { ThreadSafe = false, RestitutionThreshold = 1, Stabilization = .5, Callbacks = {
    Enter = CALLBACKS.Enter, Exit = CALLBACKS.Exit, PositionSteps = 3
}, SetCollisionBetween = {},
    Tags = {"DEFAULT"}, StaticTags = {"STATIC_DEFAULT"}
}

function Physics.__GetEvents(World)
    local w = World.LovrWorld
    PhysNative.IterateStartArray(w,CALLBACKS.Enter)
    PhysNative.IterateEndArray(w,CALLBACKS.Exit)
end

function Physics.NewWorld(Parameters)
    Parameters = Parameters or DefaultParameters

    local Tags, StaticTags = Parameters.Tags or DefaultParameters.Tags, Parameters.StaticTags or DefaultParameters.StaticTags

    for _, Tag in pairs(StaticTags) do
        table.insert(Tags,Tag)
    end

    AstralEngine.Assert(#Tags <= 31,"Too many tags passed when creating world!\n"..table.concat(Tags,"\n"),"PHYSICS")

    local W = NewWorld{
        tags = Tags,
        staticTags = StaticTags,
        maxColliders = Parameters.MaxColliders,
        threadSafe = Parameters.ThreadSafe or DefaultParameters.ThreadSafe,
        allowSleep = Parameters.AllowSleep,
        stabilization = Parameters.Stabilization or DefaultParameters.Stabilization,
        maxPenetration = Parameters.MaxPenetration,
        restitutionThreshold = Parameters.RestitutionThreshold or DefaultParameters.RestitutionThreshold,
        velocitySteps = Parameters.VelocitySteps,
        positionSteps = Parameters.PositionSteps,
    }

    W:setCallbacks{
        exit = (Parameters.Callbacks or DefaultParameters.Callbacks).Exit,
        enter = (Parameters.Callbacks or DefaultParameters.Callbacks).Enter,
        nativeEnter = PhysNative.NativeEnter,
        nativeExit = PhysNative.NativeExit
    }

    if Parameters and Parameters.SetCollisionBetween then
        for Tag, List in pairs(Parameters.SetCollisionBetween) do
            for Tag2, State in pairs(List) do

                if State then
                    W:enableCollisionBetween(Tag,Tag2)
                else
                    W:disableCollisionBetween(Tag,Tag2)
                end
            end
        end
    end

    if Parameters and Parameters.Gravity then
        if type(Parameters.Gravity) == "number" then
            W:setGravity(vec3(0,Parameters.Gravity,0))
        else
            W:setGravity(vec3(Parameters.Gravity))
        end
    end

    assert(W, "Failed to create world!")

    local T = {
        Name = Parameters and Parameters.Name or ("UNNAMED_WORLD_"..N),
        WorldId = N,
        LovrWorld = W,
        DefaultTag = Parameters.DefaultTag or nil,
        TagLookUp = {},
        StaticTags = StaticTags,
        Tags = Tags,
        SyncState = false,
        __NativeId = PhysNative.RegisterWorld(W)
    }

    for _, v in pairs(Tags) do
        T.TagLookUp[v] = true
    end

    setmetatable(T,Meta)

    Physics.Worlds[N] = T

    WorldColliders[N] = { [&F_Col] = table.new(250,0), [&F_Trans] = table.new(250,0), [&F_Flags] = table.new(250,0) }
    LuaToJoltToSync[N] = { [&F_Col] = table.new(70,0), [&F_Trans] = table.new(70,0) }

    N = N + 1
    return T
end

local FF_GetPose, FF_FromPose, CC_SetPose, CC_SetVel, CC_SetAngVel

local FieldToFlag = {
    Static = tonumber("101100000001",2)
}

local function ProcessFlags(ColRef)
    local Flags = 0
    for i,v in pairs(FieldToFlag) do
        local FIELD = ColRef[i]
        if FIELD then
            Flags = bit.bor(Flags, v)
        end
    end
    return Flags
end

function Physics.__BindCollider(World, ColRef, Transform)
    local WId = World.WorldId
    local Col = ColRef.ColRef
    if not FF_GetPose or not FF_FromPose then
        FF_GetPose = Col.getPose
        FF_FromPose = Transform.FromPose
        CC_SetPose = Col.setPose
        CC_SetVel = Col.setLinearVelocity
        CC_SetAngVel = Col.setAngularVelocity
    end

    local Flags = ProcessFlags(ColRef)

    table.insert(WorldColliders[WId][&F_Col], Col)
    table.insert(WorldColliders[WId][&F_Trans], Transform)
    table.insert(WorldColliders[WId][&F_Flags],Flags)
end

function Physics.__UpdateSyncField(World, ColliderRef, Field, Value)
    local WId = World.WorldId
    local FlagVal = FieldToFlag[Field]
    if not FlagVal then return end

    local Id

    for i,v in pairs(WorldColliders[WId][&F_Col]) do
        if v == ColliderRef then Id = i break end
    end

    if not Id then return end
    local t = WorldColliders[WId][&F_Flags]

    if Value then
        t[Id] = bit.bor(t[Id], FlagVal)
    else
        t[Id] = bit.band(t[Id],bit.bnot(FlagVal))
    end
end

function Physics.__UnbindCollider(World, v)
    local WId = World.WorldId
    local Index = table.find(WorldColliders[WId][&F_Col],v) or table.find(WorldColliders[WId][&F_Trans],v)
    if not Index then return end
    local Max = #WorldColliders[WId][&F_Col]
    WorldColliders[WId][&F_Col][Index] = WorldColliders[WId][&F_Col][Max]
    WorldColliders[WId][&F_Trans][Index] = WorldColliders[WId][&F_Trans][Max]
    WorldColliders[WId][&F_Flags][Index] = WorldColliders[WId][&F_Flags][Max]
    WorldColliders[WId][&F_Col][Max] = nil
    WorldColliders[WId][&F_Trans][Max] = nil
    WorldColliders[WId][&F_Flags][Max] = nil
end

local MainWorld

function Physics.SetMainWorld(W)
    MainWorld = W
    if Physics.__OnWorldReset then
        Physics.__OnWorldReset(MainWorld)
    end
end

function Physics.GetMainWorld()
    return MainWorld
end

function Physics.UpdateTransforms(World)
    local band = bit.band
    local Entry = WorldColliders[World.WorldId]
    local Colls, Trans, Flags = Entry[&F_Col], Entry[&F_Trans], Entry[&F_Flags]
    local n = #Colls
    local FromPose, GetPose = FF_FromPose, FF_GetPose
    for i = 1, n do
        if band(Flags[i], SHOULD_MOVE) == 0 then
            FromPose(Trans[i],GetPose(Colls[i]))
        end
    end
end

function Physics.__DequeueToSyncLTJ(Col)
    local t = LuaToJoltToSync[Col.World.WorldId]
    Col = Col.ColRef

    local SelfPtr = nil
    for i = 1, #t[&F_Col] do
        if t[&F_Col][i] == Col then SelfPtr = i break end
    end
    if not SelfPtr then return end

    t[&F_Col][SelfPtr] = t[&F_Col][#t[&F_Col]]
    t[&F_Trans][SelfPtr] = t[&F_Trans][#t[&F_Trans]]
    t[&F_Trans][#t[&F_Trans]] = nil
    t[&F_Col][#t[&F_Col]] = nil
end

function Physics.__QueueToSyncLTJ(W,Col,Transform)
    local t = LuaToJoltToSync[W.WorldId]

    local a = t[&F_Col]
    for i = 1, #a do
        if a[i] == Col then return end
    end

    table.insert(t[&F_Col],Col)
    table.insert(t[&F_Trans],Transform)
end

function Physics.LuaToJolt(World)
    local Entry = LuaToJoltToSync[World.WorldId]

    local ColT, TransT = Entry[&F_Col], Entry[&F_Trans]

    local n = #ColT

    for i = n, 1, -1 do
        CC_SetPose(ColT[i], TransT[i][1], TransT[i][2])
        ColT[i] = nil; TransT[i] = nil
    end
end

Meta.Methods.LuaToJolt = Physics.LuaToJolt
Meta.Methods.UpdateTransforms = Physics.UpdateTransforms

GetService.AddService("Physics", Physics)
return Physics
