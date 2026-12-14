{ lib, config, ... }:

# Declarations of config.aln.topology, for NixOS and Home-Manager alike (flake.nix's configModule); the values
# come from config.nix (set in default.nix)
let
  cfg = config.aln.topology;
  inherit (lib) types;

  ipv4 = types.strMatching "[0-9]{1,3}(\\.[0-9]{1,3}){3}";
  cidr = types.strMatching "[0-9]{1,3}(\\.[0-9]{1,3}){3}/[0-9]{1,2}";

  opt =
    type: description:
    lib.mkOption {
      inherit type description;
    };
  nullOpt =
    type: description:
    lib.mkOption {
      type = types.nullOr type;
      default = null;
      inherit description;
    };
  # set exactly once, by default.nix (config.nix) or flake.nix
  onceOpt =
    type: description:
    lib.mkOption {
      inherit type description;
      readOnly = true;
    };

  network = types.submodule {
    options = {
      subnet = nullOpt cidr "The network's IPv4 subnet (CIDR), if known";
      wifi = nullOpt (types.submodule {
        options = {
          ssid = opt types.str "The network's SSID";
          psk = nullOpt types.str "Key of its password in secrets/host/wifi_passwd.yaml; null for an open network";
        };
      }) "The network's wifi, if it has one";
    };
  };

  host = types.submodule {
    options = {
      wifi = lib.mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Networks (in `networks`, with wifi) the host connects to over wifi";
      };
      lan = nullOpt (types.submodule {
        options = {
          network = opt types.str "The network (in `networks`) the host is on";
          ip = opt ipv4 "The host's fixed address there (reserved in the router's DHCP settings)";
        };
      }) "The host's fixed LAN address, if it has one";
      domain = nullOpt types.str "Public domain whose apex and subdomains point at the host's public IP";
      wireguard = nullOpt (types.submodule {
        options = {
          ip = opt ipv4 "The host's address in wireguard.subnet";
          publicKey = nullOpt types.str "`wg pubkey` of the host's wg_privkey; null until set";
        };
      }) "The host's end of the WireGuard network, if it's on it";
    };
  };

  wireguard = types.submodule {
    options = {
      server = opt types.str "The host (in `hosts`) every other WireGuard host connects to";
      domain = nullOpt types.str "Domain whose names the server's own DNS server resolves, for clients, to its wireguard.ip";
      subnet = opt cidr "The WireGuard network";
      interface = opt types.str "Interface name, on every WireGuard host";
      port = opt types.port "UDP port the server listens on";
    };
  };
in
{
  options.aln.topology = {
    networks = onceOpt (types.attrsOf network) "LANs, by name";
    hosts = onceOpt (types.attrsOf host) "NixOS hosts, by host name";
    wireguard = onceOpt wireguard "The WireGuard network";

    hostName = onceOpt (types.nullOr types.str) ''
      The NixOS host this configuration belongs to (a Home-Manager user's HOST); null for generic
      Home-Manager users. Set by flake.nix
    '';
    self = lib.mkOption {
      type = types.raw;
      readOnly = true;
      default =
        if cfg.hostName == null then
          null
        else
          cfg.hosts.${cfg.hostName}
            or (throw "aln.topology: ${cfg.hostName} has no entry in hosts (topology/config.nix)");
      description = "The entry in `hosts` of hostName, or null without one";
    };
  };
}
