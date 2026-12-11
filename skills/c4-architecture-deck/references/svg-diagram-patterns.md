# SVG diagram patterns + verification

How to hand-author the C4 diagrams as inline SVG/HTML so they match the theme and stay
legible. The bundled `assets/deck-template.html` already contains all the CSS below; if you
copied a *different* reference theme, port these primitives into it.

## Why inline SVG (not Mermaid)
Hand-authored SVG matches the theme's exact palette, fonts, shadows, and reveal animation.
Mermaid/external libraries produce a generic look that won't sit inside a bespoke deck. The
cost is manual coordinates — manage that with the patterns below.

## The CSS primitives (in the template)

Diagram container — a framed "canvas" panel that lifts the diagram off the slide's grid
texture, plus depth on the boxes:

```css
.c4 { flex:1; min-height:0; display:flex; align-items:center; justify-content:center;
  background: radial-gradient(120% 130% at 50% -10%, #fff 0%, var(--paper-tint) 100%);
  border:1px solid var(--line-soft); border-radius:18px;
  padding: clamp(0.35rem,1vh,0.85rem) clamp(0.5rem,1.4vw,1.3rem);
  box-shadow: inset 0 1px 0 #fff, 0 14px 34px rgba(10,22,40,0.06); }
.c4 svg { width:100%; height:100%; max-height:100%; display:block; }
/* depth: soft elevation on every box, stronger + tinted on focal/hero nodes */
.c4 rect.b { filter: drop-shadow(0 5px 12px rgba(10,22,40,0.13)); transition: filter 220ms ease; }
.c4 rect.b-system, .c4 rect.b-feat { filter: drop-shadow(0 11px 24px rgba(0,63,130,0.32)); }
.c4 .arch-node:hover rect.b { filter: drop-shadow(0 12px 22px rgba(0,87,183,0.30)); }
```

Box fills + labels (brand-tinted; differentiated by tint AND label):

```css
.c4 rect.b { stroke-linejoin: round; }
.c4 .b-system    { fill: url(#cg-system); }      /* hero: our system */
.c4 .b-feat      { fill: url(#cg-feat); }         /* focal node */
.c4 .b-container { fill: url(#cg-container); }
.c4 .b-component { fill:#fff; stroke:#C9DCF4; stroke-width:1.6; }
.c4 .b-tool      { fill:var(--brand-blue-soft); stroke:#B9D2EF; stroke-width:1.4; }
.c4 .b-cluster   { fill:var(--brand-blue-mist); stroke:#C9DCF4; stroke-width:1.4; }
.c4 .b-actor     { fill:#fff; stroke:#9FB3CE; stroke-width:1.6; }
.c4 .b-ext       { fill:#F2F5FA; stroke:#A9BBD4; stroke-width:1.5; }
.c4 text.tt  { font-family:'Manrope',sans-serif; font-weight:800; font-size:15px; fill:var(--ink); }
.c4 text.tt.on { fill:#fff; }                     /* title on a dark fill */
.c4 text.ts  { font-family:var(--mono); font-size:10.5px; font-weight:600; fill:var(--ink-mute); }
.c4 text.ts.on { fill:#C9DCF4; }
.c4 text.kind { font-family:var(--mono); font-size:9px; font-weight:700; letter-spacing:0.1em;
  text-transform:uppercase; fill:var(--brand-blue); }   /* the type label */
.c4 text.kind.on  { fill:#9DC2F0; }
.c4 text.kind.ext { fill:var(--c4-ext); }
```

Edges + halo labels:

```css
.c4 .edge { fill:none; stroke:var(--brand-blue); stroke-width:2; }
.c4 .edge.soft { stroke:#9FB3CE; stroke-width:1.8; stroke-dasharray:6 5; }
.c4 .edge.warm { stroke:var(--warn); stroke-width:2; }
/* white halo via paint-order so labels stay legible over grid + lines, no background rect */
.c4 text.elabel { fill:var(--ink-soft); font-family:var(--mono); font-size:10px; font-weight:600;
  paint-order:stroke; stroke:#fff; stroke-width:3.6px; stroke-linejoin:round; }
```

Reveal + chart motion — reuse `.arch-node` / `.arch-line` (the template wires them to
`.slide.is-active` with an extended nth-of-type stagger up to ~12 nodes). Boxes are
`<g class="arch-node">`, edges are `<path class="arch-line edge">`.

Three details make the charts read precise and feel alive (all in the template CSS):

```css
/* Solid lines that DRAW ON. dasharray longer than any path → one solid dash (no dots),
   and dashoffset 2000→0 sweeps it on. No per-path pathLength needed. */
.arch-line { opacity:0; stroke-dasharray:2000; stroke-dashoffset:2000;
  transition:opacity 300ms ease, stroke-dashoffset 900ms ease; }
.slide.is-active .arch-line { opacity:1; stroke-dashoffset:0; }
/* `.edge.soft` keeps its own dasharray:6 5 (higher specificity) → stays dashed for a
   soft/optional dependency, and the same dashoffset sweep settles the dashes into place. */

.c4 svg { shape-rendering:geometricPrecision; }   /* crisp geometry */

/* breathing glow on the focal node — draws the eye to the system; reduced-motion kills it */
.c4 rect.b-system, .c4 rect.b-feat { animation:heropulse 3.6s ease-in-out infinite; }
@keyframes heropulse { 0%,100%{ filter:drop-shadow(0 10px 22px rgba(0,63,130,0.30)); }
  50%{ filter:drop-shadow(0 15px 32px rgba(0,87,183,0.46)); } }
```

Precision tips: prefer **orthogonal edges** (`M x1 y1 H xmid V y2` style) over long diagonals —
they read as engineered. Keep `.edge.soft` (dashed) for staging/optional links and solid for
hard calls. Because solid lines hide nothing, double-check every endpoint actually meets its
box once you switch them on.

The template's `<defs>` carries the gradients (`cg-system`, `cg-container`, `cg-feat`) and
arrowhead markers (`ah`, `ah-soft`, `ah-warm`). Use them; don't redefine per slide.

## Box snippet (copy + adjust x/y/labels)

```html
<g class="arch-node">
  <rect class="b b-system" x="460" y="360" width="280" height="120" rx="15"/>
  <svg x="480" y="380" width="26" height="26" class="node-ic on"><use href="#i-bot"/></svg>
  <text class="tt on" x="480" y="430" style="font-size:19px">RPA Agent</text>
  <text class="ts on" x="481" y="452">PDD -> ARP + TARP</text>
  <text class="kind on" x="480" y="472">SOFTWARE SYSTEM</text>
</g>
```

Use `.on` variants for text on a dark fill (system/container/feat). For light boxes
(component/actor/ext) drop `.on`.

## Edge snippet

```html
<path class="arch-line edge" d="M460 360 H300 V362" marker-end="url(#ah)"/>
<text class="elabel" x="360" y="352">artifacts</text>
```

`marker-end="url(#ah)"` adds the arrowhead. Place the `<text class="elabel">` near the
segment midpoint; the white halo keeps it readable where it crosses lines/grid.

## Coordinate discipline (this is where bugs hide)

- **Pick one viewBox per diagram** (e.g. `0 0 1200 600`) and lay everything out in those
  units with `preserveAspectRatio="xMidYMid meet"`.
- **Derive edge endpoints from each box's geometry.** A box at `x=350 width=320` has its
  right edge at **x=670** — start its outgoing edges at 670, not at some number copied from a
  box on another slide. Carrying coordinates across slides is the #1 source of "floating"
  edges that start in empty space.
- **Route edges through the gutters between boxes**, never through a box. When a vertical run
  would cut a box, find the empty x-lane between two columns (e.g. between an inner box's
  right edge and an outer column's left edge) and drop the riser there.
- **Edge target = semantic target.** The arrow for "staged to GCS" must end on the GCS box.
  Double-check each arrowhead lands on the box its label names.
- **Put edges before boxes** in source order so boxes render on top of line ends.
- **Edge labels**: keep them short; rely on the halo for legibility; nudge off the line if
  they collide with a box edge.

## Verification (mandatory — screenshot every diagram slide)

Static HTML has no compiler to catch overlap. Verify in a real browser:

1. **Serve over local HTTP — `file://` gets mangled.** The browser-automation navigate tool
   force-prepends `https://` to a `file://` URL and lands on an error page. Instead:
   ```bash
   cd <dir-with-the-html> && python -m http.server 8765 --bind 127.0.0.1   # run in background
   ```
   then navigate to `http://127.0.0.1:8765/<deck>.html`.
2. **Screenshot each diagram slide** (L1, L2, L3 graph, L4) and eyeball for: box overlap,
   illegible/cramped labels, edges starting off their box, edges crossing through boxes,
   arrowheads on the wrong box, label-over-box-text collisions.
3. **Navigation gotcha:** after a reload the page often lacks keyboard focus, so Arrow keys do
   nothing. Click into the slide first, or click a dot in the right-side nav (the dots are
   small — clicking the *active* dot re-centers the current slide), or use wheel-scroll which
   the deck's wheel handler catches. `End`/`ArrowUp` work once the page has focus.
4. **Fix and re-verify.** Common fixes: move a colliding label into a gutter; re-anchor edge
   origins to the true box edge; reroute a riser through an empty x-lane; repoint an arrow at
   the correct box.
5. **Stop the server** when done (`pkill -f "http.server 8765"`).

Do not claim the deck is done until you've seen each diagram slide rendered correctly.

## Polish pass (after layout is correct)
- Framed canvas (`.c4` panel) — already in the CSS above; lifts diagrams off the grid.
- Depth shadows on boxes; stronger tinted shadow on the hero/focal node so the eye lands
  there first (hierarchy by elevation, not just color).
- Balance sparse cards (e.g. an L4 call-tree card with empty space) by pushing an "at a
  glance" footer to the bottom with `margin-top:auto`.
