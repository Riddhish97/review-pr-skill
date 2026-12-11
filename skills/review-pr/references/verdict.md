# Buckets, verdict, comment style, posting

## Votes → buckets
- Majority `confirmed` → keep, bucket by impact below. Report votes as `3/3`, `2/3`.
- Majority `refuted` → ⚪ drop; list it with the refuting reason.
- Split or mostly `unsure` → ❓ Ask, using the sharpest verifier `question`.
- Unverified (non-blocking on low/medium tier) → bucket on the finder's own fields.

| Bucket | Rule |
|---|---|
| 🔴 Must fix | Confirmed, introduced by the PR, `evidence_kind: code`, impact breaks-behavior / data-loss / security / rollback-blocker. Also CI failing because of this PR. An `inferred` one (rests on code nobody read) is ❓ instead. |
| 🟠 Should fix | Introduced by the PR, lower impact: `perf`, or `minor` that is still wrong behaviour (a rare path, an edge input). |
| ❓ Ask | The code can't settle it. A real, answerable question, not a disguised accusation. |
| 🟢 Optional | `minor` that is an improvement, not wrong behaviour; cheap and low risk. |
| 📦 Follow-up | Real but pre-existing, or needs a refactor beyond this PR's intent. Pre-existing issues the PR makes newly reachable are bucketed as if introduced. |
| ⚪ Skip | Refuted, duplicate, style-only, caught by lint/CI, or already raised. Never posted. |

## Proposed event (first match wins)
| Situation | Event |
|---|---|
| ≥1 confirmed 🔴 | REQUEST_CHANGES |
| high tier, no 🔴 | COMMENT, body ends "Leaving approval to the code owners since this touches <reason>." |
| low tier, no 🔴, CI not failing | APPROVE (body notes "comments are non-blocking" if any) |
| medium tier, no 🔴, zero posted findings, CI not failing | APPROVE |
| medium tier with any posted finding | COMMENT (approve on a re-review with nothing open) |
| CI pending | COMMENT if there are comments, else nothing yet |
| re-review, every earlier 🔴 fixed | as above; if your own earlier REQUEST_CHANGES still stands and approval isn't allowed, offer to dismiss it |

No moving target: after you approved a PR, later findings are non-blocking unless verifiers confirm
a 🔴. Never block on something you could have raised before, unless new commits introduced it.
The event is a proposal: the user picks it when they say yes.

## Where findings go
- 🔴 and ❓: inline, always.
- 🟠: inline up to the 3-inline cap (🔴 first, then by impact); the rest one line each in the body.
- 🟢 (max 2) and 📦: body only, one line each.

## Comment style
- Blocking comments have no prefix; others start with `Non-blocking:`, `Nit:` or `Question:`.
- ≤4 lines: the consequence first, then the evidence (`file:line`, other repo's path), then the
  smallest fix. No tutorial text, no praise, no "consider maybe", no restating the code.
- Out of scope but real: `Non-blocking, separate PR: …`. Pre-existing: say `(pre-existing)`.
- Questions are answerable: "can `userId` be null on the cron path? If so …".
- A ```` ```suggestion ```` block only for a small, certain fix on the anchored lines.

**Body** (≤6 lines):
1. What you checked, concretely ("Checked both retry paths and the queue consumer: neither drops a message").
2. Verdict line. Re-review: `Re-checked at <short sha>.` then `fixed:` / `still open:` lists.
3. Bot threads: "The bot thread on `x` is real; the one on `y` is stale (fixed in <sha>)."
4. Overflow 🟠, 🟢 and 📦 lines.

## Anchors
Inline comments must land on a RIGHT-side line listed in `$DIR/hunks.txt` (`path start end`). If the
finding's line isn't in a hunk, use the nearest changed line in the same file; if the file has no
hunk, put the comment in the body.

## Posting (only after the user's yes)
```bash
# $DIR/review.json: {"commit_id": "<reviewed sha>", "event": "COMMENT|APPROVE|REQUEST_CHANGES",
#                    "body": "...", "comments": [{"path": "...", "line": 42, "side": "RIGHT", "body": "..."}]}
gh api "repos/<owner>/<repo>/pulls/<n>/reviews" --input "$DIR/review.json"
```
Right before posting, check `gh api repos/<owner>/<repo>/pulls/<n> --jq .head.sha` still equals
`commit_id`; if it moved, review the new commits first.

Re-review replies, own threads only:
```bash
gh api "repos/<owner>/<repo>/pulls/<n>/comments/<comment id>/replies" -f body="fixed in <short sha>"
gh api graphql -f query='mutation($id:ID!){resolveReviewThread(input:{threadId:$id}){thread{isResolved}}}' -f id=<thread id>
```
Resolve only threads you started. Never resolve another human's thread.

Dismiss your own stale REQUEST_CHANGES (on the user's yes):
```bash
gh api -X PUT "repos/<owner>/<repo>/pulls/<n>/reviews/<review id>/dismissals" \
  -f message="Blockers fixed at <sha>." -f event=DISMISS
```
