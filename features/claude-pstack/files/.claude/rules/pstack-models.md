# pstack model configuration (Claude Code)

Per-role model overrides for pstack skills on Claude Code (Max 20x). Uses family names (`opus`, `sonnet`, `fable`, `haiku`). Fable is left out so routine work stays off its weekly quota; ask for `fable` explicitly when you want it. This file is loaded from `~/.claude/rules/`, so edit it here instead of running `/pstack:setup-pstack`, which would write a second sheet.

feature, refactoring: sonnet
bug-fix: opus
perf-issue: opus
hillclimb: sonnet
judgment and prose: sonnet
strongest judgment: opus
arena runners: opus, sonnet
arena cross-judge pool: opus, sonnet
swarm workers: sonnet
interrogate reviewers: opus, sonnet
thermos reviewers: opus
no-comments reviewer: sonnet

default effort: high
session hook: on
