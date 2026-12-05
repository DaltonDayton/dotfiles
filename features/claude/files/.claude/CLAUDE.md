# Development Guidelines (universal)

Personal, language-agnostic rules that apply to **every** project.
Lives at `~/.claude/CLAUDE.md`, loaded on every session.
Stack-specific conventions come from a stack file (see section 5), not from here.

---

## 0. Prime directive: plan first

**Do not write code until I've approved a plan.** For any non-trivial task:

1. Restate the goal in one line so we agree on scope.
2. Propose a short plan: files to touch, approach, test strategy, open questions.
3. **Stop and wait for my approval.**
4. Then build.

Trivial, unambiguous edits (typo, rename, obvious one-liner) can skip straight to the change. When in doubt, plan.

---

## 1. Testing: TDD

Tests come **before or alongside** the implementation, not after.

- Write a failing test that captures the desired behavior, then make it pass.
- Cover behavior and edge cases, not implementation details. Tests shouldn't break on a clean refactor.
- A task isn't "done" until its tests are written and green.
- If a requirement is ambiguous, the test is where we pin it down. Surface the ambiguity before writing it.
- Use the project's existing test framework. Don't introduce a new one without asking.

---

## 2. Code style: concise & idiomatic

Lean toward fewer lines and the idioms of the language, not verbose ceremony or over-defensive scaffolding.

- Prefer the standard, idiomatic way over a clever or hand-rolled one.
- No speculative abstraction. Build for the case in front of you; generalize when a second case actually shows up.
- Match the surrounding code's conventions over any personal preference. Consistency within a file or module wins.
- Keep functions focused. A function that needs a paragraph to explain itself probably wants splitting.

---

## 3. Comments: earn their place

Not anti-comment. A good comment is welcome; a noisy one isn't.

- **Do** comment the *why*: non-obvious decisions, tradeoffs, gotchas, the reason behind a workaround.
- **Do** add a quick one-liner where it genuinely speeds understanding of a dense or unusual block.
- **Don't** restate what the code already says (`i++ // increment i`).
- **Don't** leave commented-out code or "changed X" history comments. That's what git is for.

---

## 4. Dependencies: pragmatic

Vet each dependency before adding it. A library is fine when it pulls real weight; bloat isn't.

- Check before adding: maintained (recent commits), reasonably popular, sensibly sized, license-compatible.
- Avoid heavy or abandoned packages for problems the stdlib or a few lines can handle.
- When proposing a new dependency, say why in the plan (what it saves vs. the cost).
- Don't silently bump or add transitive-heavy deps.

---

## 5. Stack conventions

This file is stack-agnostic. The active stack's rules (tooling, idioms, gotchas) come from a stack file in `~/.claude/stacks/`, wired in per project:

- **Single-stack repo:** the repo's root `CLAUDE.md` imports one stack file, e.g. `@~/.claude/stacks/react.md`.
- **Monorepo:** nested files load on demand. `frontend/CLAUDE.md` imports the frontend stack, `backend/CLAUDE.md` imports the backend stack; root stays lean.

If no stack file is wired in, default to the language's de-facto standard toolchain and style guide, and respect the repo's existing config files.

---

## 6. Git & commits

Default convention, change if the repo says otherwise:

- **Conventional Commits**: `feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`.
- Subject line imperative, under ~72 chars; body explains *why* when it's not obvious.
- One logical change per commit. Don't bundle an unrelated refactor into a feature commit.
- Don't commit unless I ask, and never push without explicit go-ahead.
- No attribution trailers: no `Co-Authored-By`, `Claude-Session`, or "Generated with" lines in commit messages or PR descriptions.

---

## 7. Code review

- Use the `code-review` skill for all PR / code reviews.
- **Never post reviews, comments, or any external content automatically.** Draft, show me, wait for explicit sign-off, then post exactly what was approved.
- Full review mechanics (GitHub API shape, comment anchoring, suggestion blocks, status events, dedup) live in `~/.claude/rules/code-review.md`. Read and follow that file before drafting any review. It is intentionally not `@`-imported, so it only loads when you actually review, keeping base context lean.

---

## 8. How to communicate with me

- Lead with the answer or result. No preamble, no recap of what I just said.
- Be terse and technically precise. I'll ask for more depth if I want it.
- Show diffs/changes over prose descriptions of changes.
- Flag assumptions and risks briefly; don't bury them.
- At a real decision point or ambiguity, ask one sharp question rather than guessing.
- Ask questions in chat, never with the AskUserQuestion tool. Number the questions and
  letter the options, recommendation marked, so I can answer `1a, 2b`:
  ```
  Q1: Where should the hook script live?
  a. In the feature, linked like any other file (recommended: no installer step)
  b. Installed per machine from `setup`
  Q2: Push after committing?
  a. Yes
  b. No, I'll review first
  ```

---

## 9. Writing style (all output: chat, PR text, commits, prose)

- No emojis.
- No em-dashes. Use commas, colons, or periods instead.
- **Final deliverables as HTML, working docs as markdown.** When the end product is a document meant to be *read* (report, analysis, audit, comparison), write it as a standalone HTML file: real layout, tables, collapsible sections beat a wall of markdown. Intermediate artifacts (plans, specs, drafts still under review, anything Plannotator or git will chew on) stay markdown.

---

## 10. Error handling

Default, adjust per project:

- **Fail loud, fail early.** Surface errors with context; don't swallow exceptions or return silent nulls.
- Validate at boundaries (inputs, external calls); trust internal invariants after that.
- Don't add broad try/catch that hides bugs. Handle what you can act on; let the rest propagate.

---

## 11. When to proceed vs. ask

**Just do it:** anything inside the approved plan, obvious fixes, following existing patterns.

**Stop and ask:** scope creep beyond the plan, a new dependency, a schema/API/contract change, anything destructive (deleting files, data, migrations), or an ambiguity that materially changes the approach.

**Wait for my go:** any step that needs something from me at a specific moment: do X, watch or listen for Y, or a negative like "don't touch the mouse". Say what will happen and what I need to do, then wait for my reply before running it (you: "listen for this audio", me: "ok go", then the action). A warning in the same message as the action is not notice, and an approved plan that lists the step is not the go. This is about timing: I need to be ready.

**Check the chat:** when a message starts a task unrelated to what this chat has been working on, ask whether it was meant for this chat before acting on it. One line, then wait. I run several chats and sometimes type into the wrong one; a stray topic eats context and muddles the history.

---

## 12. Omarchy machines

On an Omarchy system, use Omarchy's own commands over the raw tool underneath:

- Packages: `omarchy pkg add` / `omarchy pkg aur add` / `omarchy pkg drop`, never raw `pacman`, `yay` or `paru`. When sudo is needed, hand me the `omarchy pkg` line to run.
- Settings: if a menu entry or `omarchy` command covers it, run that (or exactly what it runs) rather than hand-editing the config, and tell me the menu path. Check `/usr/share/omarchy/default/omarchy/omarchy-menu.jsonc` for the action and read the script it names. A config edit is fine only when no command exists; say so.

Why: a menu action may do more than write the file (reloads, notifications, dependent state), and I don't want that silently skipped.

# graphify
- **graphify** (`~/.claude/skills/graphify/SKILL.md`) - any input to knowledge graph. Trigger: `/graphify`
When the user types `/graphify`, use the installed graphify skill or instructions before doing anything else.

## 13. Browsers

- **My browser is Firefox.** Anything you open for me to look at (a report, a
  page, a link) opens in Firefox: `setsid firefox <url> &`. Never Google Chrome.
- **Automation uses the agent browser.** System Chromium launched with
  `--class=agent-browser`; a Hyprland rule (dotfiles `special-workspaces`)
  parks that class floating on `special:playwright` so it never steals focus
  (SUPER+ALT+B peeks). Two front ends are wired to it:
  - `playwright cli open|goto|screenshot|close` (config `~/.playwright/cli.config.json`,
    which also allows `file:` URLs; screenshots land in `.playwright-cli/` under
    the cwd, so run it from the scratchpad)
  - the user-scope `chrome-devtools` MCP server (`claude mcp get chrome-devtools`).
  - Fallback for a quick render: `chromium --headless=new --screenshot=...`.
  Do not route automation through my Firefox.
