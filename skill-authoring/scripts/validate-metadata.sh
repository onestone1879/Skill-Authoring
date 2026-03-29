#!/usr/bin/env bash
# scripts/validate-metadata.sh — Validate SKILL.md YAML frontmatter compliance
# Usage: bash scripts/validate-metadata.sh <skill-directory>
# Exit 0 = PASS, Exit 1 = FAIL
set -euo pipefail

SKILL_DIR="${1:?Usage: $0 <skill-directory>}"
SKILL_FILE="$SKILL_DIR/SKILL.md"
ERRORS=0

if [ ! -f "$SKILL_FILE" ]; then
  echo "ERROR: $SKILL_FILE not found." >&2
  exit 1
fi

echo "=== validate-metadata ==="
echo "Target: $SKILL_FILE"
echo ""

# ── Extract frontmatter ──────────────────────────────
FM=$(sed -n '1 { /^---$/!q; }; 1,/^---$/p' "$SKILL_FILE" | sed '1d;$d')
if [ -z "$FM" ]; then
  echo "FAIL: No YAML frontmatter found." >&2
  exit 1
fi

# ── Check 1: name field exists and is kebab-case ─────
NAME=$(echo "$FM" | grep '^name:' | sed 's/^name: *//' | tr -d '[:space:]')
if [ -z "$NAME" ]; then
  echo "FAIL: Missing 'name' field in frontmatter." >&2
  ERRORS=$((ERRORS + 1))
elif ! echo "$NAME" | grep -qE '^[a-z0-9]+(-[a-z0-9]+)*$'; then
  echo "FAIL: name '$NAME' is not valid kebab-case (lowercase, numbers, single hyphens)." >&2
  ERRORS=$((ERRORS + 1))
else
  echo "PASS: name '$NAME' is valid kebab-case."
fi

# ── Check 2: name matches parent directory name ──────
DIR_NAME=$(basename "$SKILL_DIR")
if [ "$NAME" != "$DIR_NAME" ]; then
  echo "FAIL: name '$NAME' does not match directory name '$DIR_NAME'." >&2
  ERRORS=$((ERRORS + 1))
else
  echo "PASS: name matches directory name."
fi

# ── Check 3: description exists and ≤1024 characters ─
DESC=$(echo "$FM" | grep '^description:' | sed 's/^description: *//')
if [ -z "$DESC" ]; then
  echo "FAIL: Missing 'description' field in frontmatter." >&2
  ERRORS=$((ERRORS + 1))
else
  DESC_LEN=${#DESC}
  if [ "$DESC_LEN" -gt 1024 ]; then
    echo "FAIL: description is $DESC_LEN characters (max 1024)." >&2
    ERRORS=$((ERRORS + 1))
  else
    echo "PASS: description is $DESC_LEN characters (≤1024)."
  fi
fi

# ── Check 4: description uses third person ───────────
if echo "$DESC" | grep -qiE '\b(I |I,|my |we |our |you |your )\b'; then
  echo "FAIL: description contains first/second person pronouns." >&2
  ERRORS=$((ERRORS + 1))
else
  echo "PASS: description uses third-person perspective."
fi

# ── Check 5: description has negative triggers ───────
if echo "$DESC" | grep -qiE '(not applicable|don.t use|do not use|not for|not intended)'; then
  echo "PASS: description contains negative triggers."
else
  echo "WARN: description may lack negative triggers (e.g., 'Not applicable to...')."
fi

# ── Summary ──────────────────────────────────────────
echo ""
echo "=== SUMMARY ==="
echo "Errors: $ERRORS"

if [ "$ERRORS" -gt 0 ]; then
  echo "VALIDATION FAILED" >&2
  exit 1
fi
echo "VALIDATION PASSED"
exit 0
