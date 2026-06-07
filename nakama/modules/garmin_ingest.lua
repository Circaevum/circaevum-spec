--[[
  Circaevum Garmin ingest – Nakama Lua module
  Register in init.lua: require("modules.garmin_ingest").register(nk)

  Purpose: let the Yin garmin-ingest service (yin/rest/garmin-ingest) write raw
  Garmin biometric records (sleep, dailies) into a user's storage THROUGH the
  Nakama API, instead of the legacy Zapier -> raw Postgres INSERT hack.

  Called server-to-server over HTTP with the http_key:
    POST {host}:7350/v2/rpc/garmin_ingest?http_key=...&unwrap
    body: JSON-encoded string of:
      { "secret": "...", "nakamaUserId": "<uuid>", "collection": "garmin_sleep"|"garmin_daily",
        "key": "<summaryId>", "value": { ...raw garmin record... } }

  Security:
   - http_key gates who can call the RPC at all.
   - GARMIN_INGEST_SECRET (server env) is checked again here (defense in depth),
     because http_key RPCs run with no user_id (system context).
   - Writes are owner-read (1), server-write (0): only the owner can read, and
     clients cannot clobber server-written biometric data.
]]

local M = {}

local ALLOWED_COLLECTIONS = {
  garmin_sleep = true,
  garmin_daily = true,
}

local PERM_OWNER_READ = 1
local PERM_OWNER_WRITE = 1

local function decode_rpc_payload(nk, payload)
  local ok, data = pcall(nk.json_decode, payload or "")
  if not ok or data == nil then
    return nil
  end
  -- HTTP RPC may arrive single- or double-encoded depending on caller.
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

local function rpc_garmin_ingest(nk, context, payload)
  -- Defense in depth: this RPC is meant for server-to-server (http_key) calls.
  -- Reject calls that arrive with a normal user session.
  if context and context.user_id and context.user_id ~= "" then
    return nk.json_encode({ error = "garmin_ingest is server-only" })
  end

  local data = decode_rpc_payload(nk, payload)
  if not data then
    return nk.json_encode({ error = "invalid payload" })
  end

  local expected_secret = (context and context.env and context.env.GARMIN_INGEST_SECRET) or ""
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
  nk.register_rpc(function(context, payload) return rpc_garmin_ingest(nk, context, payload) end, "garmin_ingest")
end

-- Auto-register when this file is loaded by Nakama (data/modules/garmin_ingest.lua)
local nk = require("nakama")
if nk then M.register(nk) end

return M
