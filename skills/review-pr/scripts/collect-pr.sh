#!/usr/bin/env bash
# Collect one PR for /review-pr into a per-PR state dir and point a detached worktree at its head.
# Usage: collect-pr.sh <PR URL>   -> prints the state dir as its last line.
# Needs: gh (logged in), git, jq. Works with macOS bash 3.2 and BSD tools.
set -euo pipefail

STATE_ROOT="${REVIEW_PR_STATE:-$HOME/.cache/review-pr}"
URL="${1:-}"

die() { echo "collect-pr: $*" >&2; exit 1; }
for tool in gh git jq; do command -v "$tool" >/dev/null || die "$tool not installed"; done
gh auth status >/dev/null 2>&1 || die "gh is not logged in: run 'gh auth login'"

URL="${URL%%#*}"
RE='github\.com/([^/]+)/([^/]+)/pull/([0-9]+)'
[[ "$URL" =~ $RE ]] || die "not a PR URL: ${1:-<empty>}"
OWNER="${BASH_REMATCH[1]}"; REPO="${BASH_REMATCH[2]}"; PR="${BASH_REMATCH[3]}"
API="repos/$OWNER/$REPO/pulls/$PR"
DIR="$STATE_ROOT/$OWNER-$REPO-$PR"
mkdir -p "$DIR"

# RIGHT-side line ranges that can take an inline comment: "path start end".
hunks_from_diff() {
  awk '/^\+\+\+ /{f=substr($0,7); next}
       /^@@/{ if (match($0,/\+[0-9]+(,[0-9]+)?/)) {
                s=substr($0,RSTART+1,RLENGTH-1); n=split(s,a,",");
                len=(n<2)?1:a[2]; if (len>0) print f, a[1], a[1]+len-1 } }' "$1"
}

fetch_threads() {
  gh api graphql --paginate -F owner="$OWNER" -F repo="$REPO" -F pr="$PR" -f query='
query($owner:String!, $repo:String!, $pr:Int!, $endCursor:String) {
  repository(owner:$owner, name:$repo) { pullRequest(number:$pr) {
    reviewThreads(first:100, after:$endCursor) {
      pageInfo { hasNextPage endCursor }
      nodes { id isResolved isOutdated path line
        comments(first:30) { nodes { databaseId author { login } body createdAt url } } } } } } }' \
  | jq -s '[.[].data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved==false)]'
}

# A local clone whose origin is this repo: the current directory (adds a ref and a worktree to it, never
# touches its checkout; REVIEW_PR_USE_CWD=0 turns this off), else a cached partial clone.
find_clone() {
  local top
  if [[ "${REVIEW_PR_USE_CWD:-1}" != 0 ]] && top=$(git rev-parse --show-toplevel 2>/dev/null) \
     && git -C "$top" remote get-url origin 2>/dev/null | grep -qi "github.com[:/]$OWNER/$REPO\(\.git\)\{0,1\}$"; then
    echo "$top"; return
  fi
  local c="$STATE_ROOT/clones/$OWNER-$REPO"
  [[ -d "$c/.git" ]] || gh repo clone "$OWNER/$REPO" "$c" -- -q --filter=blob:none >&2 \
    || die "could not clone $OWNER/$REPO"
  echo "$c"
}

FILES=$(gh api --paginate "$API/files?per_page=100" --jq '.[] | {path:.filename, additions, deletions}' | jq -s -c .)
gh api "$API" | jq --arg o "$OWNER" --arg r "$REPO" --argjson files "$FILES" '{
    number, title, body, url:.html_url, author:.user.login,
    state:(if .merged_at then "MERGED" else (.state|ascii_upcase) end), isDraft:.draft,
    baseRefName:.base.ref, baseSha:.base.sha, headRefName:.head.ref, headRefOid:.head.sha,
    additions, deletions, files:$files, owner:$o, repo:$r}' > "$DIR/meta.json"
gh api -H "Accept: application/vnd.github.v3.diff" "$API" > "$DIR/diff.patch"
HEAD_WANT=$(jq -r .headRefOid "$DIR/meta.json")
BASE=$(jq -r .baseRefName "$DIR/meta.json")
gh api "repos/$OWNER/$REPO/commits/$HEAD_WANT/check-runs?per_page=100" \
  --jq '.check_runs[] | "\(.name)\t\(.conclusion // .status)\t\(.html_url)"' > "$DIR/checks.txt" 2>/dev/null \
  || echo "could not read checks" > "$DIR/checks.txt"
fetch_threads > "$DIR/threads.json"
gh api user --jq .login > "$DIR/me.txt"
hunks_from_diff "$DIR/diff.patch" > "$DIR/hunks.txt"
[[ -f "$DIR/findings.json" ]] || echo '{"rounds":[],"findings":[]}' > "$DIR/findings.json"

# A worktree from an earlier round stays bound to the clone that made it, so fetch into that clone.
if [[ -e "$DIR/wt/.git" ]]; then
  CLONE=$(cd "$DIR/wt" && cd "$(git rev-parse --git-common-dir)/.." && pwd)
else
  CLONE=$(find_clone)
fi
REF="refs/review-pr/$PR"
git -C "$CLONE" fetch -q origin "+pull/$PR/head:$REF"
git -C "$CLONE" fetch -q origin "$BASE" || echo "collect-pr: could not fetch base $BASE" >&2
# One worktree per PR, reused across rounds: re-point it at the new head.
if [[ -e "$DIR/wt/.git" ]]; then
  git -C "$DIR/wt" checkout -q --detach "$REF"
else
  git -C "$CLONE" worktree add -q --detach "$DIR/wt" "$REF"
fi
HEAD_SHA=$(git -C "$DIR/wt" rev-parse HEAD)
[[ "$HEAD_SHA" == "$HEAD_WANT" ]] || die "worktree at $HEAD_SHA but PR head is $HEAD_WANT (pushed mid-run? re-run)"

# Fixed point for blame and base diffs: origin/<base> keeps moving, and after a merge it contains the PR.
BASE_SHA=$(jq -r .baseSha "$DIR/meta.json")
git -C "$CLONE" cat-file -e "$BASE_SHA^{commit}" 2>/dev/null || git -C "$CLONE" fetch -q origin "$BASE_SHA" 2>/dev/null || true
MERGE_BASE=$(git -C "$CLONE" merge-base "$REF" "$BASE_SHA" 2>/dev/null || git -C "$CLONE" merge-base "$REF" "origin/$BASE")
echo "$MERGE_BASE" > "$DIR/base.txt"
STATE=$(jq -r .state "$DIR/meta.json")
[[ "$STATE" == "OPEN" ]] || echo "collect-pr: note: this PR is $STATE" >&2

echo "pr: $OWNER/$REPO#$PR ($STATE)  head: ${HEAD_SHA:0:9}  base: $BASE @ ${MERGE_BASE:0:9}  files: $(jq '.files|length' "$DIR/meta.json")" \
  " diff lines: $(wc -l < "$DIR/diff.patch" | tr -d ' ')  open threads: $(jq length "$DIR/threads.json")" \
  " prior rounds: $(jq '.rounds|length' "$DIR/findings.json")  clone: $CLONE"
echo "$DIR"
