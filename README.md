# assembly-teams

The home of `asgo` and `asco`, the launchers of the G.Music Assembly's five
teams (A1 to A5).

- `asgo <team> <session> ["first message"]` opens a tmux session with a Claude
  Code agent of that team, open to Remote Control, and pastes the first message
  once the agent is ready.
- `asco <team> <short-name> ["first message"]` opens a Codex thread in the
  local Codex app-server daemon, so it shows in the ChatGPT app. Its title is
  `<team>X-<short-name>`.
- Both record each new session or thread in `~/.miadi/session-registry.jsonl`
  and send one email about it (`asgo-notify`). A watcher (`asgo-watch`, a
  systemd user timer) catches team sessions started some other way.

The help printed by `asgo` and `asco` is in French.

## Built beside mct, with William's work

`asgo` stands on **mct**, William's team launcher for the Miadi factory. mct
is the `mct` command of the npm package
[`@miadi/chronicle-tui`](https://www.npmjs.com/package/@miadi/chronicle-tui),
built from the folder `packages/chronicle-tui` of
[github.com/jgwill/Miadi](https://github.com/jgwill/Miadi). `asgo` follows the
pattern of its `mctgo` wrapper and calls `mct new` for every Claude seat.

This repo is not a fork of mct. It consumes the published package at an exact
version and never copies or patches its code. What is specific to the Assembly
lives here, beside mct:

| layer | owner | in this repo |
|---|---|---|
| mct (`@miadi/chronicle-tui`) | William, jgwill/Miadi | `package.json` pins the tested version, nothing else |
| the Assembly layer | Gerico1007 | the A-team table, `asgo`, `asco`, `asco-launch` (Codex, which mct does not do), `asgo-notify`, `asgo-watch` |

Ideas from this layer that would help every mct user are offered upstream as
issues, once they have run here.

## Layout

```
shell/asgo.sh          asgo() and asco(), sourced from ~/.bashrc
bin/asco-launch        Codex app-server client (WebSocket JSON-RPC over the daemon's unix socket)
bin/asgo-notify        registry line + email, fail-silent
bin/asgo-watch         registers team sessions and Codex threads started outside asgo
systemd/               asgo-watch.service and asgo-watch.timer (every minute)
teams/teams.json       the team table mct reads (MIADI_TEAMS_FILE)
config.example         the local config template
package.json           mct, pinned to the tested version
TESTED.md              the versions this was tested on
```

## Configuration

Personal values never go in the repo. Copy the template and fill it in:

```bash
mkdir -p ~/.config/assembly
cp config.example ~/.config/assembly/config
chmod 600 ~/.config/assembly/config
```

| key | used by | meaning |
|---|---|---|
| `ASSEMBLY_NOTIFY_TO` | `asgo-notify` | the address that receives one email per new session or thread. Empty: the payload waits in `~/.miadi/asgo-outbox.jsonl` |
| `ASSEMBLY_HOST_LABEL` | `asgo-notify` | the host name in each registry line and email. Empty: the hostname |

`ASSEMBLY_TEAMS_CONFIG` names another file. Mail goes through msmtp
(`~/.msmtprc`, not part of this repo).

## The pinned mct

`package.json` names one exact version of `@miadi/chronicle-tui`, and
`package-lock.json` holds the tested tree. `npm ci` installs it in
`node_modules/`. An upgrade is a deliberate change: new version on a branch,
the tests, one live test session, the result written in `TESTED.md`, then the
merge.

## Status

This is step S1 of the plan: today's working files, imported with personal
values moved to the config.

- `shell/asgo.sh` still calls the `mct` found on `PATH`. The switch to the
  pinned copy comes with the install step.
- `teams/teams.json` writes folders as `~/…`. mct compares folders as absolute
  paths, so the install step will write a copy with the home folder expanded to
  `~/.config/assembly/teams.json`. Until then that file is kept by hand.
- There is no install script yet.

## Requirements

bash, tmux, Node 22 or later, Python 3, Claude Code (`claude --agent <name>`
with the team agents in `~/.claude/agents/`), the Codex CLI with its
app-server daemon for `asco`, and msmtp for the email.
