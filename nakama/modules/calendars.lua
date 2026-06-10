--[[
  Circaevum Calendars & Sharing – Nakama Lua module
  Register in init.lua: require("modules.calendars").register(nk)
  Collections: calendars, calendar_events, calendar_subscriptions, calendar_invites
]]

local M = {}

local COLLECTION_CALENDARS = "calendars"
local COLLECTION_CALENDAR_EVENTS = "calendar_events"
local COLLECTION_SUBSCRIPTIONS = "calendar_subscriptions"
local COLLECTION_INVITES = "calendar_invites"

local PERM_OWNER = 1
local PERM_PUBLIC_READ = 2

local FRIEND_STATE_FRIEND = 0

local function get_caller_id(context)
  if context and context.user_id and context.user_id ~= "" then
    return context.user_id
  end
  return nil
end

local function calendar_key(calendar_id)
  return "calendar:" .. calendar_id
end

local function event_key(calendar_id, event_id)
  return "calendar:" .. calendar_id .. ":event:" .. event_id
end

local function subscription_key(owner_user_id, calendar_id)
  return "sub:" .. owner_user_id .. ":" .. calendar_id
end

local function invite_key(owner_user_id, calendar_id)
  return "invite:" .. owner_user_id .. ":" .. calendar_id
end

local function decode_storage_value(nk, r)
  if not r or r.value == nil then return nil end
  if type(r.value) == "string" then
    return nk.json_decode(r.value)
  end
  return r.value
end

-- RPC: create or update calendar
local function rpc_write_calendar(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local data = nk.json_decode(payload or "{}")
  local name = data.name or "Calendar"
  local now = os.time()
  local calendar_id = data.calendarId
  local is_update = calendar_id and calendar_id ~= ""
  local existing = nil

  if is_update then
    local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = user_id } }
    local objects, err = nk.storage_read(keys)
    if err or not objects or #objects == 0 then
      return nk.json_encode({ error = "calendar not found" }), nil, { code = 404, message = "Calendar not found" }
    end
    existing = nk.json_decode(objects[1].value)
    if existing.ownerUserId ~= user_id then
      return nk.json_encode({ error = "forbidden" }), nil, { code = 403, message = "Forbidden" }
    end
    calendar_id = existing.id
  else
    calendar_id = nk.uuid_v4()
  end

  local calendar = {
    id = calendar_id,
    ownerUserId = user_id,
    name = name,
    color = data.color or "#00C8FF",
    source = data.source or "native",
    visibility = data.visibility or "private",
    writeMode = data.writeMode or "owner",
    createdAt = is_update and (existing and existing.createdAt or now) or now,
    updatedAt = now
  }

  local perm_read = (calendar.visibility == "public") and PERM_PUBLIC_READ or PERM_OWNER
  local writes = {
    {
      collection = COLLECTION_CALENDARS,
      key = calendar_key(calendar_id),
      user_id = user_id,
      value = calendar,
      permission_read = perm_read,
      permission_write = PERM_OWNER
    }
  }
  local _, write_err = nk.storage_write(writes)
  if write_err then
    return nk.json_encode({ error = "storage_write failed" }), nil, { code = 500, message = tostring(write_err) }
  end

  return nk.json_encode(calendar)
end

-- RPC: get a calendar and its events without auth; only succeeds if calendar visibility is "public"
-- Callable with any session (e.g. guest). Payload: { calendarId, ownerId }. Returns { calendar, events }.
local function rpc_get_public_calendar(nk, context, payload)
  local data = nk.json_decode(payload or "{}")
  local calendar_id = data.calendarId
  local owner_id = data.ownerId
  if not calendar_id or calendar_id == "" or not owner_id or owner_id == "" then
    return nk.json_encode({ error = "calendarId and ownerId required" }), nil, { code = 400, message = "Bad request" }
  end

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = owner_id } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "calendar not found" }), nil, { code = 404, message = "Calendar not found" }
  end

  local cal = nk.json_decode(objects[1].value)
  if cal.visibility ~= "public" then
    return nk.json_encode({ error = "calendar is not public" }), nil, { code = 403, message = "Forbidden" }
  end

  local limit = math.min(tonumber(data.limit) or 500, 1000)
  local ev_objects, _, ev_err = nk.storage_list(owner_id, COLLECTION_CALENDAR_EVENTS, limit, "", "")
  local events = {}
  if not ev_err and ev_objects then
    local prefix = "calendar:" .. calendar_id .. ":event:"
    for _, er in ipairs(ev_objects) do
      if er.key and string.find(er.key, prefix, 1, true) then
        table.insert(events, nk.json_decode(er.value))
      end
    end
  end

  return nk.json_encode({ calendar = cal, events = events })
end

-- RPC: list own, subscribed, and optionally discoverable calendars
local function rpc_list_calendars(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local data = nk.json_decode(payload or "{}")
  local include_discoverable = data.includeDiscoverable == true

  local result = { own = {}, subscribed = {}, discoverable = {} }

  -- Own calendars
  local objects, cursor, err = nk.storage_list(user_id, COLLECTION_CALENDARS, 100, "", user_id)
  if not err and objects then
    for _, r in ipairs(objects) do
      local cal = decode_storage_value(nk, r)
      if cal then table.insert(result.own, cal) end
    end
  end

  -- Subscriptions
  objects, cursor, err = nk.storage_list(user_id, COLLECTION_SUBSCRIPTIONS, 100, "", user_id)
  if not err and objects then
    for _, r in ipairs(objects) do
      local sub = decode_storage_value(nk, r)
      if sub then table.insert(result.subscribed, sub) end
    end
  end

  -- Discoverable: friends' calendars with visibility friends or public
  if include_discoverable then
    local friends, _, friend_err = nk.friends_list(user_id, 100, FRIEND_STATE_FRIEND, "")
    if not friend_err and friends then
      for _, f in ipairs(friends) do
        local friend_id = f.user and f.user.id
        if friend_id and friend_id ~= user_id then
          -- Server bypass to read friend's calendars; we enforce visibility (friends/public) below
          local cal_objects, _, list_err = nk.storage_list(friend_id, COLLECTION_CALENDARS, 50, "", "")
          if not list_err and cal_objects then
            for _, r in ipairs(cal_objects) do
              local cal = decode_storage_value(nk, r)
              if cal.visibility == "friends" or cal.visibility == "public" then
                table.insert(result.discoverable, {
                  id = cal.id,
                  ownerUserId = cal.ownerUserId,
                  ownerUsername = f.user and f.user.username or "",
                  name = cal.name,
                  color = cal.color,
                  visibility = cal.visibility
                })
              end
            end
          end
        end
      end
    end
  end

  return nk.json_encode(result)
end

-- RPC: subscribe to a calendar (checks visibility)
local function rpc_subscribe_calendar(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local data = nk.json_decode(payload or "{}")
  local owner_user_id = data.ownerUserId
  local calendar_id = data.calendarId
  if not owner_user_id or not calendar_id then
    return nk.json_encode({ error = "ownerUserId and calendarId required" }), nil, { code = 400, message = "Bad request" }
  end

  if owner_user_id == user_id then
    return nk.json_encode({ error = "cannot subscribe to own calendar" }), nil, { code = 400, message = "Use own list" }
  end

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = owner_user_id } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "calendar not found" }), nil, { code = 404, message = "Calendar not found" }
  end

  local cal = nk.json_decode(objects[1].value)
  if cal.visibility == "private" then
    return nk.json_encode({ error = "calendar is private" }), nil, { code = 403, message = "Private" }
  end
  if cal.visibility == "friends" then
    local friends, _, fe = nk.friends_list(user_id, 100, FRIEND_STATE_FRIEND, "")
    local is_friend = false
    if not fe and friends then
      for _, f in ipairs(friends) do
        if f.user and f.user.id == owner_user_id then is_friend = true break end
      end
    end
    if not is_friend then
      return nk.json_encode({ error = "calendar is friends-only" }), nil, { code = 403, message = "Friends only" }
    end
  end
  -- group:<id> could be checked via group_user_list here; omitted for brevity

  local now = os.time()
  local sub = {
    calendarId = calendar_id,
    ownerUserId = owner_user_id,
    displayName = data.displayName or cal.name,
    color = data.color or cal.color,
    canWrite = (cal.writeMode == "members"),
    createdAt = now
  }

  local writes = {
    {
      collection = COLLECTION_SUBSCRIPTIONS,
      key = subscription_key(owner_user_id, calendar_id),
      user_id = user_id,
      value = sub,
      permission_read = PERM_OWNER,
      permission_write = PERM_OWNER
    }
  }
  local _, write_err = nk.storage_write(writes)
  if write_err then
    return nk.json_encode({ error = "storage_write failed" }), nil, { code = 500, message = tostring(write_err) }
  end

  return nk.json_encode(sub)
end

-- RPC: unsubscribe
local function rpc_unsubscribe_calendar(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local data = nk.json_decode(payload or "{}")
  local owner_user_id = data.ownerUserId
  local calendar_id = data.calendarId
  if not owner_user_id or not calendar_id then
    return nk.json_encode({ error = "ownerUserId and calendarId required" }), nil, { code = 400, message = "Bad request" }
  end

  local key = subscription_key(owner_user_id, calendar_id)
  local del = {
    { collection = COLLECTION_SUBSCRIPTIONS, key = key, user_id = user_id }
  }
  nk.storage_delete(del)
  return nk.json_encode({ ok = true })
end

-- RPC: list events for all subscribed calendars (for GL layers)
local function rpc_list_subscribed_events(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local data = nk.json_decode(payload or "{}")
  local limit_per_cal = tonumber(data.limitPerCalendar) or 200

  local result = { calendars = {} }

  local objects, _, err = nk.storage_list(user_id, COLLECTION_SUBSCRIPTIONS, 100, "", user_id)
  if err or not objects then
    return nk.json_encode(result)
  end

  for _, r in ipairs(objects) do
    local sub = nk.json_decode(r.value)
    local owner_id = sub.ownerUserId
    local cal_id = sub.calendarId

    -- List owner's events (caller_id "" = server bypass; we verified subscription above)
    local ev_objects, ev_cursor, ev_err = nk.storage_list(owner_id, COLLECTION_CALENDAR_EVENTS, limit_per_cal, "", "")
    local events = {}
    if not ev_err and ev_objects then
      for _, er in ipairs(ev_objects) do
        if er.key and string.find(er.key, "calendar:" .. cal_id .. ":event:") then
          table.insert(events, nk.json_decode(er.value))
        end
      end
    end

    table.insert(result.calendars, {
      calendarId = cal_id,
      ownerUserId = owner_id,
      displayName = sub.displayName or "",
      color = sub.color or "#00C8FF",
      events = events
    })
  end

  return nk.json_encode(result)
end

-- RPC: send calendar invite (userId or username; viewLink/appLink stored for invitee)
local function rpc_calendar_invite(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local data = nk.json_decode(payload or "{}")
  local invitee_id = data.userId
  local username = data.username
  local calendar_id = data.calendarId
  if not calendar_id then
    return nk.json_encode({ error = "calendarId required" }), nil, { code = 400, message = "Bad request" }
  end
  if not invitee_id and (not username or username == "") then
    return nk.json_encode({ error = "userId or username required" }), nil, { code = 400, message = "Bad request" }
  end

  if not invitee_id and username then
    local users, uerr = nk.users_get_username({ username })
    if uerr or not users or #users == 0 then
      return nk.json_encode({ error = "user not found" }), nil, { code = 404, message = "User not found" }
    end
    invitee_id = users[1].user_id
  end

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = user_id } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "calendar not found" }), nil, { code = 404, message = "Calendar not found" }
  end

  local cal = nk.json_decode(objects[1].value)
  local now = os.time()
  local invite = {
    calendarId = calendar_id,
    ownerUserId = user_id,
    ownerUsername = context.username or "",
    message = data.message or ("Shared '" .. cal.name .. "' with you"),
    canWrite = data.canWrite == true,
    createdAt = now,
    viewLink = data.viewLink and tostring(data.viewLink) or nil,
    appLink = data.appLink and tostring(data.appLink) or nil
  }

  local writes = {
    {
      collection = COLLECTION_INVITES,
      key = invite_key(user_id, calendar_id),
      user_id = invitee_id,
      value = invite,
      permission_read = PERM_OWNER,
      permission_write = PERM_OWNER
    }
  }
  local _, write_err = nk.storage_write(writes)
  if write_err then
    return nk.json_encode({ error = "storage_write failed" }), nil, { code = 500, message = tostring(write_err) }
  end

  return nk.json_encode({ ok = true })
end

-- RPC: list pending calendar invites for the current user (invitee)
local function rpc_list_calendar_invites(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local objects, _, err = nk.storage_list(user_id, COLLECTION_INVITES, 100, "", user_id)
  local invites = {}
  if not err and objects then
    for _, r in ipairs(objects) do
      table.insert(invites, nk.json_decode(r.value))
    end
  end
  return nk.json_encode({ invites = invites })
end

-- RPC: accept calendar invite (creates subscription, optionally delete invite)
local function rpc_accept_calendar_invite(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" }), nil, { code = 401, message = "Unauthorized" }
  end

  local data = nk.json_decode(payload or "{}")
  local owner_user_id = data.ownerUserId
  local calendar_id = data.calendarId
  if not owner_user_id or not calendar_id then
    return nk.json_encode({ error = "ownerUserId and calendarId required" }), nil, { code = 400, message = "Bad request" }
  end

  local inv_keys = { { collection = COLLECTION_INVITES, key = invite_key(owner_user_id, calendar_id), user_id = user_id } }
  local inv_objects, inv_err = nk.storage_read(inv_keys)
  if inv_err or not inv_objects or #inv_objects == 0 then
    return nk.json_encode({ error = "invite not found" }), nil, { code = 404, message = "Invite not found" }
  end
  local invite = nk.json_decode(inv_objects[1].value)

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = owner_user_id } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "calendar not found" }), nil, { code = 404, message = "Calendar not found" }
  end

  local cal = nk.json_decode(objects[1].value)
  local now = os.time()
  local sub = {
    calendarId = calendar_id,
    ownerUserId = owner_user_id,
    displayName = data.displayName or cal.name,
    color = data.color or cal.color,
    canWrite = invite.canWrite == true,
    createdAt = now
  }

  local writes = {
    {
      collection = COLLECTION_SUBSCRIPTIONS,
      key = subscription_key(owner_user_id, calendar_id),
      user_id = user_id,
      value = sub,
      permission_read = PERM_OWNER,
      permission_write = PERM_OWNER
    }
  }
  local _, write_err = nk.storage_write(writes)
  if write_err then
    return nk.json_encode({ error = "storage_write failed" }), nil, { code = 500, message = tostring(write_err) }
  end

  nk.storage_delete(inv_keys)
  return nk.json_encode(sub)
end

function M.register(nk)
  if not nk or not nk.register_rpc then
    return
  end
  nk.register_rpc(function(context, payload) return rpc_write_calendar(nk, context, payload) end, "rpc_write_calendar")
  nk.register_rpc(function(context, payload) return rpc_list_calendars(nk, context, payload) end, "rpc_list_calendars")
  nk.register_rpc(function(context, payload) return rpc_subscribe_calendar(nk, context, payload) end, "rpc_subscribe_calendar")
  nk.register_rpc(function(context, payload) return rpc_unsubscribe_calendar(nk, context, payload) end, "rpc_unsubscribe_calendar")
  nk.register_rpc(function(context, payload) return rpc_list_subscribed_events(nk, context, payload) end, "rpc_list_subscribed_events")
  nk.register_rpc(function(context, payload) return rpc_calendar_invite(nk, context, payload) end, "rpc_calendar_invite")
  nk.register_rpc(function(context, payload) return rpc_accept_calendar_invite(nk, context, payload) end, "rpc_accept_calendar_invite")
  nk.register_rpc(function(context, payload) return rpc_list_calendar_invites(nk, context, payload) end, "rpc_list_calendar_invites")
  nk.register_rpc(function(context, payload) return rpc_get_public_calendar(nk, context, payload) end, "rpc_get_public_calendar")
end

-- Auto-register when this file is loaded by Nakama (data/modules/calendars.lua)
local nk = require("nakama")
if nk then M.register(nk) end

return M
