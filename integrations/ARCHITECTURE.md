# Integration stem + leaves

How **OAuth/webhook adapters** stack on Nakama in CIR today, and how that relates to older “seed” adapter docs.

## Mental model

```
                    Yin-portal (Connect / Sync buttons)
                              │  VITE_*_URL only (public)
                              ▼
              ┌───────────────────────────────────────┐
              │  Leaf services (yin/rest/*/)          │
              │  garmin-ingest · google-calendar-sync │
              │  copy from yin/rest/_template/leaf/   │
              └─────────────────┬─────────────────────┘
                                │  integration_ingest RPC
                                ▼
              ┌───────────────────────────────────────┐
              │  Stem (center)                        │
              │  Nakama + integration_ingest.lua      │
              │  INTEGRATION_INGEST_SECRET on droplet │
              └───────────────────────────────────────┘
```

| Layer | Where config lives | Examples |
|-------|-------------------|----------|
| **Stem** | Droplet Nakama compose + shared secret | `INTEGRATION_INGEST_SECRET`, `NAKAMA_*` |
| **Leaf** | Per-adapter `.env` (secrets); prod adds base URLs | `GOOGLE_CLIENT_*`; **`ADAPTER_BASE_URL`**, **`PORTAL_BASE_URL`** on droplet |
| **Portal** | `.env` (Nakama secrets) + Vite mode files | `.env.development` / `.env.production` for `VITE_*_SYNC_URL` |

Leaf adapters derive OAuth callback + portal return via **`@circaevum/adapter-kit/public-urls`** — unset base URLs → **localhost defaults** (no hopping redirect URIs in `.env`).

**OAuth redirect URI** always hits the **leaf adapter** (e.g. `gcal-sync.circaevum.com/.../callback`), not Yin-portal. **Return URL** sends the browser back to the portal (`?google=linked`, `?garmin=linked`).

Local dev uses **localhost** in leaf + portal env; production uses **separate** prod URLs at deploy time. Local `.env` is not shipped.

## Canonical registry — two-layer contract

**`registry.json` is the single source of truth for the platform view of every integration**: ids, stack order, ports, env var names, legal attribution, Zhong flower slots, portal labels, secrets lists, planned entries.

**`leaf.json`** (beside each adapter in `yin/rest/*/`) holds only the **adapter-local runtime config** — fields the running Node process needs that are not platform concerns:

| Field | Owner | Why |
|-------|-------|-----|
| `id` | both | leaf needs it at runtime; registry needs it as key |
| `version` | leaf only | per-adapter schema version |
| `rpc` | leaf only | Nakama RPC name the adapter calls |
| `adapter.port` | both | registry for ops/Zhong; leaf for `process.env.PORT` fallback |
| `adapter.storePath` | leaf only | local filesystem path to JSON token store |
| `oauth.*` | leaf only | vendor-specific OAuth endpoints & params used by the running server |

Everything else (`name`, `status`, `stackOrder`, `domain`, `modes`, `collections`, `portal`, `operator`, `legal`, `secrets`) lives **only in `registry.json`**. Do not copy these into `leaf.json`.

The template server (`yin/rest/_template/leaf/server.js`) reads `leaf.json` for `id`, `adapter.port`, `adapter.storePath`, and `oauth.*`. Real adapters (garmin-ingest, google-calendar-sync) implement their own `oauth.js` / `store.js` modules; their `leaf.json` is documentation-consistent but not read at runtime.

- **`README.md`** — stem hex (10) + six petal indices for Zhong right flower

Shared code: **`yin/rest/_kit`** (`@circaevum/adapter-kit`) — OAuth PKCE, JSON link store, `integration_ingest` writer, optional Express shell.

New leaf checklist: copy **`yin/rest/_template/leaf/`** → register in `registry.json` → allow collections in **`integration_ingest.lua`** → portal client + operator panel when ready.

Legacy per-vendor RPCs (`garmin_ingest`, `google_calendar_ingest`) remain deployed; new writes prefer **`integration_ingest`** with `integrationId`.

## Zhong visualization

Right flower **stem** (spiral index **10**) = Nakama spine. **Petals** 24, 23, 9, 2, 11, 25 = first six registry leaves. Extra integrations stack on the stem in **`IntegrationLeafStack`** only.

## Relation to older adapter docs

| Doc | Era | Idea |
|-----|-----|------|
| [`yang/web/docs/architecture/ADAPTER_ARCHITECTURE.md`](../../web/docs/architecture/ADAPTER_ARCHITECTURE.md) | Yin/Yang **seeds** in GL repo | Pluggable `yin-seed` / `yang-seed` interfaces, Zhong as browser API contract |
| **This stem + leaf system** | CIR **Yin/rest** services | Concrete Node adapters + Nakama RPC + registry + `@circaevum/adapter-kit` |

Both aim at **pluggable integrations** without forking the GL or portal. The leaf system is the **operational** layer (deploy, OAuth, secrets, operator UI). The seed doc is the **conceptual** GL/backend interface layer.

### Alignment with circaevum-spec / three-circa (Patrick)

`registry.json` is now the canonical adapter manifest for CIR ingest adapters. The remaining open question is whether this registry should be referenced from `circaevum-spec` or `three-circa` (for the GL/seed interface layer), and how it maps to the `yin-seed` adapter interfaces in `ADAPTER_ARCHITECTURE.md`. Until that cross-repo alignment happens, treat **`yang/spec/integrations/registry.json`** as authoritative for all ingest leaves.
