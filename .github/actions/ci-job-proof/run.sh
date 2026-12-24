#!/usr/bin/env bash
set -euo pipefail
export RUNNER_ENVIRONMENT="${RUNNER_ENVIRONMENT:-}"

export CI_JOB_PROOF_CHECKPOINT_ENROLLMENT="${CI_JOB_PROOF_CHECKPOINT_ENROLLMENT:-}"
export CI_JOB_PROOF_UNIVERSE="${CI_JOB_PROOF_UNIVERSE:-}"
export CI_JOB_PROOF_SELECTION="${CI_JOB_PROOF_SELECTION:-}"
export CI_JOB_PROOF_CACHE_PACKAGE="${CI_JOB_PROOF_CACHE_PACKAGE:-}"
export CI_JOB_PROOF_CACHE_MODE="${CI_JOB_PROOF_CACHE_MODE:-resolve}"
export CI_JOB_PROOF_CACHE_DIGEST="${CI_JOB_PROOF_CACHE_DIGEST:-}"
export CI_JOB_PROOF_PULL_REQUEST="${CI_JOB_PROOF_PULL_REQUEST:-}"
export CI_JOB_PROOF_DEFAULT_BRANCH="${CI_JOB_PROOF_DEFAULT_BRANCH:-main}"
export CI_JOB_PROOF_BRANCH="${CI_JOB_PROOF_BRANCH:-}"

package_root="$(cd "${GITHUB_ACTION_PATH:?GITHUB_ACTION_PATH is required}/../../.." && pwd)"
readonly package_root
readonly workspace="${GITHUB_WORKSPACE:?GITHUB_WORKSPACE is required}"
readonly step_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
staged_directory="$(mktemp -d "${TMPDIR:-/tmp}/ci-job-proof-output.XXXXXX")"
readonly staged_directory
staged_output="${staged_directory}/github-output"
readonly staged_output
trap 'rm -f -- "$staged_output"; rmdir -- "$staged_directory"' EXIT
: > "$staged_output"

GITHUB_OUTPUT="$staged_output" harn run \
  --standalone \
  --allow-process-network \
  --grant runner_environment=env:RUNNER_ENVIRONMENT,expose=RUNNER_ENVIRONMENT \
  --grant token=env:GH_TOKEN,expose=GH_TOKEN \
  --grant event=env:CI_JOB_PROOF_EVENT,expose=CI_JOB_PROOF_EVENT \
  --grant checkpoint_enrollment=env:CI_JOB_PROOF_CHECKPOINT_ENROLLMENT,expose=CI_JOB_PROOF_CHECKPOINT_ENROLLMENT \
  --grant proof_universe=env:CI_JOB_PROOF_UNIVERSE,expose=CI_JOB_PROOF_UNIVERSE \
  --grant commit=env:CI_JOB_PROOF_COMMIT,expose=CI_JOB_PROOF_COMMIT \
  --grant repository=env:CI_JOB_PROOF_REPOSITORY,expose=CI_JOB_PROOF_REPOSITORY \
  --grant workflow=env:CI_JOB_PROOF_WORKFLOW,expose=CI_JOB_PROOF_WORKFLOW \
  --grant identities=env:CI_JOB_PROOF_IDENTITIES,expose=CI_JOB_PROOF_IDENTITIES \
  --grant selection=env:CI_JOB_PROOF_SELECTION,expose=CI_JOB_PROOF_SELECTION \
  --grant merge_group_head_ref=env:CI_JOB_PROOF_MERGE_GROUP_HEAD_REF,expose=CI_JOB_PROOF_MERGE_GROUP_HEAD_REF \
  --grant registrar_job=env:CI_JOB_PROOF_REGISTRAR_JOB,expose=CI_JOB_PROOF_REGISTRAR_JOB \
  --grant registrar_step=env:CI_JOB_PROOF_REGISTRAR_STEP,expose=CI_JOB_PROOF_REGISTRAR_STEP \
  --grant run_id=env:CI_JOB_PROOF_RUN_ID,expose=CI_JOB_PROOF_RUN_ID \
  --grant attempt=env:CI_JOB_PROOF_ATTEMPT,expose=CI_JOB_PROOF_ATTEMPT \
  --grant cache_package=env:CI_JOB_PROOF_CACHE_PACKAGE,expose=CI_JOB_PROOF_CACHE_PACKAGE \
  --grant cache_mode=env:CI_JOB_PROOF_CACHE_MODE,expose=CI_JOB_PROOF_CACHE_MODE \
  --grant cache_digest=env:CI_JOB_PROOF_CACHE_DIGEST,expose=CI_JOB_PROOF_CACHE_DIGEST \
  --grant pull_request=env:CI_JOB_PROOF_PULL_REQUEST,expose=CI_JOB_PROOF_PULL_REQUEST \
  --grant default_branch=env:CI_JOB_PROOF_DEFAULT_BRANCH,expose=CI_JOB_PROOF_DEFAULT_BRANCH \
  --grant branch=env:CI_JOB_PROOF_BRANCH,expose=CI_JOB_PROOF_BRANCH \
  --grant github_output=env:GITHUB_OUTPUT,expose=GITHUB_OUTPUT \
  --grant github_workspace=env:GITHUB_WORKSPACE,expose=GITHUB_WORKSPACE \
  --read-only-root "$package_root" \
  --write-root "$workspace" \
  --write-root "$staged_directory" \
  "$package_root/scripts/ci-job-proof/cli.harn"

cat -- "$staged_output" >> "$step_output"
