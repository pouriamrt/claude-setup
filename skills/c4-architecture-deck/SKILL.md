---
name: c4-architecture-deck
description: >-
  Generate a polished, presentation-grade HTML slide deck that explains a codebase or
  system using the C4 model (Context -> Container -> Component -> Code), with hand-authored
  inline-SVG architecture diagrams that match a reference visual theme. Use this whenever
  the user wants an architecture presentation, a C4 diagram deck, an "explain the codebase"
  slide deck, an architecture overview/walkthrough for engineers or stakeholders, or asks to
  visualize a system's structure as slides -- even when they say "architecture slides",
  "system design deck", "C4 diagrams", "present how this codebase is built", or "make a deck
  like <existing.html> but about the architecture", without naming C4 explicitly. Also use
  when they want a new deck that matches the look of an existing presentation. This skill
  pulls in the frontend-design, ui-ux-pro-max, impeccable, and design-taste skills for visual
  quality and anti-generic polish.
---

# C4 Architecture Deck

Turn a codebase into a presentation-grade, self-contained HTML slide deck that explains its
architecture through the **C4 model**, with hand-authored inline-SVG diagrams that match a
chosen visual theme. The output is one `.html` file that opens in any browser — no build
step, no dependencies beyond Google Fonts.

## What you produce

A single self-contained `.html` deck with the bundled (or copied) slide engine:
scroll-snap full-bleed slides, dot navigation, arrow/wheel/touch nav, speaker notes on `N`,
print on `P`, and a progress rail. The default structure is **8 slides**:

1. **Cover** — title, the four C4 levels as chips.
2. **C4 primer + legend** — the zoom ladder (Context -> Container -> Component -> Code) and
   the element vocabulary (Person / System / Container / Component / External).
3. **L1 System Context** — the system, its human actors, its external neighbours.
4. **L2 Containers** — the deployable/runnable units and data stores inside the boundary.
5. **L3 Components (graph)** — the major building blocks inside the main container and how
   they call each other.
6. **L3 Components (detail/roster)** — a denser view (e.g. a sub-agent/module roster) when
   the component count is high; fold into slide 5 if it's small.
7. **L4 Code** — ONE component, up close: a call hierarchy + key maps. Use L4 sparingly.
8. **Recap** — the four levels stacked as a "you-are-here" ladder.

Scale the slide count to the system: a tiny codebase may collapse L3 into one slide and skip
the L4 dive; a large one may want two L4 dives. Let the architecture decide.

## Workflow

Do these in order. Steps 0–2 gather; 3 builds; 4–5 verify and refine.

### 0. Invoke the design skills (each plays a distinct role)
This skill is a thin orchestrator over the design skills — lean on them rather than
hand-rolling taste. Invoke each where it adds the most value (and skip gracefully any that
aren't installed on this machine). Crucially, **none of them may override a copied reference
theme** — they raise the craft and catch generic-looking output, but the theme stays verbatim
(see step 1). Their roles:

- **`frontend-design`** — *direction + craft bar*: typography hierarchy, one orchestrated
  staggered page-load reveal, depth/atmosphere, meticulous detail. When matching a reference
  theme, apply the craft bar to execute that *existing* aesthetic — do not invent a new one.
- **`ui-ux-pro-max`** — *the diagram rulebook*: layout/spacing/hierarchy for dense node-edge
  diagrams. Key picks: hierarchy via size/spacing/contrast (not color alone), every box gets a
  type label (color-not-only), edge direct-labeling, subtle gridlines, >=4.5:1 text contrast,
  8px spacing rhythm, staggered reveals.
- **design-taste skill** (e.g. **`design-taste-frontend`**, or `gpt-taste` / a similar
  taste skill if that's what's installed) — *anti-slop guard*: keep the deck from reading as
  templated/AI-generic. Use it to sanity-check the cover, type scale, and overall feel for
  default-y choices before committing.
- **`impeccable`** — *audit + polish*: best used in **step 5** as a critique pass over the
  rendered deck — visual hierarchy, cognitive load, contrast/accessibility, spacing,
  alignment, micro-interactions. It turns "renders fine" into "feels deliberate."

Use whichever of these skills are installed; skip the rest. Treat these as a panel: frontend-design + ui-ux-pro-max + the taste skill inform *authoring*
(steps 3); impeccable critiques the *result* (step 5). If two skills conflict, the reference
theme wins, then accessibility/legibility, then taste.

### 1. Establish the theme (copy verbatim — never reinvent)
- **If the user points at a reference deck** (or one already exists, e.g. under
  `presentation/`): READ it and copy its `<style>` block and slide-engine `<script>`
  **verbatim**. You are swapping slide *bodies*, not redesigning. This is the common case and
  the highest-leverage rule — a matched theme is what makes the deck look like it belongs.
- **Otherwise**: start from the bundled `assets/deck-template.html` (the reference house style),
  which already contains the full CSS system, the C4 SVG primitives, the SVG icon/gradient
  defs, and the `Deck` JS engine. Copy it and fill in the slides.

### 2. Scan the codebase for C4 structure
Dispatch an **Explore agent** (read-only, protects your context) with a C4-oriented prompt.
The exact prompt template and what to extract per level are in
`references/c4-model.md` — read it now.

**Verify facts against the code, do not trust the agent's summary.** Scans routinely
misreport details (model IDs, which class does what, exact function names). Spot-check
anything that will appear as a label on a diagram by opening the actual file.

### 3. Author the slides
Follow `references/c4-model.md` for *what content* goes on each level, and
`references/svg-diagram-patterns.md` for *how to draw* the inline-SVG diagrams (box classes,
edges, labels, the canvas frame, depth, reveal stagger). Read both before authoring.

Diagram slides (L1/L2/L3 graph, L4 call-tree) are hand-authored inline SVG / HTML — never
Mermaid or an external library — so they match the theme's polish exactly.

### 4. Verify in the browser (mandatory — do not claim done without this)
Static HTML has no build step, so the real risks are SVG coordinate overlap, illegible
labels, and edges that float off their boxes. **Serve the file over local HTTP and screenshot
every diagram slide.** The full procedure, the known `file://` gotcha, the navigation
workaround, and the fix checklist are in `references/svg-diagram-patterns.md` under
"Verification". Fix overlaps, floating edge origins, and wrong edge targets before moving on.

### 5. Polish + audit
Once the layout is correct, add depth and balance: the framed "canvas" panel behind each SVG
diagram, soft drop-shadows on boxes (stronger + tinted on focal/hero nodes), and a footer
caption to balance any sparse card. These are in the template's CSS already; if you copied a
different theme, port them (see `references/svg-diagram-patterns.md`).

Then run an **`impeccable`** critique pass over the rendered deck (if installed) — let it flag
weak hierarchy, cramped spacing, low-contrast labels, misalignment, and any slide that still
reads as generic. Fold its high-value findings back in, re-verify in the browser (step 4), and
stop when the deck feels deliberate rather than merely correct. Keep the reference theme intact
while doing so — polish within it, don't redesign it.

## Non-negotiables (the rules that make or break the result)

- **Theme is copied verbatim; only content changes.** Matching beats originality here.
- **Every C4 box carries a type label** (PERSON / SYSTEM / CONTAINER / COMPONENT / EXTERNAL).
  Tint differentiates, the label disambiguates — never rely on color alone.
- **Edge origins derive from each box's own geometry.** Never copy edge coordinates from one
  slide to another; a box at a different x/y needs different edge endpoints. (This was a real
  bug: edges started 70px off the box because coordinates were carried over from another
  slide.)
- **Edge *targets* must be semantically correct.** An arrow labelled "staged to GCS" must
  actually point at the GCS box, not a neighbour.
- **Verify visually before claiming done.** Screenshot each diagram slide; trust the pixels,
  not the markup.

## Bundled resources

- `assets/deck-template.html` — the house-style scaffold: full CSS, C4 SVG primitives, icon
  & gradient defs, the `Deck` JS engine, and skeleton slides demonstrating the patterns. Copy
  this when there's no reference deck to match.
- `references/c4-model.md` — what C4 is, the codebase-scan Explore prompt, the recommended
  per-slide content, and the element-vocabulary → CSS-class mapping. Read before authoring.
- `references/svg-diagram-patterns.md` — how to hand-author the SVG diagrams (boxes, edges,
  halo labels, canvas frame, depth, reveal stagger) plus the browser verification procedure
  and pitfalls. Read before authoring and before verifying.
