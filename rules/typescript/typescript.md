---
paths:
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.js"
  - "**/*.jsx"
---
# TypeScript / JavaScript

Base rules: `common/engineering.md`. Tool commands: `CLAUDE.md` Defaults (`bun`, `pnpm`, `tsc --noEmit --strict`). No Prettier, tsc, or console.log hook is registered, so run checks yourself.

- Explicit parameter and return types on exported functions, shared utilities, and public methods; let locals infer. Repeated inline object shapes become named types.
- `interface` for object shapes that may be extended or implemented; `type` for unions, intersections, tuples, mapped and utility types. String-literal unions over `enum` unless interop needs one.
- No `any` in app code: `unknown` for external input, then narrow; generics when the type depends on the caller. `catch (error: unknown)` and narrow with `instanceof Error`.
- React: props as a named `interface`/`type`, callback props typed, no `React.FC` without a reason; custom hooks clean up their effects.
- Immutable updates: spread into a new object; `Readonly<T>` on inputs you must not change.
- `.js`/`.jsx`: JSDoc types when a TS migration isn't practical, kept true to runtime behavior.
- Validate at boundaries with Zod and derive types via `z.infer<typeof schema>`.
- No `console.log` in production code; use a logger (pino, winston).
- Secrets from `process.env`, checked at startup (throw if missing).
- E2E for critical flows → `e2e-runner` agent (Playwright). Security audit → `security-reviewer` agent. Broader idioms → `coding-standards` and `frontend-patterns` skills.
