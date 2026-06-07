--[[
  Circaevum Google Calendar ingest – Nakama Lua module
  Register in init.lua: require("modules.google_calendar_ingest").register(nk)

  Purpose: let the Yin google-calendar-sync service write OAuth tokens and
  synced Google Calendar events into a user's Nakama storage through the API,
  instead of using a client session from the browser.

  Called server-to-server over HTTP with the http_key:
    POST {host}:7350/v2/rpc/google_calendar_ingest?http_key=...&unwrap
    body: JSON-encoded string of:
      { "secret": "...", "nakamaUserId": "<uuid>", "collection": "tokens"|"events",
        "key": "<storage key>", "value": { ... } }

  Security:
   - http_key gates who can call the RPC at all.
   - GOOGLE_SYNC_SECRET (server env) is checked again here (defense in depth).
   - Writes are owner-read (1), owner-write (1).
]]

local M = {}

local ALLOWED_COLLECTIONS = {
  tokens = true,
  events = true,
}

local PERM_OWNER_READ = 1
local PERM_OWNER_WRITE = 1

local function decode_rpc_payload(nk, payload)
  local ok, data = pcall(nk.json_decode, payload or "")
  if not ok or data == nil then
    return nil
  end
  if type(data) == "string" then
    local ok2, inner = pcall(nk.json_decode, data)
    if ok2 and type(inner) == "table" then
      return inner
    end
    return nil
  end
  if type(data) == "table" then
    return data
  end
  return nil
end

local function rpc_google_calendar_ingest(nk, context, payload)
  if context and context.user_id and context.user_id ~= "" then
    return nk.json_encode({ error = "google_calendar_ingest is server-only" })
  end

  local data = decode_rpc_payload(nk, payload)
  if not data then
    return nk.json_encode({ error = "invalid payload" })
  end

  local expected_secret = (context and context.env and context.env.GOOGLE_SYNC_SECRET) or ""
  if expected_secret ~= "" and data.secret ~= expected_secret then
    return nk.json_encode({ error = "bad secret" })
  end

  local user_id = data.nakamaUserId
  local collection = data.collection
  local key = data.key
  local value = data.value

  if type(user_id) ~= "string" or user_id == "" then
    return nk.json_encode({ error = "missing nakamaUserId" })
  end
  if not ALLOWED_COLLECTIONS[collection] then
    return nk.json_encode({ error = "collection not allowed: " .. tostring(collection) })
  end
  if type(key) ~= "string" or key == "" then
    return nk.json_encode({ error = "missing key" })
  end
  if type(value) ~= "table" then
    return nk.json_encode({ error = "missing value object" })
  end

  local writes = {
    {
      collection = collection,
      key = key,
      user_id = user_id,
      value = value,
      permission_read = PERM_OWNER_READ,
      permission_write = PERM_OWNER_WRITE,
    },
  }

  local _, write_err = nk.storage_write(writes)
  if write_err then
    return nk.json_encode({ error = "storage_write failed: " .. tostring(write_err) })
  end

  return nk.json_encode({ ok = true, collection = collection, key = key })
end

function M.register(nk)
  if not nk or not nk.register_rpc then
    return
  end
  nk.register_rpc(function(context, payload) return rpc_google_calendar_ingest(nk, context, payload) end, "google_calendar_ingest")
end

local nk = require("nakama")
if nk then M.register(nk) end

return M
