"""Offline check: uv run --with httpx --with pytest pytest <this file>. Synthetic data only."""

from __future__ import annotations

import json
import sys
from pathlib import Path

import httpx
import pytest

sys.path.insert(0, str(Path(__file__).parent))
import fetch_transcript as ft

SITE = "https://t-my.sharepoint.com/personal/u_x_ca"
ITEM = "drives/D1/items/I1"
NAME = "Lab - Demo (Room 1)-20260921_151129-Meeting Recording.mp4"
DOC = {
    "entries": [
        {
            "text": "Hello.",
            "speakerDisplayName": "Ann",
            "startOffset": "00:00:01.5",
            "endOffset": "00:00:02.0",
        },
        {
            "text": "Second line.",
            "speakerDisplayName": "Ann",
            "startOffset": "00:00:03.0",
            "endOffset": "00:00:04.0",
        },
        {
            "text": "  ",
            "speakerDisplayName": "Bob",
            "startOffset": "00:00:04.5",
            "endOffset": "00:00:04.6",
        },
        {
            "text": "Hi Ann.",
            "speakerDisplayName": "Bob",
            "startOffset": "00:00:05.0",
            "endOffset": "00:01:09.9",
        },
    ]
}


def har(headers: list[dict]) -> dict:
    cached = {
        "url": f"https://t-my.sharepoint.com/_api_cached/v2.1/{ITEM}/oneDrive.transcode?x=1",
        "headers": [],
    }
    api = {"url": f"{SITE}/_api/v2.0/{ITEM}", "headers": headers}
    return {
        "log": {"entries": [{"request": cached}, {"request": cached}, {"request": api}]}
    }


def serve(request: httpx.Request) -> httpx.Response:
    assert request.headers["authorization"] == "Bearer t"
    path = request.url.path
    if path.endswith("/media/transcripts"):
        return httpx.Response(
            200,
            json={"value": [{"id": "T1", "isDefault": True, "languageTag": "en-CA"}]},
        )
    if path.endswith("/streamContent"):
        assert request.url.params["format"] == "json"  # vtt drops speaker names
        return httpx.Response(200, json=DOC)
    return httpx.Response(200, json={"name": NAME})


def test_end_to_end(tmp_path, monkeypatch):
    p = tmp_path / "a.har"
    p.write_text(
        json.dumps(
            har(
                [
                    {"name": "Authorization", "value": "Bearer t"},
                    {"name": ":path", "value": "/"},
                ]
            )
        )
    )
    real = httpx.Client
    monkeypatch.setattr(
        ft.httpx,
        "Client",
        lambda **kw: real(transport=httpx.MockTransport(serve), **kw),
    )
    monkeypatch.setattr(
        sys, "argv", ["x", str(p), "--out-dir", str(tmp_path), "--json"]
    )
    ft.main()
    md = (tmp_path / "2026-09-21_Lab-Demo-Room-1_transcript.md").read_text(
        encoding="utf-8"
    )
    assert md.startswith("# Lab - Demo (Room 1) - 2026-09-21 15:11")
    assert "**Ann** [00:00:01]  \nHello. Second line." in md
    assert (
        "**Bob** [00:00:05]  \nHi Ann." in md and md.count("**Bob**") == 1
    )  # blank entry skipped
    assert (
        json.loads(
            (tmp_path / "2026-09-21_Lab-Demo-Room-1_transcript.json").read_text(
                encoding="utf-8"
            )
        )
        == DOC
    )


def test_page_export_needs_no_network(tmp_path, monkeypatch):
    # The export stream_page.js downloads: no auth is replayed, so any HTTP call is a bug.
    p = tmp_path / "stream-transcript-I1.json"
    p.write_text(json.dumps({"name": NAME, "languageTag": "en-CA", "doc": DOC}))
    monkeypatch.setattr(ft.httpx, "Client", None)
    monkeypatch.setattr(sys, "argv", ["x", str(p), "--out-dir", str(tmp_path)])
    ft.main()
    md = (tmp_path / "2026-09-21_Lab-Demo-Room-1_transcript.md").read_text(
        encoding="utf-8"
    )
    assert md.startswith("# Lab - Demo (Room 1) - 2026-09-21 15:11")
    assert "**Bob** [00:00:05]  \nHi Ann." in md
    assert "(en-CA)" in md


def test_unknown_input_exits_with_hint(tmp_path, monkeypatch):
    p = tmp_path / "x.json"
    p.write_text("{}")
    monkeypatch.setattr(sys, "argv", ["x", str(p)])
    with pytest.raises(SystemExit, match="Neither a HAR"):
        ft.main()


def test_sanitized_har_exits_with_hint():
    with pytest.raises(SystemExit, match="sensitive data"):
        ft.load_auth(har([{"name": "User-Agent", "value": "x"}]))
