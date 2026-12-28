-- > CONST
local INSTANCING_THRESHOLD = 5
local FREE_THRESHOLD = math.floor(INSTANCING_THRESHOLD / 2) -- at what point do we free
-- Why? Because if we have a table that constantly goes between 19 and 20, we will be freeing and allocating a LOT

-- buffer alloc rules
local MAX_BYTES = 10 -- should be more than plenty
local MAX_ALLOC_SIZE = MAX_BYTES * (1024 * 1024)
local MAX_BUFFER_SIZE = --[[max memory:]]
    math.floor(MAX_ALLOC_SIZE --[[matrix size:]] / 64)

local ALLOCATION_STEP = 1.2 -- when we want to reallocate, how much more do we allocate

-- > RUNTIME

local Renderer = select(1, ...)
local Component = GetService("Component")

local mat4 = mat4

-- > LOAD SHADERS
local ShaderService = GetService("ShaderService")

--- > GRAPHICS SHADERS

local SSAO_SAMPLES = 32
local ExtractShaderData = { Flags = { SSAO_Samples = SSAO_SAMPLES }, Defines = { } }
local OITExtractShader_NON_MS = ShaderService.NewShader(Enum.ShaderType.Graphics, "fill", "Camera/CameraComposite.glsl", ExtractShaderData)
ExtractShaderData.Defines.SHADER_IS_MS = true
local OITExtractShader_MS     = ShaderService.NewShader(Enum.ShaderType.Graphics, "fill", "Camera/CameraComposite.glsl", ExtractShaderData)

local BlurShader = ShaderService.NewShader(Enum.ShaderType.Graphics, "fill", "Camera/BlurPass.glsl")

local FinalShader = ShaderService.NewShader(Enum.ShaderType.Graphics, "fill", "Camera/Finalise.frag")

local MainShader = ShaderService.NewShader(Enum.ShaderType.Graphics, "Camera/Camera.glsl")

--- > COMPUTE SHADERS

local Data = { Raw = true, Defines = { USE_ATOMICS = true } }
local Success, ExtractSHShader = pcall(ShaderService.NewShader, Enum.ShaderType.Compute, "PBR/GetSH.comp", Data)
if not Success then
    -- Lets try compile w/o atomics
    Data.Defines.USE_ATOMICS = nil
    ExtractSHShader = ShaderService.NewShader(Enum.ShaderType.Compute, "PBR/GetSH.comp", Data)
end

Data = nil

local ViewCullShader = ShaderService.NewShader(Enum.ShaderType.Compute, "Instancing/ViewCullCompute.comp")

local LightCullShader = nil -- TODO

-- > GET PRECOMPUTED ASSETS

local SSAO_Noise_Image = lovr.data.newImage(4, 4, "rg8")
SSAO_Noise_Image:mapPixel(function()
    local a = math.random() * 2 * math.pi
    return math.cos(a) * 0.5 + 0.5 * 255, math.sin(a) * 0.5 + 0.5 * 255
end)
local SSAO_Noise_Texture = AstralEngine.Graphics.NewTexture(SSAO_Noise_Image, { usage = { "sample" }, linear = true })
SSAO_Noise_Texture:setSampler(lovr.graphics.newSampler({ wrap = 'repeat', filter = 'linear' }))
SSAO_Noise_Image:release()

local BlurSampler = lovr.graphics.newSampler({ wrap = "clamp" })

local ViewcullPass = lovr.graphics.newPass({depth = false})
Renderer.PassStorage.AddPass(false, ViewcullPass, 1)

local function randRange(a, b)
    return a + (b - a) * math.random()
end

local function mix(a, b, t)
    return a + (b - a) * t
end

local KernelT = {}

for i = 0, SSAO_SAMPLES - 1 do
    local x = randRange(-1, 1)
    local y = randRange(-1, 1)
    local z = randRange(0, 1)

    local len = math.sqrt(x * x + y * y + z * z)
    if len < 1e-6 then len = 1 end
    x, y, z = x / len, y / len, z / len

    local r = math.random()
    local scale = i / SSAO_SAMPLES
    scale = mix(0.1, 1, scale * scale)
    x, y, z = x * r * scale, y * r * scale, z * r * scale

    local Idx = i * 4 + 1
    KernelT[Idx]     = x
    KernelT[Idx + 1] = y
    KernelT[Idx + 2] = z
    KernelT[Idx + 3] = 0.0
end

local SSAO_Kernel_Buffer = lovr.graphics.newBuffer({layout = "std140", "vec4"}, SSAO_SAMPLES)
SSAO_Kernel_Buffer:setData(KernelT)

-- > MAIN SHADER METHODS

local BFI_Transform = "mat4"
local BFI_Material = "mat4"
local BFI_Scale = "vec3"
local BFI_IndexList = "u32"
local BFI_IndirectDrawCall = {
  { name = 'indexCount', type = 'u32' },
  { name = 'instanceCount', type = 'u32' },
  { name = 'firstIndex', type = 'u32' },
  { name = 'vertexOffset', type = 'i32' },
  { name = 'firstInstance', type = 'u32' }
}

local Indirect_Reset = { indexCount = 0, instanceCount = 0, firstIndex = 0, vertexOffset = 0, firstInstance = 0} -- indexCount *will* be written to between draws

-- > HANDLE RENDERING DATA
-- >> STACK
-- >>> CAMERA

local Cams = {}
local CamCount = 0
Renderer.CameraStorage = Cams

function Renderer.AddCamera(Entity)
    CamCount = CamCount + 1
    Cams[#Cams + 1] = Entity
end

function Renderer.RemoveCamera(Entity)
    local Idx
    for _, v in ipairs(Cams) do
        if v == Entity then
            Idx = v
            break
        end
    end
    if not Idx then
        return
    end
    local Last = Cams[#Cams]
    Cams[Idx] = Last
    Cams[#Cams] = nil
    CamCount = CamCount - 1
end

-- >>> DRAWS

local GeometryRegistryTop = 1
local GeometryTypeRegistry = {}

function Renderer.NewGeometryType(FunctionSingle, FunctionBulk)
    local t = GeometryRegistryTop

    GeometryTypeRegistry[t] = {
        Single = FunctionSingle,
        Bulk = FunctionBulk,
    }

    GeometryRegistryTop = GeometryRegistryTop + 1

    return t
end

-- enum for Geometry Table State

local GTS_NEEDS_UPDATE = 1
local GTS_NEEDS_ALLOC = 2
local GTS_READY = 3
local GTS_NEEDS_FREE_FULL = 4
local GTS_NEEDS_FREE_GPU = 5
local GTS_NEEDS_REALLOC = 6

local ALLOCATOR_STATE_NONE = 0
local ALLOCATOR_STATE_READY = 1
local ALLOCATOR_STATE_NEEDS_FILL = 2

local DrawTable = {
    Solid = {},
    Transparent = {},
}
Renderer.DrawTable = DrawTable

-- Shader pipelines

local ShaderRegistry = {}
local ShaderList = {}
local ShaderManifest = {}
local ShaderListTop = 0

local BASE_MANIFEST = {
    TransparentPipeline = true,
    SolidPipeline = true,
    SendDirectLightingData = true,
    SendIndirectLightingData = true,
    CanBeInstanced = true,
}

local function SortFunc(a, b)
    return a.Priority < b.Priority
end

local function SortShaders()
    for i = 1, #ShaderList do
        ShaderList[i] = nil
        ShaderManifest[i] = nil
    end

    local Idx = 1
    for _, Val in pairs(ShaderRegistry) do
        ShaderList[Idx] = Val
        Idx = Idx + 1
    end

    table.sort(ShaderList, SortFunc)

    ShaderListTop = #ShaderList
    for i = 1, ShaderListTop do
        local s = ShaderList[i]
        ShaderManifest[i] = s.Manifest
        ShaderList[i] = s.SubShaders
    end
end

function Renderer.BindShaderPipeline(Name, Shader, Config)
    local RegistryInfo = table.new(0, 4)

    Name = AstralEngine.Assert(tostring(Name), "Cannot bind an unnamed shader pipeline!", "Renderer")

    AstralEngine.Assert(
        ShaderRegistry[Shader] == nil,
        "Shader pipeline with shader: " .. tostring(Shader) .. " already exists!",
        "Renderer"
    )

    local Manifest

    if Config and Config.Manifest then
        Manifest = {}

        for i, v in pairs(Config.Manifest) do
            Manifest[i] = v
        end

        for i, v in pairs(BASE_MANIFEST) do
            if Manifest[i] == nil then
                Manifest[i] = v
            end
        end
    else
        Manifest = BASE_MANIFEST
    end

    RegistryInfo.Priority = Config and Config.Priority or 101
    RegistryInfo.Manifest = Manifest
    RegistryInfo.Name = Name
    RegistryInfo.Shader = Shader

    local Flags = {
      PASS_TRANSPARENT = true,
      PIPELINE_INSTANCED = false,
      PIPELINE_LOOKUP_INDEX = false,
    }

    RegistryInfo.SubShaders = {}

    RegistryInfo.SubShaders.S = Shader

    RegistryInfo.SubShaders.T = Shader:clone(Flags)
    Flags.PIPELINE_INSTANCED = true
    RegistryInfo.SubShaders.TI = Shader:clone(Flags)
    Flags.PIPELINE_LOOKUP_INDEX = true
    RegistryInfo.SubShaders.TIL = Shader:clone(Flags)

    Flags.PASS_TRANSPARENT = false
    RegistryInfo.SubShaders.SIL = Shader:clone(Flags)
    Flags.PIPELINE_LOOKUP_INDEX = false
    RegistryInfo.SubShaders.SI = Shader:clone(Flags)

    ShaderRegistry[Shader] = RegistryInfo

    SortShaders()
end

function Renderer.UnbindShaderPipeline(Name)
    for i, v in pairs(ShaderRegistry) do
        if v.Name == Name then
            ShaderRegistry[i].SubShaders = nil
            ShaderRegistry[i] = nil

            if DrawTable.Solid[v.Shader] or DrawTable.Transparent[v.Shader] then
                AstralEngine.Log(
                    "Unbound shader pipeline with geometry bound to shader. Geometry will be ignored",
                    "warn",
                    "Renderer"
                )
            end

            SortShaders()
            return
        end
    end
end

Renderer.GetMainShader = function()
    return MainShader
end

Renderer.SetMainShader = function(Shader)
  MainShader = Shader
end

Renderer.BindShaderPipeline("__PRIMARY_GEOMETRY_PIPELINE", MainShader)

-- Geometry/Register

local function Enqueue(Table, Entity)
    if Table.Queue[Entity] then
        return
    elseif Table.Queue[Entity] == false then
        Table.Queue[Entity] = true
        return
    end

    for i = 1, Table.Top do
        if Table[i] == Entity then
            return
        end
    end

    Table.Queue[Entity] = true

    Table.Queue.ToCheck = true
    Table.State = GTS_NEEDS_UPDATE
end

local function Dequeue(Table, Entity)
    if Table.Queue[Entity] then
        Table.Queue[Entity] = nil   -- means we have yet to add this entity to the render array, meaning we can delete it here
    else
        Table.Queue[Entity] = false -- remove and we presume it already exists
    end

    Table.Queue.ToCheck = true
    Table.State = GTS_NEEDS_UPDATE
end

local BB_FORMAT = {"f32", stride = 4}

local CachedBoundingBoxes = setmetatable({},{__mode = "k"})

function DrawTable.SetViewcullData(Geo,Dat)
  local BoxCache = CachedBoundingBoxes[Geo]

  if Dat then
    if not BoxCache then
      BoxCache = {
        BoundingBox = lovr.graphics.newBuffer(BB_FORMAT, 6),
        ObjIdxCount = 0
      }

      CachedBoundingBoxes[Geo] = BoxCache
    end

    BoxCache.ObjIdxCount = Dat.IndexCount
    BoxCache.BoundingBox:setData(Dat,1,1,6)
  elseif BoxCache then
    CachedBoundingBoxes[Geo] = nil
  end
end

function DrawTable.AddToStack(Entity, IsSolid, Material, GeometryHash, DrawType, Shader)
    local SubTable = IsSolid and DrawTable.Solid or DrawTable.Transparent

    Shader = Shader or MainShader

    AstralEngine.Assert(GeometryTypeRegistry[DrawType], "No DrawType " .. DrawType .. " exists in registry", "Renderer")

    local LookUpShader = ShaderRegistry[Shader]
    if not LookUpShader then
      AstralEngine.Log(
          "Shader "
          .. tostring(Shader)
          .. " is missing from shader registy. Objects with this shader will not be drawn",
          "warn",
          "Renderer"
      )
    else
      local Manifest = LookUpShader.Manifest
      if IsSolid and not Manifest.SolidPipeline then
          return
      end
      if not IsSolid and not Manifest.TransparentPipeline then
          return
      end
    end

    local ShaderTable = SubTable[Shader] or {}
    SubTable[Shader] = ShaderTable

    Material = Material or false

    local MatTable = ShaderTable[Material] or {}
    ShaderTable[Material] = MatTable

    local GeometryTable = MatTable[GeometryHash]
        or { Top = 0, Type = DrawType, Hash = GeometryHash, Queue = table.new(10, 50) }

    MatTable[GeometryHash] = GeometryTable

    Enqueue(GeometryTable, Entity)
end

function DrawTable.Invalidate(Shader, Material, GeometryHash)
    Material = Material or false

    for i = 1, 2 do
        local t1 = DrawTable[i == 1 and "Solid" or "Transparent"][Shader or MainShader]

        if not t1 then
            goto continue
        end

        local t2 = t1[Material]

        if not t2 then
            goto continue
        end

        local t3 = t2[GeometryHash]

        if not t3 then
            goto continue
        end

        t3.State = GTS_NEEDS_UPDATE

        ::continue::
    end
end

function DrawTable.RemoveFromStack(Entity, IsSolid, Material, GeometryHash, Shader)
    -- here the RenderTarget component will know material, geometry hash and state
    local SubTable = IsSolid and DrawTable.Solid or DrawTable.Transparent

    Shader = Shader or MainShader

    local ShaderTable = SubTable[Shader]

    if not ShaderTable then
        return
    end

    Material = Material or false

    local MatTable = ShaderTable[Material]

    if not MatTable then
        return
    end

    local GeometryTable = MatTable[GeometryHash]

    if not GeometryTable then
        return
    end

    Dequeue(GeometryTable, Entity)
end

local function Populate(Table, From)
    local T_Transform, T_Mat, T_Scale =
        Table.InstTransformData, Table.Material_MatrixInstanced, Table.Material_ObjectScaleInstanced
    local CompReg = Component.Components
    local C_Transform, C_Material = CompReg.Transform.Storage, CompReg.Material.Storage

    local EmptyMatrix = CompReg.Material.Userdata.EmptyMatrix

    for EntId = From, Table.Top do
        local Ent = Table[EntId]

        local Transform, Material = C_Transform[Ent], C_Material[Ent]

        -- Transform always exists if its here. If it doesnt, then we will crash elsewhere, so fuck it

        T_Transform[EntId] = Transform[3]
        T_Scale[EntId] = Transform[5]

        if Material then
            T_Mat[EntId] = Material[9]
        else
            T_Mat[EntId] = EmptyMatrix
        end
    end

    -- fetch all tables and connect them
    Table.AllocatorState = ALLOCATOR_STATE_READY
    Table.IsInstanced = true
end

local function DrawTableFix(Table, Where, Key, Shader)
    -- this will be called if the table needs repairs or changes to be made

    local ShaderTable = ShaderRegistry[Shader]
    local Manifest = ShaderTable.Manifest

    local State = Table.State
    local Inst = Table.IsInstanced

    -- resolve queue first
    local Queue = Table.Queue
    if Queue.ToCheck then
        Queue.ToCheck = nil

        local T_Transform, T_Mat, T_Scale =
            Table.InstTransformData, Table.Material_MatrixInstanced, Table.Material_ObjectScaleInstanced

        -- set nil so we can iterate it correctly

        local Top = Table.Top

        local CompReg = Component.Components
        local C_Transform, C_Material = CompReg.Transform.Storage, CompReg.Material.Storage

        local EmptyMatrix = CompReg.Material.Userdata.EmptyMatrix

        local ShaderUpdated = Manifest.EntityChanged

        if ShaderUpdated then
            ShaderUpdated(Table, Queue)
        end

        local RT = CompReg.RenderTarget.Storage

        for i, v in pairs(Queue) do
            local NewObj = RT[i]
            if v then
                Top = Top + 1
                Table[Top] = i

                if Inst then
                    local Transform, Material = C_Transform[i], C_Material[i]

                    T_Transform[Top] = Transform[3]
                    T_Scale[Top] = Transform[5]
                    NewObj[9] = Top

                    if Material then
                        T_Mat[Top] = Material[9]
                    else
                        T_Mat[Top] = EmptyMatrix
                    end
                end
            else

                local Idx = NewObj and NewObj[9] or -1

                if Idx == -1 then
                  for j = 1, Top do
                      if Table[j] == i then -- remove
                          Idx = j
                          break
                      end
                  end
                end

                if NewObj then
                    NewObj[9] = -1
                end

                if Idx == Top and Inst then
                    Table[Top] = nil
                    T_Transform[Top] = nil
                    T_Mat[Top] = nil
                    T_Scale[Top] = nil
                elseif Idx ~= Top then
                    local TopEnt = Table[Top]
                    Table[Top] = nil

                    Table[Idx] = TopEnt
                    RT[TopEnt][9] = Idx

                    if Inst then
                        T_Transform[Top], T_Transform[Idx] = nil, T_Transform[Top]
                        T_Mat[Top], T_Mat[Idx] = nil, T_Mat[Top]
                        T_Scale[Top], T_Scale[Idx] = nil, T_Scale[Top]
                    end

                    Top = Top - 1
                end
            end

            Queue[i] = nil
        end

        Table.Top = Top

        State = GTS_NEEDS_UPDATE

        if GeometryTypeRegistry[Table.Type].Bulk and Manifest.CanBeInstanced then
            if Top >= INSTANCING_THRESHOLD and not Table.IsInstanced then
                State = GTS_NEEDS_ALLOC
            elseif Top == 0 then
                State = GTS_NEEDS_FREE_FULL
            elseif Table.IsInstanced and Top > Table.AllocSize then
                State = GTS_NEEDS_REALLOC
            elseif Table.IsInstanced and Top < FREE_THRESHOLD then
                State = GTS_NEEDS_FREE_GPU
            end
        end
    end

    if
        State == GTS_NEEDS_FREE_FULL
        or (State == GTS_NEEDS_FREE_GPU and (Table.IsInstanced or Table.AllocatorState ~= ALLOCATOR_STATE_NONE))
    then
        if Table.IsInstanced or Table.AllocatorState ~= ALLOCATOR_STATE_NONE then
            if Table.GPU_Transform then
                Table.GPU_Transform:release()
                Table.GPU_Material:release()
                Table.GPU_Scale:release()
                Table.GPU_Indirect:release()
                Table.GPU_IdxList:release()

                Table.GPU_Indirect = nil
                Table.GPU_Transform = nil
                Table.GPU_Material = nil
                Table.GPU_Scale = nil
                Table.GPU_IdxList = nil
            end

            Table.InstTransformData = nil
            Table.Material_MatrixInstanced = nil
            Table.Material_MatrixInstanced = nil
            Table.AllocatorState = ALLOCATOR_STATE_NONE

            if Manifest.InstFree then
                Manifest.InstFree(Table)
            end
        end

        if State == GTS_NEEDS_FREE_FULL then
            for i in pairs(Table) do
                Table[i] = nil
            end

            Where[Key] = nil -- remove table ref
            return false
        end

        Table.IsInstanced = false
    elseif State == GTS_NEEDS_REALLOC then
        -- keep old lua tables

        Table.GPU_Material:release()
        Table.GPU_Scale:release()
        Table.GPU_Transform:release()
        Table.GPU_IdxList:release()

        local NewBuffer = lovr.graphics.newBuffer
        local Alloc = Table.Top * ALLOCATION_STEP

        if Alloc > MAX_BUFFER_SIZE then
            AstralEngine.Error(
                "OUT OF BUFFER MEMORY. MAX INST BUFFER MEMORY 10MB OR " .. MAX_BUFFER_SIZE .. " INSTANCES",
                "RENDER"
            )
        end

        Table.GPU_Transform = NewBuffer(BFI_Transform, Alloc)
        Table.GPU_Material = NewBuffer(BFI_Material, Alloc)
        Table.GPU_Scale = NewBuffer(BFI_Scale, Alloc)
        Table.GPU_IdxList = NewBuffer(BFI_IndexList, Alloc)

        Table.AllocSize = Alloc

        Table.State = GTS_READY

        local OldSize = #Table.InstTransformData
        Populate(Table, OldSize)

        if Table.IsInstanced then
            Table.GPU_Transform:setData(Table.InstTransformData)
            Table.GPU_Material:setData(Table.Material_MatrixInstanced)
            Table.GPU_Scale:setData(Table.Material_ObjectScaleInstanced)
        end

        if Manifest.InstRealloc then
            Manifest.InstRealloc(Table, Alloc, OldSize)
        end
    elseif State == GTS_NEEDS_ALLOC then
        local New = table.new
        local NewBuffer = lovr.graphics.newBuffer

        local Alloc = Table.Top * ALLOCATION_STEP

        if Alloc > MAX_BUFFER_SIZE then
            AstralEngine.Error(
                "OUT OF BUFFER MEMORY. MAX INST BUFFER MEMORY 10MB OR " .. MAX_BUFFER_SIZE .. " INSTANCES",
                "RENDER"
            )
        end

        Table.InstTransformData = New(Alloc, 0)
        Table.Material_MatrixInstanced = New(Alloc, 0)
        Table.Material_ObjectScaleInstanced = New(Alloc, 0)

        Table.GPU_Transform = NewBuffer(BFI_Transform, Alloc)
        Table.GPU_Material = NewBuffer(BFI_Material, Alloc)
        Table.GPU_Scale = NewBuffer(BFI_Scale, Alloc)
        Table.GPU_IdxList = NewBuffer(BFI_IndexList, Alloc)

        Table.GPU_Indirect = NewBuffer(BFI_IndirectDrawCall) -- Alloc size doesnt matter here. Also why we dont reallocate it

        Table.AllocSize = Alloc

        Table.State = GTS_NEEDS_UPDATE
        Table.AllocatorState = ALLOCATOR_STATE_NEEDS_FILL

        if Manifest.InstAlloc then
            Manifest.InstAlloc(Table, Alloc)
        end

        return true
        -- we can only update it NEXT frame since more performance friendly
    elseif State == GTS_NEEDS_UPDATE or Table.AllocatorState then
        local T_Transform, T_Mat, T_Scale =
            Table.InstTransformData, Table.Material_MatrixInstanced, Table.Material_ObjectScaleInstanced
        if Table.AllocatorState == ALLOCATOR_STATE_NEEDS_FILL then
            Populate(Table, 1)
        end

        if Table.IsInstanced then
            Table.GPU_Transform:setData(T_Transform)
            Table.GPU_Material:setData(T_Mat)
            Table.GPU_Scale:setData(T_Scale)
        end

        if Manifest.InstUpdate then
            Manifest.InstUpdate(Table)
        end
    end

    Table.State = GTS_READY

    return true
end

-- > DRAWING

local function GetDrawFunc(IsSolid)
    local Idx = IsSolid and "Solid" or "Transparent"
    local IsTransparent = not IsSolid

    return function()
        local Cameras = Cams
        local Stack = DrawTable[Idx]

        local ComponentRegistry = Component.Components
        local CSCamera = ComponentRegistry.Camera.Storage
        local CSTransform = ComponentRegistry.Transform.Storage
        local CSEnv = ComponentRegistry.Environment.Storage

        local pairs = pairs
        local FunctionRegistry = GeometryTypeRegistry

        local Lighting = Renderer.Lighting

        local ShaderListTop = ShaderListTop
        local ShaderList = ShaderList
        local ShaderManifest = ShaderManifest

        local ViewcullPass = ViewcullPass
        if IsSolid then
          ViewcullPass:reset()
          ViewcullPass:setShader(ViewCullShader)
        end

        for CamId = 1, CamCount do
            local EntId = Cameras[CamId]
            local Camera = CSCamera[EntId]
            local CamReg = Camera.__reg

            if Camera.Active then
                local Pass = CamReg[IsSolid and "PassSolid" or "PassTransparent"]

                local Projection = Camera.__Mat
                local CamTransform = CSTransform[EntId]
                local TransformMatrix = CamTransform[3]
                local Culling = Camera.CullBackface and "back"

                -- ASSIGN PASS VARIABLES

                if IsSolid then
                    CamReg.PassMain:reset()
                    Pass:reset()
                    CamReg.PassTransparent:reset()
                end

                Pass:setViewPose(1, TransformMatrix)
                Pass:setProjection(1, Projection)
                Pass:setFaceCull(Culling)
                Pass:setDepthTest(">=")
                local DoViewCull = Camera.CullView

                local Planes = Camera.__FrustumPlanesBuffer

                Pass:setViewCull(DoViewCull)
                if DoViewCull then
                  Camera:RecomputeFrustum()
                end

                local EnvComponent = CSEnv[EntId]
                local Buff1, Buff2, Skybox

                if IsTransparent then
                    Pass:setDepthWrite(false)
                    Pass:setDepthTest(">=")
                    Pass:setBlendMode(1, "add", "premultiplied")
                    Pass:setBlendMode(2, "add", "premultiplied")
                end

                if EnvComponent then
                    -- draw skybox only on solid pass

                    Buff1 = EnvComponent.UserHarmonics
                    Buff2 = EnvComponent.__EnvHarmonics
                    Skybox = EnvComponent[1]

                    local SkyboxShader = EnvComponent[15]

                    -- recalculate SH if we need to

                    if EnvComponent.__UpdateBuffers then
                        Pass:setShader(ExtractSHShader)
                        Pass:send("envMap", Skybox)
                        Pass:send("SHBuffer", Buff2)

                        local Size = Skybox:getHeight()

                        local x, y = ExtractSHShader:getWorkgroupSize()

                        Pass:compute((Size + x - 1) / x, (Size + y - 1) / y, 6)

                        EnvComponent.__UpdateBuffers = false
                    end

                    if IsSolid then
                        Pass:setShader(SkyboxShader)
                        Pass:skybox(Skybox)
                    end
                    -- uses a unique shader so we draw it first
                else
                    Skybox = ComponentRegistry.Environment.Userdata.EmptySkybox
                    Buff1 = ComponentRegistry.Environment.Userdata.EmptyBuffer
                    Buff2 = Buff1
                end

                -- CONFIGURE SHADER

                for i = 1, ShaderListTop do
                    local Shader, Manifest = ShaderList[i], ShaderManifest[i]

                    Pass:push("state")

                    local RootShader = Shader.S
                    local ShaderKind = IsTransparent and "T" or "S"
                    local CurShader = IsTransparent and Shader.T or RootShader
                    Pass:setShader(CurShader) -- we reset shader later but thats ok, this is because shaders transfer same bindings between them, so we dont need to rebing Light_LightCount or etc

                    if Manifest.SendDirectLightingData then
                        Pass:send("Light_LightCount", Lighting.LightCount)
                        Pass:send("Lighting_Data", Lighting.LightBuffer)
                        Pass:send("Lighting_LTC", Lighting.LTCTexture)
                        Pass:send("Lighting_LTC_Amp", Lighting.LTCAmp)
                        Pass:send("CamTransform", TransformMatrix)
                    end

                    if Manifest.SendIndirectLightingData and EnvComponent then
                        Pass:send("PBR_SphericalHarmonics_User", Buff1)
                        Pass:send("PBR_SphericalHarmonics", Buff2)
                        Pass:send("PBR_EnvMap", Skybox)
                    end

                    local CanBeInstanced = Manifest.CanBeInstanced

                    if Manifest.Setter then
                        Manifest.Setter(Pass, CurShader, IsSolid, Camera, CamTransform)
                    end

                    local Geom = Stack[RootShader]
                    if Geom then
                        for Material, GeometryList in pairs(Geom) do
                            Pass:setMaterial(Material or nil)

                            for DrawHash, GeometryTable in pairs(GeometryList) do
                                Pass:push("state")

                                local ShouldContinue = GeometryTable.State == GTS_READY
                                    or DrawTableFix(GeometryTable, GeometryList, DrawHash, RootShader)

                                if ShouldContinue then
                                    local Functions = FunctionRegistry[GeometryTable.Type]
                                    if CanBeInstanced and GeometryTable.IsInstanced and Functions.Bulk then
                                        if DoViewCull then -- instanced geometry needs GPU side view cull
                                          ViewcullPass:send("INSTANCE_Transform", GeometryTable.GPU_Transform)

                                          local BBDat = CachedBoundingBoxes[DrawHash]
                                          ViewcullPass:send("BoundingBox", BBDat.BoundingBox)

                                          Indirect_Reset.indexCount = BBDat.ObjIdxCount
                                          GeometryTable.GPU_Indirect:setData(Indirect_Reset)
                                          GeometryTable.GPU_IdxList:clear()

                                          ViewcullPass:send("IndexList", GeometryTable.GPU_IdxList)
                                          ViewcullPass:send("IndirectDraw",GeometryTable.GPU_Indirect)
                                          ViewcullPass:send("Planes", Planes)
                                          local Top = GeometryTable.Top
                                          ViewcullPass:send("objectCount",Top)
                                          local Groups = math.ceil((Top + 63) / 64)
                                          ViewcullPass:compute(Groups,1,1)

                                          Pass:setShader(Shader[ShaderKind.."IL"]) -- instanced, with list
                                          Pass:send("LookupIdx", GeometryTable.GPU_IdxList)
                                        else
                                          Pass:setShader(Shader[ShaderKind.."I"]) -- instanced
                                        end

                                        Pass:send("INSTANCE_Transform", GeometryTable.GPU_Transform)
                                        Pass:send("INSTANCE_Material", GeometryTable.GPU_Material)
                                        Pass:send("INSTANCE_Scale", GeometryTable.GPU_Scale)

                                        Functions.Bulk(Pass, GeometryTable, DrawHash, DoViewCull)
                                    else
                                        Pass:setShader(CurShader) -- uninstanced, default
                                        Functions.Single(Pass, GeometryTable, DrawHash)
                                    end
                                end

                                Pass:pop("state")
                            end
                        end
                    end

                    Pass:pop("state")
                end
            end
        end
    end
end

Renderer.DrawSolid = GetDrawFunc(true)

Renderer.DrawTransparent = GetDrawFunc(false)

function Renderer.Composite()
    local Cameras = Cams
    local ComponentRegistry = Component.Components
    local CSCamera, CSTransform, CSEnv =
        ComponentRegistry.Camera.Storage, ComponentRegistry.Transform.Storage, ComponentRegistry.Environment.Storage

    local mat4 = mat4

    for CamId = 1, CamCount do
        local Entity = Cameras[CamId]
        local Camera = CSCamera[Entity]

        local CamReg = Camera.__reg

        local MainPass = CamReg.PassMain
        local CompositePass = CamReg.PassComposite
        local BlurPassH = CamReg.PassBlurH
        local BlurPassV = CamReg.PassBlurV

        local SolidTexture = CamReg.TextureSolid
        local TransparentTexture = CamReg.TextureTransparent
        local RevealTexture = CamReg.TextureReveal
        local DepthTexture = CamReg.TextureDepth

        local Projection = Camera.__Mat
        local InvProjection = mat4(Projection):invert()
        local ViewMatrix = mat4(CSTransform[Entity][3]):invert()

        local Near = CamReg.Near

        local Samples = CamReg.Samples
        local IsMS = Samples > 1

        -- FX

        local BloomData = ComponentRegistry.BloomFX.Storage[Entity]
        local DoBloom = BloomData and BloomData.Active or false

        local DOFData = ComponentRegistry.DepthOfFieldFX.Storage[Entity]
        local DoDOF = DOFData and DOFData.Active or false

        local FogData = ComponentRegistry.FogFX.Storage[Entity]
        local DoFog = FogData and FogData.Active or false

        -- COMPOSITION
        CompositePass:reset()
        CompositePass:setShader(IsMS and OITExtractShader_MS or OITExtractShader_NON_MS)
        CompositePass:setBlendMode("none")

        -- extract config
        if IsMS then
          CompositePass:send("samples", Samples)
        end
        CompositePass:send("TexSolid", SolidTexture)
        CompositePass:send("TexTransparent", TransparentTexture)
        CompositePass:send("TexReveal", RevealTexture)
        CompositePass:send("TexDepth", DepthTexture)
        CompositePass:send("TexNormal", Camera.TextureNormal)
        CompositePass:send("CamNear", Near)

        -- fog
        CompositePass:send("Fog_DoFog", DoFog)
        if DoFog then
            CompositePass:send("Fog_Info", FogData.__gpuBuffer)
        end

        -- bloom
        CompositePass:send("ExtractBloom", DoBloom)
        if DoBloom then
            CompositePass:send("BrightnessThreshold", BloomData.Threshold)
        end

        -- ssao
        CompositePass:send("Proj", Projection)
        CompositePass:send("ProjInv", InvProjection)
        CompositePass:send("ViewMatrix", ViewMatrix)
        CompositePass:send("SSAO_Noise", SSAO_Noise_Texture)
        CompositePass:send("SSAO_Kernel", SSAO_Kernel_Buffer)

        CompositePass:setDepthWrite(false)
        CompositePass:setSampler("nearest")
        CompositePass:fill()

        -- BLUR PASS

        BlurPassV:reset()
        BlurPassV:setShader(BlurShader)
        BlurPassV:setSampler(BlurSampler)

        BlurPassH:reset()
        BlurPassH:setShader(BlurShader)
        BlurPassH:setSampler(BlurSampler)

        BlurPassH:send("DepthSamples",Samples)
        BlurPassV:send("DepthSamples",Samples)
        if IsMS then
          BlurPassH:send("Depth_Tex_MS", DepthTexture)
          BlurPassV:send("Depth_Tex_MS", DepthTexture)
        else
          BlurPassH:send("Depth_Tex", DepthTexture)
          BlurPassV:send("Depth_Tex", DepthTexture)
        end

        BlurPassH:send("Horizontal", true)
        BlurPassV:send("Horizontal", false)

        BlurPassH:send("AO_Tex", CamReg.TextureAO)
        BlurPassH:send("DoBloom", DoBloom)
        BlurPassH:send("Color_Tex", CamReg.TextureComposite)

        BlurPassH:send("CamNear", Near)

        BlurPassV:send("CamNear", Near)

        BlurPassH:send("DoDOF", DoDOF)
        BlurPassV:send("DoDOF", DoDOF)

        if DoDOF then
            local DOFBuffer = DOFData.__gpuBuffer
            local DataDist = DOFData.FadeDistance

            BlurPassH:send("DOFData", DOFBuffer)
            BlurPassH:send("DOFFadeDist", DataDist)
            BlurPassV:send("DOFData", DOFBuffer)
            BlurPassV:send("DOFFadeDist", DataDist)
        end

        if DoBloom then
            local Size, Strength = BloomData.Size, BloomData.Strength

            BlurPassH:send("Bloom_Tex", CamReg.TextureBloom)
            BlurPassH:send("BloomSize", Size)
            BlurPassH:send("BloomStrength", Strength)

            BlurPassV:send("BloomSize", Size)
            BlurPassV:send("BloomStrength", Strength)
            BlurPassV:send("Bloom_Tex", CamReg.TextureBlurBloomH)
        end

        BlurPassH:fill()

        BlurPassV:send("Horizontal", false)
        BlurPassV:send("AO_Tex", CamReg.TextureBlurAOH)
        BlurPassV:send("Color_Tex", CamReg.TextureBlurColorH)
        BlurPassV:send("DoBloom", DoBloom)
        BlurPassV:fill()

        -- FINALISE

        MainPass:reset()
        MainPass:setShader(FinalShader)

        MainPass:send("ColorTex", CamReg.TextureBlurColorV)
        MainPass:send("AO", CamReg.TextureBlurAOV)
        MainPass:send("DoBloom", DoBloom)
        MainPass:send("Bloom", CamReg.TextureBlurBloomV)

        local Env = CSEnv[Entity]
        MainPass:send("gamma", Env and Env[12] or 1)
        MainPass:send("exposure", Env and Env[13] or 1)
        MainPass:send("saturation", Env and Env[14] or 1)

        MainPass:fill(CamReg.TextureBlurColorV)
    end
end

Renderer.Late[#Renderer.Late + 1] = function()
    local RS = GetService("RunService")

    RS.BindToStep("_REND_SCENE_SOLID", Enum.StepPriority.RenderSceneSolid, Renderer.DrawSolid)
    RS.BindToStep("_REND_SCENE_TRANS", Enum.StepPriority.RenderSceneTransparent, Renderer.DrawTransparent)
    RS.BindToStep("_REND_SCENE_COMPOSITE", Enum.StepPriority.RenderSceneComposite, Renderer.Composite)
end

function Renderer.__OnRenderTargetReady()
    local ES = GetService("Entity")
    ES.OnTransformChanged:Connect(function(Ent)
        local RT = Ent.RenderTarget
        if RT then
            RT:Invalidate()
        end
    end)
end
