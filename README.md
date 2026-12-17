# NBA Catchup

Daily NBA recap page — Chaz NBA + Chris PG-1 uploads since the last run, ESPN fantasy (matchup, roster, league leaders, standings), last night's final scores with highlight links, and a morning ntfy push. See [PLAN.md](PLAN.md) for scope and roadmap.

## Develop

```sh
npm install
npm run build      # fetch real data once (APIs + LLM), writes out/ and caches data/days/<date>.json
npm run dev        # styling loop at http://localhost:3000: renders from the cache, live reload, no API calls
npm run preview    # full build + plain static serve
npm run typecheck
```

`npm run build` is a preview: it uses the saved window (or the last 24h) and never advances it. `npm run daily` is what the timer runs; it records the run time so tomorrow's page picks up from there.

Styling: edit the TSX in `src/components/` or `src/styles.css` while `npm run dev` runs — the page re-renders from the cached recap and the browser reloads itself. Re-run `npm run build` when you want fresh data.

## Layout

| Path              | What                                                                   |
| ----------------- | ---------------------------------------------------------------------- |
| `src/config.ts`   | Channels, NBA highlight playlist ID (**update each season**), timezone |
| `src/sources/`    | YouTube Data API (`UULF…` long-form playlists = no Shorts) and ESPN    |
| `src/collect.ts`  | Gathers everything; each section succeeds or fails on its own          |
| `src/components/` | Page markup (Preact TSX → static HTML)                                 |
| `out/`            | Generated site: `index.html` = today, `YYYY-MM-DD/` = archive          |
| `data/`           | `state.json` (last run) and raw per-day JSON                           |

## Deploy (olympus, Docker)

Runs on olympus in Docker; the server-wide setup is documented in the `homelab` repo (`docs/architecture.md`, `decisions.md`).

```sh
./deploy.sh --setup   # first time, or after changing deploy/: also installs the systemd timer
./deploy.sh           # later code updates: copies the source and rebuilds the image
```

`deploy.sh` only deploys a commit that's committed and pushed to `origin/main`. Before the first deploy, create `/srv/nba-catchup/.env` on olympus from `.env.example` (chmod 600).

| File                         | What                                                                                |
| ---------------------------- | ----------------------------------------------------------------------------------- |
| `Dockerfile`                 | Node 22 image with the app and its dependencies                                     |
| `docker/publish.sh`          | What a run does: copy the live build, run `npm run daily` into it, switch `current` |
| `deploy/compose.yaml`        | Copied to `/srv/nba-catchup/`; mounts `data/` and `www/`                            |
| `deploy/nba-catchup.service` | Runs `docker compose run --rm -T job`                                               |
| `deploy/nba-catchup.timer`   | 06:00 America/New_York, `Persistent=true` catches up after downtime                 |

On olympus: `/srv/nba-catchup/data/` holds state and per-day JSON, `/srv/nba-catchup/www/current` is the live site (served by Caddy at `/nba/`; the build sets `BASE_PATH=/nba/` so links include it), and `www/builds/` keeps the last 3 builds. Each run starts from a copy of the live build, so past days carry forward and a failed run leaves the site untouched. Roll back with `ln -sfn builds/<older> www/current.tmp && mv -T www/current.tmp www/current`. Logs: `journalctl -u nba-catchup`. `cat /srv/nba-catchup/DEPLOYED` shows the deployed commit.
