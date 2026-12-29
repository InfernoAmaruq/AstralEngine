local Renderer = GetService "Renderer"
local Component = GetService "Component"
local Scheduler = GetService "Scheduler" -- we need scheduler since camera construction must never yield

local NewTexture = lovr.graphics.newTexture
local NewPass = lovr.graphics.newPass

local MaxSamples = lovr.graphics.getLimits().textureSamples

-- CONSTS

local PASS_PRIORITY_GEOM = 10000
local PASS_PRIORITY_COMMIT = 10100

local TEXTURE_USAGE = { "render", "sample" }
local TEX_DATA_CAMERA_TEXTURE       = { format = "rgba8", mipmaps = false, usage = TEXTURE_USAGE }
local TEX_DATA_OIT  --[[WEIGHT]]    = { format = "rg16f", mipmaps = false, usage = TEXTURE_USAGE }
local TEX_DATA_DEPTH                = { format = "d32f",  mipmaps = false, usage = TEXTURE_USAGE }
local TEX_DATA_GEOM --[[GEO/CLR/B]] = { format = "rgba8", mipmaps = false, usage = TEXTURE_USAGE }
local TEX_DATA_AO   --[[AO/BLUR]]   = { format = "r16",   mipmaps = false, usage = TEXTURE_USAGE }

local FRUSTUM_BUFFER_FORMAT = "vec4"

local CAMERA_PROJECTION = Enum "CameraProjectionType" {
  Perspective = 1,
  Orthographic = 2,
  Other = 3
}

local SamplingAffectedTextures = {
  TextureDepth = true,
  TextureNormal = true,
  TextureSolid = true,
  TextureTransparent = true,
  TextureReveal = true
}

local TextureKeyToData = {
  Texture = TEX_DATA_CAMERA_TEXTURE,

  TextureTransparent = TEX_DATA_GEOM,
  TextureSolid = TEX_DATA_GEOM,
  TextureReveal = TEX_DATA_OIT,

  TextureDepth = TEX_DATA_DEPTH,
  TextureNormal = TEX_DATA_GEOM,

  TextureComposite = TEX_DATA_CAMERA_TEXTURE,
  TextureAO = TEX_DATA_AO,
  TextureBloom = TEX_DATA_CAMERA_TEXTURE,

  TextureBlurBloomH = TEX_DATA_CAMERA_TEXTURE,
  TextureBlurAOH = TEX_DATA_AO,
  TextureBlurColorH = TEX_DATA_CAMERA_TEXTURE,
  TextureBlurBloomV = TEX_DATA_CAMERA_TEXTURE,
  TextureBlurAOV = TEX_DATA_AO,
  TextureBlurColorV = TEX_DATA_CAMERA_TEXTURE
}

-- note: textures should NEVER be written (set to readonly) and neither should passes

--[[ TO STORE:
  Texture

  TextureTransparent
  TextureSolid
  TextureReveal

  TextureDepth(Solid?)
  TextureDepthTransparent? --> possibly for Forward+
  TextureNormal
  
  TextureComposite
  TextureAO
  TextureBloom

  TextureBlurBloomH
  TextureBlurAOH
  TextureBlurColorH
  TextureBlurBloomV
  TextureBlurAOV
  TextureBlurColorV

  PassMain
  PassSolid
  PassTransparent
  PassComposite
  PassBlurH
  PassBlurV

  Samples

  ProjectionMatrix -- copy on read (__index override)
  Width -- for ortho
  Height -- for ortho
  FieldOfView -- for pers
  Far
  Near
  ProjectionType

  -- resolution we can get from the canvas at runtime, no need to hold a copy in memory

  ClearColor -- copy on read
  FrustumPlanesBuffer -- private
  LightBuffer -- private

  CullBackface -- dnu
  CullView -- dnu
  NearestSampling -- dnu

  RebuildCallback -- dnu

  Active -- dnu
]]

-- FUNCTIONS

local function RebuildTextures(t,w,h)
  local Samples = t.Samples
  for Key, Dat in pairs(TextureKeyToData) do
    if rawget(t,Key) then
      t[Key]:release()
    end
    Dat.samples = SamplingAffectedTextures[Key] and Samples or 1
    rawset(t, Key, NewTexture(w,h,Dat))
    Dat.samples = 1
  end
end

local function RebuildMSTextures(t,w,h)
  local Samples = t.Samples
  for Key in pairs(SamplingAffectedTextures) do
    local Dat = TextureKeyToData[Key]

    if rawget(t, Key) then
      t[Key]:release()
    end

    Dat.samples = Samples
    rawset(t, Key, NewTexture(w,h,Dat))
    Dat.samples = 1
  end
end

local TempCanvas = {}
local TempClear = { {0,0,0,0}, depth = nil }
local DepthDat = { readonly = false, texture = nil }
local function RebuildCanvases(t)
  local Samples = t.Samples

  TempCanvas.depth = false
  TempCanvas.samples = 1
  TempCanvas[1] = t.Texture
  TempCanvas[2] = nil
  TempCanvas[3] = nil
  t.PassMain:setCanvas(TempCanvas)

  DepthDat.texture = t.TextureDepth
  DepthDat.readonly = false
  TempCanvas.samples = Samples
  TempCanvas.depth = DepthDat
  TempCanvas[1] = t.TextureSolid
  TempCanvas[2] = t.TextureNormal
  t.PassSolid:setCanvas(TempCanvas)

  DepthDat.readonly = true
  TempCanvas[1] = t.TextureTransparent
  TempCanvas[2] = t.TextureReveal
  t.PassTransparent:setCanvas(TempCanvas)

  TempCanvas.depth = false
  TempCanvas.samples = 1
  TempCanvas[1] = t.TextureComposite
  TempCanvas[2] = t.TextureAO
  TempCanvas[3] = t.TextureBloom
  t.PassComposite:setCanvas(TempCanvas)

  TempCanvas[1] = t.TextureBlurColorH
  TempCanvas[2] = t.TextureBlurAOH
  TempCanvas[3] = t.TextureBlurBloomH
  t.PassBlurH:setCanvas(TempCanvas)

  TempCanvas[1] = t.TextureBlurColorV
  TempCanvas[2] = t.TextureBlurAOV
  TempCanvas[3] = t.TextureBlurBloomV
  t.PassBlurV:setCanvas(TempCanvas)

  local R,G,B,A = t.__own.__ClearColor:unpack()
  TempClear[1][1] = R
  TempClear[1][2] = G
  TempClear[1][3] = B
  TempClear[1][4] = A
  t.PassSolid:setClear(TempClear)
  TempClear.depth = false
  t.PassTransparent:setClear(TempClear)
  TempClear.depth = nil
end

local function DefaultRebuild(self,w,h)
  RebuildTextures(self.__reg,w,h)
  RebuildCanvases(self.__reg)
end

local function ViewportToRay() end -- TODO

local Static = { -- works both on class and without it
  ScreenPointToRay = function()
  end,
  ViewPointToRay = function()
  end,
  WorldToViewPoint = function()
  end
}

local RecomputeTable = { Vec4(), Vec4(), Vec4(), Vec4(), Vec4(), Vec4() }

local Public = {
  RecomputeFrustum = function(self)
    local Transform = Component.Components.Transform.Storage[self.__own]

    local C = self.__Mat * Transform.TransformMatrix:invert()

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

    self.__FrustumPlanesBuffer:setData(RecomputeTable)
  end,
  RebuildProjectionMatrix = function(self) -- Note: Matrix must be rebuilt AFTER the main pass canvas was set
    local reg = self.__reg
    if reg.ProjectionType == CAMERA_PROJECTION.Perspective then
      local ResX, ResY = reg.PassMain:getDimensions()
      local Aspect = ResX / ResY
      reg.__own.__Mat:perspective( math.rad(reg.FieldOfView), Aspect, reg.Near, reg.Far )
    elseif reg.ProjectionType == CAMERA_PROJECTION.Orthographic then
      reg.__own.__Mat:orthographic( -reg.Width, reg.Width, -reg.Height, reg.Height, reg.Near, reg.Far )
    end
  end
}

local function RegIndex(reg,k) -- this is for stuff that either doesnt exist, or must be returned as a copy
  if k == "ProjectionMatrix" then
    return mat4(reg.__own.__Mat)
  elseif k == "Resolution" then
    return vec2(reg.PassSolid:getDimensions())
  elseif k == "IsPrimary" then
    return Renderer.GetPrimaryCamera == reg.__own
  elseif k == "ClearColor" then
    return vec4(reg.__own.__ClearColor):mul(255)
  else
    return Public[k] or Static[k] or AstralEngine.Error("No field "..k.." on Component 'CAMERA'", "CAMERA",2)
  end
end
local RegMetatable = {__index = RegIndex}

local DefaultProjectionData = {
  Far = 0,
  Near = 0.05,
  FieldOfView = 70,
  Width = 100,
  Height = 100,
  ProjectionType = CAMERA_PROJECTION.Perspective
}

local function NewIndex(self,k,v)
  if type(k) == "string" and k:sub(1,7) == "Texture" or k:sub(1,4) == "Pass" then
    AstralEngine.Error("Cannot write to camera texture/pass","CAMERA",2)
    return nil
  elseif k == "Far" or k == "Near" or k == "FieldOfView" or k == "Width" or k == "Height" or k == "ProjectionType" then
    rawset(self.__reg,k,v or DefaultProjectionData[k])
    Public.RebuildProjectionMatrix(self)
  elseif k == "RebuildCallback" then
    rawset(self,k,v)
  elseif k == "ClearColor" then
    self.__ClearColor:set(v / 255)
    self.SolidPass:setClearColor(self.__ClearColor)
  elseif k == "Resolution" then
    if self.RebuildCallback then
      self:RebuildCallback(v.x, v.y)
    end
  elseif k == "Samples" then

    if (math.frexp(v) ~= 0.5 --[[pow of 2 check]] or v < 1 or v > MaxSamples) then
      AstralEngine.Error("Invalid sample count provided. Must be between 1 and "..MaxSamples.." and must be a power of two. Got: "..v, "CAMERA", 2)
    end

    rawset(self.__reg,k,v)
    RebuildMSTextures(self.__reg, self.__reg.Texture:getDimensions())
    RebuildCanvases(self.__reg)
  elseif k == "ProjectionMatrix" then
    self.__Mat:set(v)
    self.__reg.ProjectionType = CAMERA_PROJECTION.Other
  end
end

-- COMPONENT

local Camera = {
  Name = "Camera"
}

local CallbackSet = false
local function OnWindowResize(...)
  for _, v in pairs(Component.Components.Camera.Storage) do
    if v.RebuildCallback then v:RebuildCallback(...) end
  end
end

function Camera.New(Input, Entity)
  Scheduler.PushSyncBlock()

  if not CallbackSet and AstralEngine.Signals.OnWindowResize then
    AstralEngine.Signals.OnWindowResize:Connect(OnWindowResize)
    CallbackSet = true
  end

  if not Component.GetComponent(Entity, "Transform") then
    Component.AddComponent(Entity, "Transform")
  end

  local W, H = (Input.Resolution or vec2(AstralEngine.Window.GetWindowDimensions())):unpack()
  local Near = Input.Near or 0.05
  local Far = Input.Far or 0
  local FieldOfView = Input.FieldOfView or 70
  local Samples = Input.Samples or 4

  if (math.frexp(Samples) ~= 0.5 --[[pow of 2 check]] or Samples < 1 or Samples > MaxSamples) then
    AstralEngine.Error("Invalid sample count provided. Must be between 1 and "..MaxSamples.." and must be a power of two. Got: "..Samples, "CAMERA", 4)
  end

  local Proj, ProjType = Input.Projection or nil, Input.ProjectionType

  local IsPrimary = Input.IsPrimary

  if IsPrimary == nil then
    IsPrimary = not Renderer.GetPrimaryCamera()
  end

  local R,G,B,A = (Input.ClearColor or vec4(255)):div(255):unpack()
  local ClearColor = vec4(R or 1,G or 1,B or 1,A or 1)

  local Reg = setmetatable({
    PassMain = NewPass(),
    PassSolid = NewPass(),
    PassTransparent = NewPass(),
    PassComposite = NewPass(),
    PassBlurH = NewPass(),
    PassBlurV = NewPass(),

    Samples = Samples,

    Width = W,
    Height = H,
    Far = Far,
    Near = Near,
    FieldOfView = FieldOfView,
    ProjectionType = Proj and CAMERA_PROJECTION.Other or (ProjType or CAMERA_PROJECTION.Perspective),

    __own = false
  },RegMetatable) -- in Reg we put fields that DO require changes, since then __index resolves them but __newindex does not, so we can handle updates

  local self = { -- we put fields that dont require any changes higher up or any rebuilds
    RebuildCallback = Input.Rebuild or DefaultRebuild,
    CullBackface = Input.CullBackface == nil and true or Input.CullBackface,
    CullView = Input.CullView or false,
    NearestSampling = Input.NearestSampling or false,
    Active = Input.Active == nil and true or Input.Active,
    __ClearColor = Vec4(ClearColor),
    __Mat = Mat4(Proj),
    __own = Entity,
    __reg = Reg,
    __FrustumPlanesBuffer = lovr.graphics.newBuffer(FRUSTUM_BUFFER_FORMAT, 6)
  }

  Reg.__own = self

  setmetatable(self, {__index = self.__reg, __newindex = NewIndex})

  RebuildTextures(Reg,W,H)
  RebuildCanvases(Reg)
  self:RebuildProjectionMatrix()

  Renderer.PassStorage.AddPass(false, Reg.PassSolid,       PASS_PRIORITY_GEOM)
  Renderer.PassStorage.AddPass(false, Reg.PassTransparent, PASS_PRIORITY_GEOM + 1)
  Renderer.PassStorage.AddPass(false, Reg.PassComposite,   PASS_PRIORITY_GEOM + 10)
  Renderer.PassStorage.AddPass(false, Reg.PassBlurH,       PASS_PRIORITY_GEOM + 13)
  Renderer.PassStorage.AddPass(false, Reg.PassBlurV,       PASS_PRIORITY_GEOM + 16)
  Renderer.PassStorage.AddPass(false, Reg.PassMain,        PASS_PRIORITY_COMMIT)
  Renderer.AddCamera(Entity)

  if IsPrimary then
    Renderer.SetPrimaryCamera(self)
  end

  Scheduler.PopSyncBlock()

  return self
end

function Camera.Destroy(self, Entity)
  Renderer.PassStorage.RemovePass(self.PassSolid)
  Renderer.PassStorage.RemovePass(self.PassTransparent)
  Renderer.PassStorage.RemovePass(self.PassComposite)
  Renderer.PassStorage.RemovePass(self.PassBlurH)
  Renderer.PassStorage.RemovePass(self.PassBlurV)
  Renderer.PassStorage.RemovePass(self.PassMain)

  self.PassSolid:release()
  self.PassTransparent:release()
  self.PassComposite:release()
  self.PassBlurH:release()
  self.PassBlurV:release()
  self.PassMain:release()

  self.__FrustumPlanesBuffer:release()

  for Key in pairs(TextureKeyToData) do
    self.__reg[Key]:release()
  end

  self.__reg = nil

  if Renderer.GetPrimaryCamera() == self then
    Renderer.SetPrimaryCamera()
  end
  Renderer.RemoveCamera(Entity)
end

return Camera
