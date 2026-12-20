{
  lib,
  config,
  ...
}:

# Network namespaces (netns-nixos), each with a veth to the host; attach a service with
# `systemd.services.<name>.networkNamespace`. The host's nftables decides which namespace may open connections
# to which (talksTo); replies are let through by conntrack.
let
  cfg = config.aln.netns;

  # any ipv4 not "the internet"
  private = [
    # private
    "10.0.0.0/8"
    "172.16.0.0/12"
    "192.168.0.0/16"
    # CGNAT
    "100.64.0.0/10"
    # loopback
    "127.0.0.0/8"
    # link-local
    "169.254.0.0/16"
    # multicast
    "224.0.0.0/4"
  ];

  nftSet = xs: "{ ${lib.concatMapStringsSep ", " toString xs} }";

  hostOriginUids = map (u: config.users.users.${u}.uid) cfg.hostOriginUsers;

in
{
  config = lib.mkIf cfg.enable {

    # each namespace: eth0 (its end of the veth to ve-<name>), routed through the host
    networking.namespaces = lib.mapAttrs (_: ns: {
      veths.eth0.peer.name = ns.hostInterface;
      config.networking = {
        interfaces.eth0.ipv4.addresses = [
          {
            inherit (ns) address;
            prefixLength = 30;
          }
        ];
        defaultGateway = {
          address = ns.hostAddress;
          interface = "eth0";
        };
        inherit (cfg) nameservers;
        # the namespace's own firewall: only its ports, from the veth (the host filters who)
        firewall.interfaces.eth0 = {
          allowedTCPPorts = ns.tcpPorts;
          allowedUDPPorts = ns.udpPorts;
        };
      };
    }) cfg.namespaces;

    # the host's end of each veth
    networking.interfaces = lib.mapAttrs' (
      _: ns:
      lib.nameValuePair ns.hostInterface {
        ipv4.addresses = [
          {
            address = ns.hostAddress;
            prefixLength = 30;
          }
        ];
      }
    ) cfg.namespaces;

    # the veths are configured above, not by NetworkManager
    networking.networkmanager.unmanaged = [ "interface-name:ve-*" ];

    # masquerade namespaces' internet traffic as the host (only out of externalInterface: traffic between
    # namespaces is routed as is, so each sees the other's real address)
    networking.nat = {
      enable = true;
      internalIPs = lib.mapAttrsToList (_: ns: ns.address) cfg.namespaces;
    };
    # with filterForward, leave namespace traffic to the table below
    networking.firewall.extraForwardRules = ''
      iifname "ve-*" accept
      oifname "ve-*" accept
    '';

    networking.nftables.tables.aln-netns = {
      family = "inet";
      content = ''
        set private {
          type ipv4_addr
          flags interval
          elements = ${nftSet private}
        }

        # only traffic to or from a namespace; the rest of the host's forwarding is untouched
        chain forward {
          type filter hook forward priority filter; policy accept;
          iifname "ve-*" jump netns
          oifname "ve-*" jump netns
        }

        chain netns {
          # replies to allowed connections
          ct state established,related accept
          ct state invalid drop

          # talksTo: new connections from one namespace to another's ports
          ${let
            edgeRules =
              from: to:
              let
                t = cfg.namespaces.${to};
                rule = proto: ports: ''
                  iifname "${cfg.namespaces.${from}.hostInterface}" oifname "${t.hostInterface}" ip daddr ${t.address} ${proto} dport ${nftSet ports} ct state new accept comment "${from} -> ${to}"
                '';
              in
              lib.optionalString (t.tcpPorts != [ ]) (rule "tcp" t.tcpPorts)
              + lib.optionalString (t.udpPorts != [ ]) (rule "udp" t.udpPorts);
            in 
            lib.pipe cfg.namespaces [
              (lib.mapAttrsToList (n: ns: map (edgeRules n) ns.talksTo))
              lib.concatLists
              lib.concatStrings
            ]
          }
          # port forwards into a namespace (netns-nixos portForwards, or DNAT rules on the host)
          oifname "ve-*" ct status dnat accept

          # internet: anything not private, out of the host (masqueraded by networking.nat)
          ${lib.concatStrings (
            lib.mapAttrsToList (
              n: ns:
              lib.optionalString ns.internet ''
                iifname "${ns.hostInterface}" oifname != "ve-*" ip daddr != @private accept comment "${n} -> internet"
              ''
            ) cfg.namespaces
          )}

          # reject rather than drop, so a connection that isn't allowed fails at once instead of timing out
          reject with icmpx admin-prohibited
        }

        # namespaces can't reach services on the host
        chain input {
          type filter hook input priority filter - 1; policy accept;
          iifname "ve-*" ct state new meta l4proto != icmp drop
        }

        # only these users on the host can reach the namespaces
        chain output {
          type filter hook output priority filter; policy accept;
          oifname "ve-*" ct state new meta skuid != ${nftSet hostOriginUids} drop
        }
      '';
    };
  };
}
