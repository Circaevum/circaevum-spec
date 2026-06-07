# Circaevum integration registry

Canonical list of **stackable integration leaves** for Yin adapters, Yin-portal connect buttons, Yang-portal operator panels, and **Zhong right-flower visualization**.

**Architecture (stem vs leaves, env layers, relation to seed docs):** [`ARCHITECTURE.md`](ARCHITECTURE.md)

## Stem + petals (Zhong right flower)

| Slot | Spiral idx | Role |
|------|------------|------|
| **Stem (center)** | 10 | Nakama + `integration_ingest` RPC |
| Petal 1 | 24 | First stack leaf (Garmin) |
| Petal 2 | 23 | Second leaf (Google Calendar) |
| Petal 3 | 9 | Third leaf |
| Petal 4 | 2 | Fourth leaf |
| Petal 5 | 11 | Fifth leaf |
| Petal 6 | 25 | Sixth leaf |

More than six active integrations: extra leaves appear only in the **stack view** on the stem hex (not as separate grid dots).

## Add a new leaf

1. Copy `yin/rest/_template/leaf/` → `yin/rest/{name}/`
2. Fill `leaf.json` (legal.attribution required if vendor terms say so)
3. Add entry to `registry.json` with unique `stackOrder`
4. Extend `integration_ingest.lua` allowlist for `collections`
5. Portal client + operator panel when ready
6. Deploy Lua + adapter + set `INTEGRATION_INGEST_SECRET` on Nakama

## Shared kit

`yin/rest/_kit` (`@circaevum/adapter-kit`):

- OAuth PKCE + Nakama session validation
- JSON link store
- `integration_ingest` RPC writer
- Express leaf shell

Legacy RPCs (`garmin_ingest`, `google_calendar_ingest`) remain until adapters migrate.
