# eury: from the checkout to the published package

Written 2026-12-24 by 🌳 Salix (A2), from what was checked on eury that day.

## Where eury is

- `~/.bashrc` lines 197-198 source `~/salix/repos/assembly-teams/shell/asgo.sh`: the checkout, on branch
  `1-ashe-manifest-foundation`, 19 commits behind `main`, with uncommitted agent templates.
- `~/.local/bin/` links `asgo-notify`, `asgo-watch`, `asco-launch`, `email-notify`, `sugi-notify`,
  `assembly-manifest`, `assembly-launch` and `asgo-hermes-mcp` into that checkout. `asgo-trace` is missing.
- `asgo-watch.timer` runs `~/.local/bin/asgo-watch` every minute, so it follows the link.
- `mct` on the path is the global `@miadi/chronicle-tui` 0.28.1, the version the package pins.
- `questions-reponses` is installed by its own `installer.sh` into `~/.local/lib/questions-reponses`. The
  package does not carry it, and this migration does not touch it.
- Nothing else on the account names the checkout's path.

## Where it goes

`@gmusicassembly/asgo` 0.1.1 from npm, installed globally, so a problem found on eury is a problem of a
published version that anyone can install.

## Steps, once 0.1.1 is published

```bash
npm install -g @gmusicassembly/asgo@0.1.1
P=$(npm root -g)/@gmusicassembly/asgo
assembly-install --dry-run        # read it: 8 links move, asgo-trace is added, the table and the words are kept
assembly-install                  # each replaced link is kept as <name>.bak-<yymmddHHMM>
```

Then in `~/.bashrc`, the line that sources the checkout's `shell/asgo.sh` sources `$P/shell/asgo.sh` instead
(`assembly-install` never edits `~/.bashrc`). In a new shell:

```bash
type asgo | head -3               # the function, from the package's asgo.sh
readlink -f ~/.local/bin/email-notify ~/.local/bin/asgo-watch   # under $P/bin
"$P/bin/asgo-agents" check        # same for the six, jamai with jamai_stems
asgo A2 essai-migration --dry-run # a plan, exit 0, no session
email-notify --help >/dev/null && echo email-notify ok
systemctl --user start asgo-watch.service; journalctl --user -u asgo-watch.service -n 5
```

The next launch of each team renders its agent from the package. A running seat keeps the agent it was
started with.

## Back to the checkout

Put the `~/.bashrc` line back, and move each `~/.local/bin/<name>.bak-<stamp>` over its link. The checkout is
left as it is, so nothing else has to change.

## After the switch

- The kit's `miadi-assembly` package (jgwill/miadi-orchestration-kit#261) pins `@gmusicassembly/asgo@0.1.0`.
  It moves to 0.1.1 once 0.1.1 is on npm.
- The checkout's uncommitted templates are on `main` or in 0.1.1. They can be dropped once the switch is
  checked.
