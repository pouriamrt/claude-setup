# C4 model — content reference

The C4 model describes software at four zoom levels. Each level zooms in one notch and adds
detail; the same system gets four maps. Pick the altitude that answers the question.

| Level | Name | Shows | Audience question |
|------|------|-------|-------------------|
| **L1** | System Context | the system as one box + the people and external systems around it | "who uses it, what it talks to" |
| **L2** | Container | the deployable/runnable units and data stores **inside** the system | "what are the runtime pieces" |
| **L3** | Component | the major building blocks inside one container + how they call each other | "how is it built internally" |
| **L4** | Code | the classes/functions inside **one** component | "how does this one piece work" |

L4 is used **sparingly** — one targeted dive on the gnarliest/most-interesting component
earns its place; covering everything at L4 is noise.

## Element vocabulary → CSS class

Boxes are differentiated by **tint AND a type label** (never color alone). The bundled theme
provides these classes (see `svg-diagram-patterns.md` for the full CSS):

| C4 element | meaning | rect class | text label |
|-----------|---------|-----------|-----------|
| Person | a human actor | `b-actor` | `PERSON` |
| Software System (ours) | the system under focus | `b-system` | `SOFTWARE SYSTEM` |
| Container | a runtime unit / data store | `b-container` | `CONTAINER` / `CONTAINER · STORE` |
| Component | a building block inside a container | `b-component` | `COMPONENT` |
| External system | someone else's system | `b-ext` | `EXTERNAL` |
| Focal/hero node | the one box the eye should land on | `b-feat` (or `b-system`) | — |
| Cluster | a group of components shown as one box | `b-cluster` | — |
| Boundary | dashed frame you are zooming inside of | `boundary` + `boundary-tag` | — |

## Scanning a codebase for C4 structure

Dispatch a read-only **Explore agent** with a prompt like the template below. Adapt the file
list to the actual repo. Ask for a **compact structured report**, not code dumps.

```
I'm building a C4-model architecture deck for the codebase at <ROOT>. Return an ACCURATE
structural map across C4 levels — names, files, one-line responsibilities, dependency edges.
Be thorough but compact; NOT long code dumps.

Read the entrypoints, config/deploy, the main package modules, and the data/schema layer.

Report in clearly labeled sections:

1. C4 L1 (System Context): the software system itself. Human actors (who, and how they
   interact). External systems it touches (name, protocol/intent, direction of each
   relationship: who calls whom). Include the primary input/trigger.

2. C4 L2 (Containers): separately deployable/runnable units + data stores. For each: tech,
   responsibility, and what talks to what.

3. C4 L3 (Components inside the main container): the major building blocks (entrypoint,
   routers/coordinators, handlers, the core modules, utilities, schemas, callbacks). Show the
   call/dependency edges between them and what state/data each reads or writes.

4. C4 L4 (Code) for ONE component — <pick the gnarliest: the renderer, the parser, the core
   algorithm>: main functions/classes and their call hierarchy.

Also report exact version/model/config identifiers and VERIFY them against the code — do not
trust my summary or restate assumptions.
```

**After the scan: verify before drawing.** Open the actual files for any fact that will be a
diagram label (exact module names, which model/version, who-calls-whom). Scans misreport
details surprisingly often.

## Per-slide content guide (8-slide default)

### S1 — Cover
Eyebrow + display headline naming the system; chips for the four C4 levels; a meta line
crediting the stack. Keep it to the theme's cover pattern.

### S2 — C4 primer + legend
A 30-second explanation of the four-level zoom ladder, plus the element-vocabulary legend
(Person / System / Container / Component / External) so the audience can read the diagrams.
Use the theme's "ladder" rows + a legend grid.

### S3 — L1 System Context
One hero **System** box (`b-system`) centered. **Persons** (`b-actor`) across the top.
**External systems** (`b-ext`) around the sides/bottom. A channel box (e.g. the UI users go
through) often sits between persons and the system. Label every edge with intent + direction
(who initiates). Keep it to ~3 persons and ~5 externals — fold minor ones into edge labels.

### S4 — L2 Containers
A dashed **boundary** enclosing the **containers** (`b-container`). Persons/externals sit
outside the boundary. For each container show tech + responsibility. Label edges with the
mechanism ("read/write state", "save artifact", "LLM calls", "telemetry", "staged to ...").
Route edges through gutters between boxes — don't cut through a box (see svg patterns).

### S5 — L3 Components (graph)
A boundary labelled with the container/entrypoint. The **coordinator/router/entrypoint** at
top (use `b-feat` so it pops). Its immediate collaborators (tools/handlers) in a row. Heavy
clusters of similar items (e.g. "12 worker agents") collapse into one `b-cluster` box —
detail them on the next slide. Support modules (utilities, schemas, callbacks) as
`b-component` along the bottom. Annotate edges with the call mechanism.

### S6 — L3 Components (detail / roster)
When the component count is high, a denser HTML-card view: group by stage/role, with model or
tech pills and the output/artifact each produces. Skip this slide (fold into S5) if the
component set is small.

### S7 — L4 Code (one component)
Pick the most interesting component. Left: a **call hierarchy** as an indented mono tree
(entry function highlighted). Right: supporting maps/tables (e.g. a type→implementation map)
and a short list of the load-bearing tricks/gotchas in that file. Add an "at a glance" footer
(line count, # helpers, key property) to balance the card.

### S8 — Recap
The four levels as a stacked "you-are-here" ladder, each rung cross-referencing its slide(s).
A closing card. Speaker-notes hint.

## Speaker notes
Write a talk track for every slide (3 bullets, spoken voice) keyed by slide `id` in the
`.notes-section[data-for="<id>"]` blocks. Presentable standalone.
