# gitsalin

**Mirror your git repositories to any number of destinations, automatically.**

`Ruby 4.0` · `Rails 8.1` · `Docker`

gitsalin gives a team a single, reliable place to declare "this repository should exist,
identically, on these other remotes" and then keeps that true automatically. Push once to
your primary remote; gitsalin propagates every branch and tag to your mirrors within
seconds. No manual `git push` to five places, no brittle cron scripts, no forgotten remotes.

![gitsalin demo](assets/demo.gif)

## Why mirror

Teams increasingly keep the same repository on more than one host:

- **Redundancy and disaster recovery**: a mirror on a second provider survives an outage
  or an account loss.
- **Migration in progress**: moving from GitHub to self-hosted Gitea or GitLab without a
  hard cutover.
- **Access boundaries**: an internal mirror for CI that cannot reach the public internet.
- **Vendor independence**: avoid lock-in by continuously replicating to an alternative.

Today this is usually done with ad-hoc `git push --mirror` scripts, CI jobs, or paid
provider features: fragile, hard to observe, and easy to misconfigure (an accidental
`--mirror` deletes refs on the destination). gitsalin makes mirroring a first-class,
observable, self-hosted service instead.

## Features

- **Automatic mirroring**: branches and tags sync to one or more destinations, triggered
  by webhook, on a schedule, or on demand.
- **Safe by default**: propagation is additive-only; gitsalin never deletes a ref on a
  destination.
- **Exact mirror mode (opt-in)**: per repository, make destinations match the source
  exactly. Branches and tags are force-pushed, and ones removed from the source are
  deleted on the destination. Turning it on requires typing the repository name.
- **Provider-agnostic**: any git URL works as a source or a destination.
- **Multi-user**: one self-hosted instance, with every user's repositories, remotes, and
  secrets kept isolated.
- **Secure credentials**: PAT and SSH credentials, encrypted at rest and redacted from
  logs.
- **Observable**: every sync has status, timing, and logs; failures notify the owner.
- **Easy to run**: `docker compose up` brings up the whole stack on a single host.
- **API and MCP server**: a JSON API and a built-in MCP server expose repositories,
  destinations, credentials, and syncs to scripts and AI agents, not just the web UI.

## Tech stack

**Backend**
- Ruby 4.0, Rails 8.1
- [Apache CouchDB](https://couchdb.apache.org/) as the system of record, via a small
  in-house document-model layer (no ActiveRecord/SQL)
- [KeyDB](https://docs.keydb.dev/) as the Sidekiq broker and per-repository lock store
- Sidekiq for background sync jobs
- Faraday for outbound HTTP to git providers

**Frontend**
- Server-rendered ERB views, no client-side framework
- Propshaft for assets, Importmap for JavaScript (no Node.js, no bundler)
- Turbo and Stimulus (Hotwire) for the sprinkles of interactivity that need it

**Security**
- bcrypt for password hashing
- Lockbox for encrypting credentials at rest

**Integration**
- A versioned JSON API (`/api/v1`) for repositories, destinations, credentials, and syncs
- A Model Context Protocol (MCP) server so AI agents and automation can drive gitsalin
  directly, using the same API keys as the REST API, built on the official
  [MCP Ruby SDK](https://github.com/modelcontextprotocol/ruby-sdk)

**Runtime**
- One Docker image for both the Rails web process (Puma) and the Sidekiq worker
- Docker Compose to orchestrate CouchDB, KeyDB, the web process, and the worker

## How it works

```
developer --push--> source remote
                          |
                    webhook (or schedule, or manual trigger)
                          v
                  +----------------+       enqueues        +------------------+
                  |  gitsalin web  | ---------------------> |  Sidekiq worker  |
                  +----------------+                        +------------------+
                                                                       |
                                                      fetches source, pushes refs
                                        +------------------------------+------------------------------+
                                        v                              v                              v
                                 destination A                  destination B                  destination C
```

Every sync fetches the source, computes what changed, and pushes branches and tags to each
destination additively. In the default mode nothing is ever deleted on a destination, no
matter what happens on the source.

A repository can opt into **exact mirror mode** instead (in the web UI, or with
`sync_mode: "exact"` plus `confirm_name` set to the repository name in the API and MCP).
Each sync then force-pushes every selected branch and tag and deletes destination branches
and tags that the source no longer has. Deletion stays bounded: only `refs/heads` and
`refs/tags` matching the repository's include/exclude filters are touched, a sync is
refused when the source has no branches, and every deleted ref is listed in the sync log.

## Screenshots

| | |
|---|---|
| ![1](assets/screenshots/1.png) | ![2](assets/screenshots/2.png) |
| ![3](assets/screenshots/3.png) | ![4](assets/screenshots/4.png) |
| ![5](assets/screenshots/5.png) | ![6](assets/screenshots/6.png) |
| ![7](assets/screenshots/7.png) | ![8](assets/screenshots/8.png) |
| ![9](assets/screenshots/9.png) | ![10](assets/screenshots/10.png) |
| ![11](assets/screenshots/11.png) | ![12](assets/screenshots/12.png) |

## Installation

gitsalin ships as a single Docker image (used for both the web process and the worker) plus
Docker Compose to wire it up with CouchDB and KeyDB. Docker and the Docker Compose plugin
are the only prerequisites.

### 1. Get the code and configure it

```bash
git clone git@github.com:faizath/gitsalin.git
cd gitsalin
cp .env.example .env
```

Open `.env` and fill in the generated secrets. Each one has a generator command in the file
comments; the important ones:

```bash
openssl rand -hex 32   # COUCHDB_SECRET, COUCHDB_ERLANG_COOKIE, KEYDB_PASSWORD, GITSALIN_MASTER_KEY
openssl rand -hex 64   # SECRET_KEY_BASE
```

Also set `GITSALIN_BASE_URL` to the URL you'll access gitsalin at (for example
`http://localhost:3000` for a local evaluation, or your real domain for a deployment).

### 2. Bring up the stack

You can either build the application image from source, or use the prebuilt image published
to GitHub Container Registry. Both options use the same `compose.yml` unmodified.

**Option A: build from source**

```bash
docker compose up -d --build
```

**Option B: use the prebuilt image**

```bash
docker pull ghcr.io/faizath/gitsalin:latest
docker tag ghcr.io/faizath/gitsalin:latest gitsalin-app:latest
docker compose up -d
```

The web and worker services share a single image, so pulling and tagging it once covers
both. Compose only builds locally when the `gitsalin-app:latest` tag doesn't already exist,
so tagging the pulled image first skips the build entirely.

### 3. First run

Once `docker compose ps` shows `web` and `worker` as healthy, visit the base URL you
configured (for example `http://localhost:3000`). The first account you register becomes
the instance admin.

By default `FORCE_SSL=true`, which assumes gitsalin sits behind a TLS-terminating reverse
proxy. If you're evaluating locally over plain HTTP with no proxy in front, set
`FORCE_SSL=false` in `.env` and recreate the `web`/`worker` services so the change takes
effect.

## MCP server

gitsalin serves MCP over Streamable HTTP at `/mcp`. The older `/api/mcp-http` URL serves
the same endpoint for existing client configs. The server speaks protocol revision
2026-07-28 (sessionless, with `server/discover`) and, through the `initialize` handshake,
2025-11-25, 2025-06-18, 2025-03-26, and 2024-11-05.

Authenticate with an API key from **API keys** in the web UI. Admin keys also get the
user-management tools. Requests from a browser must come from `GITSALIN_BASE_URL`'s
origin; clients that send no `Origin` header, such as CLIs, are accepted.

Claude Code:

```bash
claude mcp add --transport http gitsalin https://gitsalin.example.com/mcp \
  --header "Authorization: Bearer <api key>"
```

Codex (`~/.codex/config.toml`):

```toml
[mcp_servers.gitsalin]
url = "https://gitsalin.example.com/mcp"
http_headers = { "Authorization" = "Bearer <api key>" }
```

Other clients (`mcpServers` JSON):

```json
{
  "mcpServers": {
    "gitsalin": {
      "type": "http",
      "url": "https://gitsalin.example.com/mcp",
      "headers": { "Authorization": "Bearer <api key>" }
    }
  }
}
```

## Unsynced mirrors

A mirror is unsynced when it is an enabled destination whose last sync never ran or
failed. This reflects the last sync attempt, not live drift: a source push that triggers no
sync leaves a mirror marked as synced.

- **Dashboard**: the **Unsynced** button lists them across all repositories, each with
  its last error and a **Sync now** button that syncs only that mirror.
- **API**: `GET /api/v1/destinations/unsynced` with an API key. Optional `status`
  (`never`, `failed`, or `never,failed`), `limit` (default 25, max 100), and `skip`.
  Returns `{ "destinations": [...], "has_more", "limit", "skip" }`, where each destination
  includes its `repository` id and name.
- **MCP**: the `list_unsynced_destinations` tool takes the same arguments and returns the
  same shape.

## Command-line client

`cli/` holds `gitsalin`, a command-line client for the `/api/v1` API, built for scripts
and coding agents. It uses only the Ruby standard library (Ruby 3.2 or newer) and does not
need the Rails app.

```bash
cd cli && gem build gitsalin-cli.gemspec && gem install gitsalin-cli-*.gem
# or run it in place: ruby cli/exe/gitsalin <command>

gitsalin login --url https://gitsalin.example.com --api-key gsk_...
gitsalin repos list --fields id,name,health
gitsalin sync trigger repository:1234 --wait --timeout 300
gitsalin jobs logs repository:1234 sync_job:0001-ab12 --human
gitsalin destinations unsynced --status failed
```

- **Output**: compact JSON on stdout. `--human` prints tables and `--fields a,b` keeps only
  those keys in each record. Errors go to stderr as `{"error": ..., "code": ...}`.
- **Exit codes**: 0 ok, 2 usage, 3 auth, 4 not found, 5 validation, 6 server or network,
  7 a `sync trigger --wait` that failed, partly failed, or timed out.
- **Discovery**: `gitsalin help --json` describes every command, argument, option, and
  exit code as JSON. `gitsalin <command> --help` shows usage and examples.
- **Credentials**: the URL and key come from `--url`/`--api-key`, then
  `GITSALIN_URL`/`GITSALIN_API_KEY`, then the file `gitsalin login` writes
  (`~/.config/gitsalin/config.json`, mode 0600). Secrets such as tokens, SSH keys, and
  passwords are read with `--secret-file` or `--secret-stdin`, never from arguments.
- **Safety**: deleting a repository, destination, credential, or user requires `--yes`.

Commands cover repositories, destinations, unsynced mirrors, syncs and their jobs and logs,
credentials, and (with an admin key) users. Following a sync uses
`GET /api/v1/repositories/:id/jobs`, `.../jobs/:job_id`, and `.../jobs/:job_id/logs`, and
`GET /api/v1/me` shows the key in use. The MCP server offers the same job data through
`list_sync_jobs`, `get_sync_job`, and `get_sync_job_logs`.

Run its tests with `cd cli && rake test`.

## Configuration reference

The full list of variables lives in `.env.example`; the ones you'll always set:

| Variable | Purpose |
|---|---|
| `COUCHDB_USER` / `COUCHDB_PASSWORD` | CouchDB admin credentials |
| `COUCHDB_SECRET` / `COUCHDB_ERLANG_COOKIE` | Random secrets that keep the CouchDB node's identity stable across restarts |
| `KEYDB_PASSWORD` | Auth for KeyDB, used as the Sidekiq broker and REDIS_URL |
| `GITSALIN_MASTER_KEY` | Encrypts stored credentials (PATs, SSH keys) at rest |
| `SECRET_KEY_BASE` | Rails session and cookie signing key |
| `GITSALIN_BASE_URL` | The public URL gitsalin is served at |
| `FORCE_SSL` | Enforces TLS and secure cookies; set to `false` only for local plain-HTTP evaluation |

## Local development (without Docker)

Docker Compose is the primary supported path, but you can also run gitsalin directly:

```bash
bundle install
# start CouchDB and KeyDB yourself, or reuse the compose services for just those two:
docker compose up -d couchdb keydb
bin/rails s
```

You'll still need a `.env` (or exported environment variables) pointing at whichever CouchDB
and KeyDB instances you're running against.
