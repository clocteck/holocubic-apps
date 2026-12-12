local Storage = {}
Storage.__index = Storage

local function checksum(payload)
  local a, b = 1, 0
  for i = 1, #payload do
    a = (a + payload:byte(i)) % 65521
    b = (b + a) % 65521
  end
  return string.format("%08x", b * 65536 + a)
end

function Storage.new(fs, codec, prefix, validate)
  return setmetatable({fs=fs, codec=codec, prefix=prefix, validate=validate, generation=0}, Storage)
end

function Storage:read_slot(slot, legacy)
  local path = string.format("%s.%d", self.prefix, slot)
  if legacy then path = path .. ".0" end
  local ok, raw = pcall(self.fs.getcontents, path)
  if not ok or type(raw) ~= "string" or #raw > 20000 then return end
  local hex, payload = raw:match("^([0-9a-f]+)\n(.+)$")
  if not payload or hex ~= checksum(payload) then return end
  local decoded, packed = pcall(self.codec.decode, payload)
  if not decoded or type(packed) ~= "table" or type(packed.generation) ~= "number" or
     packed.generation % 1 ~= 0 or packed.generation < 1 or packed.generation > 2^53 or
     packed.generation % 2 ~= slot or not self.validate(packed.state) then return end
  return packed
end

function Storage:load()
  local newest
  -- 旧版重启后若 JSON 把代数解成浮点数，曾将进度写入 .0.0 或 .1.0。
  -- 同代优先正规槽，代数更大的历史存档仍可救回。
  for _, legacy in ipairs({false, true}) do
    for slot = 0, 1 do
      local candidate = self:read_slot(slot, legacy)
      if candidate and (not newest or candidate.generation > newest.generation) then
        newest = candidate
      end
    end
  end
  if newest then
    self.generation = newest.generation
    return newest.state
  end
end

function Storage:save(state)
  if not self.validate(state) then return false end
  local generation = self.generation + 1
  local ok, payload = pcall(self.codec.encode, {generation=generation, state=state})
  if not ok or type(payload) ~= "string" or #payload == 0 or #payload > 19980 then return false end
  local slot = generation % 2
  local path = string.format("%s.%d", self.prefix, slot)
  local wrote, result = pcall(self.fs.putcontents, path, checksum(payload) .. "\n" .. payload)
  if not wrote or not result then return false end
  local read_back = self:read_slot(slot)
  if not read_back or read_back.generation ~= generation then return false end
  self.generation = generation
  return true
end

return Storage
