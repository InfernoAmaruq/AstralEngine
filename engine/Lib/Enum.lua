local Enums = {}

local Funcs = {
    GetTop = function(self)
        local n = 0
        local Val
        local Name
        for N, V in pairs(self) do
            local Idx = V.Value
            if Idx > n then
                n = Idx
                Val = V
                Name = N
            end
        end
        return n, Name, Val
    end,
    __Append = function(self,e,v)
        if (type(e) == "table") then
          for i,v in pairs(e) do
            rawset(self,i,v)
          end
        else
          rawset(self,e,v)
        end
    end
}

local OnIndex = function(_,n)
  if Funcs[n] then return Funcs[n] end
  error("Unknown enum: "..n)
end

local BaseMT = {__index = OnIndex}

local Iterator = function(self)
  return next, self.__Data, nil
end

local EnumToString = function(self)
  local s = self.__Name..":\n"
  for i,v in pairs(self.__Data) do
    s = s.."\t"..i.." -> "..v.."\n"
  end

  return s
end

local function NewEnum(_, Name)
  assert(type(Name) == "string", "Name is not a string")
  assert(not Enums[Name], "Enum with name ["..Name.."] already exists")

  local Created = false
  return function(E)
    if Created then error("Attempt to call Enum constructor a 2nd time") end
    Created = true

    local Data = {}

    for i,v in pairs(E) do
      Data[i] = v
    end

    local Proxy = {__Data = Data, __Name = Name}

    Enums[Name] = Proxy

    setmetatable(Proxy, {__index = Data, __type == "Enum."..Name,
        __pairs = Iterator,
        __tostring =EnumToString
      })
    setmetatable(Data, BaseMT)

    return Proxy
  end
end


return setmetatable(Enums, { __call = NewEnum })
