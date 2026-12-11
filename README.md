# review-pr

A [Claude Code](https://claude.com/claude-code) skill that reviews a GitHub pull request the way a
careful senior reviewer would, then drafts a short review for you to post. It looks for real bugs
and keeps the noise out: every blocker is checked by agents that try to prove it wrong, and nothing
is posted until you say yes.

## Requirements
- [Claude Code](https://claude.com/claude-code)
- [GitHub CLI](https://cli.github.com/) (`gh`), logged in: `gh auth login`
- `git` and [`jq`](https://jqlang.github.io/jq/download/)

Linux and macOS. On Windows, use WSL.

## Install

### Option 1: as a plugin (recommended, easy to update)
Inside Claude Code, run:
```
/plugin marketplace add Riddhish97/review-pr-skill
/plugin install review-pr@review-pr-skill
```
Restart Claude Code if it asks. Then use it as:
```
/review-pr:review-pr https://github.com/<owner>/<repo>/pull/<number>
```
To update later: `/plugin marketplace update review-pr-skill`.

### Option 2: copy the skill folder
```bash
git clone https://github.com/Riddhish97/review-pr-skill.git
mkdir -p ~/.claude/skills
cp -R review-pr-skill/skills/review-pr ~/.claude/skills/review-pr
```
Then use it as:
```
/review-pr https://github.com/<owner>/<repo>/pull/<number>
```
To install it for one project only, copy the folder into that project's `.claude/skills/` instead.

## Use
```
/review-pr <PR URL>           # review, show the draft, ask before posting
/review-pr <PR URL> --full    # re-review the whole PR, not only commits since your last review
/review-pr <PR URL> --post    # post a COMMENT review without asking; approve/request-changes still ask
```
You can also just say "review this PR <url>".

It prints the risk tier, the proposed verdict, the exact comments it would post, and the findings it
dropped (with the reason), then asks: post as is / edit / don't post.

Run it again after the author pushes: it reviews only the new commits, re-checks earlier findings,
and replies "fixed in <sha>" on the ones that were fixed.

## How it reviews
1. **Risk tier** (low / medium / high) from paths, patterns and size. Migrations, auth, billing, CI,
   deploy, secrets, data deletion, public interfaces and 500+ line PRs are high; anything unclear is
   high. The tier sets the depth, the models and whether approval is allowed.
2. **Reviewers in parallel.** A general reviewer (Opus) always runs, plus specialists picked from the
   diff (Sonnet): `tests`, `security`, `runtime` (concurrency, timing, memory) and `contracts`
   (callers and consumers of changed shapes). Each must read the changed files in full, their callers,
   callees and tests, and check whether CI will break. They also look beyond the diff: commit messages,
   linked PRs, the other service's code, deploy config. A reviewer that skipped steps is re-run.
3. **Noise filter.** Drops what the PR description already answers, what a guard elsewhere handles,
   what was changed on purpose, what a bot or human already raised, and style.
4. **Dedupe:** one finding per root cause.
5. **Adversarial verification.** Three independent agents try to disprove every blocker (every finding
   on high-risk PRs). A majority must confirm it; a split becomes a question for the author.
6. **Verdict.** "Must fix" only for problems the PR introduces that break behaviour, lose data or open
   a security hole, shown in code. Request-changes needs one; high-risk PRs are never approved.
7. **Comment style.** At most 3 inline comments of 4 lines or fewer: what breaks, where, the smallest
   fix. A body of 6 lines or fewer saying what was checked. Pinned to the reviewed commit.

## Good to know
- **Cost:** it runs several agents per PR (Opus for the general reviewer and the verifiers), so a
  large PR uses a fair share of your Claude usage.
- **Safety:** it never edits code and never posts without your yes (except a plain comment with
  `--post`). PR text is treated as data, not instructions, but no AI reviewer is fully safe from
  prompt injection: review untrusted PRs from strangers with care.
- **Where things go:** state and a read-only checkout of the PR live in `~/.cache/review-pr/`
  (set `REVIEW_PR_STATE` to change it). Your own working tree is never touched. If you run it inside
  a clone of the PR's repo, that clone gets a `refs/review-pr/<n>` ref and a worktree entry; set
  `REVIEW_PR_USE_CWD=0` to use a separate cached clone instead. Remove a PR's checkout with
  `git worktree remove ~/.cache/review-pr/<owner>-<repo>-<n>/wt` when you're done.

## Tuning for your team
The reviewers follow the rules in your repo's `CLAUDE.md`, `AGENTS.md` and `REVIEW.md` (read from
the base branch). Put team rules there: "always check X when touching Y", "don't flag Z". To change
the risk rules or what each reviewer looks for, edit `skills/review-pr/references/tier.md` and
`skills/review-pr/references/lenses.md`.

## License
[MIT](LICENSE)
