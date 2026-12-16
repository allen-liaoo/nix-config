# Nix-Config
My NixOS, Home-Manager, and Wrapper Module Configs

![cover](assets/cover.png)

## Features
**Standalone** home-manager modules (*: wrapper modules).
| Feature | Component |
|---|---|
| Shell | [Fish](https://fishshell.com)\*, [Starship](https://starship.rs)\* |
| Editor | [Neovim](https://neovim.io) [(nvimx)](https://github.com/allen-liaoo/nvimx) |
| WM | [Niri](https://niri-wm.github.io/niri/) [⌃](/home/_modules/de/niri) |
| Desktop Shell | [Dux Modular Shell](https://duxlabs.dev/) [⌃](/home/_modules/de/dms) |
| Theming | [Matugen](https://iniox.github.io/#matugen) [⌃](/home/_modules/de/matugen.nix) |
| Terminal | [Kitty](https://sw.kovidgoyal.net/kitty/) [⌃](/home/_modules/app/kitty.nix), [tmux](https://tmux.app/)\* |
| Launcher | [Vicinae](https://www.vicinae.com/) [⌃](/home/_modules/app/vicinae.nix) |
| Browser | [Firefox](https://www.firefox.com) [⌃](#firefox-based-browsers) |
| File Manager | [Coil.nvim](https://github.com/allen-liaoo/coil.nvim)\* |
| PDF Viewer | [Sioyek](https://sioyek.info/) [⌃](/home/_modules/app/sioyek.nix) |
| Video Player | [mpv](https://mpv.io/) [⌃](/home/_modules/app/mpv.nix) |


**Portable Shell and its Utilities**, configured via [nix-wrapper-modules](https://nix-community.github.io/nix-wrapper-modules/) [⌃](wrappers/).

**Self-Hosted** \*arr stack, Jellyfin services via [nixflix](https://github.com/kiriwalawren/nixflix) [⌃](host/barrybenson/services/arr). 
Each service is hardened (nixflix's default systemd hardening) and lives in its own network namespace (via [netns-nixos](https://github.com/allen-liaoo/netns-nixos) [⌃](host/_modules/netns.nix)).

**Nix-Specific**
- Secrets management via [sops-nix](https://github.com/Mic92/sops-nix) [⌃](host/_modules/sops.nix),[⌃](home/_modules/sops.nix).
- Declarative disks partitioning via [disko](https://github.com/nix-community/disko/) with BTRFS and LUKS [⌃](host/theseus/disko.nix).
- Wipe storage on boot via [impermanence](https://github.com/nix-community/impermanence) [⌃](host/_modules/fs/impermanence.nix).

## Structure
```
home/
  _modules/ - modules for home-manager
  <username>/ - HM users (optional HOST file ties the user to a NixOS host)
host/
  _modules/ - modules for nixos
  <hostname>/ - nixos hosts
pkgs/ - my packages
topology/ - metadata of hosts, see below
wrappers/
  _modules/ - my modules for nix-wrapper-modules
  * - wrapper configs
secrets/ - sops-nix secrets
shell.nix - devShells for the repo, including distinct neovim instances and dev env for home/ and host/
```

- Every `host/<hostname>/` is a NixOS host (`nixosConfigurations.<hostname>`). Its system/platform comes from `nixpkgs.hostPlatform`.
- Every `home/<username>/` is a Home-Manager user.
  - With a `HOST` file containing a NixOS host name, the config is `<username>@<host>` and uses that host's platform.
    The host must declare the account in `aln.users`, otherwise the config fails to build.
    `system` is set by reading the corresponding NixOS config's `nixpkgs.hostPlatform`
  - Without a `HOST` file, the user is generic (for non-NixOS machines) and the config is just `<username>` (`x86_64-linux`).

### Project Location in any system
It is required that the project is cloned to `~/nix-config` when using the Home-Manager modules.
This allows symlinking out of store files to work correctly, and sidesteps file permission issues.

## Hosts
| Name | Hardware | Type | Note | Status |
|---|---|---|----|---|
|theseus|Framework Laptop 13 (Ryzen AI 5 340)|laptop|My daily driver. NixOS + LUKS + everything in dots.|✅|
|barrybenson|Beelink Mini PC (Ryzen 7 5700U)|server|Headless homeserver with impermanence. |✅|


✅ Setup completed | 
🚧 In progress | 
📝 Planning

## Details

### Network Topology
Inter-Host network topology is represented as a module under [topology/](topology/), loaded into both NixOS and standalone HM modules (read only). 
NixOS host's [wifi](host/_modules/wifi.nix), [dns](host/_modules/wireguard/dns.nix), and [wireguard](host/_modules/wireguard/default.nix) setup can be declartively configurd via the module.

### Secrets
- Each NixOS host generates a ssh host key on initial install, which is used to derive the host age key (on boot). The age key is then used to decrypt host secrets. 
- For each user of a NixOS host (any account with `secrets/user/<username>/for_hosts.yaml`), the host decrypts the user's password for its own setup, and the user's age key to a location that the home-manager sops expects (`~/.config/sops/age/key.txt`).
  The user's home manager config then uses the age key to decrypt secrets.

### Firefox-based Browsers
My firefox (HM) module configs can be applied to any firefox-based browser, such as `floorp`, `librewolf`, or even `glide` (from external flake). 
For examples, see [firefox.nix](home/_modules/app/browser/firefox.nix) and [glide.nix](home/_modules/app/browser/_glide.nix).
Both share these centralized configs: 
- [firefox/config](home/_modules/app/browser/_firefox/config) - Shared policies, settings, extensions, and my custom module configs
- [firefox/mkModule](home/_modules/app/browser/_firefox/mkModule) - My custom modules, which includes:
  - `pywalfox.nix`- for setting up [pywalfox](https://github.com/Frewacom/pywalfox) (colors and system theming) native messaging host and extension
  - `wavefox.nix` - for setting up [WaveFox](https://github.com/QNetITQ/WaveFox) (ui styling)

The shared configs and custom modules are meant to be merged with firefox-based browser modules such as `programs.firefox`, `programs.librewolf`, etc.
