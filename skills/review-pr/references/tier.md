# Risk tier and lens routing

The tier decides how hard to look and what the verdict may be. It comes from the change, not the
author. **Fail closed:** an unreadable diff, a diff over ~1.5 MB, or anything you can't judge is high.

"Source lines" = added + removed lines, not counting docs (`*.md`, `docs/`), tests (`__tests__/`,
`test/`, `tests/`, `*.test.*`, `*.spec.*`, `*_test.go`) and lockfiles.

## High (two humans should read it) — any one of:
- **Paths:** DB migrations/schema; auth, permissions, sessions; billing or payments; `.github/workflows/`;
  Dockerfiles, deploy, Helm/k8s, Terraform, production values; CODEOWNERS; review or auto-approve
  config; agent hooks or settings (`.claude/hooks/`, `.claude/settings*.json`, `.mcp.json`), and
  scripts inside agent skills; git hooks (`.husky/`, `.githooks/`).
- **Added or removed lines matching:** data deletion (`deleteMany`, `DROP TABLE`, `dropCollection`,
  bulk deletes), credentials (`api_key|secret|password|private_key` assigned a value), signed or
  presigned URLs, tenant or storage routing.
- **Interfaces:** a change to the exported API of a shared library or package entry points
  (`main`, `exports`, `types` in package.json), or a public HTTP/GraphQL/event contract other services consume.
- **Size:** more than 500 source lines.
- **Repo rules:** a path the repo's own CODEOWNERS, REVIEW.md or review config marks as sensitive.

## Low (machine checks are enough if green)
At most 10 source lines, no high reason, and no lens below routed except `security`
(e.g. a flag flip, copy, a tracking event, a dependency patch, a test-only change).

## Medium
Everything else: ordinary product or service logic.

After the rules, ask: "does anything in this specific change still need a human?" Raise the tier one
level, and say why, when the change alters default behaviour every user or caller sees (a library's
documented env var, default or output), touches money, data or permissions indirectly, or is hard to
roll back (stored data, published packages, emails sent).

## Lenses (`general` always runs on top of these)
Match the patterns below on source lines only (not tests, docs or lockfiles), except for `tests`.
| Lens | Runs when |
|---|---|
| `tests` | medium+ and the PR changes behaviour, or touches test files |
| `security` | any tier; paths with auth, token, session, middleware, webhook, cors; or diff lines with token, secret, password, jwt, cookie, cors, origin, permission, role, acl, signature, hmac, redact, pii, revoke |
| `runtime` | medium+ and diff lines with await, timers, sleep, retry/backoff, Promise.all/race, locks, mutex, goroutines, queues, streams, cron, spawn, readFile |
| `contracts` | medium+ and the PR changes an exported function/type, API route, GraphQL schema, event/queue payload, DB model, or config/env key |

Write `tier.json` as `{"tier": "medium", "reasons": ["..."], "lenses": ["general", "tests", ...]}`.
