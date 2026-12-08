#!/usr/bin/env python3
"""Check upstream notices on the audited FFmpeg-derived MoonBit files.

This is intentionally a focused regression guard, not a complete license audit.
Add an entry when a new direct port is introduced or an existing port is fixed.
"""

from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent

CHECKS = {
    "pending_review/ac3_decode/ac3.mbt": [
        "Copyright (c) 2006 Kartikey Mahendra BHATT",
        "Copyright (c) 2007-2008 Bartlomiej Wolowiec",
        "Copyright (c) 2007 Justin Ruggles",
        "LGPL-2.1-or-later",
        "Distributed without warranty",
    ],
    "libavformat/matroska.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/matroska_track.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/matroska_block.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/matroska_cues.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/probe.mbt": [
        "Copyright (c) 2000, 2001, 2002 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/probe_elementary.mbt": [
        "Copyright (c) 2008 Michael Niedermayer",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/rawh264.mbt": [
        "Copyright (c) 2008 Michael Niedermayer",
        "Copyright (c) 2001 Fabrice Bellard",
        "Copyright (c) 2005 Alex Beregszaszi",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "patented/h264/h264_decode.mbt": [
        "Copyright (c) 2003 Michael Niedermayer",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "patented/h264/h264_access_unit.mbt": [
        "Copyright (c) 2003 Michael Niedermayer",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavutil/adler32.mbt": [
        "Copyright (C) 1995 Mark Adler",
        "This notice may not be removed or altered from any source distribution.",
        "Modified for MoonBit on 2026-12-04",
    ],
}


def main() -> int:
    failures = []
    for relative, required in CHECKS.items():
        path = ROOT / relative
        if not path.is_file():
            failures.append(f"{relative}: file missing")
            continue
        header = "\n".join(path.read_text(encoding="utf-8").splitlines()[:160])
        for notice in required:
            if notice not in header:
                failures.append(f"{relative}: missing {notice!r}")
    if failures:
        print("Port notice check failed:", file=sys.stderr)
        for failure in failures:
            print(f"  {failure}", file=sys.stderr)
        return 1
    print(f"Port notice check passed ({len(CHECKS)} files).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
