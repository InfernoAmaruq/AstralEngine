-- IMPORTS

local Renderer = GetService("Renderer")
local Component = GetService("Component")
local Scheduler = GetService("Scheduler")

-- CONSTANTS

local PASS_PRIORITY_GEOM = 10000
local PASS_PRIORITY_COMMIT = 10100

local FIRST_TEXTURE = 1
local FINAL_TEXTURE = 29

local TEX_DATA_CAMERA_TEXTURE = { samples = 1, usage = { "render", "sample" }, mipmaps = false, format = "rgba8" }

local TEX_DATA_OIT = { format = "rg16f", samples = 4, usage = { "render", "sample" }, mipmaps = false, linear = true }
local TEX_DATA_DEPTH = { format = "d32f", samples = 4, usage = { "render", "sample" }, mipmaps = false, linear = true }

local TEX_DATA_MSAA = { samples = 4, usage = { "render", "sample" }, mipmaps = false, format = "rgba8" }

local TEX_DATA_AO = { format = "r16", usage = { "render", "sample" }, mipmaps = false, samples = 1, linear = true }

local CAMERA_PROJECTION = Enum({
    Perspective = 1,
    Orthographic = 2,
    Other = 3,
}, "CameraProjectionType")

-- DEFINITION

local Camera = {
    Name = "Camera",
}

local Indexes = {
    TextureCamera = 1,

    TextureTransparent = 3,
    TextureSolid = 5,
    TextureReveal = 7,

    TextureDepth = 9,
    TextureNormal = 11,

    TextureComposite = 13,
    TextureAO = 15,
    TextureBloomExtract = 17,

    TextureBlurBloom1 = 19,
    TextureBlurBloom2 = 21,
    TextureBlurAO1 = 23,
    TextureBlurAO2 = 25,
    TextureBlurColor1 = 27,
    TextureBlurColor2 = 29,

    PassMain = 31,
    PassSolid = 32,
    PassTransparent = 33,
    PassComposite = 34,
    PassBlur1 = 35,
    PassBlur2 = 36,

    ProjectionMatrix = 37,
    FieldOfView = 38,
    Far = 39,
    Near = 40,
    Width = 41,
    Height = 42,
    ProjectionType = 43,

    BackfaceCulling = 44,
    ViewCulling = 45,
    NearestSampler = 46,

    RebuildCallback = 47,

    Active = 48,

    ClearColor = 49,
    FrustumPlanesBuffer = 50
}

local abs = math.abs
local ceil = math.ceil

local function RawViewToRay(self, Vector)
    local EntPtr = self.__EntityPtr
    local Transform = Component.Components.Transform.Storage[EntPtr]

    local NDCx = Vector.x * 2 - 1
    local NDCy = 1 - Vector.y * 2

    local Aspect = self.Aspect

    local Forward, Right, Up = Transform.ForwardVector, Transform.RightVector, Transform.UpVector

    local Dir

    if self.ProjectionType == CAMERA_PROJECTION.Perspective then
        local FOV = math.rad(self.FieldOfView)
        local TanHalf = math.tan(FOV * 0.5)

        local x = NDCx * TanHalf * Aspect
        local y = NDCy * TanHalf

        Dir = vec3(Forward + Right * x + Up * y):normalize()
    else
        local Matrix = self.ProjectionMatrix
        local Width = ceil(2 / abs(Matrix[1]))
        local Height = ceil(2 / abs(Matrix[6]))

        local Res = vec2(Width, Height):div(2)
        local XWorld = NDCx * Res.x
        local YWorld = NDCy * Res.y

        local NearDist = self.Near or 0
        local Origin = Transform.Position + Right * XWorld + Up * YWorld + Forward * -NearDist

        return Origin, vec3(Forward):normalize()
    end

    return Transform.Position, Dir
end

local function RawWorldToView(self, Pos)
    local Transform = self.__EntityPtr.Transform

    local CamPos = Transform.Position
    local CamRot = Transform.Orientation

    local LocalPos = Pos - CamPos

    local View = CamRot:conjugate() * LocalPos

    if self.ProjectionType == CAMERA_PROJECTION.Perspective then
        if View.z >= 0 then
            return nil
        end

        local Aspect = self.Aspect
        local TanHalf = math.tan(math.rad(self.FieldOfView) * 0.5)

        local NDCx = (View.x / -View.z) / (TanHalf * Aspect)
        local NDCy = (View.y / -View.z) / TanHalf

        local UVX = NDCx * 0.5 + 0.5
        local UVY = 1 - (NDCy * 0.5 + 0.5)
        return vec2(UVX, UVY)
    else
        local Near = self.Near
        local Far = self.Far

        if View.z > -Near or View.z < -Far then
            return nil
        end

        local Res = vec2(self[1]:getDimensions())

        local NDCx = View.x / Res.x
        local NDCy = View.y / Res.y

        local UVX = NDCx * 0.5 + 0.5
        local UVY = 1 - (NDCy * 0.5 + 0.5)
        return vec2(UVX, UVY)
    end
end

local function RebuildTextures(self, w, h)
    local IsAsync = Scheduler.CanAsync()
    if IsAsync then
        Scheduler.PushSyncBlock()
    end

    local NewTex = AstralEngine.Graphics.NewTexture

    for i = FIRST_TEXTURE, FINAL_TEXTURE, 2 do
        self[i]:release()
        self[i] = NewTex(w, h, self[i + 1]) -- our texture config is kept at i + 1 always
    end

    local Canvas = { samples = 1, depth = false }

    -- misc canvases
    Canvas[1] = self[1]
    self[31]:setCanvas(Canvas)

    Canvas[1], Canvas[2], Canvas[3] = self[13], self[15], self[17]
    self[34]:setCanvas(Canvas)
    Canvas[1], Canvas[2], Canvas[3] = self[27], self[23], self[19]
    self[35]:setCanvas(Canvas)
    Canvas[1], Canvas[2], Canvas[3] = self[29], self[25], self[21]
    self[36]:setCanvas(Canvas)

    -- geometry canvases

    Canvas.samples = 4
    Canvas.depth = { texture = self[9], readonly = false }
    Canvas[3] = nil

    Canvas[1], Canvas[2] = self[5], self[11]
    self[32]:setCanvas(Canvas)
    Canvas[1], Canvas[2] = self[3], self[7]
    Canvas.depth.readonly = true
    self[33]:setCanvas(Canvas)

    self[41], self[42] = w, h

    if self[43] ~= CAMERA_PROJECTION.Other then
        self:ResetProjectionMatrix()
    end

    if IsAsync then
        Scheduler.PopSyncBlock()
    end
end

local FrustumFormat = "vec4"
local RecomputeTable = { Vec4(), Vec4(), Vec4(), Vec4(), Vec4(), Vec4() }
local Methods = {
    Resize = function(self, w, h)
        if self[47] then
            self[47](self, w, h)
        end
    end,

    ScreenPointToRay = function(self, V1, V2)
        local Vector = typeof(V1) == "Vec2" and V1 or vec2(V1, V2)
        local Res = self.Resolution
        Vector = vec2(Vector.x / Res.x, Vector.y / Res.y)

        return RawViewToRay(self, Vector)
    end,
    ViewPointToRay = function(self, V1, V2)
        local Vector = typeof(V1) == "Vec2" and V1 or vec2(V1, V2)
        return RawViewToRay(self, Vector)
    end,
    WorldToViewPoint = function(self, Pos)
        return RawWorldToView(self, Pos)
    end,
    RecomputeFrustum = function(self)
        local Transform = Component.Components.Transform.Storage[self.__EntityPtr]

        local C = self[37] * Transform.TransformMatrix:invert()

        local r1 = vec4(C[1], C[5], C[9],  C[13])
        local r2 = vec4(C[2], C[6], C[10], C[14])
        local r3 = vec4(C[3], C[7], C[11], C[15])
        local r4 = vec4(C[4], C[8], C[12], C[16])

        RecomputeTable[1]:set(r4 + r1)
        RecomputeTable[2]:set(r4 - r1)
        RecomputeTable[3]:set(r4 + r2)
        RecomputeTable[4]:set(r4 - r2)
        RecomputeTable[5]:set(r3)
        RecomputeTable[6]:set(r4 - r3)

        self[50]:setData(RecomputeTable,1,1,6)
    end,
    WorldToScreenPoint = function(self, Pos)
        local V = RawWorldToView(self, Pos)

        if not V then
            return nil
        end

        return V * self.Resolution
    end,

    ResetProjectionMatrix = function(self, Matrix)
        local Type = self[43]

        if Type == CAMERA_PROJECTION.Other then
            self[37]:set(Matrix)
            return
        end

        local CurrentMatrix = self[37]
        local Far, Near, W, H = self[39], self[40], self[41], self[42]

        if Type == CAMERA_PROJECTION.Perspective then
            local FOV = math.rad(self[38])
            local Aspect = W / H
            CurrentMatrix:perspective(FOV, Aspect, Near, Far)
        else
            local HalfRes = vec2(W, H):div(2)
            CurrentMatrix:orthographic(-HalfRes.x, HalfRes.x, HalfRes.y, -HalfRes.y, Far == 0 and 10000 or Far, Near)
        end
    end,
}

local Metatable = {
    __index = function(self, k)
        local Key = Indexes[k]

        if Key then
            if k == "ProjectionMatrix" then
                return mat4(self[Key])
            else
                return self[Key]
            end
        elseif k == "Resolution" then
            return vec2(self[41], self[42])
        elseif k == "Aspect" then
            return self[41] / self[42]
        elseif k == "IsPrimary" then
            return Renderer.GetPrimaryCamera() == self
        else
            return Methods[k]
        end
    end,
    __newindex = function(self, k, v)
        local Key = Indexes[k]

        if Key then
            if k == "ProjectionMatrix" then
                self[Key]:set(v)
            elseif k == "IsPrimary" then
                Renderer.SetPrimaryCamera(v and self or nil)
            elseif Key > Indexes.ProjectionMatrix and Key <= Indexes.ProjectionType then
                rawset(self, Key, v or false)
                if self[Indexes.ProjectionType] ~= CAMERA_PROJECTION.Other then
                    Methods.ResetProjectionMatrix(self)
                end
            elseif k == "ClearColor" then
              local R,G,B,A = (v or vec4(255)):div(255):unpack()
              local PassSolid = self[32]
              PassSolid:setClear({{R,G,B,A},{0,0,0,0}})
              self[49]:set(R,G,B,A)
            else
                rawset(self, Key, v or false)
            end
        end
    end,
}

local function GetTexture(Table, W, H, Config, Key)
    local Texture = AstralEngine.Graphics.NewTexture(W, H, Config)
    Table[Key] = Texture
    Table[Key + 1] = Config

    return Texture
end

local Temp = {} -- temp table we use so we can write hash keys here and convert to index later

local EventBound = false

Camera.New = function(Input, Entity, Sink)
    Scheduler.PushSyncBlock()
    if not EventBound and AstralEngine.Signals.OnWindowResize then
        AstralEngine.Signals.OnWindowResize:Connect(function(w, h, d)
            for _, v in pairs(Component.Components.Camera.Storage) do
                if v[47] then
                    v[47](v, w, h)
                end
            end
        end)

        EventBound = true
    end

    if not Sink and not Component.GetComponent(Entity, "Transform") then
        Component.AddComponent(Entity, "Transform")
    end

    local self = table.new(47, 0)

    local W, H
    if AstralEngine.Window and AstralEngine.Window.GetWindowDimensions then
      -- is nil on headless
      W, H = (Input.Resolution or vec2(AstralEngine.Window.GetWindowDimensions())):unpack()
    else
      W, H = (AstralEngine.Assert(Input.Resolution, "No resolution provided for camera. Cannot infer from window size.","CAMERA")):unpack()
    end

    -- // ALLOCATE TEXTURES
    local CameraTexture = GetTexture(self, W, H, TEX_DATA_CAMERA_TEXTURE, Indexes.TextureCamera)

    local OIT_Transparent = GetTexture(self, W, H, TEX_DATA_MSAA, Indexes.TextureTransparent)
    local OIT_Solid = GetTexture(self, W, H, TEX_DATA_MSAA, Indexes.TextureSolid)
    local OIT_Reveal = GetTexture(self, W, H, TEX_DATA_OIT, Indexes.TextureReveal)

    local DepthTexture = GetTexture(self, W, H, TEX_DATA_DEPTH, Indexes.TextureDepth)
    local NormalTexture = GetTexture(self, W, H, TEX_DATA_MSAA, Indexes.TextureNormal)

    local CompositeTexture = GetTexture(self, W, H, TEX_DATA_CAMERA_TEXTURE, Indexes.TextureComposite)

    local AOTexture = GetTexture(self, W, H, TEX_DATA_AO, Indexes.TextureAO)
    local BloomExtract = GetTexture(self, W, H, TEX_DATA_CAMERA_TEXTURE, Indexes.TextureBloomExtract)

    local Blurred_Bloom_1 = GetTexture(self, W, H, TEX_DATA_CAMERA_TEXTURE, Indexes.TextureBlurBloom1)
    local Blurred_Bloom_2 = GetTexture(self, W, H, TEX_DATA_CAMERA_TEXTURE, Indexes.TextureBlurBloom2)
    local Blurred_AO_1 = GetTexture(self, W, H, TEX_DATA_AO, Indexes.TextureBlurAO1)
    local Blurred_AO_2 = GetTexture(self, W, H, TEX_DATA_AO, Indexes.TextureBlurAO2)
    local Blurred_Color_1 = GetTexture(self, W, H, TEX_DATA_CAMERA_TEXTURE, Indexes.TextureBlurColor1)
    local Blurred_Color_2 = GetTexture(self, W, H, TEX_DATA_CAMERA_TEXTURE, Indexes.TextureBlurColor2)

    -- In the self table textures are stored as a tuple (Texture, TEX_DATA*)

    -- // ALLOCATE PASSES

    local DepthTexDat = {texture = DepthTexture, readonly = false}

    local CameraPass = AstralEngine.Graphics.NewPass({ CameraTexture, samples = 1, depth = false })

    local OIT_SolidPass = AstralEngine.Graphics.NewPass({ OIT_Solid, NormalTexture, depth = DepthTexDat, samples = 4 })

    DepthTexDat.readonly = true
    local OIT_TransparentPass =
        AstralEngine.Graphics.NewPass({ OIT_Transparent, OIT_Reveal, depth = DepthTexDat, samples = 4 })
    OIT_TransparentPass:setClear({ { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, depth = false }) -- do not clear depth, we wanna reuse depth from solid pass

    local CompositePass =
        AstralEngine.Graphics.NewPass({ CompositeTexture, AOTexture, BloomExtract, samples = 1, depth = false })

    local BlurPassH =
        AstralEngine.Graphics.NewPass({ Blurred_Color_1, Blurred_AO_1, Blurred_Bloom_1, samples = 1, depth = false })
    local BlurPassV =
        AstralEngine.Graphics.NewPass({ Blurred_Color_2, Blurred_AO_2, Blurred_Bloom_2, samples = 1, depth = false })

    Temp.PassMain = CameraPass
    Temp.PassSolid = OIT_SolidPass
    Temp.PassTransparent = OIT_TransparentPass
    Temp.PassComposite = CompositePass
    Temp.PassBlur1 = BlurPassH
    Temp.PassBlur2 = BlurPassV

    --  // MISC VARIABLES

    Temp.ProjectionMatrix = Mat4(Input.ProjectionMatrix)
    Temp.Far = Input.Far or 0
    Temp.Near = Input.Near or 0.05
    Temp.FieldOfView = Input.FieldOfView or 70
    Temp.ProjectionType = Input.ProjectionType or CAMERA_PROJECTION.Perspective

    Temp.Width = W
    Temp.Height = H

    local IsPrimary = Input.IsPrimary

    if IsPrimary == nil then
        IsPrimary = not Renderer.GetPrimaryCamera()
    end

    Temp.BackfaceCulling = Input.BackfaceCulling == nil and true or Input.BackfaceCulling
    Temp.NearestSampler = Input.NearestSampler ~= nil and Input.NearestSampler or false
    Temp.ViewCulling = Input.ViewCulling ~= nil and Input.ViewCulling or false

    Temp.Active = Input.Active == nil and true or Input.Active

    local R,G,B,A = (Input.ClearColor or vec4(255)):div(255):unpack()
    Temp.ClearColor = Vec4(R,G,B,A)
    OIT_SolidPass:setClear({{Temp.ClearColor:unpack()},{0,0,0,0}})

    -- // SET FRUSTUM

    Temp.FrustumPlanesBuffer = lovr.graphics.newBuffer(FrustumFormat, 6)

    -- // SET REBUILDS

    Temp.RebuildCallback = Input.Rebuild or RebuildTextures

    -- // REGISTER WITH THE RENDERER

    Renderer.AddCamera(Entity)
    Renderer.PassStorage.AddPass(false, OIT_SolidPass, PASS_PRIORITY_GEOM)
    Renderer.PassStorage.AddPass(false, OIT_TransparentPass, PASS_PRIORITY_GEOM + 1)
    Renderer.PassStorage.AddPass(false, CompositePass, PASS_PRIORITY_GEOM + 10)
    Renderer.PassStorage.AddPass(false, BlurPassH, PASS_PRIORITY_GEOM + 13)
    Renderer.PassStorage.AddPass(false, BlurPassV, PASS_PRIORITY_GEOM + 16)
    Renderer.PassStorage.AddPass(false, CameraPass, PASS_PRIORITY_COMMIT)

    for i, v in pairs(Temp) do
        self[Indexes[i] or i] = v
        Temp[i] = nil
    end

    self.__EntityPtr = Entity

    setmetatable(self, Metatable)

    if Input.ProjectionMatrix then
        self[Indexes.ProjectionType] = CAMERA_PROJECTION.Other
    else
        Methods.ResetProjectionMatrix(self)
    end

    if IsPrimary then
        Renderer.SetPrimaryCamera(self)
    end

    Scheduler.PopSyncBlock()

    return self
end

Camera.Destroy = function(self, Entity)
    for i = Indexes.PassMain, Indexes.PassMain + 5 do
        local Pass = self[i]
        Renderer.PassStorage.RemovePass(Pass)
        Pass:release()
    end

    for i = FIRST_TEXTURE, FINAL_TEXTURE, 2 do
        self[i]:release()
    end

    Renderer.RemoveCamera(Entity)

    if Renderer.GetPrimaryCamera() == self then
        Renderer.SetPrimaryCamera()
    end
end

return Camera
