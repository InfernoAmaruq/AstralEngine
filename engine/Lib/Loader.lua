local fs = lovr.filesystem

local Preprocessor = nil

package.setpreprocessor = function(f)
  Preprocessor = f
end

local CLibTag = string.match(package.cpath,"%.[^%.]*$")

local LocalSearcher = "?;?.lua;?/init.lua;?"..CLibTag
local GlobalSearcher = LocalSearcher..";@Src/?;@Src/?.lua;@Src/?/init.lua;@Src/?"..CLibTag

-- require reimplementation

local function GetFirstValidPath(Path,Searcher,Prepend)
  local Result = ""

  local Try = ""
  for i = 1, #Searcher + 1 do
    local Char = Searcher:sub(i,i)
    if Char == "?" then
      Try = Try..Path
    elseif Char == ";" or Char == "" then
      if Prepend then
        Try = Prepend.."/"..Try
      end

      Try = fs.normalize(Try)

      if fs.isFile(Try) then
        return true, Try
      end

      Result = Result.."\n\tno file "..Path.." in "..Try

      Try = ""
    else
      Try = Try..Char
    end
  end

  return false, Result
end

-- why are we doing this? because lua's package.loaded in our case will see "./file.lua" and "file.lua" as totally different. So we add another package.loaders parameter for the real full path to a file
require = function(Path)
  -- try global

  local Dbg = debug.getinfo(2,"S")
  local Err = "module '"..Path.."' not found:"

  local S, RealPath = GetFirstValidPath(Path, GlobalSearcher)
  if not S then
    Err = Err..RealPath
  end

  -- try local
  if not S then
    S, RealPath = GetFirstValidPath(Path, LocalSearcher, fs.folderFromPath(Dbg.short_src))
    if not S then
      Err = Err..RealPath
    end
  end

  -- TO FIX: NOT ALWAYS CACHING CORRECTLY

  if package.loaded[Path] then return package.loaded[Path]
  elseif S and package.loaded[RealPath] then return package.loaded[RealPath] end

  for _, Loader in ipairs(package.loaders) do
    local Result, UsedPath = Loader(Path, S and RealPath or Path)

    if type(Result) == "string" then
      Err = Err..Result
    elseif type(Result) == "function" then
      local Val = Result()

      package.loaded[UsedPath or Path] = Val

      return Val
    end
  end

  error(Err,2)
end

local function TryLoad(RealPath)
  local File = fs.read(RealPath)
  if not File then
    error("No file at: "..RealPath,2)
  end
  local Norm = fs.normalize(RealPath)
  if Preprocessor then
    File = Preprocessor(fs.read(RealPath))
  end

  return loadstring(File,"@"..Norm)
end

package.loaders[2] = function(_,RealPath) -- lua loader
  if not RealPath or not fs.isFile(RealPath) then return end

  local Ext = fs.getExtension(RealPath)
  if Ext == CLibTag then
    return
  end

  local LuaFunc, Err = TryLoad(RealPath)
  if Err then error(Err, 3) end
  return LuaFunc, RealPath
end

loadfile = TryLoad

package.loaders[3] = function(_,RealPath) -- dynamic lib loader
  if not RealPath or not fs.isFile(RealPath) then return end

  local FileName = RealPath:match("([^/]+)$"):match("(.+)%.[^.]+$") or RealPath
  local Path = RealPath:match("^[^/]*/(.*)$")

  local P = fs.getRealDirectory(RealPath)
  local OSPath = P.."/"..Path

  if not fs.isFile(OSPath) then
    error("Cannot open a dynamic library from within a .zip file",2)
  end

  local Loaded = package.loadlib(OSPath, "luaopen_"..FileName)

  return Loaded, OSPath
end
