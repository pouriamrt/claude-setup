---
name: downloading-meeting-transcripts
description: Use when the user asks to download, fetch, get, or save the transcript of a meeting or recording - a Microsoft Teams meeting (teams.microsoft.com/meet or meetup-join links, or a meeting name or date), a Teams or Stream recording stored in SharePoint or OneDrive (stream.aspx links, *-my.sharepoint.com/personal/... URLs), or a HAR file captured from a SharePoint or Stream page.
---

# Downloading Teams/Stream Meeting Transcripts

## Overview

A Teams recording's transcript is attached to the video file in OneDrive or SharePoint, and the user's signed-in Chrome can already read it. **When Claude in Chrome is available, do the whole job yourself:** find the recording, fetch the transcript inside its page, write Markdown. Sending the user HAR steps is the fallback for when there is no browser to drive.

| Situation | Route |
|---|---|
| `mcp__claude-in-chrome__*` tools exist (deferred counts) | Browser route |
| No Chrome tools, Chrome fails twice, or the user hands over a HAR | HAR route |

## Browser route

Load the `claude-in-chrome` skill and its tools first, including `javascript_tool` and `find`. Work in a new tab and close it at the end. To run a snippet, read the file and pass its text to `javascript_tool`.

1. **Reach the recording's `stream.aspx` page.**
   - A `stream.aspx` link: navigate to it.
   - A Teams join link (`teams.microsoft.com/meet/…`, `/l/meetup-join/…`), a meeting name or a date: **never open the join link** (it joins the call), and it holds no recording ID anyway. Navigate to `https://www.microsoft365.com/launch/stream` and wait until the tab's host ends in `.sharepoint.com`, then run `scripts/find_recordings.js`. It returns the newest 15 recordings; put title words in its `QUERY` when you know them or the meeting is not listed. It matches whole words only, so end a partial word with `*`. Pick by title and by the local date and time in `file` (`-20261019_130639-`); `created` is UTC. If several fit, or none, list the candidates and ask. Navigate to its `stream` URL.
   - Account picker: click a work account marked *Signed in*. If a later step answers 401/403, come back and try another signed-in account before telling the user they lack access. A password or MFA prompt means stop and ask the user to sign in; never type credentials.
2. **Wait about 5 s for the player, then run `scripts/stream_page.js`.** It fetches the transcript with the page's own cookies, downloads `stream-transcript-<item>.json`, and returns a summary. Its errors name the cause: player not loaded yet, no access, or no transcript.
3. **Write the Markdown and delete the download.** Choose `<dir>` first (see Output). `<stem>` is the returned `file` without `.json`; the glob also catches Chrome's ` (1)` copies:
   ```bash
   f=$(ls -t ~/Downloads/"<stem>"*.json | head -1)
   uv run ~/.claude/skills/downloading-meeting-transcripts/scripts/fetch_transcript.py "$f" --out-dir "<dir>" && rm "$f"
   ```
   The script creates `<dir>`, writes `<YYYY-MM-DD>_<title>_transcript.md`, prints `recording:`, and exits non-zero on bad input. No file after a few seconds means Chrome asks where to save: ask the user to accept the dialog.

## HAR route

1. Send the user these steps: open the recording's `stream.aspx` link in Chrome or Edge (from a join link: Teams meeting chat → *Recap* → the recording → *Open in browser*); save the HAR outside any repository; DevTools (F12) → Network; reload and let the video start; export the HAR **with sensitive data** (Chrome 130+: first enable *Settings > Preferences > Network > Allow to generate HAR with sensitive data*). The token expires in about an hour.
2. `uv run ~/.claude/skills/downloading-meeting-transcripts/scripts/fetch_transcript.py "<har>" --out-dir "<dir>"`
3. Tell the user to delete the HAR: it holds a live Microsoft 365 session. Delete it only if they say yes.

## Output, check, report

- Default `<dir>` is `docs/` at the project root. Before writing, run `git check-ignore -q <dir>`; if it is not ignored, warn the user first, because transcripts hold other people's speech. `--json` also keeps the raw JSON.
- Check that the printed `recording:` matches the meeting the user meant (title and date).
- Report the path, duration and speaker counts. Speech from a shared room microphone carries one person's name, so mention that counts can mix people.

## Common mistakes

| Mistake | Reality |
|---|---|
| Sending HAR steps while Chrome tools exist | The browser route needs nothing from the user. Do it. |
| Opening the Teams join link | It joins the live call and finds no recording. Search instead. |
| `FileExtension:mp4` in SharePoint search | Matches nothing. `filetype:mp4` works. |
| Searching a partial word (`Roadmap` for "Roadmap.Q3") | Empty result, not "no recording". Use `Roadmap*`. |
| Reading `_api_cached/.../cdnmedia/transcripts` | Encrypted binary (note the `kid` param). Unrecoverable. |
| `format=vtt`, or no format | Both drop speaker names. Only `format=json` has `speakerDisplayName`. |
| Printing headers, cookies or query strings while debugging | Leaks the session. Print header *names* only. |
| `HTTP 401/403` | No access to the recording, or the session expired. |
| "No transcript on ..." | Transcription was off, or it is still processing. |

## Endpoints (for fixing the scripts)

`{site}` is the part before `/_api/`, e.g. `https://tenant-my.sharepoint.com/personal/user_domain_ca`. Same-origin requests from a page on that host authenticate with cookies alone; the HAR route replays `Authorization` and `Cookie`.

- Item: `{site}/_api/v2.1/drives/{drive}/items/{item}`; `name` gives the title and date.
- List transcripts: `.../items/{item}/media/transcripts`
- Content: `.../media/transcripts/{id}/streamContent?format=json`
- Search (tenant root): `/_api/search/query?querytext='filetype:mp4'`

Offline test: `uv run --with httpx --with pytest pytest ~/.claude/skills/downloading-meeting-transcripts/scripts/test_fetch_transcript.py`

## Out of scope

- YouTube or other public video: use the `yt-dlp` or `watch` skills.
- Microsoft Graph `onlineMeetings` transcripts: they need app permissions that aren't available here.
