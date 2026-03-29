#!/usr/bin/env bash
set -euo pipefail

# Source the script under test
# This should now work without executing the main logic
source "$(dirname "$0")/check-health.sh"

# ── Tests ───────────────────────────────────────────────

ERRORS=0

assert_equals() {
  local expected="$1"
  local actual="$2"
  local msg="$3"
  if [ "$expected" != "$actual" ]; then
    echo "  [FAIL] $msg: Expected '$expected', got '$actual'"
    ERRORS=$((ERRORS + 1))
  else
    echo "  [PASS] $msg"
  fi
}

test_gnu_date() {
  echo "Testing GNU date path..."
  # Mock date function
  date() {
    if [[ "$*" == *"--version"* ]]; then
      echo "date (GNU coreutils) 9.4"
      return 0
    fi
    echo "GNU: $*"
  }

  local result
  result=$(date_days_ago 7)
  assert_equals "GNU: -u -d 7 days ago +%Y-%m-%dT%H:%M:%S" "$result" "GNU date arguments"

  unset -f date
}

test_bsd_date() {
  echo "Testing BSD date path..."
  # Mock date function
  date() {
    if [[ "$*" == *"--version"* ]]; then
      return 1 # BSD date doesn't support --version
    fi
    echo "BSD: $*"
  }

  local result
  result=$(date_days_ago 7)
  assert_equals "BSD: -u -v-7d +%Y-%m-%dT%H:%M:%S" "$result" "BSD date arguments"

  unset -f date
}

test_zero_days() {
  echo "Testing 0 days edge case (GNU)..."
  date() {
    if [[ "$*" == *"--version"* ]]; then return 0; fi
    echo "GNU: $*"
  }
  local result
  result=$(date_days_ago 0)
  assert_equals "GNU: -u -d 0 days ago +%Y-%m-%dT%H:%M:%S" "$result" "0 days GNU"
  unset -f date

  echo "Testing 0 days edge case (BSD)..."
  date() {
    if [[ "$*" == *"--version"* ]]; then return 1; fi
    echo "BSD: $*"
  }
  result=$(date_days_ago 0)
  assert_equals "BSD: -u -v-0d +%Y-%m-%dT%H:%M:%S" "$result" "0 days BSD"
  unset -f date
}

test_gnu_date
test_bsd_date
test_zero_days

if [ "$ERRORS" -gt 0 ]; then
  echo "Tests failed with $ERRORS error(s)"
  exit 1
else
  echo "All tests passed!"
  exit 0
fi
