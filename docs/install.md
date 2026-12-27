## NixOS Install
Assuming that the host machine is booted with NixOS minimal ISO, and an admin machine with access to this repository and can edit secrets is accompanying the host. Essentially, what is needed to bootstrap a host is (a) a local copy of this repository with host-specific configs, and (b) host ssh keys, which are used to decrypt secrets.
#### Setup
0. (admin) Setup configs by creating `/host/<hostname>/{disko,configuration,default}.nix` (the directory alone makes it a flake output).
   Set `nixpkgs.hostPlatform` (normally in `hardware-configuration.nix`), and declare the host's account(s) with `aln.users.<username>`.
   For each user, create `home/<username>/` with a `HOST` file containing `<hostname>`. `git add` all new files, since the flake only sees tracked files.
1. Boot host with NixOS minimal ISO
2. Gain SSH access to host from admin machine  
    a. (host) Check ip with `ip a`  
    b. (host) Set password on host with `passwd`  
    c. SSH in: `ssh nixos@<ip>`
3. (host) Setup temporary git repository
```sh
git clone --recurse-submodules https://github.com/allen-liaoo/nix-config.git
cd nix-config
nix-shell -p just
# or: nix --extra-experimental-features "nix-command flakes" shell -f .tack nixpkgs.legacyPackages.x86_64-linux.just
```

#### Partition disks
4. Partition disks (might need to `lsblk` first and tweak `disko.nix`)
```
just disko <hostname>
```
If using LUKS, need to set LUKS password.
#### Obtain ssh host key and hardware-configuration
5. (host) Generate host ssh key that will be used to boot (by sops nix). This will print an age key. Copy it.
```
just gen-install-host-key <hostname>
```
6. Generate hardware configuration on host
```
just gen-hardware-config
```
7. (admin) Update the secrets so they are decryptable by the host key generated

a. Edit `.sops.yaml` by adding the host and its age key.  
b. Add secrets for the host and its user. Include user age key and password.

To generate an age key and its public key, respectively (i.e. for a user):
```
age-keygen -o ~/tmp_key.txt

```
To create a new secret file:
```sh
# Enter dev shell which installs sops
just dev 
sops secrets/<path/to/secret/file>
```
   c. Update secret encryption and push changes
```sh
just sops-rekey
```
8. Copy hardware configuration to admin
9. Push on admin, and pull on host

#### Install
10. Install and reboot. Note that if using impermanence, second param shoud be true.
```sh
just os-install <hostname> <impermanent>
sudo reboot now
```

## Home Manger Install
### On NixOS
After installing NixOS and rebooting, the users with passwords should be created. We just need to install their home manager modules.
1. Clone repository
2. Switch home manager (builds `homeConfigurations.<user>@<hostname>`)
```sh
just hm-switch
```
3. Switch repository to ssh (ssh keys to push to repo should automatically be detected)
```sh
just repo-switch-ssh
```

### Non-NixOS
> NOT TESTED
0. (admin) Use a generic user: `home/<username>/` *without* a `HOST` file, so its config is just `homeConfigurations.<username>` (`x86_64-linux`)
1. Clone repository
2. Drop age (private) key in `~/.config/sops/age/key.txt`
3. Switch home manager: `just hm-switch <username>`
4. Switch repository to ssh

#### xremap
Need to have sudo priviledge, or user is in `input` group, uinput kernel module is loaded, and `input` group has `uaccess`
```sh
sudo gpasswd -a YOUR_USER input
echo 'KERNEL=="uinput", GROUP="input", TAG+="uaccess", MODE:="0660", OPTIONS+="static_node=uinput"' | sudo tee /etc/udev/rules.d/99-input.rules
```
Otherwise there is no way to use it.
