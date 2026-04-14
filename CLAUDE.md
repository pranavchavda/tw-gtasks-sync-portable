# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Thin portable wrapper around upstream `syncall[google,tw]==1.8.6` that runs a Taskwarrior ↔ Google Tasks sync. It exists to carry two runtime monkey-patches against `syncall` and to ship a reproducible virtualenv-based runner. There is no test suite, no linter config, and no build step — the "build" is `scripts/bootstrap.sh` creating `.venv` and pip-installing `requirements.txt`.

## Commands

```bash
# First-time setup (creates .venv, installs syncall)
./scripts/bootstrap.sh

# Normal sync (reads .env if present)
./scripts/sync_tasks.sh

# Pass raw args straight to upstream tw_gtasks_sync
./scripts/sync_tasks.sh --raw -l "Work" --days 3 -r MostRecentRS

# Upstream CLI help
./scripts/sync_tasks.sh --help

# Rotate OAuth creds after invalid_grant (backs up ~/.gtasks_credentials.pickle)
./scripts/reset_oauth.sh

# Optional: symlink launcher into ~/bin
./scripts/install_local_bin.sh
```

## Architecture

Three-layer indirection, each layer exists for one specific reason:

1. **`scripts/sync_tasks.sh`** — env-var → CLI-flag translator. Sources `.env`, then maps `GTASKS_LIST`, `RESOLUTION_STRATEGY`, `SYNC_MODE` (`all`|`days`), `SYNC_DAYS`, `OAUTH_PORT`, `GOOGLE_SECRET` into the argv passed to the wrapper. `--raw` bypasses this mapping and forwards args verbatim. `--help` forwards to upstream.

2. **`tw_gtasks_sync_wrapper.py`** — the reason this repo exists. Before importing upstream, it:
   - Sets `SYNCALL_SKIP_DEPS_CHECK=1` and rewrites `sys.argv[0]` so upstream sees its expected program name.
   - Calls `_apply_syncall_runtime_patches()`, which monkey-patches three upstream functions:
     - `syncall.app_utils.inform_about_app_extras` → no-op. Upstream's extras-check produces false negatives when deps are present; this silences it.
     - `syncall.app_utils.get_resolution_strategy` → replacement that, for `RecencyRS` subclasses, injects `date_getter_A`/`date_getter_B` wrapped in `_normalize_dt_for_compare`. Fix for upstream crashing when comparing tz-aware (Google) vs tz-naive (Taskwarrior) datetimes — both sides are coerced to naive UTC before comparison.
     - `syncall.tw_gtasks_utils.convert_tw_to_gtask` → wrapper that forwards to the original, then copies `tw_item["due"]` (if present) into the returned gtask as an RFC-3339 string via `GTasksSide.format_datetime`. Upstream's `convert_tw_to_gtask` never writes the `due` field, so without this patch TW due dates are silently dropped on every TW→Google insert/update.
   - Only *after* patching does it `from syncall.scripts.tw_gtasks_sync import main` and call it.

   Any change to the patch logic must keep the import-order invariant: `app_utils` and `tw_gtasks_utils` must be patched before `syncall.scripts.tw_gtasks_sync` is imported (it binds `convert_tw_to_gtask` into its own namespace at import time). If upstream is bumped past `1.8.6`, verify all three patched names still exist and still have the same signatures.

3. **Upstream `syncall`** — does the actual sync. Not vendored; pinned in `requirements.txt`.

## State that lives outside the repo

- `~/.gtasks_credentials.pickle` — Google OAuth token cache. `reset_oauth.sh` renames it to a timestamped `.bak-…` file; the next sync triggers a fresh browser flow.
- `.venv/` at repo root — gitignored, created by bootstrap.
- `.env` at repo root — gitignored, optional, sourced by `sync_tasks.sh`. See `.env.example`.
- Taskwarrior's own data dir and `syncall`'s sync metadata cache — first sync against a new Google list can mass-create/update/delete; validate on a throwaway list first.
