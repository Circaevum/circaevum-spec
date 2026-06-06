--[[
  Circaevum Calendars & Sharing – Nakama Lua module
  Register in init.lua: require("modules.calendars").register(nk)
  Collections: calendars, calendar_events, calendar_subscriptions, calendar_invites, slug_registry, share_bundles
  Shortlinks: set env SLUG_REGISTRY_USER_ID to a dedicated user's ID (owner of slug_registry keys) for /slug resolution.
]]

local M = {}

local COLLECTION_CALENDARS = "calendars"
local COLLECTION_CALENDAR_EVENTS = "calendar_events"
local COLLECTION_SUBSCRIPTIONS = "calendar_subscriptions"
local COLLECTION_INVITES = "calendar_invites"
local COLLECTION_SLUG_REGISTRY = "slug_registry"
local COLLECTION_SHARE_BUNDLES = "share_bundles"

-- Slug shortlinks: one global registry. Create a user (e.g. slug-registry) and set SLUG_REGISTRY_USER_ID in server config to that user's ID.
local SLUG_REGISTRY_USER_ID = "0dce23e0-9f1e-423f-9c1c-1067860efd71"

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

local function bundle_key(bundle_id)
  return "bundle:" .. bundle_id
end

local function decode_storage_value(nk, r)
  if not r or r.value == nil then return nil end
  if type(r.value) == "table" then
    return r.value
  end
  if type(r.value) == "string" then
    local ok, decoded = pcall(nk.json_decode, r.value)
    if ok and decoded ~= nil then return decoded end
    return nil
  end
  return nil
end

-- Case/trim-insensitive compare for calendar layer name vs event category/layerId (public share fallback).
local function norm_layer_key(s)
  if s == nil then return "" end
  local t = string.lower(string.gsub(tostring(s), "^%s*(.-)%s*$", "%1"))
  return t
end

-- Collect events for one public calendar (same logic as rpc_get_public_calendar body).
-- pcall: one bad storage row or list quirk must not return HTTP 500 for public links.
-- storage_list returns one page only; paginate with cursor or matching rows past the first page are missed.
local function collect_public_calendar_events(nk, owner_id, calendar_id, cal, limit)
  local lim = limit
  if type(lim) ~= "number" or lim ~= lim or lim < 1 then
    lim = 500
  end
  lim = math.min(math.max(math.floor(lim), 1), 1000)
  local list_page = 100
  local max_rows_scanned = 10000

  local ok, events, coll_stats = pcall(function()
    local out = {}
    local caller_id = ""
    local prefix = "calendar:" .. tostring(calendar_id or "") .. ":event:"
    local scanned = 0
    local stats = {
      calendarId = tostring(calendar_id or ""),
      ownerId = tostring(owner_id or ""),
      limit = lim,
      listPageSize = list_page,
      maxRowsScannedCap = max_rows_scanned,
      calendarName = cal and cal.name or "",
      calendarNameNorm = norm_layer_key(cal and cal.name or ""),
      calendarEventsPages = 0,
      calendarEventsRowsScanned = 0,
      calendarEventsMatched = 0,
      usedGenericEventsFallback = false,
      genericEventsPages = 0,
      genericEventsRowsScanned = 0,
      genericEventsMatched = 0,
      collectSource = "none",
    }

    local ev_cursor = ""
    while true do
      stats.calendarEventsPages = stats.calendarEventsPages + 1
      local ev_objects, next_c, ev_err = nk.storage_list(owner_id, COLLECTION_CALENDAR_EVENTS, list_page, ev_cursor, caller_id)
      if ev_err or not ev_objects or type(ev_objects) ~= "table" or #ev_objects == 0 then
        break
      end
      for _, er in ipairs(ev_objects) do
        scanned = scanned + 1
        stats.calendarEventsRowsScanned = stats.calendarEventsRowsScanned + 1
        if scanned > max_rows_scanned then
          break
        end
        if er and type(er.key) == "string" and string.find(er.key, prefix, 1, true) then
          local ev = decode_storage_value(nk, er)
          if ev and type(ev) == "table" then
            table.insert(out, ev)
            if #out >= lim then
              break
            end
          end
        end
      end
      if #out >= lim or scanned > max_rows_scanned then
        break
      end
      ev_cursor = next_c
      if not ev_cursor or ev_cursor == "" then
        break
      end
    end

    stats.calendarEventsMatched = #out

    if #out == 0 then
      stats.usedGenericEventsFallback = true
      local cal_name = cal and cal.name or ""
      local cal_key = norm_layer_key(cal_name)
      local cid = tostring(calendar_id or "")
      -- Match yin-portal DEFAULT_LAYER_NAME: stored events often omit category (nil) for the Default layer.
      local function event_category_norm_key(ev)
        if type(ev) ~= "table" then return norm_layer_key("Default") end
        local c = ev.category
        if c ~= nil and tostring(c) ~= "" then
          return norm_layer_key(tostring(c))
        end
        if type(ev.categories) == "table" and #ev.categories > 0 then
          local z = tostring(ev.categories[1] or "")
          if z ~= "" then return norm_layer_key(z) end
        elseif type(ev.categories) == "string" and tostring(ev.categories) ~= "" then
          return norm_layer_key(ev.categories)
        end
        return norm_layer_key("Default")
      end
      scanned = 0
      ev_cursor = ""
      while true do
        stats.genericEventsPages = stats.genericEventsPages + 1
        local generic_events, next_c2, ev_err2 = nk.storage_list(owner_id, "events", list_page, ev_cursor, caller_id)
        if ev_err2 or not generic_events or type(generic_events) ~= "table" or #generic_events == 0 then
          break
        end
        for _, er in ipairs(generic_events) do
          scanned = scanned + 1
          stats.genericEventsRowsScanned = stats.genericEventsRowsScanned + 1
          if scanned > max_rows_scanned then
            break
          end
          local ev = decode_storage_value(nk, er)
          if ev and type(ev) == "table" then
            local ev_cal = tostring(ev.calendarId or "")
            local by_id = (cid ~= "" and ev_cal ~= "" and ev_cal == cid)
            local ev_layer = tostring(ev.layerId or "")
            local ev_cat_k = event_category_norm_key(ev)
            local in_calendar = by_id or ((cal_key ~= "") and (
              norm_layer_key(ev_layer) == cal_key or ev_cat_k == cal_key
            ))
            if in_calendar then
              if not ev.color and cal and cal.color then
                ev.color = cal.color
              end
              if not ev.layerId or tostring(ev.layerId) == "" then
                ev.layerId = cal_name ~= "" and cal_name or "Default"
              end
              table.insert(out, ev)
              if #out >= lim then
                break
              end
            end
          end
        end
        if #out >= lim or scanned > max_rows_scanned then
          break
        end
        ev_cursor = next_c2
        if not ev_cursor or ev_cursor == "" then
          break
        end
      end
      stats.genericEventsMatched = #out
    end

    if #out > 0 then
      stats.collectSource = stats.usedGenericEventsFallback and "generic_events" or "calendar_events"
    else
      stats.collectSource = "none"
    end

    return out, stats
  end)

  if ok and type(events) == "table" then
    return events, coll_stats
  end
  nk.logger_error("collect_public_calendar_events failed: " .. tostring(events))
  return {}, { collectSource = "error", luaError = tostring(events) }
end

-- Force a JSON array (dense list); sparse/non-sequential Lua tables encode as objects and break JS Array.isArray.
local function coerce_events_json_array(events)
  if type(events) ~= "table" then
    return {}
  end
  local out = {}
  for i = 1, #events do
    table.insert(out, events[i])
  end
  return out
end

-- Avoid HTTP 500: one bad storage blob or non-encodable value must not crash the RPC.
local function json_encode_public_calendar_response(nk, cal, events, collect_debug)
  local ev_list = coerce_events_json_array(events)
  local body = { calendar = cal, events = ev_list }
  if type(collect_debug) == "table" then
    body._debug = collect_debug
  end
  local ok, encoded = pcall(nk.json_encode, body)
  if ok then return encoded end
  nk.logger_info(("rpc_get_public_calendar: json_encode failed (%s); retrying minimal calendar"):format(tostring(encoded)))
  local mini = {
    id = cal.id,
    ownerUserId = cal.ownerUserId,
    name = cal.name,
    color = cal.color,
    visibility = cal.visibility,
    slug = cal.slug,
  }
  local mini_body = { calendar = mini, events = {} }
  if type(collect_debug) == "table" then
    mini_body._debug = collect_debug
  end
  ok, encoded = pcall(nk.json_encode, mini_body)
  if ok then return encoded end
  nk.logger_error("rpc_get_public_calendar: minimal json_encode failed: " .. tostring(encoded))
  return nk.json_encode({ error = "could not serialize calendar data" })
end

local function json_encode_public_bundle_response(nk, bundle_meta, layers)
  local ok, encoded = pcall(nk.json_encode, { bundle = bundle_meta, layers = layers })
  if ok then return encoded end
  nk.logger_info(("rpc_get_public_bundle: json_encode failed (%s); retrying bundle metadata only"):format(tostring(encoded)))
  ok, encoded = pcall(nk.json_encode, { bundle = bundle_meta, layers = {} })
  if ok then return encoded end
  nk.logger_error("rpc_get_public_bundle: fallback json_encode failed: " .. tostring(encoded))
  return nk.json_encode({ error = "could not serialize bundle data" })
end

-- Normalize slug: lowercase, only [a-z0-9-], max 80 chars.
local function normalize_slug(s)
  if type(s) ~= "string" or s == "" then return nil end
  local t = string.lower(s):gsub("[^a-z0-9%-]", ""):gsub("%-+", "-"):gsub("^%-", ""):gsub("%-$", "")
  if t == "" or #t > 80 then return nil end
  return t
end

-- RPC: create or update calendar
local function rpc_write_calendar(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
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
      return nk.json_encode({ error = "calendar not found" })
    end
    existing = decode_storage_value(nk, objects[1])
    if existing.ownerUserId ~= user_id then
      return nk.json_encode({ error = "forbidden" })
    end
    calendar_id = existing.id
  else
    calendar_id = nk.uuid_v4()
  end

  local slug_value = nil
  if data.slug ~= nil and data.slug ~= "" then
    slug_value = normalize_slug(data.slug)
  elseif is_update and existing and existing.slug then
    slug_value = existing.slug
  end

  if slug_value and SLUG_REGISTRY_USER_ID ~= "" then
    local reg_keys = { { collection = COLLECTION_SLUG_REGISTRY, key = slug_value, user_id = SLUG_REGISTRY_USER_ID } }
    local reg_objects, reg_err = nk.storage_read(reg_keys)
    if not reg_err and reg_objects and #reg_objects > 0 then
      local entry = decode_storage_value(nk, reg_objects[1])
      if entry and (entry.calendarId ~= calendar_id or entry.ownerId ~= user_id) then
        return nk.json_encode({ error = "slug already in use" })
      end
    end
  end

  -- If a calendar changes slug we used to delete the old registry entry here, but
  -- `storage_delete` can throw when the key is missing or version checks fail, which
  -- would cause `rpc_write_calendar` to return 500. To keep writes robust we skip
  -- hard-deleting the old slug; at worst an old slug continues to resolve to the
  -- same calendar until it is reused.

  local calendar = {
    id = calendar_id,
    ownerUserId = user_id,
    name = name,
    color = data.color or "#00C8FF",
    source = data.source or "native",
    visibility = data.visibility or "private",
    writeMode = data.writeMode or "owner",
    slug = slug_value,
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
    return nk.json_encode({ error = "storage_write failed: " .. tostring(write_err) })
  end

  if slug_value and SLUG_REGISTRY_USER_ID ~= "" then
    local reg_writes = {
      {
        collection = COLLECTION_SLUG_REGISTRY,
        key = slug_value,
        user_id = SLUG_REGISTRY_USER_ID,
        value = { calendarId = calendar_id, ownerId = user_id, kind = "calendar" },
        permission_read = PERM_PUBLIC_READ,
        permission_write = PERM_OWNER
      }
    }
    nk.storage_write(reg_writes)
  end

  return nk.json_encode(calendar)
end

-- RPC: resolve slug (no auth required; use guest session).
-- Payload: { slug }. Returns { kind: "calendar", calendarId, ownerId } or { kind: "bundle", bundleId, ownerId }.
-- Legacy clients: still receive calendarId when kind is calendar.
local function rpc_resolve_calendar_slug(nk, context, payload)
  local data = nk.json_decode(payload or "{}")
  local slug = normalize_slug(data.slug)
  if not slug then
    return nk.json_encode({ error = "invalid or missing slug" })
  end
  if SLUG_REGISTRY_USER_ID == "" then
    return nk.json_encode({ error = "slug resolution not configured" })
  end
  local keys = { { collection = COLLECTION_SLUG_REGISTRY, key = slug, user_id = SLUG_REGISTRY_USER_ID } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "slug not found" })
  end
  local entry = decode_storage_value(nk, objects[1])
  if not entry or not entry.ownerId then
    return nk.json_encode({ error = "slug not found" })
  end
  if entry.bundleId and entry.bundleId ~= "" and (entry.kind == "bundle" or not entry.calendarId or entry.calendarId == "") then
    return nk.json_encode({ kind = "bundle", bundleId = entry.bundleId, ownerId = entry.ownerId })
  end
  if entry.calendarId and entry.calendarId ~= "" then
    return nk.json_encode({ kind = "calendar", calendarId = entry.calendarId, ownerId = entry.ownerId })
  end
  return nk.json_encode({ error = "slug not found" })
end

-- RPC: get a calendar and its events without auth; only succeeds if calendar visibility is "public"
-- Callable with any session (e.g. guest). Payload: { calendarId, ownerId }. Returns { calendar, events }.
local function rpc_get_public_calendar(nk, context, payload)
  local outer_ok, encoded = pcall(function()
    local parse_ok, data = pcall(nk.json_decode, payload or "{}")
    if not parse_ok or type(data) ~= "table" then
      return nk.json_encode({ error = "invalid payload" })
    end
    local calendar_id = data.calendarId
    local owner_id = data.ownerId
    if not calendar_id or calendar_id == "" or not owner_id or owner_id == "" then
      return nk.json_encode({ error = "calendarId and ownerId required" })
    end

    local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = owner_id } }
    local objects, err = nk.storage_read(keys)
    if err or not objects or #objects == 0 then
      return nk.json_encode({ error = "calendar not found" })
    end

    local cal = decode_storage_value(nk, objects[1])
    if not cal or type(cal) ~= "table" then
      return nk.json_encode({ error = "calendar not found" })
    end
    if cal.visibility ~= "public" then
      return nk.json_encode({ error = "calendar is not public" })
    end

    local limit = math.min(tonumber(data.limit) or 500, 1000)
    local events, coll_stats = collect_public_calendar_events(nk, owner_id, calendar_id, cal, limit)
    local debug_rpc = data.debug == true
    if debug_rpc and type(coll_stats) == "table" then
      nk.logger_info("rpc_get_public_calendar collect: " .. nk.json_encode(coll_stats))
    end
    local attach_debug = debug_rpc and coll_stats or nil

    return json_encode_public_calendar_response(nk, cal, events, attach_debug)
  end)

  if outer_ok and type(encoded) == "string" then
    return encoded
  end
  nk.logger_error("rpc_get_public_calendar failed: " .. tostring(encoded))
  return nk.json_encode({ error = "internal error; check Nakama logs" })
end

-- RPC: create a public bundle of multiple calendars (same owner). Makes each calendar public.
-- Payload: { name, calendarIds: string[], slug? }. Returns bundle object.
local function rpc_write_share_bundle(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local name = data.name or "Shared calendars"
  local ids = data.calendarIds
  if type(ids) ~= "table" or #ids == 0 then
    return nk.json_encode({ error = "calendarIds must be a non-empty array" })
  end
  if #ids > 25 then
    return nk.json_encode({ error = "too many calendars (max 25)" })
  end

  local now = os.time()
  local bundle_id = nk.uuid_v4()
  local slug_value = nil
  if data.slug ~= nil and data.slug ~= "" then
    slug_value = normalize_slug(data.slug)
  end

  if slug_value and SLUG_REGISTRY_USER_ID ~= "" then
    local reg_keys = { { collection = COLLECTION_SLUG_REGISTRY, key = slug_value, user_id = SLUG_REGISTRY_USER_ID } }
    local reg_objects, reg_err = nk.storage_read(reg_keys)
    if not reg_err and reg_objects and #reg_objects > 0 then
      local entry = decode_storage_value(nk, reg_objects[1])
      -- One slug per target; bundles are always new IDs here (no update path yet).
      if entry and (entry.calendarId or entry.bundleId) then
        return nk.json_encode({ error = "slug already in use" })
      end
    end
  end

  local seen = {}
  for _, cid in ipairs(ids) do
    local c = tostring(cid or "")
    if c == "" or seen[c] then
      return nk.json_encode({ error = "invalid or duplicate calendarId in list" })
    end
    seen[c] = true
    local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(c), user_id = user_id } }
    local objects, err = nk.storage_read(keys)
    if err or not objects or #objects == 0 then
      return nk.json_encode({ error = "calendar not found: " .. c })
    end
    local cal = decode_storage_value(nk, objects[1])
    if not cal or cal.ownerUserId ~= user_id then
      return nk.json_encode({ error = "forbidden for calendar: " .. c })
    end
    cal.visibility = "public"
    cal.updatedAt = now
    local writes = {
      {
        collection = COLLECTION_CALENDARS,
        key = calendar_key(c),
        user_id = user_id,
        value = cal,
        permission_read = PERM_PUBLIC_READ,
        permission_write = PERM_OWNER
      }
    }
    local _, werr = nk.storage_write(writes)
    if werr then
      return nk.json_encode({ error = "failed to update calendar: " .. tostring(werr) })
    end
  end

  local bundle = {
    id = bundle_id,
    ownerUserId = user_id,
    name = name,
    calendarIds = ids,
    visibility = "public",
    slug = slug_value,
    createdAt = now,
    updatedAt = now
  }

  local bwrites = {
    {
      collection = COLLECTION_SHARE_BUNDLES,
      key = bundle_key(bundle_id),
      user_id = user_id,
      value = bundle,
      permission_read = PERM_PUBLIC_READ,
      permission_write = PERM_OWNER
    }
  }
  local _, berr = nk.storage_write(bwrites)
  if berr then
    return nk.json_encode({ error = "failed to save bundle: " .. tostring(berr) })
  end

  if slug_value and SLUG_REGISTRY_USER_ID ~= "" then
    local reg_writes = {
      {
        collection = COLLECTION_SLUG_REGISTRY,
        key = slug_value,
        user_id = SLUG_REGISTRY_USER_ID,
        value = { bundleId = bundle_id, ownerId = user_id, kind = "bundle" },
        permission_read = PERM_PUBLIC_READ,
        permission_write = PERM_OWNER
      }
    }
    nk.storage_write(reg_writes)
  end

  return nk.json_encode(bundle)
end

-- RPC: read a public bundle (guest session ok). Returns layers with events for viewer toggles.
local function rpc_get_public_bundle(nk, context, payload)
  local outer_ok, encoded = pcall(function()
    local parse_ok, data = pcall(nk.json_decode, payload or "{}")
    if not parse_ok or type(data) ~= "table" then
      return nk.json_encode({ error = "invalid payload" })
    end
    local bundle_id = data.bundleId
    local owner_id = data.ownerId
    if not bundle_id or bundle_id == "" or not owner_id or owner_id == "" then
      return nk.json_encode({ error = "bundleId and ownerId required" })
    end

    local bkeys = { { collection = COLLECTION_SHARE_BUNDLES, key = bundle_key(bundle_id), user_id = owner_id } }
    local bobjects, berr = nk.storage_read(bkeys)
    if berr or not bobjects or #bobjects == 0 then
      return nk.json_encode({ error = "bundle not found" })
    end
    local bun = decode_storage_value(nk, bobjects[1])
    if not bun or type(bun) ~= "table" or bun.visibility ~= "public" then
      return nk.json_encode({ error = "bundle is not public" })
    end

    local limit = math.min(tonumber(data.limit) or 400, 1000)
    local layers = {}
    local ids = bun.calendarIds or {}
    for _, cid in ipairs(ids) do
      local c = tostring(cid or "")
      if c ~= "" then
        local ckeys = { { collection = COLLECTION_CALENDARS, key = calendar_key(c), user_id = owner_id } }
        local cobjects, cerr = nk.storage_read(ckeys)
        if not cerr and cobjects and #cobjects > 0 then
          local cal = decode_storage_value(nk, cobjects[1])
          if cal and type(cal) == "table" and cal.visibility == "public" then
            local evs = collect_public_calendar_events(nk, owner_id, c, cal, limit)
            table.insert(layers, {
              calendarId = c,
              name = cal.name or "Layer",
              color = cal.color or "#00C8FF",
              events = coerce_events_json_array(evs)
            })
          end
        end
      end
    end

    local bundle_meta = { id = bun.id, name = bun.name, ownerUserId = bun.ownerUserId }
    return json_encode_public_bundle_response(nk, bundle_meta, layers)
  end)

  if outer_ok and type(encoded) == "string" then
    return encoded
  end
  nk.logger_error("rpc_get_public_bundle failed: " .. tostring(encoded))
  return nk.json_encode({ error = "internal error; check Nakama logs" })
end

-- RPC: list own, subscribed, and optionally discoverable calendars
local function rpc_list_calendars(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local include_discoverable = data.includeDiscoverable == true

  local result = { own = {}, subscribed = {}, discoverable = {}, ownShareBundles = {} }

  -- Own calendars
  local objects, cursor, err = nk.storage_list(user_id, COLLECTION_CALENDARS, 100, "", user_id)
  if not err and objects then
    for _, r in ipairs(objects) do
      local cal = decode_storage_value(nk, r)
      if cal then table.insert(result.own, cal) end
    end
  end

  -- Own share bundles (multi-calendar shortlink slug is stored on the bundle row)
  objects, cursor, err = nk.storage_list(user_id, COLLECTION_SHARE_BUNDLES, 100, "", user_id)
  if not err and objects then
    for _, r in ipairs(objects) do
      local bun = decode_storage_value(nk, r)
      if bun and bun.id and bun.id ~= "" then
        table.insert(result.ownShareBundles, {
          id = bun.id,
          name = bun.name,
          slug = bun.slug,
          calendarIds = bun.calendarIds or {},
          visibility = bun.visibility or "public",
        })
      end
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

-- RPC: delete a calendar owned by the caller (by id or by layer name). Removes calendar record,
-- all calendar_events for that id, and slug registry entry when configured. Does not delete generic `events` storage (client does that).
local function rpc_delete_calendar(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local calendar_id = data.calendarId
  local name_wanted = data.name
  if (not calendar_id or calendar_id == "") and (not name_wanted or name_wanted == "") then
    return nk.json_encode({ error = "calendarId or name required" })
  end

  if not calendar_id or calendar_id == "" then
    local cal_key = norm_layer_key(name_wanted)
    local objects, _, err = nk.storage_list(user_id, COLLECTION_CALENDARS, 200, "", user_id)
    if err or not objects then
      return nk.json_encode({ error = "failed to list calendars" })
    end
    for _, r in ipairs(objects) do
      local cal = decode_storage_value(nk, r)
      if cal and cal.id and norm_layer_key(cal.name) == cal_key then
        calendar_id = cal.id
        break
      end
    end
    if not calendar_id or calendar_id == "" then
      return nk.json_encode({ ok = true, deleted = false, reason = "no matching calendar" })
    end
  end

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = user_id } }
  local objects, read_err = nk.storage_read(keys)
  if read_err or not objects or #objects == 0 then
    return nk.json_encode({ ok = true, deleted = false, reason = "calendar not found" })
  end
  local cal = decode_storage_value(nk, objects[1])
  if not cal or cal.ownerUserId ~= user_id then
    return nk.json_encode({ error = "forbidden" })
  end

  local slug_clear = nil
  if cal.slug and cal.slug ~= "" then
    slug_clear = normalize_slug(tostring(cal.slug))
  end

  local prefix = "calendar:" .. calendar_id .. ":event:"
  local ev_cursor = ""
  while true do
    local ev_objects, next_c, ev_err = nk.storage_list(user_id, COLLECTION_CALENDAR_EVENTS, 100, ev_cursor, user_id)
    if ev_err or not ev_objects or #ev_objects == 0 then
      break
    end
    local batch = {}
    for _, er in ipairs(ev_objects) do
      if er.key and string.find(er.key, prefix, 1, true) then
        table.insert(batch, { collection = COLLECTION_CALENDAR_EVENTS, key = er.key, user_id = user_id })
      end
    end
    if #batch > 0 then
      nk.storage_delete(batch)
    end
    if not next_c or next_c == "" then
      break
    end
    ev_cursor = next_c
  end

  nk.storage_delete({ { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = user_id } })

  if slug_clear and SLUG_REGISTRY_USER_ID ~= "" then
    nk.storage_delete({ { collection = COLLECTION_SLUG_REGISTRY, key = slug_clear, user_id = SLUG_REGISTRY_USER_ID } })
  end

  return nk.json_encode({ ok = true, deleted = true, calendarId = calendar_id })
end

-- RPC: subscribe to a calendar (checks visibility)
local function rpc_subscribe_calendar(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local owner_user_id = data.ownerUserId
  local calendar_id = data.calendarId
  if not owner_user_id or not calendar_id then
    return nk.json_encode({ error = "ownerUserId and calendarId required" })
  end

  if owner_user_id == user_id then
    return nk.json_encode({ error = "cannot subscribe to own calendar" })
  end

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = owner_user_id } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "calendar not found" })
  end

  local cal = decode_storage_value(nk, objects[1])
  if not cal then
    return nk.json_encode({ error = "calendar not found" })
  end
  if cal.visibility == "private" then
    return nk.json_encode({ error = "calendar is private" })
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
      return nk.json_encode({ error = "calendar is friends-only" })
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
    return nk.json_encode({ error = "storage_write failed: " .. tostring(write_err) })
  end

  return nk.json_encode(sub)
end

-- RPC: unsubscribe
local function rpc_unsubscribe_calendar(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local owner_user_id = data.ownerUserId
  local calendar_id = data.calendarId
  if not owner_user_id or not calendar_id then
    return nk.json_encode({ error = "ownerUserId and calendarId required" })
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
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local limit_per_cal = tonumber(data.limitPerCalendar) or 200

  local result = { calendars = {} }

  local objects, _, err = nk.storage_list(user_id, COLLECTION_SUBSCRIPTIONS, 100, "", user_id)
  if err or not objects then
    return nk.json_encode(result)
  end

  for _, r in ipairs(objects) do
    local sub = decode_storage_value(nk, r)
    if sub then
      local owner_id = sub.ownerUserId
      local cal_id = sub.calendarId

      -- List owner's events (caller_id "" = server bypass; we verified subscription above)
      local ev_objects, ev_cursor, ev_err = nk.storage_list(owner_id, COLLECTION_CALENDAR_EVENTS, limit_per_cal, "", "")
      local events = {}
      if not ev_err and ev_objects then
        for _, er in ipairs(ev_objects) do
          if er.key and string.find(er.key, "calendar:" .. cal_id .. ":event:") then
            local ev = decode_storage_value(nk, er)
            if ev then table.insert(events, ev) end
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
  end

  return nk.json_encode(result)
end

-- RPC: send calendar invite (userId or username; viewLink/appLink stored for invitee)
local function rpc_calendar_invite(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local invitee_id = data.userId
  local username = data.username
  local calendar_id = data.calendarId
  if not calendar_id then
    return nk.json_encode({ error = "calendarId required" })
  end
  if not invitee_id and (not username or username == "") then
    return nk.json_encode({ error = "userId or username required" })
  end

  if not invitee_id and username then
    local users, uerr = nk.users_get_username({ username })
    if uerr or not users or #users == 0 then
      return nk.json_encode({ error = "user not found" })
    end
    invitee_id = users[1].user_id
  end

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = user_id } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "calendar not found" })
  end

  local cal = decode_storage_value(nk, objects[1])
  if not cal then
    return nk.json_encode({ error = "calendar not found" })
  end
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
    return nk.json_encode({ error = "storage_write failed: " .. tostring(write_err) })
  end

  return nk.json_encode({ ok = true })
end

-- RPC: list pending calendar invites for the current user (invitee)
local function rpc_list_calendar_invites(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local objects, _, err = nk.storage_list(user_id, COLLECTION_INVITES, 100, "", user_id)
  local invites = {}
  if not err and objects then
    for _, r in ipairs(objects) do
      local inv = decode_storage_value(nk, r)
      if inv then table.insert(invites, inv) end
    end
  end
  return nk.json_encode({ invites = invites })
end

-- RPC: accept calendar invite (creates subscription, optionally delete invite)
local function rpc_accept_calendar_invite(nk, context, payload)
  local user_id = get_caller_id(context)
  if not user_id then
    return nk.json_encode({ error = "unauthorized" })
  end

  local data = nk.json_decode(payload or "{}")
  local owner_user_id = data.ownerUserId
  local calendar_id = data.calendarId
  if not owner_user_id or not calendar_id then
    return nk.json_encode({ error = "ownerUserId and calendarId required" })
  end

  local inv_keys = { { collection = COLLECTION_INVITES, key = invite_key(owner_user_id, calendar_id), user_id = user_id } }
  local inv_objects, inv_err = nk.storage_read(inv_keys)
  if inv_err or not inv_objects or #inv_objects == 0 then
    return nk.json_encode({ error = "invite not found" })
  end
  local invite = decode_storage_value(nk, inv_objects[1])
  if not invite then
    return nk.json_encode({ error = "invite not found" })
  end

  local keys = { { collection = COLLECTION_CALENDARS, key = calendar_key(calendar_id), user_id = owner_user_id } }
  local objects, err = nk.storage_read(keys)
  if err or not objects or #objects == 0 then
    return nk.json_encode({ error = "calendar not found" })
  end

  local cal = decode_storage_value(nk, objects[1])
  if not cal then
    return nk.json_encode({ error = "calendar not found" })
  end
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
    return nk.json_encode({ error = "storage_write failed: " .. tostring(write_err) })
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
  nk.register_rpc(function(context, payload) return rpc_delete_calendar(nk, context, payload) end, "rpc_delete_calendar")
  nk.register_rpc(function(context, payload) return rpc_subscribe_calendar(nk, context, payload) end, "rpc_subscribe_calendar")
  nk.register_rpc(function(context, payload) return rpc_unsubscribe_calendar(nk, context, payload) end, "rpc_unsubscribe_calendar")
  nk.register_rpc(function(context, payload) return rpc_list_subscribed_events(nk, context, payload) end, "rpc_list_subscribed_events")
  nk.register_rpc(function(context, payload) return rpc_calendar_invite(nk, context, payload) end, "rpc_calendar_invite")
  nk.register_rpc(function(context, payload) return rpc_accept_calendar_invite(nk, context, payload) end, "rpc_accept_calendar_invite")
  nk.register_rpc(function(context, payload) return rpc_list_calendar_invites(nk, context, payload) end, "rpc_list_calendar_invites")
  nk.register_rpc(function(context, payload) return rpc_get_public_calendar(nk, context, payload) end, "rpc_get_public_calendar")
  nk.register_rpc(function(context, payload) return rpc_get_public_bundle(nk, context, payload) end, "rpc_get_public_bundle")
  nk.register_rpc(function(context, payload) return rpc_write_share_bundle(nk, context, payload) end, "rpc_write_share_bundle")
  nk.register_rpc(function(context, payload) return rpc_resolve_calendar_slug(nk, context, payload) end, "rpc_resolve_calendar_slug")
end

-- Auto-register when this file is loaded by Nakama (data/modules/calendars.lua)
local nk = require("nakama")
if nk then M.register(nk) end

return M
