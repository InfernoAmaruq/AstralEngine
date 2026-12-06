local Component = GetService("Component")
local Render = GetService("Renderer")

local MeshId = Render.NewGeometryType(function(Pass, Geom, Mesh)
    local TransformStorage = Component.Components.Transform.Storage
    local M = Component.Components.Material
    local MatStorage = M.Storage
    local EmptyMatrix = M.Userdata.EmptyMatrix

    local Send = Pass.send

    for i = 1, Geom.Top do
        local Ent = Geom[i]
        local Mat = MatStorage[Ent]
        local Transform = TransformStorage[Ent]

        if Mat then
            Send(Pass, "Material_Matrix", Mat[9])
            Send(Pass, "Material_ObjectScale", Transform[5])
        else
            Send(Pass, "Material_Matrix", EmptyMatrix)
        end

        Pass:mesh(Mesh, Transform[3])
    end
end, function(Pass, Geom, Mesh, IsCulled)
    if IsCulled then
        Pass:mesh(Mesh, Geom.GPU_Indirect, 1)
    else
        Pass:draw(Mesh, nil, Geom.Top)
    end
end)

local TempViewcullTable = {} -- nothing upstream keeps a reference to it so its safe to recycle

local Mesh = {}
Mesh.Name = "Mesh"

local function PopulateViewcullTable(M)
    local mx, Mx, my, My, mz, Mz = M:getBoundingBox()

    TempViewcullTable[1] = mx or nil
    TempViewcullTable[2] = Mx or nil
    TempViewcullTable[3] = my or nil
    TempViewcullTable[4] = My or nil
    TempViewcullTable[5] = mz or nil
    TempViewcullTable[6] = Mz or nil

    TempViewcullTable.IndexCount = M:getIndexCount() or nil
end

local Mt = {
    __newindex = function(self, k, v)
        if k == "Mesh" then
            AstralEngine.Assert(typeof(v) == "Mesh" or v == nil, "Not a valid mesh!", "Mesh")
            self[1] = v
            local Flag = self.__RenderTypePtr.Flags.Param_Old
            self.__RenderTypePtr:Update(Flag, Flag, v or 0, Flag, Flag)
            self.__RenderTypePtr.__Enabled = not not v
            if v then
              PopulateViewcullTable(v)
              self.__RenderTypePtr:SetViewcullData(TempViewcullTable)
            end
        end
    end,
    __index = function(self, k)
        if k == "Mesh" then
            return self[1]
        end
    end,
}

Mesh.New = function(Data, Ent, ShouldSink)
    AstralEngine.Assert(
        not Component.GetComponent(Ent, "RenderTarget"),
        "Entity already has RenderTarget component. Cannot bind more than 1 RenderTarget to an entity!",
        "Mesh"
    )

    if not Component.GetComponent(Ent, "Transform") and not ShouldSink then
        Component.AddComponent(Ent, "Transform")
    end

    local self = {}

    self[1] = Data.Mesh or false

    -- we wanna put this onto both just incase since meshes can have transparent vertices due to vertex colors
    local Stack = Component.Components.RenderTarget.Userdata.Flags.Stack_Both

    self.__RenderTypePtr = Component.AddComponent(Ent, "RenderTarget", {
        Shader = false,
        Stack = Stack,
        GeometryType = MeshId,
        GeometryHash = Data.Mesh or 0,
        Material = false,
        Enabled = not not self[1],
    })

    if self[1] then
      PopulateViewcullTable(self[1])
      self.__RenderTypePtr:SetViewcullData(TempViewcullTable)
    end

    return setmetatable(self, Mt)
end

Mesh.Destroy = function(_, e)
    if Component.GetComponent(e, "RenderTarget") then
        Component.RemoveComponent(e, "RenderTarget", true)
    end
end

return Mesh
