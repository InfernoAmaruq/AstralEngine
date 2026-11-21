--[[
--  MODULE TO MANAGE PRAGMAS, MACROS AND ASTMACROS
--]]
local Recompiler = {}

_G.meta = {}

Recompiler.Meta = {}
Recompiler.Dirs = {}

local SharedMemory = {}

local Lexer = require("Lexer")
local Code = require("Code")

local SPLITSYMBOL = "<SP>"
Lexer.SetSplitSymbol(SPLITSYMBOL)

Recompiler.MaxPasses = 5

-- APPEND STACK
_G.meta.LoadfileAppendStack = {}

function meta.LoadfileAppendStack.Push(s)
    table.insert(meta.LoadfileAppendStack, s)
end

function meta.LoadfileAppendStack.Pop()
    local Stack = meta.LoadfileAppendStack
    local Obj = Stack[#Stack]
    Stack[#Stack] = nil
    return Obj
end

function meta.LoadfileAppendStack.Clear()
    for i = #meta.LoadfileAppendStack, 1, -1 do
        meta.LoadfileAppendStack[i] = nil
    end
end

local function PREPROCESS(Src, n, File)
    for _, v in ipairs(Recompiler.Dirs) do
        if v.PRE then
            Src = v.PRE(Src, n, File) or Src
        end
    end
    return Src
end

local function POSTPROCESS(Src, n)
    for _, v in ipairs(Recompiler.Dirs) do
        if v.POST then
            Src = v.POST(Src, n) or Src
        end
    end
    return Src
end

local function Verify(c)
    for _, v in ipairs(Recompiler.Dirs) do
        if v.VER then
            if v.VER(c) then
                return true
            end
        end
    end
end

local function Free(n)
    for _, v in ipairs(Recompiler.Dirs) do
        if v.FREE then
            v.FREE(n)
        end
    end
end

local COUNTER = 0

local function Preprocess(c)
    for i = 1, #meta.LoadfileAppendStack do
        local S = meta.LoadfileAppendStack[i]
        c = S .. c
        meta.LoadfileAppendStack.Pop()
    end

    local Dirs
    if Lexer.FSearch(c) or Verify(c) then
        COUNTER = COUNTER + 1
        local N = COUNTER
        c = PREPROCESS(c, N)
        local Passes = 1
        repeat
            Dirs, c = Lexer.ExtractDirectives(c)
            if #Dirs > 0 then
                c = Code.Translate(c, Dirs, N)
            end
            Passes = Passes + 1
            c = POSTPROCESS(c, N)
        until not Dirs or #Dirs == 0 or Passes > Recompiler.MaxPasses
        Free(N)
        COUNTER = COUNTER - 1
    end

    return c
end

package.setpreprocessor(Preprocess)

_G.comp_loadstring = function(x,y)
  return loadstring(Preprocess(x),y)
end

do -- GETTING ALL THE META FILES
    local MetaTagsFolder = "@Engine/Compile/Metatags/"
    local Items = lovr.filesystem.getDirectoryItems(MetaTagsFolder)
    for _, v in ipairs(Items) do
        if lovr.filesystem.isFile(MetaTagsFolder .. v) then
            local f = loadfile(MetaTagsFolder .. v)
            if f then
                local Data = f(SharedMemory, Code.Meta)
                Recompiler.Dirs[#Recompiler.Dirs + 1] = Data
                Code.AttachDirective(Data)
                Lexer.AttachDirective(Data)
            end
        end
    end
    table.sort(Recompiler.Dirs, function(a, b)
        local PA = a.Priority or 1
        local PB = b.Priority or 1
        return PA < PB
    end)
end

if not jit then
    require("NOJIT.lua")
end

return Recompiler
