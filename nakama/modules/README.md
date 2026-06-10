# Nakama Lua modules (Circaevum)

Drop-in Lua modules for the Nakama server. Copy the contents of this folder into your Nakama server’s **data/modules** directory (or the path set by `--runtime.path`).

## Droplet SSH and deploying modules

Nakama runs on a DigitalOcean Droplet. Use these steps to SSH in and deploy an updated `calendars.lua` (or any module).

**SSH into the droplet** (from your machine, with CIR or the repo as current directory):

```bash
ssh root@142.93.251.136
```

(Use your SSH key; replace with your droplet IP if different.)

**Deploy updated `calendars.lua`** (from your machine, in the repo root):

```bash
scp yang/spec/nakama/modules/calendars.lua root@142.93.251.136:/root/modules/
```

If your Nakama modules live elsewhere on the droplet, change the path after the `:` (e.g. `/root/modules/` is correct when the container mounts `/root` as `/nakama/data` and runtime path is `modules`).

**Restart Nakama** so it reloads the Lua (on the droplet, after SSH):

```bash
cd /root
docker-compose -f docker-compose-postgres.yml restart nakama
```

Or force-recreate the container:

```bash
cd /root
docker-compose -f docker-compose-postgres.yml up -d --force-recreate nakama
```

**Optional: back up the current module before overwriting**

```bash
ssh root@142.93.251.136 "cp /root/modules/calendars.lua /root/modules/calendars.lua.bak.$(date +%Y%m%d-%H%M%S)"
```

Then run the `scp` and `restart` as above.

More on the droplet (compose file, data locations, server key): [NAKAMA-SERVER-KEY-AND-STARTUP.md](../../docs/NAKAMA-SERVER-KEY-AND-STARTUP.md).

**Troubleshooting**

- **`scp` fails or "No such file or directory"**  
  Run `scp` from the **CIR repo root** (the directory that contains `yang/`). If you're in another repo, use the full path to `calendars.lua` on your machine instead of `yang/spec/nakama/modules/calendars.lua`.

- **RPC still returns "RPC function not found" after deploy**  
  1. On the droplet, confirm the file is where Nakama reads it. The container mounts `/root` as `/nakama/data`. If Nakama’s `--runtime.path` is `/nakama/data`, Lua files must be in `/root` (not `/root/modules`). Check the compose file for `--runtime.path`:
     ```bash
     ssh root@142.93.251.136 "grep -i runtime /root/docker-compose-postgres.yml"
     ```
     If there’s no `--runtime.path`, try copying the module into `/root` as well:
     ```bash
     scp yang/spec/nakama/modules/calendars.lua root@142.93.251.136:/root/
     ```
  2. Use **recreate** so the container definitely sees the new file:
     ```bash
     ssh root@142.93.251.136 "cd /root && docker-compose -f docker-compose-postgres.yml up -d --force-recreate nakama"
     ```
  3. Check Nakama logs for Lua load errors:
     ```bash
     ssh root@142.93.251.136 "docker-compose -f /root/docker-compose-postgres.yml logs --tail 50 nakama"
     ```

- **Shortlink in browser shows “Shortlink not found” or “slug resolution not configured”**  
  Shortlinks only work if the **slug registry** is configured on the server. In `calendars.lua`, `SLUG_REGISTRY_USER_ID` must be set to a real Nakama user ID (a dedicated “slug-registry” user).  
  1. Create a user in Nakama (e.g. via console or device auth) and copy their user ID.  
  2. On the droplet, set the env when starting Nakama, or edit `calendars.lua` and set `local SLUG_REGISTRY_USER_ID = "that-user-uuid"`.  
  3. Restart Nakama and redeploy `calendars.lua`.  
  After that, when someone sets a custom slug in “Get public link”, the server stores it in the registry and `rpc_resolve_calendar_slug` can resolve it. Without this, the app will show “Shortlink not found” or “slug resolution not configured” when visiting a shortlink.

- **Shortlink does nothing (blank page)**  
  The app now shows a message when resolve fails. If you still see a blank page, the app may not be loading for that path (e.g. 404). On GitHub Pages, ensure `404.html` is in the built output so `/slug` loads the app.

---

## Calendars & sharing

**File:** `calendars.lua`

- Registers when loaded (requires `nakama` and calls `M.register(nk)` at load).
- **RPCs:** `rpc_write_calendar`, `rpc_list_calendars`, `rpc_subscribe_calendar`, `rpc_unsubscribe_calendar`, `rpc_list_subscribed_events`, `rpc_calendar_invite`, `rpc_accept_calendar_invite`, `rpc_list_calendar_invites`, `rpc_get_public_calendar`, `rpc_resolve_calendar_slug`
- **Collections:** `calendars`, `calendar_events`, `calendar_subscriptions`, `calendar_invites`

**Deploy:**

1. Copy `calendars.lua` into your Nakama `data/modules/` (e.g. `data/modules/calendars.lua`).
2. Restart Nakama so the runtime loads the file.
3. From **yin-portal** (or any client with a valid session), call `client.rpc(session, 'rpc_list_calendars', '{}')` etc.

**If you get 404 on calendar RPCs:** The server is not loading the calendars module. Ensure `calendars.lua` is in the directory configured as the Nakama runtime path (e.g. `data/modules/`) and restart Nakama. Check server logs for Lua load errors.

**Schema and payloads:** See [calendars-storage-schema.md](../calendars-storage-schema.md) in this repo.

## Optional: custom init.lua

If you prefer to load the module explicitly instead of auto-register:

```lua
local nk = require("nakama")
local calendars = require("calendars")
calendars.register(nk)
```

Ensure `calendars.lua` does not call `M.register(nk)` at the end if you use this pattern (or remove the auto-register block from `calendars.lua`).

## Google Calendar ingest (server RPC)

**File:** `google_calendar_ingest.lua`

- **RPC:** `google_calendar_ingest` (legacy; prefer `integration_ingest` for new adapters).
- See `yin/rest/google-calendar-sync/README.md`.

## Integration ingest (unified RPC)

**File:** `integration_ingest.lua`

- **RPC:** `integration_ingest` — one server-only door for all stackable adapter leaves.
- Payload: `{ secret, integrationId, nakamaUserId, collection, key, value }`.
- Allowlist per `integrationId` in the Lua module; registry in `yang/spec/integrations/registry.json`.
- Set `INTEGRATION_INGEST_SECRET` on the Nakama host (falls back to legacy vendor secrets).

**Deploy:** copy `integration_ingest.lua` to `/root/modules/`, add `require("integration_ingest")` to `init.lua`, restart Nakama.

See `yang/spec/integrations/README.md` and `yin/rest/_template/leaf/`.

## Ops metrics (weekly operator reports)

**File:** `ops_metrics.lua`

- **RPC:** `ops_metrics_snapshot` (server-only via `http_key`; checks `OPS_METRICS_SECRET` env on Nakama host).
- Returns **aggregate counts** from `users` and `storage` — no emails, no event payloads.
- Pair with **`yin/rest/ops-notify`** for SMS alerts and weekly cron.

**Deploy:** copy `ops_metrics.lua` to `/root/modules/` (same as `calendars.lua`), set `OPS_METRICS_SECRET` in Nakama’s environment, restart Nakama.

See `yin/rest/ops-notify/README.md` and `yang/spec/nakama/init.lua.example` for optional signup HTTP hooks.

## Password reset (server-only)

**File:** `password_reset.lua`

- **RPCs:** `rpc_admin_email_exists`, `rpc_admin_set_password` (both server-only via `http_key`; checks `OPS_RESET_SECRET` env on Nakama host).
- `rpc_admin_set_password` looks up a user by email and resets their email-login password (re-links the same email, like the portal's change-password).
- Backs the self-serve email reset in **`yin/rest/ops-notify`**. No client may call these (rejected if `context.user_id` is set).

**Deploy:** copy `password_reset.lua` to `/root/modules/`, add `require("password_reset")` to `init.lua`, set `OPS_RESET_SECRET` in Nakama’s environment (same value as ops-notify's `.env`), restart Nakama.
