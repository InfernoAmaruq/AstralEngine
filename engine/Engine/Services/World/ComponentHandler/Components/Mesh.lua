local Component = GetService("Component")
local Render = GetService("Renderer")

local MeshId = Render.NewGeometryType(function(Pass, Geom)
    local TransformStorage = Component.Components.Transform.Storage
    local M = Component.Components.Material
    local MatStorage = M.Storage
    local EmptyMatrix = M.Userdata.EmptyMatrix

    local Mesh = Geom.Hash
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
end, function(Pass, Geom)
    Pass:mesh(Geom.Hash, Geom.GPU_Indirect, 1)
end)

local Mesh = {}
Mesh.Name = "Mesh"

local Mt = {
    __newindex = function(self, k, v)
        if k == "Mesh" then
            AstralEngine.Assert(typeof(v) == "Mesh" or v == nil, "Not a valid mesh!", "Mesh")
            self[1] = v
            local Flag = self.__RenderTypePtr.Flags.Param_Old
            self.__RenderTypePtr:Update(Flag, Flag, v or 0, Flag, Flag)
            self.__RenderTypePtr.__Enabled = not not v
            if v then
              self.__RenderTypePtr:SetBoundingBox(v:getBoundingBox())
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
      self.__RenderTypePtr:SetBoundingBox(self[1]:getBoundingBox())
    end

    return setmetatable(self, Mt)
end

Mesh.Destroy = function(_, e)
    if Component.GetComponent(e, "RenderTarget") then
        Component.RemoveComponent(e, "RenderTarget", true)
    end
end

return Mesh
