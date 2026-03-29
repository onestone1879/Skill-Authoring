#!/usr/bin/env bash
# check-health.sh — SPRT-based degradation detector for Skill execution history.
# Part of the skill-authoring framework.
#
# Usage:
#     bash check-health.sh <path-to-skill-directory>
#     bash check-health.sh --all <path-to-skills-root>
#
# Reads state/history.jsonl and calculates a Sequential Probability Ratio Test
# (SPRT) score to determine if a skill has degraded. Designed for low-volume
# execution scenarios (<10 runs/week).
#
# Exit codes:
#     0 = all skills healthy or stable
#     1 = one or more skills flagged as degraded
#     2 = insufficient data (no history files found)
#
# SPRT Parameters:
#     p0 = 0.10  (baseline failure rate)
#     p1 = 0.30  (degraded failure rate)
#     alpha = 0.05  (false positive tolerance)
#     beta = 0.05   (false negative tolerance)
#
# Compatible with: Linux (bash 4+), macOS (bash 3.2+), Git Bash (Windows)
# Dependencies: awk, grep, date (standard POSIX tools)

set -euo pipefail

# ── SPRT parameters ─────────────────────────────────────

P0=0.10
P1=0.30
ALPHA=0.05
BETA=0.05
RETENTION_DAYS=90

# ── Helpers ──────────────────────────────────────────────

# Calculate log using awk (portable, no bc dependency)
calc() {
  awk "BEGIN { $1 }"
}

# Get SPRT boundaries
# upper = ln((1 - beta) / alpha), lower = ln(beta / (1 - alpha))
UPPER=$(calc "printf \"%.4f\", log((1 - $BETA) / $ALPHA)")
LOWER=$(calc "printf \"%.4f\", log($BETA / (1 - $ALPHA))")

# Log-likelihood ratio for a single observation
# fail: ln(p1/p0), pass: ln((1-p1)/(1-p0))
LLR_FAIL=$(calc "printf \"%.6f\", log($P1 / $P0)")
LLR_PASS=$(calc "printf \"%.6f\", log((1 - $P1) / (1 - $P0))")

# Date N days ago in ISO format (compatible with macOS and Linux)
date_days_ago() {
  local days="$1"
  if date --version >/dev/null 2>&1; then
    # GNU date (Linux, Git Bash)
    date -u -d "$days days ago" +%Y-%m-%dT%H:%M:%S
  else
    # BSD date (macOS)
    date -u -v-"${days}"d +%Y-%m-%dT%H:%M:%S
  fi
}

# ── Analyze a single skill ──────────────────────────────

analyze_skill() {
  local skill_dir="$1"
  local cutoff_date="$2"
  local skill_name
  skill_name=$(basename "$skill_dir")
  local history_file="$skill_dir/state/history.jsonl"

  if [ ! -f "$history_file" ]; then
    echo "NO_DATA|$skill_name|No state/history.jsonl found|0|0|0|0.000"
    return
  fi

  # Count non-empty lines
  local total=0
  local fails=0
  local cumulative_score=0

  while IFS= read -r line; do
    [ -z "$line" ] && continue

    # Extract timestamp — simple grep for ISO format
    local ts
    ts=$(echo "$line" | grep -oE '"timestamp"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"timestamp"[[:space:]]*:[[:space:]]*"//;s/"//' || echo "")

    # Skip entries older than retention cutoff
    if [ -n "$ts" ] && [ "$ts" \< "$cutoff_date" ]; then
      continue
    fi

    total=$((total + 1))

    # Check outcome
    local outcome
    outcome=$(echo "$line" | grep -oE '"outcome"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"outcome"[[:space:]]*:[[:space:]]*"//;s/"//' || echo "")

    # Also check for event type as fallback (execution_failure = FAIL)
    if [ -z "$outcome" ]; then
      local event
      event=$(echo "$line" | grep -oE '"event"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"event"[[:space:]]*:[[:space:]]*"//;s/"//' || echo "")
      if echo "$event" | grep -qi "fail"; then
        outcome="FAIL"
      fi
    fi

    if [ "$outcome" = "FAIL" ]; then
      fails=$((fails + 1))
      cumulative_score=$(calc "printf \"%.4f\", $cumulative_score + $LLR_FAIL")
    else
      cumulative_score=$(calc "printf \"%.4f\", $cumulative_score + $LLR_PASS")
    fi
  done < "$history_file"

  if [ "$total" -eq 0 ]; then
    echo "NO_DATA|$skill_name|history.jsonl is empty or all entries expired|0|0|0|0.000"
    return
  fi

  local fail_rate
  fail_rate=$(calc "printf \"%.3f\", $fails / $total")
  local fail_pct
  fail_pct=$(calc "printf \"%.0f\", ($fails / $total) * 100")

  # Determine verdict
  local status message
  local is_degraded
  is_degraded=$(calc "if ($cumulative_score >= $UPPER) print 1; else print 0")
  local is_healthy
  is_healthy=$(calc "if ($cumulative_score <= $LOWER) print 1; else print 0")

  if [ "$is_degraded" = "1" ]; then
    status="DEGRADED"
    message="SPRT score $cumulative_score >= upper $UPPER. Degraded ($fails/$total failures, rate=${fail_pct}%)"
  elif [ "$is_healthy" = "1" ]; then
    status="HEALTHY"
    message="SPRT score $cumulative_score <= lower $LOWER. Healthy ($fails/$total failures, rate=${fail_pct}%)"
  else
    status="INCONCLUSIVE"
    message="SPRT score $cumulative_score between [$LOWER, $UPPER]. Need more data ($fails/$total failures, rate=${fail_pct}%)"
  fi

  echo "$status|$skill_name|$message|$total|$fails|$fail_rate|$cumulative_score"
}

# ── Report ───────────────────────────────────────────────

print_report() {
  echo "============================================================"
  echo "SKILL HEALTH REPORT"
  echo "Generated: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "SPRT Parameters: p0=$P0, p1=$P1, alpha=$ALPHA, beta=$BETA"
  echo "Boundaries: upper=$UPPER, lower=$LOWER"
  echo "============================================================"

  local degraded_count=0
  local no_data_count=0
  local total_count=0

  while IFS='|' read -r status name message total fails rate score; do
    total_count=$((total_count + 1))
    case "$status" in
      HEALTHY)      echo ""; echo "✅ $name: HEALTHY";      echo "   $message" ;;
      DEGRADED)     echo ""; echo "❌ $name: DEGRADED";     echo "   $message"; degraded_count=$((degraded_count + 1)) ;;
      INCONCLUSIVE) echo ""; echo "⚠️  $name: INCONCLUSIVE"; echo "   $message" ;;
      NO_DATA)      echo ""; echo "➖ $name: NO_DATA";       echo "   $message"; no_data_count=$((no_data_count + 1)) ;;
    esac
  done

  echo ""
  echo "============================================================"

  if [ "$degraded_count" -gt 0 ]; then
    echo "❌ $degraded_count skill(s) DEGRADED"
    echo "   Action: Review state/TODO.md and recent history.jsonl entries"
    return 1
  elif [ "$total_count" -eq "$no_data_count" ]; then
    echo "➖ No execution history found for any skill"
    return 2
  else
    echo "✅ All skills within acceptable parameters"
    return 0
  fi
}

# ── Main ─────────────────────────────────────────────────

main() {
  if [ $# -lt 1 ]; then
    echo "Usage:" >&2
    echo "  bash check-health.sh <skill-directory>" >&2
    echo "  bash check-health.sh --all <skills-root>" >&2
    exit 1
  fi

  local cutoff_date
  cutoff_date=$(date_days_ago "$RETENTION_DAYS")
  local results=""

  if [ "$1" = "--all" ]; then
    if [ $# -lt 2 ]; then
      echo "ERROR: --all requires a skills root directory" >&2
      exit 1
    fi
    local root="$2"
    if [ ! -d "$root" ]; then
      echo "ERROR: Directory not found: $root" >&2
      exit 1
    fi

    local skill_md
    for skill_md in "$root"/*/SKILL.md; do
      [ -f "$skill_md" ] || continue
      local skill_dir
      skill_dir=$(dirname "$skill_md")
      results="${results}$(analyze_skill "$skill_dir" "$cutoff_date")
"
    done

    if [ -z "$results" ]; then
      echo "No skills found in $root" >&2
      exit 2
    fi
  else
    local skill_path="$1"
    if [ ! -d "$skill_path" ]; then
      echo "ERROR: Directory not found: $skill_path" >&2
      exit 1
    fi
    results=$(analyze_skill "$skill_path" "$cutoff_date")
  fi

  echo "$results" | print_report
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
