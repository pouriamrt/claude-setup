---
name: backend-patterns
description: Production constraints for Node.js, Express and Next.js API routes, covering rate limiting, multi-table writes and background jobs. Use when building or reviewing these routes and their data access.
metadata:
  origin: ECC
---

# Backend Constraints

## Rate limiting

Rate limiting must use a shared store such as Redis, a gateway, or the
platform's native limiter. Do not use per-process in-memory counters for
production APIs: they reset on deploy, split across replicas, and fail open in
serverless or multi-instance environments.

Keep the backend layer responsible for choosing the integration point and error
shape; use the `security-reviewer` agent for abuse case review.

## Multi-table writes

With Supabase, put the writes in one Postgres function and call it through
`rpc`. Let the function raise on failure. A `WHEN OTHERS` handler that returns
`success: false` leaves `error` empty, so the caller treats a rolled-back write
as done.

## Background jobs

Use a durable queue. An in-process array loses its jobs on deploy and is not
shared across replicas.
