local Renderer, Lighting = select(1, ...)

local Limits = lovr.graphics.getLimits()
local MAX_LAYERS = Limits.renderSize[3]
local ARRAY_SIZE = Limits.textureLayers

if MAX_LAYERS < 6 then
  AstralEngine.Error("GPU must support 6+ render layers on a single texture. Currently supporting: "..MAX_LAYERS.."\nTry running it with --gpu=1 or --gpu=2 if you have several GPUs","SHADOWMAP",10)
end

local Escape = string.char(27).."["
print(Escape.."38;5;93m[ASTRAL CONF]"..Escape.."0m[SHADOWMAP]:\n\tShadowmapping layers: "..MAX_LAYERS.."\n\tTexture layers: "..ARRAY_SIZE)

-- alloc patterns

-- need: cascades, points, cubes
-- say limit is 8, we can force the cubes into a few less passes. that is an option we can consider

local Shadowmap = {}

return Shadowmap
