-- Foreground-only GATT transport. UART and BLE share the WiFi engine in main.lua.
local SERVICE = "ba8c4301-2d51-49b6-bb94-90ff47f35b01"
local RX = "ba8c4302-2d51-49b6-bb94-90ff47f35b01"
local TX = "ba8c4303-2d51-49b6-bb94-90ff47f35b01"
local MAX_JSON, MAX_QUEUE, MAX_FRAMES = 512, 8192, 8

local function advertisement(name)
  local hex = SERVICE:gsub("-", "")
  local bytes = {}
  for at = #hex - 1, 1, -2 do
    bytes[#bytes + 1] = string.char(tonumber(hex:sub(at, at + 1), 16))
  end
  return string.char(2, 1, 6, 17, 7) .. table.concat(bytes) .. string.char(#name + 1, 9) .. name
end

local function start(name, decode, encode, command, on_change, on_exit)
  if not (ble and ble.link and ble.link.peer_info and ble.FLAG_WRITE and ble.FLAG_NOTIFY) then return end
  for _, key in ipairs({"gap_advertise", "gap_advertise_stop", "gatts_register", "gatts_unregister",
      "gatts_write", "gatts_notify", "gatts_disconnect", "peripheral_poll"}) do
    if type(ble[key]) ~= "function" then return end
  end

  local adv = advertisement(name)
  local service, handles = ble.gatts_register(SERVICE, {
    { uuid = RX, flags = ble.FLAG_WRITE }, { uuid = TX, flags = ble.FLAG_NOTIFY },
  })
  -- On failure Lua's second return is the module error, not the handle list.
  if not service then return nil, handles end
  local rx, tx = handles[1], handles[2]
  local client, timer
  local stopped, advertising, retry = false, false, 0

  local function advertise()
    advertising = not not ble.gap_advertise(100000, adv, "", true)
    retry = 34
  end

  -- A connection handle may be reused. The firmware's link is generation-specific.
  local function encrypted(c)
    if client ~= c then return false end
    local peer = ble.link.peer_info(c.link)
    return peer and peer.encrypted == true
  end

  local function detach(disconnect)
    local c = client
    if not c then return end
    client = nil
    c.inbox, c.outbox, c.ready = "", {}, false
    if disconnect then pcall(ble.gatts_disconnect, c.handle) end
    pcall(ble.gatts_write, rx, "")
    pcall(ble.gatts_write, tx, "")
    on_change(nil, c)
    retry = 1
  end

  local function stop()
    if stopped then return end
    stopped = true
    if timer then pcall(function() timer:unregister() end) end
    if advertising then pcall(ble.gap_advertise_stop) end
    detach(true)
    pcall(ble.gatts_unregister, service)
  end

  local function send(c, response)
    if client ~= c then return end
    local frame = encode(response) .. "\n"
    if response.networks and #response.networks == 0 then
      frame = frame:gsub('"networks"%s*:%s*{}', '"networks":[]')
    end
    if c.queued + #frame > MAX_QUEUE or #c.outbox >= MAX_FRAMES then
      detach(true)
      return
    end
    c.outbox[#c.outbox + 1] = { bytes = frame, pos = 1, locked = response.status ~= "pair_required" }
    c.queued = c.queued + #frame
  end

  local function receive(c, data)
    if not c.subscribed or #data > 20 then detach(true); return end
    -- A frame started before pairing must never run after encryption changes.
    local protected = encrypted(c)
    local from = 1
    while client == c and from <= #data do
      local lf = data:find("\n", from, true)
      if not protected then c.unsecured = true end
      c.inbox = c.inbox .. data:sub(from, lf and lf - 1 or -1)
      if #c.inbox > MAX_JSON then detach(true); return end
      if not lf then break end
      local msg = decode(c.inbox)
      local unsecured = c.unsecured
      c.inbox, c.unsecured = "", false
      local id = msg and tostring(msg.id or "") or ""
      if #id > 20 or not id:match("^%d+$") then id = "" end
      if unsecured or not encrypted(c) then
        c.ready = false
        send(c, { id = id, status = "pair_required" })
      elseif not msg or id == "" then
        send(c, { id = id, status = "error", message = "invalid request" })
      elseif msg.cmd ~= "hello" and not c.ready then
        send(c, { id = id, status = "error", message = "hello required" })
      else
        command(msg, c)
      end
      from = lf + 1
    end
  end

  local function event(e)
    local c, kind = client, e.kind
    if e.dropped and e.dropped > 0 then
      -- Never continue parsing an incomplete request after a queue overrun.
      detach(true)
      if kind ~= "connect" then return end
    end
    if kind == "advertise_done" then
      advertising, retry = false, 12
    elseif kind == "connect" then
      advertising = false
      if client then detach(true) end
      if not e.link or e.link == 0 then ble.gatts_disconnect(e.conn_handle); return end
      client = { handle = e.conn_handle, link = e.link, name = name, inbox = "", outbox = {},
        queued = 0, failed = 0, send = send, secure = encrypted }
      on_change(client)
    elseif c and c.handle == e.conn_handle and client == c then
      if kind == "disconnect" then
        detach(false)
      elseif kind == "security" and (e.link ~= c.link or e.status ~= 0) then
        detach(true)
      elseif kind == "subscribe" and e.value_handle == tx then
        c.subscribed = (e.flags & 1) == 1
        if not c.subscribed then detach(true) end
      elseif kind == "write" and e.value_handle == rx then
        receive(c, e.data)
      end
    end
  end

  local function tick()
    if stopped then return end
    if app.exiting and app.exiting() then on_exit(); return end
    for _ = 1, 12 do
      local e = ble.peripheral_poll()
      if not e then break end
      event(e)
    end
    local c = client
    if not c and not advertising then
      retry = retry - 1
      if retry <= 0 then advertise() end
    elseif c and c.subscribed and c.outbox[1] then
      local item = c.outbox[1]
      if item.locked and not encrypted(c) then detach(true); return end
      local part = item.bytes:sub(item.pos, item.pos + 19)
      if ble.gatts_write(tx, part) and ble.gatts_notify(c.handle, tx, false) then
        c.failed = 0
        item.pos = item.pos + #part
        if item.pos > #item.bytes then
          c.queued = c.queued - #item.bytes
          table.remove(c.outbox, 1)
        end
      else
        c.failed = c.failed + 1
        if c.failed >= 12 then detach(true) end
      end
    end
  end

  local ok = pcall(function()
    advertise()
    timer = tmr.create()
    timer:alarm(30, tmr.ALARM_AUTO, function()
      if not pcall(tick) then stop() end
    end)
  end)
  if not ok then stop(); return end
  return { name = name, stop = stop, advertising = function() return advertising end }
end

return { start = start }
