current_hostname := `hostname -s`
current_user := `whoami`
repo_name := read(justfile_directory() / "REPO_NAME")
nix_config := "NIX_CONFIG=\"extra-experimental-features = nix-command flakes pipe-operators\"" # setting this as merely a flag does not work; need the config to persist on child processes
host_key_path := env_var_or_default("HOST_KEY_PATH", "/etc/ssh/ssh_host_ed25519_key")
nix_query_param := "?submodules=1"

dir := justfile_directory()

# Default target — list all targets
[private]
default:
    @just --list

# Switch a NixOS config
[group("update")]
os-switch host=current_hostname:
    @echo "Running for host: {{host}}"
    {{nix_config}} \
    nixos-rebuild switch --sudo --flake {{dir}}{{nix_query_param}}#{{host}} --accept-flake-config

# Switch a Home Manager config (name: <user>@<host>, or <user> for generic users without a HOST file)
[group("update")]
hm-switch name=(current_user + "@" + current_hostname):
    @echo "Running for: {{name}}"
    {{nix_config}} \
    home-manager switch --flake {{dir}}{{nix_query_param}}#{{name}}

# Re-encrypt sops secrets with new age keys
[group("update")]
sops-rekey:
	nix-shell -p sops --run 'cd {{dir}}/secrets && find . -type f \( -name "*.yaml" -o -name "*.json" -o -name "*.env" \) -exec sops updatekeys {} \;'

# Update nvfetcher sources (nvfetcher.toml -> _sources/); pass e.g. `-f wavefox` to update only matching ones
[group("update")]
update-sources *args:
    cd {{dir}} && {{nix_config}} \
    nix shell --inputs-from {{dir}} nixpkgs#nvfetcher -c nvfetcher {{args}}

# Run nix command with experimental features enabled
[group("utility")]
nix +cmd:
    {{nix_config}} \
    nix {{cmd}}

# Build a NixOS config
[group("update")]
os-build host=current_hostname:
    @echo "Running for host: {{host}}"
    nix build {{dir}}{{nix_query_param}}#nixosConfigurations.{{host}}.config.system.build.toplevel --accept-flake-config

# Build a Home Manager config (name: <user>@<host>, or <user> for generic users without a HOST file)
[group("update")]
hm-build name=(current_user + "@" + current_hostname):
    @echo "Running for: {{name}}"
    {{nix_config}} \
    nix build {{dir}}{{nix_query_param}}#homeConfigurations.{{name}}.activationPackage --accept-flake-config
# Collect NixOS garbage
[group("utility")]
os-gc:
    sudo nix-collect-garbage -d

# Collect HM garbage
[group("utility")]
hm-gc:
    nix-collect-garbage -d

# Edit a sops secret (path relative to the repo) with this host's key, e.g. host secrets as a user
# (the root-only SSH host key is converted to an age key in memory, via sudo)
[group("update")]
sops-edit-as-host file:
    sudo -v
    cd {{dir}} && {{nix_config}} \
    nix develop {{dir}}{{nix_query_param}}#sops -c bash -c \
        'SOPS_AGE_KEY_CMD="sudo $(command -v ssh-to-age) -private-key -i {{host_key_path}}" sops edit {{file}} \
        || [ $? -eq 200 ]' # 200: file unchanged

# Initial targets
# Dont infer host/user when config has not been applied

# Format, partition, and mount disks
[group("initial")]
disko host:
    sudo {{nix_config}} \
    nix  run github:nix-community/disko/latest -- \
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
    nix-shell -p ssh-to-age --run 'cat /tmp/ssh_host_ed25519_key.pub | ssh-to-age'

# Generate hardware configuration
[group("initial")]
gen-hardware-config:
    mkdir -p {{dir}}/tmp
    sudo nixos-generate-config --no-filesystems --root /mnt --dir {{dir}}/tmp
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

    sudo {{nix_config}} \
    nixos-install --no-channel-copy --no-root-password \
        --flake "{{dir}}#{{host}}" \
        --root /mnt
    echo "NixOS installed. Please reboot."

# Switch current repository remote url (Only run after home-manager setup)
[group("initial")]
repo-switch-ssh:
    git --git-dir {{dir}}/.git remote set-url origin "git@gh_nix_config:allen-liaoo/{{repo_name}}.git"
# Note: See hm module ssh.nix for host name gh_nix_config
