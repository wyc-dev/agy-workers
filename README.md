# agy-workers

A [Claude Code](https://claude.com/claude-code) skill that turns headless **Google Antigravity CLI (`agy`)** agents into a parallel coding team. Claude is the lead; several Antigravity agents are the hands, each on its own package in its own git worktree, and you watch all of them on a live progress page in your browser.

I built it to ship [MATS](https://app.mats.trading), a 24/7 AI trading platform, as a solo founder: when one AI plan's quota runs short, the implementation work moves to another, and nothing merges until the lead has checked it.

## How it works

```
            Claude (lead)
  reads the code · designs the split · writes the contract and stubs
  writes one brief per worker · runs every test · reviews · merges
                │
     ┌──────────┼──────────┐
     ▼          ▼          ▼
  agy worker  agy worker  agy worker      headless, --mode accept-edits
  worktree a  worktree b  worktree c      edits only its own files
     │          │          │
     └──────────┴──────────┘
                │
     progress page (127.0.0.1)            files written, checks, current step,
                                          tokens, quota left, the lead's notes
```

1. **Contract and stubs first.** Workers cannot talk to each other, so the lead commits one file of shared types and a stub for every module another package imports (real signatures, bodies that throw "not built"). Every worker gets its own branch and worktree cut from that commit, and a list of files it owns; no file is on two lists.
2. **Briefs.** Each worker gets `common.md` (the rules every worker follows) plus its own brief: its files, exactly what to read, deliverables in order with checkable "done" criteria, and the decisions it cannot know.
3. **Live progress page.** `scripts/agy_status.py` watches the worktrees and Antigravity's own transcripts and serves `assets/dashboard.html` on `127.0.0.1`: per worker, its checklist, the file it is reading or writing, the last line of its reasoning, steps and tokens, changed files, denied actions and its final report, plus the quota left.
4. **Run in parallel.** `scripts/agy_run.sh` starts one worker per call, all in the same turn.
5. **Verify, don't trust.** A worker's "all tests pass" is a claim, not a result. The lead reads each diff, runs the tests, linter and typecheck itself, writes what it found onto the page, and sends failures back to the same worker conversation (`resume`) before merging.

## Why it is shaped this way

Three things observed about `agy` in headless mode:

- `agy -p … --mode accept-edits` edits files without asking, but **every shell command is auto-denied**. Workers cannot run tests, git or a package manager, so the lead runs them. A narrow `permissions.allow` rule can let named commands through; `--dangerously-skip-permissions` is never used unless the user asks for it by name.
- **A worker knows only its prompt.** The brief is the whole of its context, so the skill puts the effort into writing it.
- **A worker's final message is a claim.** Workers have reported passing tests they could not run. Everything is re-checked before it counts.

## Requirements

- Claude Code
- Antigravity CLI (`agy`), signed in (the behaviour above was observed on 1.5.25)
- Python 3 and git
- A git repository to work in

## Install

```bash
git clone https://github.com/wyc-dev/agy-workers ~/.claude/skills/agy-workers
```

Claude Code loads it from `~/.claude/skills/`. It triggers when you ask Claude to use Antigravity / agy / Gemini agents as workers or sub-agents, to split a build across them, to spend your Google AI quota instead of Claude's, or to see what they are doing in real time.

Example:

> Use agy workers to build the export feature: split it into the API, the UI and the tests, and show me the progress page.

## Files

| Path | What it is |
| --- | --- |
| `SKILL.md` | The skill: when to split work, the contract and stubs, briefs, the progress page, running, verifying, reporting |
| `references/common-brief.md` | Templates for `common.md`, a worker brief and a follow-up |
| `scripts/agy_run.sh` | Runs one headless worker in its worktree (`start` or `resume`) and saves its JSON result |
| `scripts/agy_status.py` | Collector and local server for the progress page; reads `workers.json`, writes `status.json` |
| `assets/dashboard.html` | The progress page |

## Model

`agy_run.sh` always passes `--model`: `gemini-4-neon-xhigh` unless `AGY_MODEL` says otherwise (`agy models` lists the ids). The CLI's own default is whatever you last picked interactively, so it is never relied on. `AGY_TIMEOUT` (default `3600s`) bounds a run.

## Limits and safety

- The progress bar measures files written and checks met, not tests passed. The lead's notes on the page say what was actually verified.
- The page binds to `127.0.0.1` only and reads the worktrees; it writes nothing but `status.json`.
- Antigravity's transcript location and format are internal and may change between versions; without them the page still shows files, checks and state.
- Your code goes to your Antigravity account as it would in your own use. Briefs must not contain secrets or personal details, and workers are told never to read `.env` files.
- Parallel workers spend quota in a burst; with a small quota, run fewer, more important packages.

## License

MIT. See [LICENSE](LICENSE).
