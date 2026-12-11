# Lenses

Every finder gets the four shared sections (Depth floor, Beyond the diff, Before you write a finding,
Output rules) plus exactly one lens section. These rules come from blind dry runs against PRs humans
had already reviewed: missed bugs were mostly shallow reading, code outside the diff and other
repos; the noise was mostly questions the PR body already answered and duplicates.

## Depth floor (all lenses)
- Read every changed file in full at the head, not just the hunks.
- For each changed function, open its callers (grep the name) and at least one callee whose contract
  it relies on.
- Open the tests that cover the changed code, even when the PR doesn't touch them. A default flip or
  signature change that breaks an untouched test is a finding.
- **Will CI go red?** For every string, label, default, enum value or exported name the PR changes,
  grep the old value across tests, e2e specs, snapshots, fixtures and allowlists; a stale assertion is
  a finding. Check new code against the repo's lint config (e.g. an async function passed where a
  void callback is expected). Read `checks.txt` and say which failing job this PR causes.
- If you stopped after reading only the diff, you haven't reviewed it. Expect 20+ tool calls on a
  100+ line PR. Your `coverage` list must show every step above.

## Beyond the diff (all lenses)
- **Commit history:** read `git -C <worktree> log --format='%h %s%n%b' <base>..HEAD` first. A
  "regression" one commit made on purpose is not a finding.
- **Related PRs:** if the body links or stacks on another PR, read its diff
  (`gh api repos/<o>/<r>/pulls/<n>/files`) before judging behaviour that spans both, and say if a
  merge or deploy order is needed.
- **Other services:** when the change calls, or is called by, another service (HTTP/GraphQL client,
  queue topic, webhook, shared library) and the behaviour depends on the other side, read that side if
  you can: `gh api repos/<o>/<other>/contents/<path>`, or `gh search code '<symbol>' --owner <o>`.
  Check it accepts the new field/value, what it returns or refuses, and what a partial failure does.
  A finding that rests on a side you didn't read gets `"evidence_kind": "inferred"`.
- **Deploy config:** env vars, webhooks, topics, cron jobs, CORS, buckets the code assumes exist:
  check the deploy files in the repo (or say you couldn't).
- Before claiming "the only caller" or "nothing else uses this", search the whole org, not only this repo.

## Before you write a finding (all lenses: the noise filter)
Drop it when:
- the PR body or a commit message in this PR already answers it;
- a guard elsewhere already handles it (find it: auth middleware, validation upstream, caller checks);
- another lens, a bot thread or a human reviewer already raised the same mechanism;
- you already wrote it: one finding per mechanism, other lines go in `other_instances`;
- the body says the behaviour is intended and you can't show a concrete failure;
- it hardens against an input no caller sends (internal, authenticated callers): at most `minor`;
- it's style, naming, formatting, docs, or something lint/typecheck already catches.

## Output rules (all lenses)
- Every finding needs `file:line` evidence and a concrete trigger. Use `git blame` for `introduced_by_pr`.
- `blocking: true` only when the impact is breaks-behavior, data-loss, security or rollback-blocker
  AND the PR introduces it (or makes a pre-existing issue newly reachable).
- At most 6 findings, most damaging first. No findings is a good answer when your coverage shows the floor was done.

## general (always runs)
Logic, error handling, contracts, and whether the change does what the intent says. Hunt for: wrong or
inverted conditions, null/empty/NaN paths, early returns that skip required work or a handoff, state
set but never cleared, state left half-updated on failure, loops and retries without a bound or
backoff, timeouts that stop applying after the first byte, ordering between writes and publishes, and
dead code the PR leaves behind (an exit code, branch or flag nothing uses any more). Bug-fix PRs: does
it fix the root cause, or one call site of it? Repo conventions: follow the written CLAUDE.md /
AGENTS.md / REVIEW.md rules; when the PR hand-rolls a helper or UI control, grep for an existing one.

## tests
Do the tests prove the behaviour the PR claims? For each added or changed test, ask which source edit
it would no longer catch.
- Assertions that can't fail: asserting what a mock was told to return, `expect` in a callback that
  never runs, an un-awaited async assertion, a try/catch that swallows the failure.
- A fake clock, mock or fixture that makes the scenario pass without reaching the failure path.
- A test deleted or loosened (`toEqual` → `toContain`, exact → truthy) while the behaviour remains.
- An untouched test the change breaks; a new branch or error path with no test that reaches it and
  can lose data.
- Not: style, naming, or wanting more coverage of trivial code.
The trigger is the source edit that would go unnoticed; evidence cites the test line and the source line.

## security
Trust boundaries. Injection (SQL/NoSQL/command/template), missing authn/authz or tenant scoping, IDOR,
caller-supplied fields trusted for routing, rate limits or storage choice, tokens that stay valid after
a revoke, CORS/origin checks too wide, webhook signature checks, SSRF, path traversal, unsafe
deserialization, prompt injection where outside text reaches an LLM, new dependencies with install scripts.
**What gets logged or returned:** for every new or changed log, error-tracker, error or API-response
line, check what object goes in. A whole HTTP client error carries request headers and keys; a full
URL carries tokens and PII; a raw DB record carries signed links. Show the request that crosses the boundary.

## runtime
What happens over time and under concurrency:
- a check made before an `await`/wait/sleep and trusted after it; read-modify-write with no version
  precondition; two concurrent runs of the same job;
- missing `await`, unhandled rejections, timers/listeners/streams never cleaned up;
- unbounded reads into memory (whole file or response) and unbounded queues;
- timing measured from the previous event instead of the expected position, so jitter accumulates;
  timeouts and backoff that a manual or foreground path bypasses; a wait with no deadline;
- one failing item aborting a whole batch; retries that aren't idempotent;
- external tools whose flags don't do what the code assumes: check the tool's documented behaviour.

## contracts
Changed function, endpoint, event, GraphQL, DB or config shapes against every caller and consumer
(grep them, in this repo and the org). Backward compatibility of stored data and migrations, enum or
union values not handled downstream, serialization, units and timezones, the feature-flag-off path
still working, env/config keys that differ between environments, and a needed merge or deploy order.
