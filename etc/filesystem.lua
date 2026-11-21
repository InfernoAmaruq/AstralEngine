local fs = select(1, ...)

local function normalize(path, full)
    local parts = {}

    for part in path:gmatch("[^/]+") do
        if part == ".." then
            table.remove(parts)
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end

    if full then
        return "/" .. table.concat(parts, "/")
    end
    return table.concat(parts, "/")
end

-- fs conversions
local fsType = package.config:sub(1, 1)
fsType = fsType == "\\" and "Win" or "Unix"
fs.filesystemType = fsType

fs.normalize = normalize

local patWin, patUnix = "\\", "%/"

fs.toWindows = function(path)
    return path:gsub(patUnix, patWin)
end

fs.isAbsolute = function(path)
  if fsType == "Unix" then
    return path:sub(1,1) == "/"
  else
    local slash = path:sub(3,3)
    return path:sub(1,1) and path:sub(2,2) == ":" and (slash == "\\" or slash == "/")
  end
end

fs.toUnix = function(path)
    return path:gsub(patWin, patUnix)
end

-- pathing
fs.getCurrentPath = function(level)
    level = level or 1

    local info = debug.getinfo(level + 1, "S")
    local curPath = info and (info.short_src)
    return curPath
end

fs.getExtension = function(path)
    local lastDot = path:match(".*()%.")
    if not lastDot then
        return nil
    end

    local afterDot = path:sub(lastDot + 1)
    if afterDot:find("/") then
        return nil
    end

    return path:sub(lastDot)
end

local fldrPattern = "[^/\\]+$"

fs.getExecutableFolder = function()
    return fs.getExecutablePath():gsub(fldrPattern, "")
end

fs.folderFromPath = function(p)
    return p:gsub(fldrPattern, "")
end

return fs
