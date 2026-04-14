# tw-gtasks-sync-portable

Portable, reproducible Taskwarrior ↔ Google Tasks sync wrapper.

This repo bundles upstream [`syncall`](https://github.com/bergercookie/syncall) (`syncall[google,tw]==1.8.6`) inside a self-contained virtualenv, plus a small Python wrapper that applies two runtime patches to smooth over known upstream rough edges:

- **Extras-check bypass** — silences false-negative warnings when optional extras are already installed.
- **Timezone-comparison fix** — normalizes tz-aware (Google) vs tz-naive (Taskwarrior) datetimes before `RecencyRS` comparisons, avoiding `TypeError: can't compare offset-naive and offset-aware datetimes` during sync.

If you just want `task` entries to show up in Google Tasks (and vice-versa) without fighting `pipx` / extras / tz bugs, clone this repo and run two scripts.

---

## Table of contents

1. [Prerequisites](#1-prerequisites)
2. [Get the code](#2-get-the-code)
3. [Bootstrap the virtualenv](#3-bootstrap-the-virtualenv)
4. [Google OAuth client setup](#4-google-oauth-client-setup)
5. [Configure the sync](#5-configure-the-sync)
6. [First sync (validation run)](#6-first-sync-validation-run)
7. [Everyday use](#7-everyday-use)
8. [Automating with cron / systemd](#8-automating-with-cron--systemd)
9. [Troubleshooting](#9-troubleshooting)
10. [Repo layout](#10-repo-layout)

---

## 1. Prerequisites

On the new machine, make sure these are installed and working **before** running bootstrap:

| Requirement | Check | Notes |
| --- | --- | --- |
| Python 3.10+ | `python3 --version` | Needed for `venv` + `syncall`. |
| `pip` + `venv` module | `python3 -m venv --help` | On Debian/Ubuntu: `sudo apt install python3-venv python3-pip`. |
| Taskwarrior | `task --version` | Must be already initialized — run `task` once and accept the default config if this is a fresh install. |
| Git | `git --version` | For cloning. |
| A browser on this machine | — | The first Google OAuth flow opens a local callback URL. Headless setup is possible but not covered here. |
| Network egress to Google APIs | — | Ports 443 outbound, and a loopback port for the OAuth callback (default `8081`). |

You do **not** need `pipx`, `poetry`, or a global `syncall` install. Everything lives inside `./.venv`.

## 2. Get the code

```bash
git clone https://github.com/<your-user>/tw-gtasks-sync-portable.git
cd tw-gtasks-sync-portable
chmod +x scripts/*.sh tw_gtasks_sync_wrapper.py
```

## 3. Bootstrap the virtualenv

```bash
./scripts/bootstrap.sh
```

This creates `./.venv`, upgrades `pip`, and installs `syncall[google,tw]==1.8.6` from `requirements.txt`. It is idempotent — re-run it any time you want to rebuild the venv from scratch (delete `.venv` first if you want a truly clean rebuild).

## 4. Google OAuth client setup

You have two options. **Option A** is simpler; **Option B** gives you a client you control.

### Option A — use `syncall`'s bundled client (default)

Do nothing here. If `GOOGLE_SECRET` is unset, `syncall` uses its own OAuth client credentials. You will still be prompted to grant *your* Google account access during the first sync.

### Option B — bring your own OAuth client (recommended for long-term use)

1. Go to <https://console.cloud.google.com/>, create (or pick) a project.
2. **APIs & Services → Library** → enable **Google Tasks API**.
3. **APIs & Services → OAuth consent screen** → choose *External*, fill in the minimum required fields, add your own Google account under *Test users*. You do not need to submit for verification as long as you stay in testing mode.
4. **APIs & Services → Credentials → Create credentials → OAuth client ID** → application type **Desktop app**.
5. Download the resulting JSON file. Save it somewhere stable, e.g.:
   ```bash
   mkdir -p ~/.config/tw-gtasks-sync
   mv ~/Downloads/client_secret_*.json ~/.config/tw-gtasks-sync/oauth_client.json
   chmod 600 ~/.config/tw-gtasks-sync/oauth_client.json
   ```
6. Point the wrapper at it (see next section): `GOOGLE_SECRET=~/.config/tw-gtasks-sync/oauth_client.json`.

Either way, the refresh token is cached at `~/.gtasks_credentials.pickle` after the first successful auth.

## 5. Configure the sync

Copy the example env file and edit it:

```bash
cp .env.example .env
$EDITOR .env
```

`.env` is git-ignored. Variables:

| Variable | Default | Meaning |
| --- | --- | --- |
| `GTASKS_LIST` | `My Tasks` | Name of the Google Tasks list to sync against. **Case-sensitive.** Create it in the Google Tasks UI first if it doesn't exist. |
| `RESOLUTION_STRATEGY` | `MostRecentRS` | Conflict resolution. Other values: `AlwaysFirstRS`, `AlwaysSecondRS`, `LeastRecentRS`. `MostRecentRS` is what the tz-fix patch exists for. |
| `SYNC_MODE` | `all` | `all` syncs every Taskwarrior task; `days` only syncs tasks modified in the last `SYNC_DAYS` days. |
| `SYNC_DAYS` | `7` | Only used when `SYNC_MODE=days`. |
| `OAUTH_PORT` | *(unset)* | Loopback port for the OAuth callback. Set it if `8080`/`8081` clash with something else on your box. |
| `GOOGLE_SECRET` | *(unset)* | Absolute path to your own OAuth client JSON (Option B above). Leave unset to use the bundled client. |

**Recommendation for first run:** create a disposable Google Tasks list (e.g. `TW-Test`), set `GTASKS_LIST="TW-Test"`, and only switch to your real list once you're confident nothing is being destroyed.

## 6. First sync (validation run)

```bash
./scripts/sync_tasks.sh
```

What happens:

1. The wrapper applies the two `syncall` patches.
2. `syncall` checks `~/.gtasks_credentials.pickle`. If missing or invalid, a browser tab opens asking you to grant access to Google Tasks. Approve it.
3. A local HTTP callback on `OAUTH_PORT` (default `8081`) captures the token, which is then pickled to `~/.gtasks_credentials.pickle`.
4. `syncall` reconciles Taskwarrior ↔ the chosen Google list using your `RESOLUTION_STRATEGY` and prints a per-item summary.

⚠️ **First sync against a populated list can create, update, or delete a lot of items in both directions**, depending on prior sync metadata. This is why step 5 recommends a disposable list for validation.

## 7. Everyday use

```bash
./scripts/sync_tasks.sh                          # normal run, uses .env
./scripts/sync_tasks.sh --help                   # upstream CLI help
./scripts/sync_tasks.sh --raw -l "Work" --days 3 # forward raw flags, skip .env mapping
```

Optional: install a short launcher on your `PATH`:

```bash
./scripts/install_local_bin.sh
# creates ~/bin/tw_gtasks_sync_portable → scripts/sync_tasks.sh
tw_gtasks_sync_portable
```

Make sure `~/bin` is on your `PATH` (most distros add it automatically if it exists at login).

## 8. Automating with cron / systemd

The wrapper is non-interactive after the first OAuth flow, so it's safe to schedule. A minimal crontab entry that syncs every 15 minutes and logs to a file:

```cron
*/15 * * * * /home/<you>/tw-gtasks-sync-portable/scripts/sync_tasks.sh >> /home/<you>/.cache/tw-gtasks-sync.log 2>&1
```

A systemd user timer is cleaner if you prefer:

```ini
# ~/.config/systemd/user/tw-gtasks-sync.service
[Unit]
Description=Taskwarrior ↔ Google Tasks sync

[Service]
Type=oneshot
ExecStart=%h/tw-gtasks-sync-portable/scripts/sync_tasks.sh
```

```ini
# ~/.config/systemd/user/tw-gtasks-sync.timer
[Unit]
Description=Run tw-gtasks-sync every 15 min

[Timer]
OnBootSec=2min
OnUnitActiveSec=15min
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
systemctl --user daemon-reload
systemctl --user enable --now tw-gtasks-sync.timer
```

Cron/timer runs inherit a minimal environment — if you rely on non-default values, put them in `.env` (which `sync_tasks.sh` sources) rather than in your shell rc files.

## 9. Troubleshooting

**`invalid_grant` / refresh token rejected**
Google has revoked the cached refresh token (common after a long idle period or password change). Rotate it:
```bash
./scripts/reset_oauth.sh     # moves ~/.gtasks_credentials.pickle aside with a timestamp
./scripts/sync_tasks.sh      # triggers a fresh browser flow
```

**`Address already in use` on the OAuth callback**
Something else is bound to the default port. Set a free one:
```bash
echo 'OAUTH_PORT="8765"' >> .env
./scripts/sync_tasks.sh
```

**`Missing virtualenv at …/.venv`**
You didn't run bootstrap yet, or `.venv` was deleted. Run `./scripts/bootstrap.sh`.

**Taskwarrior isn't initialized**
`syncall` needs a working `task` command. Run `task` once, accept the default config file, then retry.

**`can't compare offset-naive and offset-aware datetimes`**
If you ever see this, it means the wrapper's patch didn't take effect — check that you're running via `scripts/sync_tasks.sh` (which uses `.venv/bin/python tw_gtasks_sync_wrapper.py`) and not via a globally-installed `tw_gtasks_sync`.

**Items duplicated or deleted unexpectedly**
This is almost always a `RESOLUTION_STRATEGY` mismatch or a first-sync against a list that already had overlapping items. Stop the scheduled job, restore from Taskwarrior's undo journal (`task undo`) or Google Tasks' trash, and re-run against a disposable list until you're happy with the behavior.

**Upstream `syncall` bumped past 1.8.6**
The patches in `tw_gtasks_sync_wrapper.py` target `syncall.app_utils.inform_about_app_extras` and `syncall.app_utils.get_resolution_strategy`. If you change the pin in `requirements.txt`, verify those names still exist and still have the same signatures before trusting a sync.

## 10. Repo layout

```
tw-gtasks-sync-portable/
├── .env.example                 # copy to .env and edit
├── requirements.txt             # pins syncall[google,tw]==1.8.6
├── tw_gtasks_sync_wrapper.py    # applies runtime patches, then calls upstream main
└── scripts/
    ├── bootstrap.sh             # creates .venv and installs deps
    ├── sync_tasks.sh            # env-var → CLI-flag translator, the main entrypoint
    ├── install_local_bin.sh     # symlinks launcher into ~/bin
    └── reset_oauth.sh           # rotates ~/.gtasks_credentials.pickle
```

State that lives *outside* the repo:

- `./.venv/` — gitignored, created by bootstrap.
- `./.env` — gitignored, your config.
- `~/.gtasks_credentials.pickle` — cached Google refresh token.
- Taskwarrior's own data dir (`~/.task/` by default).
- `syncall`'s sync metadata cache (under `~/.local/share/syncall/` on Linux).
