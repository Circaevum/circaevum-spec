--[[
  Circaevum ops metrics – privacy-safe aggregates for operator reporting.
  Register in init.lua: require("modules.ops_metrics").register(nk)

  RPC ops_metrics_snapshot (http_key, server-only):
    { "secret": "...", "sinceUnix": 1234567890 }  -- optional sinceUnix (7d default)

  Returns counts only — no emails, event titles, or storage payloads.
]]

local M = {}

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

local function sql_count(nk, query, params)
  if not nk.sql_query then
    return nil, "sql_unavailable"
  end
  local ok, rows = pcall(nk.sql_query, query, params or {})
  if not ok or rows == nil then
    return nil, "sql_error"
  end
  if type(rows) ~= "table" or #rows < 1 then
    return 0, nil
  end
  local c = rows[1].count or rows[1].c
  if c == nil then
    return 0, nil
  end
  return tonumber(c) or 0, nil
end

local function count_storage_collection_since(nk, collection, since_unix)
  return sql_count(
    nk,
    "SELECT COUNT(*) AS count FROM storage WHERE collection = $1 AND create_time >= $2",
    { collection, since_unix }
  )
end

local function count_storage_collection_total(nk, collection)
  return sql_count(nk, "SELECT COUNT(*) AS count FROM storage WHERE collection = $1", { collection })
end

local function rpc_ops_metrics_snapshot(nk, context, payload)
  if context and context.user_id and context.user_id ~= "" then
    return nk.json_encode({ error = "ops_metrics_snapshot is server-only" })
  end

  local data = decode_rpc_payload(nk, payload)
  if not data then
    return nk.json_encode({ error = "invalid payload" })
  end

  local expected = os.getenv("OPS_METRICS_SECRET") or ""
  if expected == "" or data.secret ~= expected then
    return nk.json_encode({ error = "unauthorized" })
  end

  local now = os.time()
  local since = tonumber(data.sinceUnix)
  if since == nil or since ~= since or since < 1 then
    since = now - (7 * 86400)
  end

  local total_users, err_users = sql_count(nk, "SELECT COUNT(*) AS count FROM users", {})
  local new_users, err_new = sql_count(nk, "SELECT COUNT(*) AS count FROM users WHERE create_time >= $1", { since })

  local metrics = {
    ok = true,
    generatedAtUnix = now,
    sinceUnix = since,
    users = {
      total = total_users or 0,
      newSince = new_users or 0,
      sqlError = (err_users or err_new) and true or false,
    },
    storage = {},
  }

  local collections = {
    "events",
    "calendar_events",
    "calendars",
    "calendar_subscriptions",
    "calendar_invites",
    "share_bundles",
    "slug_registry",
    "garmin_daily",
    "garmin_sleep",
  }

  for _, col in ipairs(collections) do
    local total, err_t = count_storage_collection_total(nk, col)
    local newc, err_n = count_storage_collection_since(nk, col, since)
    metrics.storage[col] = {
      total = total or 0,
      newSince = newc or 0,
      sqlError = (err_t or err_n) and true or false,
    }
  end

  return nk.json_encode(metrics)
end

function M.register(nk)
  if not nk or not nk.register_rpc then
    return
  end
  nk.register_rpc(function(context, payload)
    return rpc_ops_metrics_snapshot(nk, context, payload)
  end, "ops_metrics_snapshot")
end

local nk = require("nakama")
if nk then
  M.register(nk)
end

return M
