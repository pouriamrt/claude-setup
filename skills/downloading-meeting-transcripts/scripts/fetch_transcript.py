# /// script
# requires-python = ">=3.11"
# dependencies = ["httpx"]
# ///
"""Write a Teams/Stream recording transcript as speaker-attributed Markdown.

Input is either the JSON that stream_page.js downloads in the browser, or a HAR whose
auth is replayed against SharePoint. Writes <stem>.md; --json also keeps <stem>.json.
Never prints header values: a HAR holds a live Microsoft 365 session.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path

import httpx

# Site-scoped drives API, e.g. https://t-my.sharepoint.com/personal/u_x_ca/_api/v2.0/drives/D/items/I
SITE_API = re.compile(
    r"^(https://[^/]+(?:/(?:personal|sites|teams)/[^/]+)?)/_api/v2\.[01]/drives/"
)
DRIVE_ITEM = re.compile(r"/drives/([^/]+)/items/([^/?]+)")
DROP_HEADERS = {"host", "content-length", "content-type", "accept-encoding"}


def load_auth(har: dict) -> tuple[str, str, str, dict[str, str]]:
    """Return (site_url, drive_id, item_id, headers) from the HAR."""
    entries = har["log"]["entries"]
    # The recording is the item the player hammers (transcode chunks), so take the most frequent.
    items = Counter(
        m.groups() for e in entries if (m := DRIVE_ITEM.search(e["request"]["url"]))
    )
    if not items:
        sys.exit(
            "No SharePoint drive item in the HAR. Capture it on the recording's stream.aspx page."
        )
    drive, item = items.most_common(1)[0][0]

    candidates = []
    for e in entries:
        req = e["request"]
        if not (m := SITE_API.match(req["url"])):
            continue
        hdrs = {
            h["name"]: h["value"]
            for h in req["headers"]
            if not h["name"].startswith(":") and h["name"].lower() not in DROP_HEADERS
        }
        names = {k.lower() for k in hdrs}
        if names & {"authorization", "cookie"}:
            candidates.append(("authorization" in names, m.group(1), hdrs))
    if not candidates:
        sys.exit(
            "HAR has no cookies/Authorization headers - it was exported sanitized. "
            "Re-export with 'Export HAR (with sensitive data)'."
        )
    _, site, hdrs = max(candidates, key=lambda c: c[0])  # prefer a Bearer-token request
    return site, drive, item, hdrs


def get(client: httpx.Client, url: str) -> httpx.Response:
    r = client.get(url)
    if r.status_code in (401, 403):
        sys.exit(
            f"HTTP {r.status_code}: HAR auth expired or no access. Re-capture the HAR and rerun within the hour."
        )
    r.raise_for_status()
    return r


def output_stem(item_name: str) -> tuple[str, str]:
    """('2026-09-21_Lab-Meeting_transcript', 'Lab Meeting - 2026-09-21 15:11') from a Teams recording name."""
    base = Path(item_name).stem
    m = re.search(r"-(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})\d{2}", base)
    title = base[: m.start()] if m else base
    slug = re.sub(r"[^A-Za-z0-9]+", "-", title).strip("-")
    if not m:
        return f"{slug}_transcript", title
    date = f"{m[1]}-{m[2]}-{m[3]}"
    return f"{date}_{slug}_transcript", f"{title} - {date} {m[4]}:{m[5]}"


def to_markdown(doc: dict, heading: str, source: str, lang: str) -> str:
    lines = [
        f"# {heading}",
        "",
        f"Microsoft Teams transcript ({lang}), speaker-attributed. Source: {source}",
        "",
    ]
    cur, buf, start = None, [], ""
    spoken = sorted(
        (e for e in doc["entries"] if e["text"].strip()), key=lambda e: e["startOffset"]
    )
    for e in spoken + [None]:  # sentinel flushes the last turn
        who = e and (e.get("speakerDisplayName") or "Unknown")
        if who != cur and buf:
            lines += [f"**{cur}** [{start}]  ", " ".join(buf), ""]
            buf = []
        if e is None:
            break
        if not buf:
            cur, start = who, e["startOffset"].split(".")[0]
        buf.append(e["text"].strip())
    return "\n".join(lines)


def fetch_with_har(har: dict) -> tuple[str, str, dict]:
    """Return (recording name, language, transcript doc), replaying the HAR's auth."""
    site, drive, item, hdrs = load_auth(har)
    base = f"{site}/_api/v2.1/drives/{drive}/items/{item}"
    with httpx.Client(headers=hdrs, timeout=120, follow_redirects=True) as client:
        name = get(client, base).json().get("name", item)
        transcripts = get(client, f"{base}/media/transcripts").json().get("value", [])
        if not transcripts:
            sys.exit(
                f"No transcript on '{name}' (transcription was off, or it is still processing)."
            )
        tx = next((t for t in transcripts if t.get("isDefault")), transcripts[0])
        # format=json is the only format that carries speaker names; vtt and the default drop them.
        doc = get(
            client, f"{base}/media/transcripts/{tx['id']}/streamContent?format=json"
        ).json()
    print(f"transcripts available: {len(transcripts)}")
    return name, tx.get("languageTag", "?"), doc


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        "source", type=Path, help="a HAR, or the JSON that stream_page.js downloads"
    )
    ap.add_argument("--out-dir", type=Path, default=Path("."))
    ap.add_argument(
        "--json", action="store_true", help="also write the raw transcript JSON"
    )
    args = ap.parse_args()
    # Windows consoles default to cp1252, which garbles accented recording names.
    sys.stdout.reconfigure(encoding="utf-8")  # type: ignore[union-attr]

    data = json.loads(args.source.read_text(encoding="utf-8"))
    if "doc" in data:  # already fetched in the browser by stream_page.js
        name, lang, doc = data["name"], data.get("languageTag", "?"), data["doc"]
    elif "log" in data:
        name, lang, doc = fetch_with_har(data)
    else:
        sys.exit(
            "Neither a HAR nor a stream_page.js export (expected a 'log' or a 'doc' key)."
        )

    stem, heading = output_stem(name)
    args.out_dir.mkdir(parents=True, exist_ok=True)
    md_path = args.out_dir / f"{stem}.md"
    md_path.write_text(
        to_markdown(doc, heading, name, lang), encoding="utf-8", newline="\n"
    )

    speakers = Counter(
        e.get("speakerDisplayName") or "Unknown"
        for e in doc["entries"]
        if e["text"].strip()
    )
    last = max((e["endOffset"] for e in doc["entries"]), default="?").split(".")[0]
    print(f"recording: {name}\nlanguage: {lang}")
    print(
        f"entries: {sum(speakers.values())}  duration: {last}\nspeakers: {dict(speakers.most_common())}"
    )
    print(f"wrote: {md_path}")
    if args.json:
        json_path = args.out_dir / f"{stem}.json"
        json_path.write_text(
            json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8"
        )
        print(f"wrote: {json_path}")


if __name__ == "__main__":
    main()
