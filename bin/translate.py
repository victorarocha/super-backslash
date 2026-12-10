#!/usr/bin/env python3
import json
import sys
import urllib.parse
import urllib.request

MAX_BYTES = 65536
TIMEOUT_SECS = 8


def main() -> int:
    if len(sys.argv) < 4:
        print("Usage: translate.py <from> <to> <text>", file=sys.stderr)
        return 1

    src = sys.argv[1].strip() or "auto"
    dst = sys.argv[2].strip() or "en"
    text = sys.argv[3].strip()
    if not text:
        return 0

    query = urllib.parse.urlencode(
        {
            "client": "gtx",
            "sl": src,
            "tl": dst,
            "dt": "t",
            "q": text[:4000],
        }
    )
    url = f"https://translate.googleapis.com/translate_a/single?{query}"
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "Mozilla/5.0"},
    )
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT_SECS) as resp:
            raw = resp.read(MAX_BYTES)
        data = json.loads(raw.decode("utf-8", errors="replace"))
        parts = []
        if isinstance(data, list) and data and isinstance(data[0], list):
            for seg in data[0]:
                if isinstance(seg, list) and seg and isinstance(seg[0], str):
                    parts.append(seg[0])
        translated = "".join(parts).strip()
        if not translated:
            print("No translation returned.", file=sys.stderr)
            return 1
        print(translated)
        return 0
    except Exception as exc:
        print(f"Translation failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
