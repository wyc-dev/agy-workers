---
name: agy-workers
description: Delegate coding work to Google Antigravity CLI (`agy`) agents as sub-agents, several at once, each on its own package in its own git worktree, with a live progress page the user watches in a browser, while Claude designs the split, runs the tests and integrates the result. Use this whenever the user asks to use Antigravity / agy / Gemini agents as workers or sub-agents, to "指派 agy / antigravity agent 做嘢", to split a build across Antigravity agents, to spend their Google AI plan's quota instead of Claude's on implementation, or to see what those agents are doing in real time (進度條, 工序, progress, visibility), even when they do not name this skill.
---

# Antigravity workers

Claude is the lead: it reads the codebase, decides the design, cuts the work into packages, writes each worker's brief, and afterwards tests and integrates everything. Antigravity agents (`agy`, headless) are the hands: each writes one package's files. The user watches a local page that shows, live, what each worker has written and what it is doing.

This shape exists because of three facts about `agy` in headless mode, all observed (agy 1.5.25):

- `agy -p "<prompt>" --mode accept-edits` reads and edits files without asking, but **every shell command is auto-denied** (the run ends with `denied_actions` and often an empty response). So a worker cannot run tests, git or a package manager. `--dangerously-skip-permissions` would lift that for everything; do not use it unless the user asks for it by name, and say what it allows before you do.
  - The narrow way is an allow rule: `permissions.allow` in `~/.gemini/antigravity-cli/settings.json` takes entries such as `command(pnpm exec vitest run)`, matched word by word as a prefix (each part of a `&&` or pipe chain must match on its own; deny beats allow). Headless runs honour it (observed 2026-12-08, agy 1.5.25: an allowed command ran, one outside the list was still auto-denied). Adding or widening a rule changes the user's settings, so ask first and name the exact commands. Read the file before relying on it: on the machine this skill was written on, the user allowed `pnpm exec vitest run`, `pnpm exec eslint`, and a typecheck through that project's gate lock (2026-12-08). When rules exist, name the allowed commands verbatim in the brief and tell the worker to run them before it reports; a test run executes whatever the worker wrote, so still rerun the checks yourself.
- A worker knows only its prompt. It has none of this conversation.
- Its final message is a claim, not a result. Workers have reported "all tests pass" for tests they could not run.

So: workers edit files and run only the commands an allow rule names (none by default); Claude runs everything else and treats what comes back as a draft to check.

## Before dealing work

1. **Is `agy` there and signed in?** `command -v agy`, `agy --version`, `agy usage` (quota left, per model family). If the user said their quota is low, tell them what `agy usage` shows and plan the order of work so that an early stop still leaves something whole.
2. **Is the task worth splitting?** It is when it falls into parts whose files do not overlap and whose meeting points can be written down first. One file that everyone must edit, or a design nobody has settled, is not: do that part yourself, or settle it first. Two to four workers is the useful range; more than four mostly adds integration work.
3. **Understand the code yourself first.** Read enough to name, for each package, the exact files to read (with line ranges where a file is long) and the conventions to follow. A worker that has to explore spends the user's quota finding what you already know.

## The base commit: contract and stubs

Workers cannot talk to each other, so what they share must exist before they start.

- Make a branch and worktree for the integration (never the user's main checkout).
- Write the **contract**: one file of shared types and constants that every package imports and nobody but you edits.
- Write a **stub** for every module another package will import: the real signatures, bodies that throw "not built" (or return a refusal). The owning worker replaces the bodies; the others code and write tests against the signatures and mock them.
- Write the plan or spec the briefs point to, if the work needs one, so the briefs stay short.
- Lint the stubs, commit, then cut one worktree and branch per worker from that commit, and install dependencies in each (you will run tests there).

Give each package a list of files it owns; no file appears on two lists. Shared files that many features touch (i18n catalogs, route tables, docs indexes) go to exactly one package, or stay with you for integration.

## Briefs

A run directory (in the session's scratch space, not the repository) holds everything: `common.md`, `brief-<key>.md` per worker, `workers.json`, and what the scripts write. Use short keys (`a`, `b`, `ui`).

`common.md` is the rules every worker gets. Adapt `references/common-brief.md`; it covers: you cannot run commands, so do not try; edit only your files; the stubs' signatures stand; do the deliverables in order and finish each before the next; the repository's own rules that matter; no secrets; the shape of the final report.

Each `brief-<key>.md` has four parts:

- **Your files**: the exact paths it may write.
- **Read**: the exact files (and line ranges) that show the conventions and the APIs it needs. Say what each is for.
- **Deliverables, in order**: each one a piece of code with its test, most important first, so a run that dies on quota leaves finished pieces. Say what "done" means in checkable terms (the tests to write, the cases they cover, the limits to hold).
- Anything the worker cannot know: decisions already made, traps you found, numbers to hit.

Write the brief as you would for a capable contractor who has never seen the project. Because a worker cannot run its tests, tell it that you will run them and send back what fails; ask it to verify every import and name against the real file before using it.

## The progress page

Start it **before** the workers, so the user sees them from the first second.

1. Write `<run>/workers.json` (the format is at the top of `scripts/agy_status.py`): for each worker its key, a title in the user's language, its worktree and branch, and `checks`: one line per thing it must produce, each tied to something a file check can see (a file exists; a stub marker is gone; a name appears; a path shows as changed). The bar is the share of checks that hold, so make the checks the deliverables, in order.
2. Copy `assets/dashboard.html` to `<run>/index.html`.
3. Run the collector in the background: `python3 -I <skill>/scripts/agy_status.py <run> --serve <port>` (pick a free port; it binds to 127.0.0.1 only). It prints the address.
4. Give the user the address. If you can drive their browser, open it for them and look at it once to confirm it draws.

What the page shows for each worker: state, the bar and checklist, what it is doing now (the file it is reading or writing, and the last line of its own reasoning, read from Antigravity's transcript under `~/.gemini/antigravity-cli/brain/`), steps and tokens, the files changed with line counts, and after it finishes its own report, any denied actions, and your note. The top shows the quota left.

Be honest on the page and in chat about what the bar means: files written, not tests passed. Your own findings go on the page through two kinds of note file, which the collector picks up on its next pass: `<run>/note-<key>.txt` (what you found when you checked that worker's output) and `<run>/note-main.txt` (what you, the integrator, are doing now). Keep them current; they are how the user sees the half of the work the workers do not do.

The transcript location and format are Antigravity's internals and may change with a version; when they are not found the page still shows files, checks and state.

## Running the workers

One background command per worker, all in the same turn so they run together:

```bash
<skill>/scripts/agy_run.sh <run> <key> <worktree>
```

It prefixes the prompt with a marker (so the page can find the conversation), runs `agy -p … --mode accept-edits --output-format json`, and leaves the final JSON in `<run>/out-<key>.json` (`conversation_id`, `status`, `response`, `usage`, `denied_actions`). `AGY_MODEL` picks a model (`agy models` lists them); unset, the user's own default is used, which is usually what they want. `AGY_TIMEOUT` (default `3600s`) bounds a run.

**Model.** The script always passes `--model`, `gemini-4-neon-xhigh` unless `AGY_MODEL` says otherwise (the owner, 2026-12-07: workers run on Neon XHigh; Carbon High, `gemini-4-carbon-high`, is the accepted alternative). Do not rely on the CLI's own default: it is whatever the user last chose in their interactive sessions (it was Neon High when this was written, and five runs went out on it unnoticed). `agy models` lists the ids. After a run, confirm what it used: `grep -o '"model":"[^"]*"' ~/.gemini/antigravity-cli/brain/<conversation>/.system_generated/logs/transcript.jsonl | sort | uniq -c`, and say the model in the report.

While they run, do the integration work that is yours and touches no worker's files. Do not poll; each command's end is announced to you.

## When a worker finishes

Its report is unverified. For each one:

1. Read `out-<key>.json`: `status`, `denied_actions` (a denied command means it tried to run something; check what it left half done), and the report's list of doubts.
2. `git status` and read the diff in its worktree. Check it stayed inside its files.
3. Run its tests, the linter and whatever typecheck is cheap, yourself, one worker at a time if the machine is small. Read the code as a reviewer would, not just the test results: a worker that could not run its tests may have written tests that assert little.
4. Write what you found to `note-<key>.txt`.
5. If something fails and the worker's quota allows, send it back: write the failures (the exact output, trimmed, and what you want changed) to `<run>/followup-<key>.md` and run `agy_run.sh <run> <key> <worktree> resume`, which continues that worker's own conversation. Small fixes are often cheaper to make yourself; say in your final report which you made.
6. Commit the package on its branch once it passes.

Then merge the branches into the integration branch, replace nothing by hand that a merge can do, run the project's full checks there, and only then call it built.

## When the quota runs out, or a worker dies

A worker that stops with an error, an empty response or a quota message has still left files. Stop dealing new work, check and keep what is whole, and tell the user plainly, per package: finished and tested, written but failing, half written, not started. Do not quietly finish the rest yourself if the user asked for the workers to do it; ask, or follow what they said about that.

## Reporting to the user

Say separately what the workers wrote, what you checked and how, what you fixed yourself, and what was not run. Give the address of the progress page while the run is live, and stop the collector (and say so) when the run is over. Remove the worker worktrees only when their branches are merged or the user says to.

## Things to keep in mind

- The user's code goes to their Antigravity account as it would if they used it themselves; do not put secrets, credentials or personal details in a brief, and tell workers not to read env files.
- A brief is the whole of what a worker knows. If you cannot write a clear one for a package, the package is not ready to hand off.
- Parallel workers spend quota in a burst. If the user's quota is small, say what you expect before starting, and prefer fewer, more important packages.
