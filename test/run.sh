#!/usr/bin/env bash
# Builds the test image, then runs test/install.sh in fresh containers:
#   1. on this repository: every harness must install and see the skill;
#   2. on copies with an invalid SKILL.md name, then an unquoted description: each run
#      must fail for that reason (positive controls).
# Usage: test/run.sh [docker|podman]
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
engine=${1:-$(command -v podman >/dev/null && echo podman || echo docker)}
"$engine" --version
"$engine" build -t skill-cpp-test "$root/test"

run() { "$engine" run --rm -v "$1:/repo:ro" -v "$root/test/install.sh:/install.sh:ro" skill-cpp-test bash /install.sh /repo; }

echo "== repository"
run "$root"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

control() { # what, sed script for SKILL.md, expected error
  echo "== positive control: $1 must fail"
  local bad log
  bad=$(mktemp -d -p "$tmp")
  cp -r "$root/." "$bad/"
  chmod -R a+rX "$tmp"  # mktemp -d is 0700: the container user must read the copy
  sed -i "$2" "$bad/skills/cpp/SKILL.md"
  mkdir "$bad/commands" && touch "$bad/commands/cpp.md"
  if log=$(run "$bad" 2>&1); then echo "$log"; echo "control FAILED: the broken skill passed"; exit 1; fi
  echo "$log"
  # The failure must come from the planted defect, not from an unreadable mount.
  if ! grep -q '^FAIL frontmatter name/description' <<<"$log" || ! grep -qF "$3" <<<"$log" ||
      ! grep -q '^FAIL no command hides a skill' <<<"$log" ||
      grep -qiE 'EACCES|permission denied' <<<"$log"; then
    echo "control FAILED: the run failed, but not on $1 and the planted command"; exit 1
  fi
  echo "control PASSED: $1 failed on: $3, and the planted command failed"
}

control "SKILL.md name 'CPP_bad'" 's/^name: cpp$/name: CPP_bad/' "bad name 'CPP_bad'"
control "unquoted SKILL.md description" 's/^description: "\(.*\)"$/description: \1/' \
  "mapping values are not allowed here"
