current_hostname := `hostname -s`
current_user := `whoami`
repo_name := read(justfile_directory() / "REPO_NAME")
nix_config := "NIX_CONFIG=\"extra-experimental-features = nix-command flakes pipe-operators\"" # setting this as merely a flag does not work; need the config to persist on child processes
host_key_path := env_var_or_default("HOST_KEY_PATH", "/etc/ssh/ssh_host_ed25519_key")
nix_query_param := "?submodules=1"

dir := justfile_directory()
flake := dir + nix_query_param
# Tools come from the tack pins (.tack, read with -f: the flake's own inputs are empty stubs), not
# PATH/channels/registry, so recipes work the same during bootstrap
system := arch() + "-" + if os() == "macos" { "darwin" } else { os() }
# attr path of the pinned nixpkgs' packages, e.g. `{{pkgs}}.foo`
pkgs := "nixpkgs.legacyPackages." + system
# `{{pinned_shell}} {{pkgs}}.foo -c cmd`: run cmd with foo on PATH
pinned_shell := nix_config + " nix shell -f " + dir + "/.tack"
# `"$({{pinned_path}} {{pkgs}}.foo)/bin/foo"`: store path of foo, e.g. to run it with sudo (as root would not see nix shell's PATH)
pinned_path := nix_config + " nix build --no-link --print-out-paths -f " + dir + "/.tack"
nh := pinned_shell + " " + pkgs + ".nh -c nh"

# Default target — list all targets
[private]
default:
    @just --list

# Switch a NixOS config; extra flags go to nh, e.g. `just os-switch --dry` or `just os-switch theseus --ask`
[group("update")]
os-switch host=current_hostname *args:
    {{nh}} os switch {{flake}} -H {{ if host =~ "^-" { current_hostname } else { host } }} --accept-flake-config {{ if host =~ "^-" { host } else { "" } }} {{args}}

# Switch a Home Manager config (name: <user>@<host>, or <user> for generic users without a HOST file)
[group("update")]
hm-switch name=(current_user + "@" + current_hostname) *args:
    {{nh}} home switch {{flake}} -c {{ if name =~ "^-" { current_user + "@" + current_hostname } else { name } }} {{ if name =~ "^-" { name } else { "" } }} {{args}}

# Re-encrypt sops secrets with new age keys
[group("update")]
sops-rekey:
    cd {{dir}}/secrets && {{pinned_shell}} {{pkgs}}.sops -c \
    find . -type f \( -name "*.yaml" -o -name "*.json" -o -name "*.env" \) -exec sops updatekeys {} \;

# Run nix command with experimental features enabled
[group("utility")]
nix +cmd:
    {{nix_config}} \
    nix {{cmd}}

# Build a NixOS config
[group("update")]
os-build host=current_hostname *args:
    {{nh}} os build {{flake}} -H {{ if host =~ "^-" { current_hostname } else { host } }} --accept-flake-config -o result {{ if host =~ "^-" { host } else { "" } }} {{args}}

# Build a Home Manager config (name: <user>@<host>, or <user> for generic users without a HOST file)
[group("update")]
hm-build name=(current_user + "@" + current_hostname) *args:
    {{nh}} home build {{flake}} -c {{ if name =~ "^-" { current_user + "@" + current_hostname } else { name } }} --accept-flake-config {{ if name =~ "^-" { name } else { "" } }} {{args}}

# Roll back NixOS to the previous generation, or to generation `gen` (`nh os info`); extra args go to nh, e.g. --dry
[group("update")]
os-rollback gen="" *args:
    {{nh}} os rollback {{ if gen =~ "^-" { gen } else if gen != "" { "--to " + gen } else { "" } }} {{args}}

# Roll back Home Manager to the previous generation, or to generation `gen` (see `home-manager generations`)
[group("update")]
hm-rollback gen="":
    #!/usr/bin/env bash
    set -euo pipefail
    # home-manager's own profile location: $XDG_STATE_HOME/nix/profiles if present, else per-user
    profile="${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles/home-manager"
    [ -e "$profile" ] || profile="/nix/var/nix/profiles/per-user/$USER/home-manager"
    if [ -z "{{gen}}" ]; then
        nix-env --profile "$profile" --rollback
    else
        nix-env --profile "$profile" --switch-generation {{gen}}
    fi
    "$profile/activate" --driver-version 1

# Collect garbage: delete old generations of all profiles (system and users), then gc the store
[group("utility")]
os-gc:
    {{nh}} clean all --no-gcroots

# Collect garbage: delete old generations of the current user's profiles, then gc the store
[group("utility")]
hm-gc:
    {{nh}} clean user

gc-all:
    {{nh}} clean all

# Edit a sops secret (path relative to the repo) with this host's key, e.g. host secrets as a user
# (the root-only SSH host key is converted to an age key in memory, via sudo)
[group("update")]
sops-edit-as-host file:
    sudo -v
    cd {{dir}} && {{nix_config}} \
    nix develop {{dir}}{{nix_query_param}} -c bash -c \
        'SOPS_AGE_KEY_CMD="sudo $(command -v ssh-to-age) -private-key -i {{host_key_path}}" sops edit {{file}} \
        || [ $? -eq 200 ]' # 200: file unchanged

# Initial targets
# Dont infer host/user when config has not been applied

# Format, partition, and mount disks
[group("initial")]
disko host:
    sudo {{nix_config}} "$({{pinned_path}} disko.packages.{{system}}.disko)/bin/disko" \
        --mode destroy,format,mount \
        --flake "{{dir}}#{{host}}"
    @lsblk

# Generate SSH host key, install them, and print host age key (for secrets encryption)
[group("initial")]
gen-install-host-key host:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Generating SSH host key..."
    ssh-keygen -t ed25519 -f /tmp/ssh_host_ed25519_key -N "" -C "" -q

    echo "Installing key to /mnt/etc/ssh..."
    sudo mkdir -p /mnt/etc/ssh
    sudo install -m 600 /tmp/ssh_host_ed25519_key     /mnt/{{host_key_path}}
    sudo install -m 644 /tmp/ssh_host_ed25519_key.pub /mnt/{{host_key_path}}.pub

    echo "\nAge public key (add to .sops.yaml in machine with sops admin key):"
    {{pinned_shell}} {{pkgs}}.ssh-to-age -c ssh-to-age < /tmp/ssh_host_ed25519_key.pub

# Generate hardware configuration
[group("initial")]
gen-hardware-config:
    mkdir -p {{dir}}/tmp
    sudo "$({{pinned_path}} {{pkgs}}.nixos-install-tools)/bin/nixos-generate-config" --no-filesystems --root /mnt --dir {{dir}}/tmp
    @echo "Hardware configuration generated at {{dir}}/tmp/hardware-configuration.nix. Copy it to remote, commit, and push to apply it to the flake."

# Install NixOS using the specified hostname (if impermanent=true, copy ssh key to /persist)
[group("initial")]
os-install host impermanent:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ "{{impermanent}}" = "true" ]; then
        echo "Installing key to /mnt/persist/etc/ssh..."
        sudo mkdir -p /mnt/persist/etc/ssh
        sudo install -m 600 /tmp/ssh_host_ed25519_key     /mnt/persist/{{host_key_path}}
        sudo install -m 644 /tmp/ssh_host_ed25519_key.pub /mnt/persist/{{host_key_path}}.pub
    fi

    sudo {{nix_config}} "$({{pinned_path}} {{pkgs}}.nixos-install-tools)/bin/nixos-install" \
        --no-channel-copy --no-root-password \
        --flake "{{dir}}#{{host}}" \
        --root /mnt
    echo "NixOS installed. Please reboot."

# Switch current repository remote url (Only run after home-manager setup)
[group("initial")]
repo-switch-ssh:
    git --git-dir {{dir}}/.git remote set-url origin "git@gh_nix_config:allen-liaoo/{{repo_name}}.git"
# Note: See hm module ssh.nix for host name gh_nix_config
