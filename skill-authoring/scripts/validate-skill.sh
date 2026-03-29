#!/usr/bin/env bash
# validate-skill.sh — Structural and cognitive load validator for SKILL.md files.
# Part of the skill-authoring framework.
#
# Usage:
#     bash validate-skill.sh <path-to-SKILL.md>
#
# Exit codes:
#     0 = all checks pass (or only warnings)
#     1 = one or more checks failed
#
# Checks performed:
#     1. Line count (MUST ≤ 500)
#     2. YAML frontmatter presence and format
#     3. Weak constraint word detection
#     4. Deep nested reference detection (A→B→C)
#     5. Cognitive load: reference jumps ≤ 5
#     6. Constraint keyword count (SHOULD ≤ 30)
#     7. Checklist item count per stage (SHOULD ≤ 5)
#     8. Misplaced workflows in references/
#     9. Sub-file TOC check (>100 lines MUST have TOC)
#    10. Error Recovery sections per stage
#    11. Stage-gate parity
#    12. Registry link integrity
#    13. Prohibited documentation files (README.md, CHANGELOG.md, etc.)
#
# Compatible with: Linux (bash 4+), macOS (bash 3.2+), Git Bash (Windows)
# Dependencies: grep, sed, awk (standard POSIX tools)

set -euo pipefail

ERRORS=0
WARNINGS=0

# ── Helpers ────────────────────────────────────────────

pass() { echo "  [$1] PASS"; }
fail() { echo "  [$1] FAIL: $2"; ERRORS=$((ERRORS + 1)); }
warn() { echo "  [$1] WARN: $2"; WARNINGS=$((WARNINGS + 1)); }

# Strip fenced code blocks (```...```) from content for safe pattern matching.
# Reads from stdin, writes to stdout.
strip_code_blocks() {
  sed '/^```/,/^```/d' | sed 's/`[^`]*`//g'
}

# ── Input validation ───────────────────────────────────

if [ $# -lt 1 ]; then
  echo "Usage: bash validate-skill.sh <path-to-SKILL.md>" >&2
  exit 1
fi

SKILL_FILE="$1"
if [ ! -f "$SKILL_FILE" ]; then
  echo "ERROR: File not found: $SKILL_FILE" >&2
  exit 1
fi

SKILL_DIR="$(dirname "$SKILL_FILE")"

echo "Validating: $SKILL_FILE"
LINE_COUNT=$(wc -l < "$SKILL_FILE" | tr -d ' ')
echo "Lines: $LINE_COUNT"
echo "============================================================"

# ── Check 1: Line count ───────────────────────────────

if [ "$LINE_COUNT" -gt 500 ]; then
  fail "Line Count" "Line count is $LINE_COUNT (MUST ≤ 500)"
else
  pass "Line Count"
fi

# ── Check 2: YAML frontmatter ─────────────────────────

FIRST_LINE=$(head -1 "$SKILL_FILE")
if [ "$FIRST_LINE" != "---" ]; then
  fail "YAML Frontmatter" "Missing YAML frontmatter (file must start with ---)"
else
  # Extract frontmatter (between first and second ---)
  FM=$(sed -n '2,/^---$/p' "$SKILL_FILE" | sed '$d')

  FM_ERRORS=0

  # Check name field
  if ! echo "$FM" | grep -q '^name:'; then
    fail "YAML Frontmatter" "Frontmatter missing 'name' field"
    FM_ERRORS=$((FM_ERRORS + 1))
  else
    NAME_VAL=$(echo "$FM" | grep '^name:' | head -1 | sed 's/^name:[[:space:]]*//')
    # Check kebab-case: lowercase, hyphens only, no spaces or underscores
    if echo "$NAME_VAL" | grep -qE '[A-Z _]'; then
      fail "YAML Frontmatter" "name '$NAME_VAL' is not kebab-case (lowercase, hyphens only)"
      FM_ERRORS=$((FM_ERRORS + 1))
    fi
  fi

  # Check description field
  if ! echo "$FM" | grep -q '^description:'; then
    fail "YAML Frontmatter" "Frontmatter missing 'description' field"
    FM_ERRORS=$((FM_ERRORS + 1))
  fi

  if [ "$FM_ERRORS" -eq 0 ]; then
    pass "YAML Frontmatter"
  fi
fi

# ── Check 3: Weak constraint words ────────────────────

CLEANED=$(strip_code_blocks < "$SKILL_FILE")
# Exclude lines that define prohibited words or show bad examples
CLEANED=$(echo "$CLEANED" | grep -v 'PROHIBITED' | grep -v '❌' || true)

WEAK_ERRORS=0
for PATTERN in "try to" "consider" "it is recommended" "please make sure" "please ensure"; do
  COUNT=$(echo "$CLEANED" | grep -ci "$PATTERN" || true)
  COUNT=${COUNT:-0}
  if [ "$COUNT" -gt 0 ]; then
    warn "Weak Constraint Words" "Found '$PATTERN' ($COUNT occurrence(s))"
    WEAK_ERRORS=$((WEAK_ERRORS + 1))
  fi
done

if [ "$WEAK_ERRORS" -eq 0 ]; then
  pass "Weak Constraint Words"
fi

# ── Check 4: Deep nested references ───────────────────

REF_DIR="$SKILL_DIR/references"
NESTED_ERRORS=0
if [ -d "$REF_DIR" ]; then
  # Find references linked from SKILL.md
  REFS=$(strip_code_blocks < "$SKILL_FILE" | grep -oE 'references/[0-9]+\.[a-zA-Z0-9_-]+\.md' | sort -u || true)

  for REF in $REFS; do
    REF_PATH="$SKILL_DIR/$REF"
    if [ -f "$REF_PATH" ]; then
      # Check if this referenced file itself references another file
      NESTED=$(strip_code_blocks < "$REF_PATH" | grep -oE 'references/[0-9]+\.[a-zA-Z0-9_-]+\.md' | head -5 || true)
      if [ -n "$NESTED" ]; then
        warn "Nested References" "$REF contains nested references — potential A→B→C chain"
        NESTED_ERRORS=$((NESTED_ERRORS + 1))
      fi
    fi
  done
fi

if [ "$NESTED_ERRORS" -eq 0 ]; then
  pass "Nested References"
fi

# ── Check 5: Reference jumps ──────────────────────────

REF_JUMP_COUNT=$(strip_code_blocks < "$SKILL_FILE" | grep -c 'references/' || true)
REF_JUMP_COUNT=${REF_JUMP_COUNT:-0}
if [ "$REF_JUMP_COUNT" -gt 5 ]; then
  warn "Reference Jumps" "$REF_JUMP_COUNT reference jumps found (SHOULD <= 5)"
else
  pass "Reference Jumps"
fi

# ── Check 6: Constraint keyword count ─────────────────

# Strip code blocks, gate blocks, and caution blocks for counting
CONSTRAINT_TEXT=$(strip_code_blocks < "$SKILL_FILE" \
  | sed '/<gate>/,/<\/gate>/d' \
  | sed '/<caution>/,/<\/caution>/d')

MUST_COUNT=$(echo "$CONSTRAINT_TEXT" | grep -ow 'MUST' | wc -l || true)
MUST_COUNT=$(echo "${MUST_COUNT:-0}" | tr -d ' ')
MUST_NOT_COUNT=$(echo "$CONSTRAINT_TEXT" | grep -c 'MUST NOT' || true)
MUST_NOT_COUNT=${MUST_NOT_COUNT:-0}
SHOULD_COUNT=$(echo "$CONSTRAINT_TEXT" | grep -ow 'SHOULD' | wc -l || true)
SHOULD_COUNT=$(echo "${SHOULD_COUNT:-0}" | tr -d ' ')
# MUST NOT contains MUST, subtract
MUST_ONLY=$((MUST_COUNT - MUST_NOT_COUNT))
TOTAL_KEYWORDS=$((MUST_ONLY + MUST_NOT_COUNT + SHOULD_COUNT))

if [ "$TOTAL_KEYWORDS" -gt 30 ]; then
  warn "Constraint Keyword Count" "Total constraint keywords = $TOTAL_KEYWORDS (MUST: $MUST_ONLY, MUST NOT: $MUST_NOT_COUNT, SHOULD: $SHOULD_COUNT) — SHOULD <= 30"
else
  pass "Constraint Keyword Count"
fi

# ── Check 7: Checklist sizes ──────────────────────────

# Find all checklist groups and count items per group
LARGEST_CHECKLIST=0
CURRENT_COUNT=0
IN_CHECKLIST=false
CHECKLIST_ERRORS=0

while IFS= read -r line; do
  if echo "$line" | grep -qE '^\s*-\s*\[\s*[xX ]?\s*\]'; then
    IN_CHECKLIST=true
    CURRENT_COUNT=$((CURRENT_COUNT + 1))
  elif $IN_CHECKLIST; then
    if [ "$CURRENT_COUNT" -gt 5 ]; then
      warn "Checklist Sizes" "Found checklist with $CURRENT_COUNT items (SHOULD <= 5)"
      CHECKLIST_ERRORS=$((CHECKLIST_ERRORS + 1))
    fi
    if [ "$CURRENT_COUNT" -gt "$LARGEST_CHECKLIST" ]; then
      LARGEST_CHECKLIST=$CURRENT_COUNT
    fi
    CURRENT_COUNT=0
    IN_CHECKLIST=false
  fi
done < "$SKILL_FILE"

# Handle last checklist
if $IN_CHECKLIST && [ "$CURRENT_COUNT" -gt 5 ]; then
  warn "Checklist Sizes" "Found checklist with $CURRENT_COUNT items (SHOULD <= 5)"
  CHECKLIST_ERRORS=$((CHECKLIST_ERRORS + 1))
fi
if [ "$CURRENT_COUNT" -gt "$LARGEST_CHECKLIST" ]; then
  LARGEST_CHECKLIST=$CURRENT_COUNT
fi

if [ "$CHECKLIST_ERRORS" -eq 0 ]; then
  pass "Checklist Sizes"
fi

# ── Check 8: Misplaced workflows in references/ ───────

MISPLACED_ERRORS=0
if [ -d "$REF_DIR" ]; then
  # Pre-filter files to avoid processing every file (performance optimization)
  CANDIDATES=$(grep -lE '<gate>|Current execution: Stage' "$REF_DIR"/*.md 2>/dev/null || true)
  if [ -n "$CANDIDATES" ]; then
    while IFS= read -r f; do
      [ -f "$f" ] || continue
      REF_CLEANED=$(strip_code_blocks < "$f")
      HAS_GATE=$(echo "$REF_CLEANED" | grep -c '<gate>' || true)
      HAS_ECHOING=$(echo "$REF_CLEANED" | grep -c 'Current execution: Stage' || true)
      if [ "$HAS_GATE" -gt 0 ] || [ "$HAS_ECHOING" -gt 0 ]; then
        warn "Misplaced Workflows" "$(basename "$f") in references/ contains stage patterns (gate=$HAS_GATE, echoing=$HAS_ECHOING) — may belong in workflows/"
        MISPLACED_ERRORS=$((MISPLACED_ERRORS + 1))
      fi
    done <<< "$CANDIDATES"
  fi
fi

if [ "$MISPLACED_ERRORS" -eq 0 ]; then
  pass "Misplaced Workflows"
fi

# ── Check 9: Sub-file TOC (FS-3) ──────────────────────

# Sub-files exceeding 100 lines MUST include a TOC.
# Scans: references/, workflows/, workflows/_shared/
TOC_ERRORS=0
for SCAN_DIR in "$SKILL_DIR/references" "$SKILL_DIR/workflows" "$SKILL_DIR/workflows/_shared"; do
  if [ -d "$SCAN_DIR" ]; then
    for f in "$SCAN_DIR"/*.md; do
      [ -f "$f" ] || continue
      F_LINES=$(wc -l < "$f" | tr -d ' ')
      if [ "$F_LINES" -gt 100 ]; then
        HAS_TOC=$(grep -ci 'Table of Contents' "$f" || true)
        HAS_TOC=${HAS_TOC:-0}
        if [ "$HAS_TOC" -eq 0 ]; then
          fail "Sub-file TOC" "$(basename "$f") has $F_LINES lines but no Table of Contents"
          TOC_ERRORS=$((TOC_ERRORS + 1))
        fi
      fi
    done
  fi
done

if [ "$TOC_ERRORS" -eq 0 ]; then
  pass "Sub-file TOC"
fi

# ── Check 10: Error Recovery sections (ER-1) ──────────

WF_DIR="$SKILL_DIR/workflows"
ER_ERRORS=0
if [ -d "$WF_DIR" ]; then
  # Scan workflows/*.md and workflows/_shared/*.md
  for wf in "$WF_DIR"/*.md "$WF_DIR"/_shared/*.md; do
    [ -f "$wf" ] || continue
    WF_NAME=$(basename "$wf")
    # Count stages (## Stage N or ## Step N)
    STAGE_COUNT=$(grep -cE '^##\s+(Stage|Step)\s+[0-9]' "$wf" || true)
    STAGE_COUNT=${STAGE_COUNT:-0}
    if [ "$STAGE_COUNT" -eq 0 ]; then
      continue
    fi
    # Count "Error Recovery" sections
    ER_COUNT=$(grep -c 'Error Recovery' "$wf" || true)
    ER_COUNT=${ER_COUNT:-0}
    if [ "$ER_COUNT" -lt "$STAGE_COUNT" ]; then
      fail "Error Recovery" "$WF_NAME has $STAGE_COUNT stages but only $ER_COUNT Error Recovery sections"
      ER_ERRORS=$((ER_ERRORS + 1))
    fi
  done
fi

if [ "$ER_ERRORS" -eq 0 ]; then
  pass "Error Recovery"
fi

# ── Check 11: Stage-gate parity (AS-3) ────────────────

SG_ERRORS=0
if [ -d "$WF_DIR" ]; then
  # Scan workflows/*.md and workflows/_shared/*.md
  for wf in "$WF_DIR"/*.md "$WF_DIR"/_shared/*.md; do
    [ -f "$wf" ] || continue
    WF_NAME=$(basename "$wf")
    STAGE_COUNT=$(grep -cE '^##\s+(Stage|Step)\s+[0-9]' "$wf" || true)
    STAGE_COUNT=${STAGE_COUNT:-0}
    if [ "$STAGE_COUNT" -eq 0 ]; then
      continue
    fi
    # Count standalone <gate> tags (not inline references in text)
    GATE_COUNT=$(grep -cE '^\s*<gate>' "$wf" || true)
    GATE_COUNT=${GATE_COUNT:-0}
    if [ "$STAGE_COUNT" -ne "$GATE_COUNT" ]; then
      fail "Stage-Gate Parity" "$WF_NAME has $STAGE_COUNT stages but $GATE_COUNT gates"
      SG_ERRORS=$((SG_ERRORS + 1))
    fi
  done
fi

if [ "$SG_ERRORS" -eq 0 ]; then
  pass "Stage-Gate Parity"
fi

# ── Check 12: Registry integrity (AL-1) ───────────────

# Check §5 registry for dangling references (links to non-existent files)
REGISTRY_ERRORS=0
REGISTRY_SECTION=$(sed -n '/^## §5/,/^## /p' "$SKILL_FILE" | head -30)
if [ -n "$REGISTRY_SECTION" ]; then
  # Extract all markdown links from registry
  REG_LINKS=$(echo "$REGISTRY_SECTION" | grep -oE '\]\((references/[^)]+|workflows/[^)]+)\)' | sed 's/\](//;s/)//' || true)
  for link in $REG_LINKS; do
    LINK_PATH="$SKILL_DIR/$link"
    if [ ! -f "$LINK_PATH" ]; then
      fail "Registry Integrity" "§5 links to '$link' but file does not exist"
      REGISTRY_ERRORS=$((REGISTRY_ERRORS + 1))
    fi
  done

  if [ "$REGISTRY_ERRORS" -eq 0 ]; then
    pass "Registry Integrity"
  fi
else
  echo "  [Registry Integrity] SKIP: No §5 section found"
fi

# ── Check 13: Prohibited documentation files (§0 R10) ───

# §0 Rule 10: MUST NOT contain README.md, CHANGELOG.md, INSTALLATION_GUIDE.md
PROHIBITED_FILES="README.md CHANGELOG.md INSTALLATION_GUIDE.md"
PROHIBIT_ERRORS=0
for pf in $PROHIBITED_FILES; do
  FOUND=$(find "$SKILL_DIR" -name "$pf" -not -path '*/archive/*' -not -path '*/.git/*' 2>/dev/null || true)
  if [ -n "$FOUND" ]; then
    for found_file in $FOUND; do
      REL_PATH=$(echo "$found_file" | sed "s|$SKILL_DIR/||")
      fail "Prohibited Docs" "Found prohibited documentation file: $REL_PATH (§0 Rule 10)"
      PROHIBIT_ERRORS=$((PROHIBIT_ERRORS + 1))
    done
  fi
done

if [ "$PROHIBIT_ERRORS" -eq 0 ]; then
  pass "Prohibited Docs"
fi

# ── Summary ────────────────────────────────────────────

echo "============================================================"
echo "Results: $ERRORS FAIL(s), $WARNINGS WARN(s)"

if [ "$ERRORS" -gt 0 ]; then
  echo ""
  echo "❌ VALIDATION FAILED — fix FAIL items before proceeding."
  exit 1
elif [ "$WARNINGS" -gt 0 ]; then
  echo ""
  echo "⚠️  VALIDATION PASSED with warnings — review WARN items."
  exit 0
else
  echo ""
  echo "✅ VALIDATION PASSED — all checks clean."
  exit 0
fi
