#!/usr/bin/env python3
"""Audit a Chinese news TTS script and optional rendered audio.

Examples:
  python3 scripts/audit_tts_script.py /tmp/briefing.txt
  python3 scripts/audit_tts_script.py /tmp/briefing.txt --audio /path/news.mp3
  python3 scripts/audit_tts_script.py /tmp/briefing.txt --min-cjk 1200 --max-cjk 1500 --min-seconds 300 --json

Exit status is non-zero when a requested limit is not met.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
from pathlib import Path


def is_cjk(char: str) -> bool:
    code = ord(char)
    return (
        0x3400 <= code <= 0x4DBF
        or 0x4E00 <= code <= 0x9FFF
        or 0xF900 <= code <= 0xFAFF
        or 0x20000 <= code <= 0x2FA1F
    )


def audio_duration(path: Path) -> tuple[float | None, str | None]:
    afinfo = shutil.which("afinfo")
    if afinfo:
        proc = subprocess.run(
            [afinfo, str(path)], capture_output=True, text=True, check=False
        )
        match = re.search(r"estimated duration:\s*([0-9.]+)\s*sec", proc.stdout)
        if match:
            return float(match.group(1)), "afinfo"

    ffprobe = shutil.which("ffprobe")
    if ffprobe:
        proc = subprocess.run(
            [
                ffprobe,
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-of",
                "default=noprint_wrappers=1:nokey=1",
                str(path),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        try:
            return float(proc.stdout.strip()), "ffprobe"
        except ValueError:
            pass

    return None, None


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("script", type=Path)
    parser.add_argument("--audio", type=Path)
    parser.add_argument("--min-cjk", type=int, default=1200)
    parser.add_argument("--max-cjk", type=int, default=1500)
    parser.add_argument("--min-seconds", type=float, default=300.0)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    text = args.script.read_text(encoding="utf-8")
    total = len(text)
    nonspace = sum(not char.isspace() for char in text)
    cjk = sum(is_cjk(char) for char in text)
    ascii_alnum = sum(char.isascii() and char.isalnum() for char in text)
    paragraphs = len([part for part in re.split(r"\n\s*\n", text) if part.strip()])
    density = ascii_alnum / nonspace if nonspace else 0.0

    result: dict[str, object] = {
        "script": str(args.script),
        "total_chars": total,
        "nonspace_chars": nonspace,
        "cjk_chars": cjk,
        "paragraphs": paragraphs,
        "ascii_alnum_density": round(density, 4),
        "numeric_dense": density >= 0.05,
        "cjk_target": [args.min_cjk, args.max_cjk],
        "cjk_ok": args.min_cjk <= cjk <= args.max_cjk,
    }

    failures: list[str] = []
    if not result["cjk_ok"]:
        failures.append(
            f"CJK count {cjk} is outside {args.min_cjk}-{args.max_cjk}"
        )

    if args.audio:
        if not args.audio.exists():
            failures.append(f"audio not found: {args.audio}")
        else:
            duration, provider = audio_duration(args.audio)
            result["audio"] = str(args.audio)
            result["duration_seconds"] = duration
            result["duration_probe"] = provider
            result["duration_target_seconds"] = args.min_seconds
            result["duration_ok"] = duration is not None and duration >= args.min_seconds
            if duration is None:
                failures.append("could not read audio duration with afinfo or ffprobe")
            elif duration < args.min_seconds:
                failures.append(
                    f"audio duration {duration:.3f}s is below {args.min_seconds:.3f}s"
                )
            else:
                result["cjk_chars_per_second"] = round(cjk / duration, 3)
                result["total_chars_per_second"] = round(total / duration, 3)

    result["failures"] = failures
    result["ok"] = not failures

    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(f"script: {args.script}")
        print(f"CJK chars: {cjk} (target {args.min_cjk}-{args.max_cjk})")
        print(f"total chars: {total}; non-space: {nonspace}; paragraphs: {paragraphs}")
        print(f"ASCII/alnum density: {density:.1%}; numeric-dense: {density >= 0.05}")
        if args.audio:
            duration = result.get("duration_seconds")
            if isinstance(duration, float):
                print(
                    f"audio: {duration:.3f}s via {result.get('duration_probe')} "
                    f"(target >= {args.min_seconds:.3f}s)"
                )
                if duration > 0:
                    print(
                        f"rates: {cjk / duration:.3f} CJK/s; "
                        f"{total / duration:.3f} total chars/s"
                    )
        if failures:
            for failure in failures:
                print(f"FAIL: {failure}")
        else:
            print("PASS")

    return 0 if not failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
