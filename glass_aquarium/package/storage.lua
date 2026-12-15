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

function Storage:read_slot(slot)
  local ok, raw = pcall(self.fs.getcontents, self.prefix .. "." .. slot)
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
  local a, b = self:read_slot(0), self:read_slot(1)
  local newest = a and b and (a.generation > b.generation and a or b) or a or b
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
  local path = self.prefix .. "." .. slot
  local wrote, result = pcall(self.fs.putcontents, path, checksum(payload) .. "\n" .. payload)
  if not wrote or not result then return false end
  local read_back = self:read_slot(slot)
  if not read_back or read_back.generation ~= generation then return false end
  self.generation = generation
  return true
end

return Storage
