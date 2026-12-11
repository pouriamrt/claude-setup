// Run with javascript_tool on the recording's stream.aspx page, once the player has loaded.
// Fetches the transcript with the page's own cookies (no token to copy), downloads it as
// stream-transcript-<item>.json for fetch_transcript.py, and returns a summary.
// Return only the summary: never headers, cookies or tokens.
const ids = performance
  .getEntriesByType('resource')
  .map((e) => e.name.match(/\/drives\/([^/]+)\/items\/([^/?]+)/))
  .filter(Boolean)
  .map((m) => `${m[1]}/items/${m[2]}`);
if (!ids.length) throw new Error('The player has requested no drive item yet: wait a few seconds and rerun.');
// The recording is the item the player requests most (transcode chunks, thumbnails).
const counts = {};
ids.forEach((k) => (counts[k] = (counts[k] || 0) + 1));
const key = Object.keys(counts).sort((a, b) => counts[b] - counts[a])[0];
const base = `${location.pathname.split('/_layouts/')[0]}/_api/v2.1/drives/${key}`;

async function get(path) {
  const r = await fetch(base + path, { credentials: 'include', headers: { accept: 'application/json' } });
  if (r.status === 401 || r.status === 403) throw new Error(`HTTP ${r.status}: no access to this recording, or signed out.`);
  if (!r.ok) throw new Error(`HTTP ${r.status} on ${path || 'the item'}`);
  return r.json();
}

const { name } = await get('');
const list = (await get('/media/transcripts')).value ?? [];
if (!list.length) throw new Error(`No transcript on "${name}": transcription was off, or it is still processing.`);
const tx = list.find((t) => t.isDefault) ?? list[0];
// format=json is the only format that carries speaker names; vtt and the default drop them.
const doc = await get(`/media/transcripts/${tx.id}/streamContent?format=json`);

const file = `stream-transcript-${key.split('/').pop()}.json`;
const blob = new Blob([JSON.stringify({ name, languageTag: tx.languageTag, doc })], { type: 'application/json' });
const a = Object.assign(document.createElement('a'), { href: URL.createObjectURL(blob), download: file });
document.body.append(a);
a.click();
a.remove();

const speakers = {};
const spoken = doc.entries.filter((e) => (e.text || '').trim());
spoken.forEach((e) => {
  const s = e.speakerDisplayName || 'Unknown';
  speakers[s] = (speakers[s] || 0) + 1;
});
({
  recording: name,
  language: tx.languageTag,
  transcripts: list.length,
  entries: spoken.length,
  duration: doc.entries.at(-1)?.endOffset?.split('.')[0],
  speakers,
  file,
});
