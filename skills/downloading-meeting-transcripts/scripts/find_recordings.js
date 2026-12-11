// Run with javascript_tool on any page of the tenant's SharePoint
// (https://www.microsoft365.com/launch/stream lands on one).
// Lists the recordings the signed-in user can open, newest first.
// Add title words to QUERY to narrow it, e.g. 'filetype:mp4 Weekly sync*'.
// Search matches whole words only: 'Roadmap' misses "Roadmap.Q3 (Review)", 'Roadmap*' finds it.
// FileExtension:mp4 matches nothing here; filetype:mp4 works.
const QUERY = 'filetype:mp4';

const kql = encodeURIComponent(QUERY.replace(/'/g, "''"));
const props = 'Title,Filename,Created,SPWebUrl,DefaultEncodingURL';
const res = await fetch(
  `/_api/search/query?querytext='${kql}'&rowlimit=15&selectproperties='${props}'` +
    `&sortlist='Created:descending'&trimduplicates=false`,
  { headers: { accept: 'application/json;odata=nometadata' } },
);
if (!res.ok) throw new Error(`search HTTP ${res.status}`);
const rows = (await res.json()).PrimaryQueryResult?.RelevantResults?.Table?.Rows ?? [];
rows.map((row) => {
  const o = Object.fromEntries(row.Cells.map((c) => [c.Key, c.Value]));
  // DefaultEncodingURL is the file's own URL; stream.aspx wants its server-relative path.
  const path = decodeURIComponent(new URL(o.DefaultEncodingURL).pathname);
  return {
    title: o.Title,
    file: o.Filename,
    created: o.Created,
    stream: `${o.SPWebUrl}/_layouts/15/stream.aspx?id=${encodeURIComponent(path)}`,
  };
});
