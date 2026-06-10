--[[
  Circaevum password reset – server-only RPCs backing the ops-notify email flow.
  Register in init.lua: require("modules.password_reset").register(nk)

  Both RPCs are http_key / server-only and gated by OPS_RESET_SECRET (set on the
  Nakama host, same value as ops-notify's .env). No client may call them.

  rpc_admin_email_exists  { "secret": "...", "email": "user@example.com" }
    -> { exists = true|false }            -- lets ops-notify avoid emailing non-users

  rpc_admin_set_password  { "secret": "...", "email": "...", "password": "..." }
    -> { ok = true } | { error = "not_found" | "set_failed" | ... }
    Resets the email-login password for the matching account (mirrors the
    portal's change-password, which re-links the same email to update the hash).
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

local function trim_lower_email(value)
  if type(value) ~= "string" then
    return ""
  end
  return (value:gsub("^%s+", ""):gsub("%s+$", "")):lower()
end

local function server_only(context)
  return not (context and context.user_id and context.user_id ~= "")
end

-- Nakama's Lua sandbox removes os.getenv, so read from the runtime context.env
-- (populated by Nakama's --runtime.env "KEY=value"). Fall back to os.getenv only
-- if the host happens to expose it.
local function read_env(context, key)
  if context and type(context.env) == "table" and context.env[key] then
    return context.env[key]
  end
  if os and type(os.getenv) == "function" then
    local ok, value = pcall(os.getenv, key)
    if ok and value then
      return value
    end
  end
  return ""
end

local function secret_ok(context, data)
  local expected = read_env(context, "OPS_RESET_SECRET")
  return expected ~= "" and data.secret == expected
end

local function find_user_id_by_email(nk, email)
  if not nk.sql_query then
    return nil, "sql_unavailable"
  end
  local ok, rows = pcall(nk.sql_query, "SELECT id FROM users WHERE email = $1 LIMIT 1", { email })
  if not ok or type(rows) ~= "table" then
    return nil, "sql_error"
  end
  if #rows < 1 then
    return nil, nil
  end
  return rows[1].id, nil
end

local function rpc_admin_email_exists(nk, context, payload)
  if not server_only(context) then
    return nk.json_encode({ error = "server-only" })
  end
  local data = decode_rpc_payload(nk, payload)
  if not data or not secret_ok(context, data) then
    return nk.json_encode({ error = "unauthorized" })
  end
  local email = trim_lower_email(data.email)
  if email == "" then
    return nk.json_encode({ error = "invalid_input" })
  end
  local user_id, err = find_user_id_by_email(nk, email)
  if err then
    return nk.json_encode({ error = err })
  end
  return nk.json_encode({ exists = user_id ~= nil })
end

-- Set an account's email-login password.
-- Returns ok(bool), method(string|nil), detail(string|nil).
local function set_password(nk, user_id, email, password)
  -- Preferred path: runtime link_email re-links the same email, which updates
  -- the stored hash. Not all Nakama builds expose it (2.11 Lua lacks it), so we
  -- only try when present and fall through to a direct hash write otherwise.
  if type(nk.link_email) == "function" then
    local ok = pcall(nk.link_email, user_id, email, password)
    if ok then
      return true, "link_email", nil
    end
  end
  -- Fallback: write a bcrypt hash straight into users.password. Nakama stores
  -- that column as BYTEA holding the ASCII bcrypt string ($2a$10$...), and Go's
  -- bcrypt verifies pgcrypto's $2a$ output. convert_to keeps the exact bytes.
  if type(nk.sql_exec) ~= "function" then
    return false, nil, "sql_exec_unavailable"
  end
  pcall(nk.sql_exec, "CREATE EXTENSION IF NOT EXISTS pgcrypto", {})
  local ok, err = pcall(
    nk.sql_exec,
    "UPDATE users SET password = convert_to(crypt($1, gen_salt('bf', 10)), 'UTF8'), update_time = now() WHERE id = $2",
    { password, user_id }
  )
  if ok then
    return true, "sql_bcrypt", nil
  end
  return false, nil, tostring(err)
end

local function rpc_admin_set_password(nk, context, payload)
  if not server_only(context) then
    return nk.json_encode({ error = "server-only" })
  end
  local data = decode_rpc_payload(nk, payload)
  if not data or not secret_ok(context, data) then
    return nk.json_encode({ error = "unauthorized" })
  end
  local email = trim_lower_email(data.email)
  local password = type(data.password) == "string" and data.password or ""
  if email == "" or #password < 8 then
    return nk.json_encode({ error = "invalid_input" })
  end
  local user_id, err = find_user_id_by_email(nk, email)
  if err then
    return nk.json_encode({ error = err })
  end
  if not user_id then
    return nk.json_encode({ error = "not_found" })
  end
  local ok, method, detail = set_password(nk, user_id, email, password)
  if not ok then
    return nk.json_encode({ error = "set_failed", detail = detail })
  end
  return nk.json_encode({ ok = true, method = method })
end

function M.register(nk)
  if not nk or not nk.register_rpc then
    return
  end
  nk.register_rpc(function(context, payload)
    return rpc_admin_email_exists(nk, context, payload)
  end, "rpc_admin_email_exists")
  nk.register_rpc(function(context, payload)
    return rpc_admin_set_password(nk, context, payload)
  end, "rpc_admin_set_password")
end

local nk = require("nakama")
if nk then
  M.register(nk)
end

return M
