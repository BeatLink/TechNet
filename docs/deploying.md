# Deploying

Every host is deployed by [X-Nix](../nix/5-modules/services/x-nix.nix) on Heimdall, never by hand:
no `nixos-rebuild`, `nixtool` or `switch-to-configuration` from a shell.

## How a change reaches the hosts

- Every deployment has `auto_switch` on, except Freya's: X-Nix builds and caches Freya, and switches it only when a
  person asks it to. For the others, once `origin/main` moves, X-Nix builds the closure in the TechNet cache
  and switches the host, usually within minutes. Landing on `main` is therefore deploying, and a generation
  deployed from a branch would be replaced by `main` within the hour.
- The cache builds on Heimdall only (`caches.technet.host`); Odin never builds. A Thor build that takes four
  minutes on Odin takes about twenty on Heimdall, and that is accepted.
- One unbuildable package anywhere in a closure blocks that host's switch.
- Heimdall builds one system at a time (X-Nix's default for `max_concurrent_builds`). Two at once ran its `nix-work`
  slice out of memory: systemd-oomd killed nix-daemon 22 times on 2026-12-25 and 26, ending both builds each time.
  A waiting build takes the free slot by its deployment's `build_priority`: Odin 40, Heimdall 30, Ragnarok 20,
  Thor 10, Freya 0. Thor's aarch64 builds run under QEMU and can take hours, so they wait behind every other host's.
- A watched input moves into the lock only once its repository's `nix-cache.yml` or `cross.yml` run for the new commit
  has passed (`wait_for_cache`), so hosts download its packages instead of building them. A failed run holds the
  input; X-Nix takes it anyway after 6 hours, or after 10 minutes when no such run appears.
- X-Nix can lag a merge by a few minutes; `refresh_flake` on `technet-config` makes it read the new revision.
- X-Nix's switch watchdog gives up after 240 s (`activation_timeout`), but the switch keeps running and usually
  completes, and on Odin build time counts against the limit. Read `get_deployment` or the host's
  `/run/current-system` before treating it as failed; it is usually "switched late".
- X-Nix evaluates `github:BeatLink/TechNet` per host, so a commit landing mid-deploy can split the fleet across
  revisions. To check what a host runs, compare against the deployed drv's `outputs.out.path`, not a fresh
  `nix eval`, which may include later commits.

## Driving X-Nix from a session

These steps use the tools of X-Nix's `x-nix` MCP server. No agent on Odin has it
([odin](odin.md#mcp-servers)), so a session there asks the owner to do them in X-Nix. The server takes an admin
token, so a switch, rollback or reboot asked for through it happens for real.

- The flake is `technet-config`; the deployments are `freya`, `heimdall`, `odin`, `ragnarok` and `thor`.
- `freya` is switched only on request. A fleet run that a person starts over every host, or over `@arm`, includes it,
  whatever its `auto_switch` says; leave it out of the run to hold it back.
- `run_deployment_action` takes `dry-activate`, `switch` or `boot` and answers with a job id at once. Follow it
  with `get_job`. Check the deployment's `running_job` first and never start a second action on it: with
  `auto_switch` on, a drift switch may already be running, and a second action ends the one waiting.
- A switch can run from the deployment's last evaluated revision rather than the head `refresh_flake` just
  reported; on 2026-11-25 an Odin switch ran one merge behind that way. Read the `rev=` in the job's command, and
  if it is older than the merge, wait until `list_deployments` shows `evaluation.flake_revision` at the merge and
  switch again. Then check the change is on the host.
- Never evaluate or build `nixosConfigurations` on Odin, `--dry-run` included. CI evaluates and X-Nix builds; to
  see what a change would build, ask X-Nix (`diff_deployment`, `get_closure`). An emulated build of Thor on Odin
  froze the laptop within minutes on 2026-11-29 and forced a reboot. An app's own flake packages are fine to
  build there.
- A fix to X-Nix itself cannot be deployed through X-Nix, which would run the old code. Land the bump, run
  `refresh_flake`, stop X-Nix's queued build so its switch cannot collide, then switch by hand as below.
- A switch by hand is for when X-Nix itself is the problem, and only on the user's explicit order:
  `ssh <host> 'sudo -n nixos-rebuild switch --flake github:BeatLink/TechNet#<Host> --refresh'`. First check no
  X-Nix switch is running (`pgrep -af switch-to-configuration`) and whether its last one already landed.

## Before landing

- Make sure nothing a switch would stop or remove is mid-run: backups, checks, long jobs. A switch once removed
  borgmatic in the middle of an upload.
- A change that restarts the user's desktop apps on Odin needs the user's go-ahead before the merge.
- Review a risky change with a `dry-activate` through X-Nix's `run_deployment_action`, and read the "would stop"
  list. If it unmounts a live filesystem (removing `tmp.mount` did, and hung Thor), deploy it to boot and reboot.
- `git add` new files before building: a flake only sees tracked files.
- Merge `main` into a PR branch rather than rebasing it. A rebase takes the branch's `flake.lock` whole and silently
  reverts every input bump that landed meanwhile. After any rebase that touched the lock, compare it with
  `git log main -- flake.nix flake.lock`.
- Never pipe a build, copy or flash whose exit status matters through `tail` or `head`: the pipeline reports the
  pager's status.

## After a switch

A switch exits 0 in all of these cases:

- **New user units** are written but not started in the running session. Check `systemctl --user is-active`.
- **Group changes** do not reach a running service. Compare `Groups:` in `/proc/<MainPID>/status` with `id`, and
  restart the unit.
- **A new `home.persistence` directory** mounts after Home Manager has written into it, hiding those files. Restart
  `home-manager-beatlink.service` and any new user service writing there.
- **Re-pointing a persisted `/etc/<dir>`** mounts the new, empty backing directory over the `environment.etc` files
  just installed. Pre-seed them from `/etc/static/<dir>/` with the module's owner and mode, or reinstall them right
  after and restart the service.
- **NetworkManager profiles** come from `NetworkManager-ensure-profiles`, a oneshot the switch neither stops nor
  starts. Start it by hand, then check `journalctl -u NetworkManager | grep keyfile:` is empty.
- **Secrets**: grep the switch log for `failed to decrypt` (see [conventions](conventions.md#secrets)).
- **Pi-hole lists**: check `pihole -q <domain>` names the new list.

systemd keeps no timestamps or `Result` for an inactive oneshot across a switch, so date runs such as `nix-gc`
from the journal (`journalctl -u nix-gc -o short-unix -g 'store paths deleted' -n 1`), not `systemctl show`.

## CI

[`ci.yml`](../.github/workflows/ci.yml) only evaluates: for every host in `nixosConfigurations` it computes the
system's derivation, the sanity check `nixos-rebuild` runs before a build or switch, and builds nothing. Building
is X-Nix's job on Heimdall, so a change that evaluates but fails to build shows up in X-Nix, not in CI. Its first
job reads the flake's `checks` output to fill the matrix, so a new host joins with no workflow edit.

- `main` is protected by the `main` ruleset: nothing lands except through a pull request whose `flake-evaluates`
  check passed on a branch up to date with `main` (`gh pr update-branch` after another merge), and no one, admins
  included, can skip it. X-Nix lands its lock updates the same way (`land_update = "pull_request"`): it pushes them
  to `x-nix/flake-update`, opens a pull request as the `x-nix-technet` GitHub App, and sets it to squash-merge once
  CI passes (`merge_pull_request = "squash"`).

- A job stops after 30 minutes, and a hung one is re-run with "Re-run failed jobs".
- Freya (armv7l) is evaluated on an x86_64 runner, since Heimdall cross-builds it from x86_64.
- Thor is evaluated on an arm64 runner, because [`gnss.nix`](../nix/4-platforms/devices/pinephone/gnss.nix) reads a file out
  of an aarch64 source at evaluation time.
- Odin's check stubs Packet Tracer (`ciModules` in `flake.nix`), since its installer is added by hand.

## Cross-architecture builds

Odin and Heimdall can both build aarch64 under binfmt emulation, but hosts are built on Heimdall only
([above](#driving-x-nix-from-a-session)). qemu-user cannot emulate user namespaces, so a check phase
that runs `bwrap` fails whatever the sandbox setting; turn the check off (as in
[`calls.nix`](../nix/5-modules/mobile/calls.nix)). Emulation also cannot run foreign tools that talk to the host
kernel, such as `zpool`; see [installing](installing.md#disko-for-an-aarch64-host).
