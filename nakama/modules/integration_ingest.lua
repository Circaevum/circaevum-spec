--[[
  Circaevum integration ingest – unified Nakama Lua RPC
  Register in init.lua: require("modules.integration_ingest").register(nk)

  Server-to-server writes for Yin adapter services (OAuth, webhooks, pull sync).
  Replaces per-vendor RPCs (garmin_ingest, google_calendar_ingest, …) over time.

  POST {host}:7350/v2/rpc/integration_ingest?http_key=...&unwrap
  body: {
    "secret": "...",
    "integrationId": "google_calendar"|"garmin"|...,
    "nakamaUserId": "<uuid>",
    "collection": "...",
    "key": "...",
    "value": { ... }
  }
]]

local M = {}

local PERM_OWNER_READ = 1
local PERM_OWNER_WRITE = 1

-- integrationId -> allowed storage collections
local INTEGRATION_COLLECTIONS = {
  garmin = {
    garmin_sleep = true,
    garmin_daily = true,
  },
  google_calendar = {
    tokens = true,
    events = true,
  },
  apple_calendar = {
    events = true,
    tokens = true,
  },
  strava = {
    events = true,
    tokens = true,
  },
  luma = {
    events = true,
    tokens = true,
  },
  github = {
    events = true,
    tokens = true,
  },
  victron = {
    events = true,
    tokens = true,
  },
}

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

local function expected_secret(context)
  local env = context and context.env
  if not env then
    return ""
  end
  return env.INTEGRATION_INGEST_SECRET
    or env.GOOGLE_SYNC_SECRET
    or env.GARMIN_INGEST_SECRET
    or ""
end

local function rpc_integration_ingest(nk, context, payload)
  if context and context.user_id and context.user_id ~= "" then
    return nk.json_encode({ error = "integration_ingest is server-only" })
  end

  local data = decode_rpc_payload(nk, payload)
  if not data then
    return nk.json_encode({ error = "invalid payload" })
  end

  local secret = expected_secret(context)
  if secret ~= "" and data.secret ~= secret then
    return nk.json_encode({ error = "bad secret" })
  end

  local integration_id = data.integrationId
  local user_id = data.nakamaUserId
  local collection = data.collection
  local key = data.key
  local value = data.value
  local items = data.items

  if type(integration_id) ~= "string" or integration_id == "" then
    return nk.json_encode({ error = "missing integrationId" })
  end
  if type(user_id) ~= "string" or user_id == "" then
    return nk.json_encode({ error = "missing nakamaUserId" })
  end

  local allowed = INTEGRATION_COLLECTIONS[integration_id]
  if not allowed then
    return nk.json_encode({ error = "unknown integrationId: " .. tostring(integration_id) })
  end

  -- Batch mode: { items: [ { collection, key, value }, ... ] }
  if type(items) == "table" and #items > 0 then
    if #items > 100 then
      return nk.json_encode({ error = "batch too large (max 100 items)" })
    end
    local writes = {}
    for i, item in ipairs(items) do
      if type(item) ~= "table" then
        return nk.json_encode({ error = "invalid item at index " .. tostring(i) })
      end
      local col = item.collection
      local k = item.key
      local v = item.value
      if not allowed[col] then
        return nk.json_encode({ error = "collection not allowed for " .. integration_id .. ": " .. tostring(col) })
      end
      if type(k) ~= "string" or k == "" then
        return nk.json_encode({ error = "missing key at index " .. tostring(i) })
      end
      if type(v) ~= "table" then
        return nk.json_encode({ error = "missing value at index " .. tostring(i) })
      end
      writes[#writes + 1] = {
        collection = col,
        key = k,
        user_id = user_id,
        value = v,
        permission_read = PERM_OWNER_READ,
        permission_write = PERM_OWNER_WRITE,
      }
    end
    local _, write_err = nk.storage_write(writes)
    if write_err then
      return nk.json_encode({ error = "storage_write failed: " .. tostring(write_err) })
    end
    return nk.json_encode({
      ok = true,
      integrationId = integration_id,
      written = #writes,
      batch = true,
    })
  end

  if not allowed[collection] then
    return nk.json_encode({ error = "collection not allowed for " .. integration_id .. ": " .. tostring(collection) })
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

  return nk.json_encode({
    ok = true,
    integrationId = integration_id,
    collection = collection,
    key = key,
  })
end

function M.register(nk)
  if not nk or not nk.register_rpc then
    return
  end
  nk.register_rpc(function(context, payload) return rpc_integration_ingest(nk, context, payload) end, "integration_ingest")
end

local nk = require("nakama")
if nk then M.register(nk) end

return M
