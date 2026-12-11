---
paths:
  - "**/*.go"
  - "**/go.mod"
  - "**/go.sum"
---
# Go

Base rules: `common/engineering.md`. Idioms → `golang-patterns` skill; tests → `golang-testing` skill. No gofmt or vet hook is registered, so run them yourself.

- `gofmt` and `goimports` are mandatory. `gofmt` is on PATH; `goimports`, `staticcheck`, and `gosec` are not. Install into `~/go/bin`: `go install golang.org/x/tools/cmd/goimports@latest` · `go install honnef.co/go/tools/cmd/staticcheck@latest` · `go install github.com/securego/gosec/v2/cmd/gosec@latest`.
- Before calling it done: `go vet ./...`, `staticcheck ./...`, `gosec ./...`.
- Accept interfaces, return structs. Keep interfaces small (1–3 methods) and define them where they are used, not where they are implemented.
- Inject dependencies through constructors (`NewUserService(repo, logger)`); functional options (`func WithPort(p int) Option`) for optional config.
- Wrap every error with context: `fmt.Errorf("create user: %w", err)`.
- `context.Context` for cancellation and timeouts: `ctx, cancel := context.WithTimeout(ctx, 5*time.Second)` then `defer cancel()`.
- Secrets via `os.Getenv`, checked at startup; fail fast when empty.
- Tests: table-driven `go test`; always `go test -race ./...` (needs cgo: `CGO_ENABLED=1` and MSYS2 `gcc` are both present here); coverage via `go test -cover ./...`.
