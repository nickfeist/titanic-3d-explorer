---
name: plan-milestone
description: Plan a milestone or large feature of the Titanic 3D Explorer as small, cheap, independent parts, each with a model level, a step budget and a one-page brief. Use when asked to plan, split up or estimate Milestone 4 or any work too big for one agent, before starting any of it.
---

# Plan a milestone

**Why:** in Milestones 2C and 3, agents used 88% of all tokens, and 80% of the cost was re-sending long conversations. Parts that ended near 120,000 tokens, with a one-page brief, cost about a fifth of the average feature. Plan for short conversations.

Planning spends tokens too. Read the milestone's section in `docs/IMPLEMENTATION_PLAN.md`, `AGENTS.md`, and only the code you must name. Write a plan of **under 2,500 words**.

## 1. Settle what only the user can decide

List them first, with your recommendation: downloads, looks and style, dropping a requirement, real people, pushing and pull requests, and which model levels may be used. For a style nobody has seen yet, plan one small **proof** and stop there for the user's answer. Never build ten before one is accepted.

## 2. Split into parts

A good part:

- has **one result** that can be seen or tested, in one place or system
- owns its files. No other running part writes them. Shared files get one owner, or a small first part that adds slots
- needs at most two other parts to be finished
- can be done in **25 to 60 tool calls** and about 120,000 tokens. If the brief says "and" three times, split it
- has a check that a machine can run, and at most four review views

Order: shared interfaces and tests, then the proof, then independent parts, then integration. Build the automatic check **before** the parts that rely on it: it lets a cheaper model do them safely.

## 3. Choose a model level for each part

Score each question 0, 1 or 2 and add them up.

| Question | 0 | 1 | 2 |
| --- | --- | --- | --- |
| **How open is it?** | A finished example to copy | Some choices, within a pattern | A new design, or an unknown cause |
| **What does a mistake cost?** | One file, easily redone | Several files | Shared code, saves, or facts shown to visitors |
| **Who catches a mistake?** | An automatic check | A quick look | Expert reading or a trained eye |
| **How much must be held in mind?** | One or two files | One system | Several systems, or conflicting sources |

| Score | Level | Now | Typical work |
| --- | --- | --- | --- |
| 0 to 1 | **1 Quick** | Haiku | Checking a quotation on a page, renaming, lists, moving files |
| 2 to 4 | **2 Standard** | Sonnet | Placing people and props, tests to a pattern, documents, a known fix |
| 5 to 8 | **3 Deep** | Opus | Shaders, shared systems, new looks, history with conflicting witnesses, performance hunting, planning and review |

- **Facts shown to visitors are never level 1**, though level 1 may check a quotation.
- Choose the lowest level that fits. A strong check lowers it; no check raises it.
- **Move up one level** after two failed rounds on the same fault, or when the agent reports a surprise in shared code. Start a fresh agent with what was learned. Do not lengthen the old conversation.
- A dearer model than these needs the user's request. If you are not Claude Code, match the levels to your own quick, standard and deep models.

## 4. Write the plan

`docs/MILESTONE_<N>_PLAN.md` holds the user's decisions, the shared rules by link, and one table:

| Part | Result | Needs | Files it owns | Level and score | Steps | Check | Taken by |
| --- | --- | --- | --- | --- | --- | --- | --- |

Then *Done when* for the milestone, and the risks. Link to rules that exist already (`run-milestone`, `verify-and-capture`, `blender-pipeline`); do not repeat them.

For each **kind** of part, write one brief of a page or less, `docs/milestone-<n>/<KIND>_BRIEF.md`, modelled on `docs/milestone-3/LIFE_BRIEF.md`: files, rules, the interface with real names, one finished example to copy, exact commands, and how to stay lean. An agent should need the brief, `AGENTS.md` and nothing else.

## 5. Estimate

Per part: level 2 with a brief, about 0.4 million weighted tokens; level 3, 1 to 2 million. Weighted means 0.1 × cache reads + 1.25 × cache writes + 5 × output. Correct these with `run-milestone/token_use.py` after the first two parts.

Before showing the plan, check that every part has a level with a reason, a check, its own files and a step budget, and that no two parts that run together share a file.
