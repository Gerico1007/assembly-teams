# Tested versions

The versions `asgo` and `asco` were last tested on. An upgrade of any of them
adds a dated entry below, with the test session that proved it.

| dependency | version | how it is held |
|---|---|---|
| mct, `@miadi/chronicle-tui` | 0.28.0 (published 2026-11-25) | exact in `package.json`, tree in `package-lock.json` |
| Codex CLI and its app-server daemon | codex-cli 0.172.0 | not pinned: the Codex installer selects its release itself |
| Node | v24.15.0 | system |
| Python | 3.13.5 | system |
| tmux | 3.7c | system |
| msmtp | 1.8.24 | system |

## 2026-11-29, step S1

- Pinned mct: `node_modules/.bin/mct new A1 pin-probe … --remote -d --dry-run --json` answered `ready`, with the same agent launch as the global mct 0.28.0.
- `asgo-notify` reading the config: with the real config, the test session `asgo-config-test-2611291340` was registered and its email sent through msmtp, outbox empty. With no config (`ASSEMBLY_TEAMS_CONFIG` pointing at a missing file, isolated `HOME`), the payload was registered and queued in the outbox, exit 0.
- `asco-launch --list-threads` answered on codex-cli 0.172.0 (read-only).
