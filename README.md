# review-pr

A Claude Code skill that reviews one GitHub pull request and drafts a short review you can post.
The method behind it is in [How it reviews](#how-it-reviews) below.

## Install
You need Claude Code plus `gh` (logged in with `gh auth login`), `git` and `jq`. It works on Linux and macOS.

**As a plugin** (from a git repo holding this folder):
```
/plugin marketplace add <owner>/<repo>
/plugin install review-pr@review-pr-skill
```
Run it as `/review-pr:review-pr <PR URL>`.

**Or copy the skill folder:**
```bash
cp -R skills/review-pr ~/.claude/skills/review-pr
```
Run it as `/review-pr <PR URL>`.

## Use
```
/review-pr https://github.com/<owner>/<repo>/pull/123
/review-pr <url> --full    # re-review the whole PR, not only commits since your last review
/review-pr <url> --post    # pre-approves posting a COMMENT review; approve/request-changes still ask
```
It prints the tier, the proposed verdict, the exact comments and the dropped findings, then asks
before posting anything. Run it again after the author pushes: it reviews only the new commits,
re-checks earlier findings, and replies "fixed in <sha>" on the ones that were fixed.

State lives in `~/.cache/review-pr/<owner>-<repo>-<n>/`. Set `REVIEW_PR_STATE` to move it.
The PR is checked out in a detached git worktree there, never in your working tree. If you run
the skill from inside a clone of the PR's repo, that clone is used; otherwise a partial clone is
cached. Reusing your clone adds a `refs/review-pr/<n>` ref and a worktree entry to it, but never
touches your checkout; set `REVIEW_PR_USE_CWD=0` to always use the cache instead. Remove the worktree with `git worktree remove` when you're done with the PR.

## How it reviews
1. **Risk tier** (low / medium / high) from paths, patterns and size. Migrations, auth, billing,
   CI, deploy, secrets, data deletion, public interfaces and 500+ line PRs are high. Anything
   unclear is high. The tier decides the depth, the models and whether approval is allowed.
2. **Finders in parallel.** A general reviewer (Opus) always runs, plus routed lenses (Sonnet):
   `tests`, `security`, `runtime` (concurrency, timing), `contracts` (callers and consumers of
   changed shapes). Every finder follows a **depth floor**: read changed files in full, their
   callers, callees and tests, and grep for stale tests or allowlists that will turn CI red. It
   also looks **beyond the diff**, at commit messages, linked PRs, the other service's code and
   deploy config. A finder that quits early on a real PR is re-run.
3. **Noise filter before writing.** Drop what the PR body already answers, what a guard elsewhere
   handles, what was made on purpose, what a bot or person already raised, and style.
4. **Dedupe** to one finding per mechanism.
5. **Adversarial verification.** Three independent Opus agents try to *disprove* every blocker.
   On high-tier PRs they check every finding. A majority must confirm. A split becomes a question.
   "It's intended" doesn't count as a refutation when the finding shows a concrete failure.
6. **Buckets and verdict.** 🔴 Must fix only for issues the PR introduces, that break behaviour,
   lose data or open a security hole, and that are shown in code. Then 🟠 / ❓ / 🟢 / 📦 / ⚪.
   REQUEST_CHANGES needs a confirmed 🔴. High tier never approves. Medium approves only with zero
   findings and CI not failing.
7. **Comment style.** At most 3 inline comments, each ≤4 lines: consequence, evidence, smallest
   fix. The body is ≤6 lines and says what was checked. The review is pinned to the reviewed SHA
   and re-checked before posting.

## Tuning for your repo
Finders read `CLAUDE.md`, `AGENTS.md` and `REVIEW.md` from the PR's base branch. Write
team-specific rules there, such as "always check X when touching Y" or "don't flag Z". To change
the tier rules or lenses for everyone, edit `skills/review-pr/references/tier.md` and `lenses.md`.
