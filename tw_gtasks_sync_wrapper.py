#!/usr/bin/env python3
from __future__ import annotations

import os
import sys
from datetime import datetime, timezone
from typing import Any, cast


def _normalize_dt_for_compare(dt: datetime) -> datetime:
    """Normalize mixed aware/naive datetimes to naive UTC for safe comparisons."""
    if dt.tzinfo is not None and dt.utcoffset() is not None:
        return dt.astimezone(timezone.utc).replace(tzinfo=None)
    return dt


def _apply_syncall_runtime_patches() -> None:
    import syncall.app_utils as app_utils
    from item_synchronizer.resolution_strategy import RecencyRS

    # Avoid false negatives from extras checks when dependencies are already installed.
    def _ignore_extras_check(*_args: Any, **_kwargs: Any) -> None:
        return None

    app_utils.inform_about_app_extras = _ignore_extras_check

    def _patched_get_resolution_strategy(
        resolution_strategy_name: str, side_A_type: type, side_B_type: type
    ):
        rs_cls = app_utils.name_to_resolution_strategy_type[resolution_strategy_name]
        if issubclass(rs_cls, RecencyRS):
            return rs_cls(
                date_getter_A=lambda item: cast(
                    datetime,
                    _normalize_dt_for_compare(item[side_A_type.last_modification_key()]),
                ),
                date_getter_B=lambda item: cast(
                    datetime,
                    _normalize_dt_for_compare(item[side_B_type.last_modification_key()]),
                ),
            )
        return rs_cls()

    app_utils.get_resolution_strategy = _patched_get_resolution_strategy


def main() -> int:
    os.environ.setdefault("SYNCALL_SKIP_DEPS_CHECK", "1")
    sys.argv[0] = "tw_gtasks_sync"
    _apply_syncall_runtime_patches()

    from syncall.scripts.tw_gtasks_sync import main as syncall_main

    return int(syncall_main())


if __name__ == "__main__":
    raise SystemExit(main())
