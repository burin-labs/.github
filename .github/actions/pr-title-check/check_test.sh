#!/usr/bin/env bash
# Test for check.sh. Stubs `gh pr view` with canned pull request JSON so every
# branch is exercised without a network call. Run: bash check_test.sh
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
stub_dir="$(mktemp -d)"
trap 'rm -rf "$stub_dir"' EXIT

cat > "$stub_dir/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s' "$STUB_PR_JSON"
STUB
chmod +x "$stub_dir/gh"
PATH="$stub_dir:$PATH"
export PATH

failures=0
pass_count=0

# run_case <name> <expected exit> <title> <isDraft> <body> [PR_NUMBER override] [suggestions] [author login] [author is_bot]
run_case() {
  local name="$1" expected="$2" title="$3" draft="$4" body="$5"
  local pr_number="${6-42}"
  local area_suggestions="${7-}"
  local author="${8-burin-labs-agent}"
  local is_bot="${9-false}"
  STUB_PR_JSON="$(jq -n --arg t "$title" --arg b "$body" --argjson d "$draft" \
    --arg a "$author" --argjson bot "$is_bot" \
    '{title:$t, body:$b, isDraft:$d, author:{login:$a, is_bot:$bot}}')"
  export STUB_PR_JSON
  local out status
  out="$(REPO=burin-labs/example PR_NUMBER="$pr_number" AREAS='CI|Actions|Docs|Harn bridge' AREA_SUGGESTIONS="$area_suggestions" \
    bash "$here/check.sh" 2>&1)"
  status=$?
  if [[ "$status" -eq "$expected" ]]; then
    pass_count=$((pass_count + 1))
  else
    failures=$((failures + 1))
    echo "FAIL: ${name}"
    echo "  expected exit ${expected}, got ${status}"
    echo "  output: ${out}"
  fi
}

good_body='Fixes the release runner health check reporting unknown for any runner that finished a job in the last minute, because the liveness probe read a stale cache entry. Fleet dashboards flapped during every deploy window. The risk is that a runner which is genuinely down reads as live for one cache interval.'

# The org template as it ships: comments plus one heading, nothing else.
unfilled_template="$(cat "$here/../../pull_request_template.md")"

checklist_only='## What changed

## Checklist

- [ ] The title follows the convention.
- [ ] Secrets are redacted.

Closes #123 items: 1, 2

🤖 Generated with [Claude Code](https://claude.com/claude-code)'

run_case "well-formed title and body passes" 0 '[CI] Fix the flaky release runner probe' false "$good_body"
run_case "multi-word area passes" 0 '[Harn bridge] Recover the settling response' false "$good_body"
run_case "missing bracket tag fails" 1 'Fix the flaky release runner probe' false "$good_body"
run_case "unlisted area fails" 1 '[Kitchen] Fix the flaky release runner probe' false "$good_body"
run_case "repository suggestion still fails" 1 '[Build] Fix the flaky release runner probe' false "$good_body" 42 'Build=CI|Lint=CI'
run_case "lowercase first word fails" 1 '[CI] fix the flaky release runner probe' false "$good_body"
run_case "trailing period fails" 1 '[CI] Fix the flaky release runner probe.' false "$good_body"
run_case "release title is exempt" 0 'Release v0.10.126' false ''
run_case "dependabot default title is exempt" 0 'Bump the cargo group across 1 directory with 50 updates' false '' 42 '' app/dependabot true
run_case "dependabot conventional title is exempt" 0 'chore(deps): bump actions/checkout from 4 to 5' false '' 42 '' app/dependabot true
# The exemption follows the bot identity, so a person cannot borrow its title shape.
run_case "human conventional deps title fails" 1 'chore(deps): bump actions/checkout from 4 to 5' false "$good_body"
run_case "non-bot account named like the bot fails" 1 'Bump the cargo group across 1 directory with 50 updates' false "$good_body" 42 '' app/dependabot false
run_case "recovered WIP draft is exempt" 0 'WIP (recovered): whatever' true ''
run_case "empty body fails" 1 '[CI] Fix the flaky release runner probe' false ''

# The negative control the previous version of this check got wrong: an
# author who opens a PR and touches nothing must fail, not pass.
run_case "unedited template body fails" 1 '[CI] Fix the flaky release runner probe' false "$unfilled_template"
run_case "headings and checklist only fails" 1 '[CI] Fix the flaky release runner probe' false "$checklist_only"

# A description that names an HTML comment inline, on one line, used to lose every
# later line: a line range from the first `<!--` found no `-->` line and ran to the
# end of the body. This is the shape that body had.
inline_comment_body='## What changed

When a ship pull request is green, Smart Ship posts one comment that carries a hidden `<!-- smart-ship stale-approval=<head> -->` marker, so each head is told once and a new head is told again.

## Why

GitHub keeps showing such a pull request as approved while Smart Ship waits, and nothing says why, so authors wait for a merge that will not come until someone records a fresh approval.'
run_case "inline comment on one line keeps the prose after it" 0 '[CI] Fix the flaky release runner probe' false "$inline_comment_body"

# The negative control: prose that exists only inside a comment is still not author prose.
comment_only_prose='<!-- When a ship pull request is green, Smart Ship posts one comment that carries a hidden marker, so each head is told once and a new head is told again, and nobody has to guess why it waits. -->'
run_case "prose only inside a comment fails" 1 '[CI] Fix the flaky release runner probe' false "$comment_only_prose"

# A merge queue or push event carries no PR number. Skipping there is what
# keeps this check from deadlocking a queue it was never meant to gate.
run_case "absent PR number skips instead of failing" 0 '[CI] Fix the flaky release runner probe' false "$good_body" ''

# The failure must make the correction actionable, while a malformed mapping
# must fail closed rather than recommend an area the repository rejects.
suggestion_out="$(REPO=burin-labs/example PR_NUMBER=42 AREAS='CI|Actions|Docs|Harn bridge' \
  AREA_SUGGESTIONS='Build=CI|Lint=CI' STUB_PR_JSON="$(jq -n --arg t '[Build] Fix the build' --arg b "$good_body" '{title:$t, body:$b, isDraft:false}')" \
  bash "$here/check.sh" 2>&1 || true)"
if [[ "$suggestion_out" == *'For [Build], use [CI].'* ]]; then
  pass_count=$((pass_count + 1))
else
  failures=$((failures + 1))
  echo "FAIL: mapped rejection names the accepted area"
  echo "  output: ${suggestion_out}"
fi

if REPO=burin-labs/example PR_NUMBER=42 AREAS='CI|Actions|Docs|Harn bridge' \
  AREA_SUGGESTIONS='Build=Kitchen' STUB_PR_JSON="$(jq -n --arg t '[Build] Fix the build' --arg b "$good_body" '{title:$t, body:$b, isDraft:false}')" \
  bash "$here/check.sh" >/dev/null 2>&1; then
  failures=$((failures + 1))
  echo "FAIL: suggestion to an unaccepted area passed"
else
  pass_count=$((pass_count + 1))
fi

echo
if [[ "$failures" -eq 0 ]]; then
  echo "check.sh: ${pass_count} cases passed."
else
  echo "check.sh: ${failures} case(s) failed, ${pass_count} passed."
  exit 1
fi
