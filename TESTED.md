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

## 2026-11-29, sugi-notify

- `tests/test_sugi_notify.sh`: 13 checks pass (three types accepted, unknown type, release without version, non-http link, bad project name, long summary, six links and missing summary refused, no config kept in the outbox, subject and strict keys).
- First real send: `sugi-notify --type done --project assembly-teams --version 094ea06 …`, subject `[notify] done — assembly-teams 094ea06`. msmtp: `smtpstatus=250`, `exitcode=EX_OK`, sender and recipient taken from `~/.msmtprc` and the local config.

## 2026-11-29, the sugi-notify skill and the instruction field

- `tests/test_sugi_notify.sh`: 15 checks pass, two of them new (an instruction accepted, an instruction over 500 characters refused), and the strict keys now end with `instruction`, `null` when absent.
- Skill seen by Claude: an agent with a `tools:` list sees `sugi-notify` only when `Skill` is in that list (headless probe on Claude Haiku, with and without it). The `skills:` field in an agent definition did not make it visible. After adding `Skill`, the real `synth` agent answered YES.
- Skill seen by Codex: the app-server's `skills/list` returns `sugi-notify`, scope `user`, enabled, from the link in `~/.codex/skills`.
- Real send at 14:06:48: `[notify] done — assembly-teams 0995e9d`, with an instruction asking Sugi to confirm receipt. msmtp: `smtpstatus=250`, `exitcode=EX_OK`.
