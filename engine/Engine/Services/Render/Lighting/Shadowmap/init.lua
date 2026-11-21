local Renderer, Lighting = select(1, ...)

local Shadowmap = {}

local Manager = loadfile(lovr.filesystem.getCurrentPath().."/../Manager.lua")(Renderer, Lighting)

Shadowmap.Add = Manager.Register
Shadowmap.Remove = Manager.Deregister

return Shadowmap
