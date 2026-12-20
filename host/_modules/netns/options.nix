{
  lib,
  config,
  ...
}:
let
  cfg = config.aln.netns;

  nsOpts =
    { name, config, ... }:
    {
      options = {
        id = lib.mkOption {
          type = lib.types.ints.between 1 254;
          description = "Unique per host; the namespace gets <subnet>.<id>.0/30";
        };
        tcpPorts = lib.mkOption {
          type = lib.types.listOf lib.types.port;
          default = [ ];
          description = "Ports listened on inside the namespace (not on the host), open to namespaces that talk to this one";
        };
        udpPorts = lib.mkOption {
          type = lib.types.listOf lib.types.port;
          default = [ ];
          description = "Like tcpPorts, for UDP";
        };
        talksTo = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Namespaces this one may open connections to, on their tcpPorts/udpPorts";
        };
        internet = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether the namespace may open connections to non-private addresses (masqueraded)";
        };
        address = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "${cfg.subnet}.${toString config.id}.2";
          description = "The namespace's address (its end of the veth, eth0)";
        };
        hostAddress = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "${cfg.subnet}.${toString config.id}.1";
          description = "The host's end of the veth, the namespace's gateway";
        };
        hostInterface = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = "ve-${name}";
          description = "The host's end of the veth";
        };
      };
    };
in
{
  options.aln.netns = {
    enable = lib.mkEnableOption "services in network namespaces, isolated by the host's firewall";
    subnet = lib.mkOption {
      type = lib.types.strMatching "[0-9]+\\.[0-9]+";
      default = "10.200";
      description = "First two octets of the namespaces' /16. All namespaces should have address \"<subnet>.<ns_id>.2\" (Host has .1). Private to the host.";
    };
    nameservers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "1.1.1.1"
        "1.0.0.1"
      ];
      description = "DNS servers of every namespace (reached over the internet, not through the host)";
    };
    hostOriginUsers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "root" ];
      description = "Users on the host allowed to open connections into the namespaces";
    };
    namespaces = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule nsOpts);
      default = { };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions =
      let
        ids = lib.mapAttrsToList (_: ns: ns.id) cfg.namespaces;
      in
      [
        {
          assertion = lib.allUnique ids;
          message = "aln.netns: namespace ids must be unique";
        }
        {
          assertion = config.networking.nat.externalInterface != null;
          message = "aln.netns: set networking.nat.externalInterface (the uplink to masquerade to)";
        }
        {
          assertion = config.networking.nftables.enable;
          message = "aln.netns: needs networking.nftables.enable";
        }
      ]
      ++ lib.concatLists (
        lib.mapAttrsToList (
          n: ns:
          # talksTo must name a namespace that has something to talk to
          map (to: {
            assertion = cfg.namespaces ? ${to} && (cfg.namespaces.${to}.tcpPorts ++ cfg.namespaces.${to}.udpPorts) != [ ];
            message = "aln.netns.namespaces.${n}.talksTo: ${to} isn't a namespace with ports";
          }) ns.talksTo
        ) cfg.namespaces
      )
      # nftables matches uids, which must be known at build time
      ++ map (u: {
        assertion = config.users.users ? ${u} && config.users.users.${u}.uid != null;
        message = "aln.netns.hostOriginUsers: ${u} needs a fixed uid";
      }) cfg.hostOriginUsers;
  };
}
