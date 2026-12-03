---@class Collider: Component

local Physics = GetService("Physics", "Physics")
local Component = GetService("Component", "Component")
local WorldSer = GetService("Entity")

local Signal = require("@Engine/Lib/Signal.lua")
local bit = bit

local INHM = Enum({
    None = 0,
    Root = 1,
},"ColliderSizeInheritance")

local Collider = {
    Name = "Collider",
    Userdata = {},
}

Collider.Userdata.HardDependency = {
    Transform = true
}

-- FLAGS
@flag:IDX_T_DOF = 1;
@flag:IDX_R_DOF = 2;

@macro<L,!USEBRACK>{VALIDATEDOF(&OBJ) = local RDOF, TDOF = &OBJ[&IDX_R_DOF], &OBJ[&IDX_T_DOF]; if (RDOF == nil or RDOF == "") and (TDOF == nil or TDOF == "") then error("CANNOT SET ALL DEGREES OF FREEDOM TO NIL. USE STATIC OR ANCHORED COLLIDER") end}

local SHAREDT = {
    -- states
    SetTranslationDOF = function(self, v)
        AstralEngine.Assert(not self.IsStatic,"Cannot change DOF on static collider!","COLLIDER")
        VALIDATEDOF(self)
        self.ColRef:setDegreesOfFreedom(v,self[&IDX_R_DOF])
        self[&IDX_T_DOF] = v
    end,
    SetRotationDOF = function(self, v)
        AstralEngine.Assert(not self.IsStatic,"Cannot change DOF on static collider!","COLLIDER")
        VALIDATEDOF(self)
        self.ColRef:setDegreesOfFreedom(self[&IDX_T_DOF],v)
        self[&IDX_R_DOF] = v
    end,
    SetTag = function(self, v)
        self.ColRef:setTag(v)

        local IsStatic = self.World:IsStaticTag(v)
        Physics.__UpdateSyncField(self.World.WorldId,self.ColRef,"Static",IsStatic)
    end,

    ResetMass = function(self)
        self.ColRef:resetMassData()
    end,

    -- shapes
    RemoveShape = function(self,Shape)
        AstralEngine.Assert(#self.ShapeList <= 1,"CANNOT REMOVE SHAPE FROM COLLIDER. COLLIDER CANNOT HAVE ZERO SHAPES","COLLIDER")
        self.ConRef:removeShape(Shape.__ShapePtr)
        table.remove(self.ShapeList,table.find(self.ShapeList,Shape))
    end,
    AddShape = function(self,Shape)
        self.ColRef:addShape(Shape.__ShapePtr)
        table.insert(self.ShapeList(Shape))
    end,
    GetRootShape = function(self)
        return self.ShapeList[1]
    end,
    GetShapes = function(self)
        return self.ShapeList
    end,

    -- phys
    ApplyForce = function(self, v)
        AstralEngine.Assert(not self.IsStatic,"Cannot apply force to static collider!","COLLIDER")
        self.ColRef:applyForce(v)
    end,
    ApplyTorque = function(self, v)
        AstralEngine.Assert(not self.IsStatic,"Cannot apply force to static collider!","COLLIDER")
        self.ColRef:applyTorque(v)
    end,
    ApplyImpulse = function(self, v)
        AstralEngine.Assert(not self.IsStatic,"Cannot apply impulse to static collider!","COLLIDER")
        self.ColRef:applyLinearImpulse(v)
    end,
    ApplyAngularImpulse = function(self, v)
        AstralEngine.Assert(not self.IsStatic,"Cannot apply impulse to static collider!","COLLIDER")
        self.ColRef:applyAngularImpulse(v)
    end,

    MoveKinematic = function(self,Pos,Angle,dt)
        local Quat

        if dt <= 0.01 then return end

        if typeof(Angle) == "Vec3" then
            Quat = quat():setEuler(Angle:unpack())
        else
            Quat = Angle or quat.identity
        end

        self.ColRef:moveKinematic(Pos,Quat,dt)
    end,

    OnObjectResize = function(self,v)
        if self.OnResize then
            self:OnResize(v)
        end
        if bit.band(self.InheritanceMethod.Value, INHM.Root.Value) ~= 0 then
            self.ShapeList[1]:SetSize(v:abs())
            self.ColRef:setAwake(true)
        end
    end
}

local Bound = false

local function CALLFUNC(self, ...)
    return self[".NEXTCALL"](self.ColRef, ...)
end

local LIST = {
    RotationDOF = &IDX_R_DOF, TranslationDOF = &IDX_T_DOF,
}

local DirectGetters = {
    Continuous = "isContinuous",
    Enabled = "isEnabled",
    Tag = "getTag",
    Trigger = "isSensor",
    Kinematic = "isKinematic",
    Awake = "isAwake",
    GravityScale = "getGravityScale",
    CanSleep = "isSleepingAllowed",
    AutomaticMass = "getAutomaticMass",
    Inertia = "getInertia",
    Mass = "getMass",
    Restitution = "getRestitution",
    Friction = "getFriction",

    AngularDamping = "getAngularDamping",
    LinearDamping = "getLinearDamping",
}

local DirectSetters = {
    Continuous = "setContinuous",
    Enabled = "setEnabled",
    Trigger = "setSensor",
    Awake = "setAwake",
    GravityScale = "setGravityScale",
    CanSleep = "setSleepingAllowed",
    CenterOfMass = "setCenterOfMass",
    AutomaticMass = "setAutomaticMass",
    Inertia = "setInertia",
    Mass = "setMass",
    Restitution = "setRestitution",
    Friction = "setFriction",
    Kinematic = "setKinematic",

    AngularDamping = "setAngularDamping",
    LinearDamping = "setLinearDamping",

    AngularVelocity = "setAngularVelocity",
    LinearVelocity = "setLinearVelocity"
}

local FIELDTOFUNC = {
    RotationDOF = SHAREDT.SetRotationDOF,
    TranslationDOF = SHAREDT.SetTranslationDOF,
    Tag = SHAREDT.SetTag,
}

local GETTERS = {
    Static = function(self)
        return self.World:IsStaticTag(self.ColRef:getTag())
    end,
    AngularVelocity = function(self)
        return vec3(self.ColRef:getAngularVelocity())
    end,
    LinearVelocity = function(self)
        return vec3(self.ColRef:getLinearVelocity())
    end,
    CenterOfMass = function(self)
        return vec3(self.ColRef:getCenterOfMass())
    end,
}

local METATAB = {
    __index = function(self, k)
        local Col = self.ColRef
        local a = SHAREDT[k]
        if a then
            return a
        end
        local v = Col[k]
        if type(v) == "function" then
            rawset(self, ".NEXTCALL", v)
            return CALLFUNC
        end
        local DirectGetter = DirectGetters[k]
        if DirectGetter then
            return self.ColRef[DirectGetter](self.ColRef)
        end
        local Getter = GETTERS[k]
        if Getter then return Getter(self) end
        return v or (LIST[k] and rawget(self,LIST[k])) or rawget(self, k)
    end,
    __newindex = function(self, k, v)
        local DirectSetter = DirectSetters[k]
        if DirectSetter then
            return self.ColRef[DirectSetter](self.ColRef,v)
        end
        local Func = FIELDTOFUNC[k]
        if type(k) == "string" and Func then
            Func(self,v)
        else
            AstralEngine.Error("CANNOT WRITE TO COLLIDER FIELD: "..k,"COLLIDER",2)
        end
    end
}

function Collider.New(DATA, e)
    local Transform = assert(Component.GetComponent(e, "Transform"), "NO COMPONENT TYPE OF 'Transform' PRESENT, CANNOT ADD COLLIDER!")

    if not Bound then
        WorldSer.OnTransformChanged:Connect(function(Ent,Mat)
            local Col = Ent.Collider
            if Col and not Col.World.SyncState then
                Col.ColRef:setPose(Mat:getPose())
            end
        end)
        Bound = true
    end

    local EntPtr = WorldSer.GetEntityFromId(e)

    local World = DATA.World or Physics.GetMainWorld()

    AstralEngine.Assert(World, "No world provided or no main world created!","COLLIDER")

    local RawWorld = World.LovrWorld
    local COLLIDER = RawWorld:newCollider(0,0,0)
    COLLIDER:setPose(Transform.Position,Transform.Orientation)
    COLLIDER:setTag(DATA.Tag or World.DefaultTag)

    local InheritanceMethod = DATA.InheritanceMethod or INHM.Root

    local Shapes = DATA.Shapes or (DATA.Shape and {DATA.Shape})

    local Size = Transform.Scale:abs()

    if Shapes and typeof(Shapes[1]) == "Enum.ColliderShape" then
        Shapes[1] = Physics.Shapes.NewShape(Shapes[1])
    end

    local ShouldSetSize = bit.band(InheritanceMethod.Value, INHM.Root.Value) ~= 0

    if not Shapes then
        local Type = DATA.ShapeType
        local MeshComponent = Component.GetComponent(e, "Mesh")
        local Mesh = DATA.Mesh or ( MeshComponent and MeshComponent.Mesh )

        -- also check "Shape" component!

        if not Type then
            if Mesh then
                Type = Enum.ColliderShape.Convex
            else
                Type = Enum.ColliderShape.Box
            end
        end

        if Type.Value > 4 then
            AstralEngine.Assert(Mesh, "No mesh provided for mesh collider!","COLLIDER")
        end

        local Config = {Mesh = Mesh, Size = ShouldSetSize and Size or nil}

        Shapes = {Physics.Shapes.NewShape(Type,Config)}
    end

    if ShouldSetSize then
        Shapes[1]:SetSize(Size)
    end

    for _,v in ipairs(Shapes) do
        COLLIDER:addShape(v.__ShapePtr)
    end

    local IsStatic = World:IsStaticTag(COLLIDER:getTag())

    local Tab = {
        World = World,
        ColRef = COLLIDER,
        ShapeList = Shapes,
        Tags = 0,
        IsStatic = IsStatic,
        [&IDX_T_DOF] = DATA.TranslationDOF or "xyz",
        [&IDX_R_DOF] = DATA.RotationDOF or "xyz",
        Touched = Signal.new(),
        TouchEnded = Signal.new(),
        Entity = EntPtr,
        InheritanceMethod = InheritanceMethod
    }

    if not IsStatic then
        COLLIDER:setDegreesOfFreedom(Tab[&IDX_T_DOF],Tab[&IDX_R_DOF])
    end

    local T = setmetatable(Tab,METATAB)

    COLLIDER:setUserData(T)

    Physics.__BindCollider(World, T, Transform)

    if DATA.Trigger then
        T.ColRef:setSensor(true)
    end
    if DATA.Kinematic and not IsStatic then
        T.ColRef:setKinematic(true)
    end

    return T
end

function Collider.Destroy(self)
    Physics.__DequeueToSyncLTJ(self)
    Physics.__UnbindCollider(self.World,self.ColRef)

    self.Touched:Destroy()
    self.TouchEnded:Destroy()
    self.Entity = nil

    self.ColRef:setUserData(nil)
    self.ColRef:destroy()
    for i in pairs(self) do
        self[i] = nil
    end
end

return Collider
