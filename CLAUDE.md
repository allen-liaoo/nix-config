# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A single flake providing multi-host NixOS configs and multi-user Home-Manager configs. Flake outputs are
generated from the `host/` and `home/` directory layout, and shared modules are always imported but opt-in
via `aln.*` options (see Architecture below) rather than imperatively imported per host/user.

**This repo must live at `~/nix-config`** on any machine using the Home-Manager modules — out-of-store
symlinks (dotfiles) are resolved relative to that fixed path (see `lib/path.nix`).

## Commands

All common operations go through `just` (see `justfile`). Run `just` with no args to list targets.

```sh
# Apply configs (defaults: host=$(hostname -s), name=$(whoami)@$(hostname -s))
just os-switch [host]        # nh os switch
just hm-switch [name]        # nh home switch; name is <user>@<host>, or <user> for generic users

# Build without applying (useful to verify a change compiles)
just os-build [host]
just hm-build [name]

# Garbage collection
just os-gc
just hm-gc

# Secrets (sops-nix)
just sops-rekey              # re-encrypt all secrets after adding/removing an age key

# Arbitrary nix command with this repo's experimental features enabled
just nix <cmd>
```

Flake-wide check (same as CI, see `.github/workflows/flake-check.yml`):

```sh
nix --extra-experimental-features "nix-command flakes pipe-operators" flake check --all-systems
```

There is no separate lint/test suite beyond `nix flake check`; correctness is largely enforced by the
NixOS/Home-Manager module system's own type/option evaluation, so a `just os-build`/`hm-build` for the
affected host/user is the practical way to "test" a change.

Dev shells (nixvim/nixd wired to a specific host or user config) are available per host/user, e.g.:

```sh
nix develop .#dev-theseus            # NixOS host shell
nix develop .#dev-allenl@theseus     # Home-Manager user@host shell (dev-<user> for generic users)
nix develop .#sops                   # age/sops/ssh-to-age tools
```

The flake reads only git-tracked files when used as `.` / via `just` (`?submodules=1`): new files
(e.g. a `host/<h>/default.nix` or `home/<u>/HOST`) must be `git add`ed before they take effect.

Initial machine bootstrap (disko partitioning, host key generation, install) is documented in
`docs/install.md`; VM setup for local testing/building in `docs/vm_setup.md`.

## Architecture

### Outputs generated from the directory layout

There is no central registry of hosts/users; `flake.nix` derives everything from directories
(excluding `_`-prefixed and hidden ones):

- `nixosConfigurations.<h>` for every `host/<h>/`. The platform comes from the host's own
  `nixpkgs.hostPlatform` (set in `hardware-configuration.nix` or `configuration.nix`), not from the flake.
- `homeConfigurations` for every `home/<u>/`:
  - If `home/<u>/HOST` exists (plain text, a NixOS host name), the config is `<u>@<host>`, takes that host's
    platform, and asserts that the host declares the account in `aln.users.<u>` (a missing host throws).
  - Otherwise the user is generic (meant for non-NixOS machines) and the config is `<u>` on `x86_64-linux`.
  - `home.username` is set from the directory name.
- `devShells` (`shell.nix`) mirror both: `dev-<h>`, and `dev-<name>` per Home-Manager config.

Adding a host means creating `host/<h>/`; adding a user means creating `home/<u>/` (plus `HOST` and an
`aln.users.<u>` entry on that host), never editing `flake.nix`. There is no `ctx`/`inventory` special arg.

### Opt-in modules

Modules under `host/_modules/` and `home/_modules/` do **not** get conditionally imported by hosts/users.
Instead, `alnLib.importRecursive` (`lib/path.nix`) unconditionally imports every `.nix` file (and
subdirectory) under `_modules` that doesn't start with `_`, and each module stays inert behind
`lib.mkIf` on an `aln.<feature>.enable` option (or similar) that defaults to off. Hosts and users opt in
from their own directory, e.g. `host/theseus/default.nix`:

```nix
aln.de.enable = true;
aln.io.enable = true;
```

Downstream modules (e.g. `host/_modules/io/*.nix`) then gate their own config on `config.aln.io.enable`.
When adding a new module, follow this pattern: declare an `aln.*` option with an off default and gate on it,
rather than adding conditional imports elsewhere. Some modules derive enablement from other declared
config instead, e.g. i2c/uinput turn on when an `aln.users` account is in the `i2c`/`uinput` group
(`aln.userGroups`).

Files/dirs prefixed with `_` (e.g. `_stylix.nix`, `de/dms/_widget.nix`) are excluded from
`importRecursive` — used for shared helpers that shouldn't be auto-loaded as standalone modules, or for
work-in-progress/disabled files.

### Users (`host/_modules/users.nix`)

Accounts managed by this repo are declared per host as `aln.users.<name>` (same type as `users.users`),
not directly in `users.users`. Definitions are forwarded to `users.users` with their priorities intact, but
`config.aln.users` is evaluated only from those definitions — so `aln.userGroups` (primary + extra groups,
used to create `users.groups` and to enable i2c/uinput) never reads third-party `users.users` entries.
Reading groups from `users.users` directly causes infinite recursion (e.g. a module setting a user's
`extraGroups` from `config.users.groups`). Other per-account wiring keys off `users.users`:
`hashedPasswordFile` defaults to the `passwd_<name>` sops secret, sops decrypts secrets for any account with
`secrets/user/<name>/for_hosts.yaml`, and impermanent hosts persist every created home under `/home/`.

### Directory layout

```
host/_modules/   - opt-in NixOS modules (imported by every host)
host/<hostname>/ - per-host config (default.nix: aln.* toggles and aln.users; configuration.nix, disko.nix,
                   hardware-configuration.nix, network.nix)
home/_modules/   - opt-in Home-Manager modules (imported for every user)
home/<username>/ - per-user config (default.nix: aln.* toggles; optional HOST file)
lib/             - importRecursive, out-of-store path helpers
secrets/         - sops-nix encrypted secrets, split under host/ and user/
scripts/         - standalone imperative scripts unrelated to nix modules
docs/            - install/VM-setup/imperative-post-install notes
```

### Secrets (sops-nix)

Each host has an SSH host key generated on install; sops-nix derives an age key from it at boot to
decrypt host secrets. For each account on a NixOS host that has `secrets/user/<name>/for_hosts.yaml`
(see `host/_modules/sops.nix`), the host also decrypts that user's password and
their personal age key into `~/.config/sops/age/key.txt`, which the user's Home-Manager sops config then
uses to decrypt user secrets. `.sops.yaml` creation rules are order-sensitive (first regex match wins) —
check existing rules there before adding a new secret path. After adding/removing an age key, run
`just sops-rekey`.

### Notable conventions

- `config.aln.pkgs.{unstable,nur,aln}` (read-only options from `configModule` in `flake.nix`) sit alongside
  the default `pkgs` (nixpkgs pinned to the `nixpkgs` input) — reach for these when a package is only in
  unstable/NUR/the author's own `alnpkgs` flake. `config.aln.lib` likewise holds the repo's lib (`lib/`),
  and `config.aln.sources` the tack pins (`.tack/pins.toml`): flake outputs for the `nixexpr` group, store paths for
  the `raw` group, and each pin's lock metadata (tag, version, rev, ...) in `config.aln.sources._meta.<name>`.
  There are no `specialArgs`/`extraSpecialArgs`.
- These are options, so they can't be used in `imports` (infinite recursion). Third-party modules
  (sops-nix, impermanence, disko, vicinae, xremap, dms, ...) are instead imported for every host/user in
  `flake.nix` and stay inert until enabled; host-specific ones (nixos-hardware, nixflix) are added per host
  there too.
- The Firefox-based-browser modules (`home/_modules/app/browser/firefox/`) are designed to be merged into
  any Firefox-based browser's HM options (`programs.firefox`, `programs.librewolf`, `programs.glide`,
  etc.), not just `programs.firefox` — see README for details.
- Network topology (LANs and their wifi, each host's LAN address, domains and wifi networks, the WireGuard
  network) lives only in
  `topology/config.nix`, as plain data. NixOS and Home-Manager modules alike read it through the read-only
  `config.aln.topology` (declared in `topology/options.nix`, set and checked in `topology/default.nix`, imported
  by `configModule`; `aln.topology.self` is the entry of the config's host, null for generic users) and derive
  everything else from it, rather than hardcoding addresses or importing the file directly.
- `barrybenson`'s self-hosted media stack is managed by nixflix (`host/barrybenson/services/`), which
  creates the service users, the `media` group, and state/media dirs.
