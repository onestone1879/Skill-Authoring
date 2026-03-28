---
name: skill-authoring
description: System-level meta-skill for writing, evaluating, and optimizing Agent Skill documents. Triggered when creating new Skills, refactoring existing Skills, reviewing SKILL.md quality, or understanding the Skill framework. Not applicable to executing specific business skills.
---

# Skill Authoring & Optimization Guide (Meta-Skill)

> Skills are "operation manuals written for AI to read." This skill teaches how to write high-quality Skill documents that enable Agents to follow and execute reliably.

---

## §0 Hard Constraints (CAUTION)

<caution>
The following rules MUST be strictly observed when writing or modifying any Skill.

1. All Skill content (SKILL.md, references/, scripts/) MUST be written in **English**. (N/A — requires LLM judgement)
2. SKILL.md body MUST be kept within **500 lines / 5000 Tokens**. Overflow content MUST be split into `references/` sub-files.
3. YAML frontmatter `description` MUST use a **third-person declarative sentence** containing trigger conditions and out-of-scope boundaries.
4. All constraint rules MUST use **RFC 2119 uppercase keywords** (MUST / MUST NOT / SHOULD / MAY). Weak words ('note', 'consider', 'try to') are PROHIBITED.
5. SKILL.md MUST NOT contain deep nested references (A→B→C). All sub-files MUST be **flat-indexed** directly from SKILL.md.
6. Every workflow stage MUST contain a **TICK checklist + compound `<gate>` block** (if any check fails, MUST NOT proceed).
7. Skill documents MUST use concrete action verbs (extract, validate, compare, write). MUST NOT use vague cognitive verbs (understand, note, think about). (N/A — requires LLM judgement)
8. Total MUST/MUST NOT/SHOULD count per SKILL.md SHOULD ≤ **30**. Each checklist SHOULD contain ≤ **5** items.
9. YAML frontmatter `name` MUST exactly match the parent directory name. `description` MUST be ≤ **1024 characters**, MUST contain positive triggers ("Use when…") and negative triggers ("Not applicable to…").
10. Skill directories MUST NOT contain human-centric documentation files (README.md, CHANGELOG.md, INSTALLATION_GUIDE.md). If the Agent already handles a task reliably, SHOULD NOT duplicate it as a Skill instruction.
11. Within a single SKILL.md, the same concept MUST use a single consistent term. SHOULD prefer domain-native terminology over generic synonyms. (N/A — requires LLM judgement)
12. Workflow content follows the single-ownership principle: without a `workflows/` directory, detailed procedures go in §2; with a `workflows/` directory, §2 MUST contain only summaries and a routing table, detailed procedures MUST be in `workflows/`. Procedural documents (execution sequences with stages) MUST NOT be placed in `references/`. The `workflows/` directory follows the **1/2/3 rule**: 1 workflow → MUST NOT use `workflows/`; 2 workflows → MAY use; 3+ workflows → MUST use.
</caution>

---

## §1 Core Design Principles

### Progressive Disclosure

The Skill system uses three-layer loading to control context consumption:

| Layer | Content | Load Timing | Token Budget |
|-------|---------|-------------|-------------|
| **L1 Metadata** | YAML frontmatter (name + description) | Injected globally at Agent startup | ~100 Tokens/skill |
| **L2 Core Instructions** | SKILL.md body | Triggered by `search_skills` / `file_read` | ≤5000 Tokens |
| **L3 Reference Resources** | `references/` sub-files, `scripts/` | Read on-demand before specific stages | Unlimited |

### LLM-Oriented Writing Principles

- **Positive guidance first**: `You MUST read schema.json first` ✅ — `Don't forget to read schema.json` ❌
- **High-constraint → scripts**: Machine-verifiable rules go into `scripts/`, not model "eyeball checks"
- **Low-constraint → text**: Exploratory, creative tasks use natural language descriptions
- **Constraint layering**: Red lines use MUST/MUST NOT, best practices use SHOULD, discretionary space uses MAY
- **Terminology consistency**: Pick one term per concept and use it everywhere. Prefer domain-native words over generic synonyms.

### Harness-Derived Principles

Four principles from the LLM Harness Pattern. See [006.harness-principles.md](references/006.harness-principles.md) for full detail.

1. **Deterministic Validation > Self-Review**: Code-verifiable rules should never rely on Agent self-assessment. See [005](references/005.deterministic-validation.md) for patterns.
2. **Execute-Verify Loop**: Stage output → auto-verify → inject failure feedback → retry. Error Recovery follows the standard 3-tier template (Retry/Degrade/Escalate).
3. **Constraint Inheritance**: §0 `<caution>` = global (inherited by all). Sub-file `<caution>` = local (scoped). On conflict: §0 wins.
4. **Agent Legibility**: Enums exhaustive, paths explicit, examples copy-pasteable, no tribal knowledge.

### Constraint Positioning Rule

- §0 hard constraints are placed at the **absolute top** of the document
- `<gate>` blocks are placed **immediately after** the checklist they guard

### CoT Reasoning Control

- **High-constraint stages** (validation, gating): avoid CoT-triggering language
- **Low-constraint analytical stages** (requirements, design): MAY use reasoning

### Anti-Skip Trio

1. **Echoing**: Each stage opening declares `"Current execution: Stage X — <Name>"`
2. **TICK Checklist**: Binary `- [ ]` items — no free-form self-assessment
3. **External Verify-Execute Loop**: Post-write validation uses deterministic scripts

### Glossary

| Term | Definition |
|------|------------|
| **Stage** | A discrete phase in a workflow with its own checklist, gate, and error recovery |
| **Gate** | A compound blocking instruction (`<gate>`) that prevents proceeding until all checklist items pass |
| **TICK Checklist** | Binary `- [ ]` checklist — forced YES/NO judgments, no free-form assessment |
| **Echoing** | Stage opening declaration: `"Current execution: Stage X — <Name>"` |
| **Progressive Disclosure** | Three-layer loading (L1 Metadata → L2 Core → L3 References) to control context consumption |
| **Dispatcher Pattern** | §2 serves as a routing table; detailed procedures live in `workflows/` |
| **Verify-Repair Loop** | Iterative cycle: Quality Check → repair → re-check, max 3 cycles |

---

## §2 Workflows

| ID  | Workflow | Trigger | Path |
|-----|----------|---------|------|
| 001 | Create New Skill | Creating a new Skill from scratch | [001.create-skill.md](workflows/001.create-skill.md) |
| 002 | Optimize Existing Skill | Reviewing/improving an existing Skill | [002.optimize-skill.md](workflows/002.optimize-skill.md) |
| 003 | Quality Check | Evaluating Skill quality (scoring + audit) | [003.quality-check.md](workflows/003.quality-check.md) |

#### Internal Shared Workflows (`_shared/`, 1xx series)

| ID  | Workflow | Called By | Path |
|-----|----------|-----------|------|
| 101 | Scoring | 003 | [101.scoring.md](workflows/_shared/101.scoring.md) |
| 102 | Audit | 003 | [102.audit.md](workflows/_shared/102.audit.md) |
| 103 | Verify-Repair Loop | 001 (Stage 5), 002 (Stage 3) | [103.verify-repair-loop.md](workflows/_shared/103.verify-repair-loop.md) |

### 001 — Create New Skill 🤝

End-to-end 6-stage process: Requirements Analysis → Structure Building → Workflow Writing → Split & Validation Scripts → Verification → Registration. Collaborative mode — Agent drafts, user approves at key gates. See [001.create-skill.md](workflows/001.create-skill.md) for full execution details.

### 002 — Optimize Existing Skill 🤖

3-stage review cycle: Review (30-item checklist scoring) → Improvement (per-item repair) → Verification (verify-repair loop + before/after comparison). Converges when Quality Check passes, with a max 3-cycle retry limit. See [002.optimize-skill.md](workflows/002.optimize-skill.md) for full execution details.

### 003 — Quality Check 🤖

Composes Scoring (101), Audit (102), and a cross-file Semantic Review into a single quality evaluation pass. Outputs a unified PASS/FAIL verdict. Can be used standalone ("evaluate but don't fix") or called internally by 103 Verify-Repair Loop. See [003.quality-check.md](workflows/003.quality-check.md) for full execution details.

---

## §3 Directory Structure

```
<workspace>/skills/<skill-name>/
├── SKILL.md          ← L2 main document (≤500 lines)
├── .env              ← [optional] environment config
├── references/       ← L3 sub-files: domain knowledge (flat index)
│   ├── 001.xxx.md
│   └── 002.yyy.md
├── workflows/        ← [conditional] detailed workflow execution documents
│   ├── 001.xxx.md    ← public workflows (0xx series)
│   ├── 002.yyy.md
│   └── _shared/      ← internal reusable workflows (1xx series)
│       ├── 101.zzz.md
│       └── 102.www.md
├── scripts/          ← deterministic validation scripts (tiny CLIs)
│   └── validate.sh
├── assets/           ← [optional] few-shot references, output templates, and static resources
└── state/            ← [optional] runtime state layer
    ├── TODO.md       ← known issues, ideas, improvements
    └── history.jsonl ← execution log (OTel GenAI aligned)
```

**Sub-file rules:**
- Sub-files exceeding 100 lines MUST include a TOC at the top (format: `## Table of Contents` with `- [Section Name](#anchor)` links)
- All sub-files MUST be flat-indexed from SKILL.md (no chained references A→B→C). Same-level cross-references within `references/` are permitted (e.g., 003→001)
- Machine-verifiable constraints SHOULD be encapsulated as `scripts/`

**Workflow rules:**
- `workflows/` is activated by the 1/2/3 rule (see §0 rule 12)
- Each workflow file MUST follow the full stage structure: echoing + pre-conditions + expected output + steps + TICK checklist + `<gate>` + error recovery
- Public workflows use `0xx.descriptive-name.md` naming; internal shared workflows reside in `workflows/_shared/` with `1xx.descriptive-name.md` naming
- When `workflows/` is active, §2 MUST contain only summaries and a routing table — detailed stages go in `workflows/`

**Script interface rules:** (see [005.deterministic-validation.md § Script Interface Convention](references/005.deterministic-validation.md#script-interface-convention) for full spec)
- Scripts are tiny CLIs accepting arguments; stdout = success, stderr = failure with human-readable descriptions; no library code

**State layer rules:**
- `state/` separates runtime data ("live layer") from definitions ("published layer")
- `state/TODO.md`: known issues + ideas + improvements (broad scope, captures fleeting insights)
- `state/history.jsonl`: execution records + failure analysis (OTel GenAI schema)
- State data SHOULD use JSON format over Markdown for higher Agent modification fidelity (Anthropic research: models show higher accuracy when updating structured JSON vs free-form text)
- Long-running Skills SHOULD maintain `state/progress.json` for cross-session resumption

**Memory architecture labels** (informational, for Skill authors):

| File | Memory Type | Purpose |
|------|------------|---------|
| `SKILL.md` | Procedural Memory | How to do things / routing table |
| `workflows/` | Procedural Memory | Detailed execution sequences |
| `references/` | Semantic Memory | Domain knowledge and rules |
| `state/history.jsonl` | Episodic Memory | What happened before |
| `state/TODO.md` / `state/progress.json` | Working Memory | What to do next |

---

## §4 Human-Machine Collaboration

Stages are marked with collaboration mode icons:
- 🤖 = Agent executes independently
- 👤 = User executes (Agent waits)
- 🤝 = Collaborative (Agent drafts, user approves)

When collaboration mode is 🤝:
- Agent MUST present deliverables and wait for user confirmation before proceeding to the next stage
- Agent MUST NOT assume approval; explicit user confirmation is required

---

## §5 Sub-skill Registry

| ID  | Name | Description | Path |
|-----|------|-------------|------|
| 001 | skill-template | Standard SKILL.md skeleton with directory structure guide | [001.skill-template.md](references/001.skill-template.md) |
| 002 | checklist-patterns | TICK checklist & anti-skip design patterns with compound blocking | [002.checklist-patterns.md](references/002.checklist-patterns.md) |
| 003 | quality-rubric | Multi-dimension quality scoring + RFC 2119 reference + Domain Invocation Effect | [003.quality-rubric.md](references/003.quality-rubric.md) |
| 004 | history-schema | OTel GenAI aligned execution log schema + error types + retention policy | [004.history-schema.md](references/004.history-schema.md) |
| 005 | deterministic-validation | Validation patterns: scripts, DB constraints, code-level clamp/truncate | [005.deterministic-validation.md](references/005.deterministic-validation.md) |
| 006 | harness-principles | LLM Harness Pattern derived principles: validation, execute-verify, inheritance, legibility | [006.harness-principles.md](references/006.harness-principles.md) |
| 007 | llm-validation-prompts | Optional LLM-based validation prompt templates for discovery, logic, and edge-case testing | [007.llm-validation-prompts.md](references/007.llm-validation-prompts.md) |
