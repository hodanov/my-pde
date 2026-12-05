# Repository Guidelines

This is a personal development environment (PDE) for macOS (arm64) + Docker.
Neovim runs inside a Docker container; AI agent configs and dotfiles live on the host.

## Project Structure

- `environment/`: Docker image and toolchain pins.
  - `environment/otel/`: local Grafana LGTM stack (compose, dashboard provisioning) that receives Claude Code's OpenTelemetry export.
- `nvim/`: Neovim configuration (`init.lua` + modular Lua).
- `scripts/`: Go apps, one module per directory (`agent-stats`, `ai-bridge`, `config-diff`, `nvim-sync`, `pipeline-metrics`, `scaffold`). Each has its own `README.md`.
  - `scripts/ai-bridge/`: Go daemon bridging Neovim to host-side AI CLIs. See `scripts/ai-bridge/AGENTS.md`.
- `ai-agents/`: AI agent/skill definitions and settings deployed to `~/.claude`, `~/.codex`.
  - `ai-agents/agents/`: subagent definitions (review, investigation).
  - `ai-agents/skills/`: shared skills that run in any repository (dev workflow, review, plan export, etc.).
  - `ai-agents/personal/skills/`: hobby / private-life skills, distributed as the separate `personal` plugin.
  - `ai-agents/hooks/`: portable hooks (formatters, lint report, bash guard, git-state, context anchors), wired by `hooks/hooks.json` and shipped with the `ai-agents` plugin.
  - `ai-agents/settings/`: Claude and Codex settings, machine-local hooks, and shared rules. Placement rules: `.claude/rules/hook-authoring.md`.
  - Skills that rewrite this repository's own paths live in `.claude/skills/` instead and are not distributed. Placement rules: `.claude/rules/skill-authoring.md`.
  - Deployment to each CLI (Claude, Codex) is done via mise tasks (`mise.toml` at the repo root).
- `dotfiles/`: Shell and terminal configs (`.zshrc`, `wezterm/`). Both are deployed as symlinks (`mise run zshrc-link` / `dotfiles-link`), so host edits show up as repo diffs.
- `docs/plan/`: implementation plans. `docs/adr/`: architecture decision records (why, not how). `docs/runbook/`: incident response procedures. `docs/log/`: work logs.
- `assets/`: screenshots and static media.
- `.github/workflows/`: CI workflows (lint, test, version bumps).

## Build, Test, and Development Commands

### Docker (dev container)

- `docker compose -f environment/docker/docker-compose.yml up -d` — build and start.
- `docker container exec -it nvim-dev bash --login` — enter the container.
- Both `mise run docker:build` and the compose service use the image tag `my-pde-nvim:dev`, so an image built by the former is what `up -d` starts.

### Claude Code telemetry (local)

- `docker compose -f environment/otel/docker-compose.yml up -d` — start the receiver. Grafana is at `http://localhost:13000`; OTLP/HTTP is `localhost:4318`.
- Claude Code exports metrics, events, and traces there through the `OTEL_*` entries in the `env` block of `ai-agents/settings/claude/settings.json`. They apply only from user settings (deployed by `mise run settings-copy`), not from the repository's `.claude/settings.json`, and take effect on the next Claude Code start.
- Dashboards are the JSON files in `environment/otel/dashboards/`; Grafana reloads them automatically.
  - `Claude Code Usage` is the overview (including Skill quality and the session list); `Claude Code Session` drills into one session (per-prompt latency breakdown, event timeline, traces). Keep queries generic: aggregate by `skill_name` / `hook_name` instead of hard-coding names, since the dashboards are shared beyond this repo.

### Task runner (mise)

Tasks and host tool versions are managed by [mise](https://mise.jdx.dev) via `mise.toml` at the repo root. Run `mise tasks ls` for the full list.

### Go apps under `scripts/` (agent-stats, ai-bridge, config-diff, nvim-sync, pipeline-metrics, scaffold)

- `mise run <app>:build` — build the binary (e.g. `mise run ai-bridge:build`).
- `mise run <app>:test` — run Go tests; `mise run go:test` runs all apps.
- `mise run <app>:lint` — golangci-lint + goimports check; `mise run go:lint` runs all apps.
- `mise run go:vuln` — govulncheck for every app (also run weekly by `automation-go-vuln-scan.yml`).
- `mise run ai-bridge:install` — sign and register with launchd (local only).
- `mise run ai-bridge:generate` — regenerate mocks.

### AI Agents / Skills deployment

- `mise run claude-link` — symlink `ai-agents/global-instructions.md` to `~/.claude/CLAUDE.md`.
- `mise run skills-copy` — copy skills to all CLIs.
- `mise run agents-copy` — copy agent definitions to Claude.
- `mise run settings-copy` — copy settings and hooks to Claude and Codex.
- Claude Code: the `deploy-ai-config` skill wraps this flow (which task for which edit, plus verification).

### Dotfiles

- `mise run dotfiles-link` — symlink WezTerm config to `~/.config/wezterm` and the global Go tools config to `~/.config/mise/conf.d/go-tools.toml`.
- `mise run zshrc-link` — symlink `dotfiles/.zshrc` to `~/.zshrc` (backs up an existing regular file; `zshrc-unlink` reverts). Kept separate from `dotfiles-link` because it replaces the login shell config.

### Tool version updates

- `mise.toml` is the single source of truth for tool versions. Daily CI (`automation-tools-bump.yml`) bumps the pins and regenerates the derived artifacts.
- New releases wait out the cooldown in `[settings] minimum_release_age` (14 days, matching Dependabot's `cooldown`): `mise upgrade --bump` and the tools-bump workflow pick the newest release older than it and never downgrade a pin. Go and rustup are exempt because their sources publish no release date. CI's own mise binary follows the same cooldown through `.github/actions/setup-mise`.
- `mise run pins:sync` — regenerate `environment/tools/go/go-tools.txt`, the Dockerfile ARG defaults, and `dotfiles/mise/go-tools.toml` from `mise.toml` (CI verifies sync via `pins:check`).
- `dotfiles/mise/go-tools.toml` is the global mise config for the Go toolchain used outside mise-managed repos (go, golangci-lint, and gopls for Claude Code's `gopls-lsp` plugin; per-repo Go versions come from `go.mod` via `GOTOOLCHAIN=auto`). `dotfiles-link` symlinks it into `~/.config/mise/conf.d/`; run `mise install` outside any repo after a bump to apply it.

## Parallel Work (git worktrees)

- Worktrees live outside the checkout: `~/workspace/.worktrees/<repo>/<name>/` (override the base with `WORKTREE_BASE`). Never create worktrees inside the repository.
- Claude Code: `claude --worktree [<name>]` and subagent `isolation: worktree` follow this layout automatically via the `WorktreeCreate` hook (`ai-agents/settings/claude/hooks/worktree-create.sh`). `<name>` is disposable — omit it to auto-generate one.
- The hook creates a placeholder branch named after `<name>`. Once the task is understood, rename it to a plain descriptive slug (no `wt/` or `agent/` prefix): `git branch -m <slug>`. Renaming works while checked out; the `commit-and-draft-pr` skill enforces this before push.
- Other CLIs / manual use: `git worktree add ~/workspace/.worktrees/<repo>/<name> -b <slug> origin/main`.
- Remove with `git worktree remove <path>`; git refuses dirty worktrees unless `--force` is given.
- mise: worktree checkouts contain their own `mise.toml`, which mise refuses until trusted. One-time setup per machine: `mise settings add trusted_config_paths "~/workspace/.worktrees"` (trusts every config under the worktree base — same trust you would grant per repo with `mise trust`).

## Coding Style

- Per-language conventions that a linter cannot check load on demand from path-scoped rules in `.claude/rules/` (and personal rules in `~/.claude/rules/`) when you touch matching files. Conventions a formatter/linter _can_ enforce are left to hooks rather than duplicated as rules.
- Comments: don't write them. Code carries the "what"; the "why" goes in commit messages, PRs, and `docs/plan/**`. Mechanical exceptions only (godoc on exported Go identifiers, linter directives, shebangs) — see `.claude/rules/code-comments.md`. This applies to code samples and diffs in issues and PRs too, not just to files you edit.
- Dockerfile/toolchain version constraints live in `.claude/rules/dockerfile-versions.md`; tool versions are pinned and updated via workflows or scripts, not manual edits. For Claude this is enforced by the `guard-version-pins.sh` PreToolUse hook.
- For sub-directory conventions, see each directory's `AGENTS.md`. (`scripts/ai-bridge/` also has a `CLAUDE.md` importing its `AGENTS.md` so the Go conventions auto-load for Claude.)

## Testing & Linting

- `mise run lint` runs every repo-wide linter (CI parity); `mise run verify:changed` maps changed files to the matching tests/linters. Run them from the repository root — markdownlint and friends resolve their config relative to cwd.
- In Claude this is automatic: `PostToolUse` hooks format on write, and the `lint-changed.sh` Stop hook reports what still fails, naming the tool.
- AI Bridge has Go unit tests: `mise run ai-bridge:test`.
- No repository-level test suite beyond per-directory checks.
- In Claude, the repo-local Stop hook `.claude/hooks/test-changed.sh` auto-runs `go test` for changed `scripts/<app>` apps (report-only, non-blocking; opt out with `TEST_CHANGED_DISABLE=1`).

## Commit & PR Guidelines

- Use short conventional prefixes: `feat:`, `fix:`, `refactor:`, `chore:`, `build(deps):`.
- Keep messages concise and action-focused (imperative mood).
- Note whether a container rebuild is required when changing tool versions.

## Platform

- macOS (arm64) + Docker. Adjust `environment/docker/nvim.dockerfile` for other platforms.
- Rebuild the image after changing tool versions or `environment/tools/node/package.json`.
