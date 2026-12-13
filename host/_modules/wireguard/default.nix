{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.aln.wireguard;
  peers = import ./_peers.nix;
  inherit (peers) server clients interface;
  hostName = config.aln.host.name;
  isServer = hostName == server.host;
  self = if isServer then server else clients.${hostName};

  # a host only needs the other end's public key: the server always listens, with the clients that have
  # one as peers; a client needs the server's
  keyedClients = lib.filterAttrs (_: c: c.publicKey != null) clients;
  missingKeys =
    if isServer then
      lib.attrNames (lib.filterAttrs (_: c: c.publicKey == null) clients)
    else
      lib.optional (server.publicKey == null) server.host;
  ready = isServer || server.publicKey != null;

  # NM keyfile peer section, see nm-settings-nmcli(5) "wireguard peer"
  peerSection =
    p: attrs:
    lib.nameValuePair "wireguard-peer.${p.publicKey}" (
      attrs // { allowed-ips = lib.concatMapStrings (ip: ip + ";") attrs.allowed-ips; } # trailing ";"!
    );
in
{
  options.aln.wireguard.enable = lib.mkEnableOption ''
    this host's end of the WireGuard network in _peers.nix: the server listens for every client;
    a client gets an on-demand split tunnel (`nmcli connection up ${interface}`) to the server that carries
    only the server's LAN domain (DNS and traffic); everything else stays direct
  '';

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = isServer || clients ? ${hostName};
            message = "aln.wireguard: ${hostName} is neither the server nor a client in host/_modules/wireguard/_peers.nix";
          }
        ];
        warnings = lib.optional (missingKeys != [ ]) (
          "aln.wireguard: ${if ready then "leaving out peers" else "inactive"} until publicKey is set for "
          + "${lib.concatStringsSep ", " missingKeys} in host/_modules/wireguard/_peers.nix"
        );

        environment.systemPackages = [ pkgs.wireguard-tools ]; # wg show, for debugging
      }

      (lib.mkIf ready {
        networking.networkmanager.ensureProfiles = {
          profiles.${interface} = {
            connection = {
              id = interface;
              type = "wireguard";
              interface-name = interface;
              autoconnect = if isServer then "true" else "false";
            };
            wireguard = {
              private-key = "$WG_PRIVKEY";
            }
            // lib.optionalAttrs isServer { listen-port = toString server.port; };
            ipv4 =
              {
                method = "manual";
              }
              // (
                if isServer then
                  { address1 = "${server.ip}/24"; }
                else
                  {
                    address1 = "${self.ip}/32";
                    # split DNS: only *.<lanDomain> goes to barrybenson's dnsmasq ("~" = routing-only domain in
                    # systemd-resolved, not a search suffix); other names keep the other connections' DNS
                    dns = "${server.ip};";
                    dns-search =  lib.concatMapStrings (d: "~${d};") [ server.lanDomain server.endpoint ]; # trailing ";"!
                  }
              );
            ipv6.method = "disabled";
          }
          // lib.listToAttrs (
            if isServer then
              lib.mapAttrsToList (_: c: peerSection c { allowed-ips = [ "${c.ip}/32" ]; }) keyedClients
            else
              [
                (peerSection server {
                  endpoint = "${server.endpoint}:${toString server.port}";
                  # split tunnel: the WireGuard subnet and the server's LAN address (where *.bb.lan points)
                  allowed-ips = [
                    peers.subnet
                    "${server.lanIp}/32"
                  ];
                  persistent-keepalive = "25"; # keep the NAT mapping open
                })
              ]
          );
          environmentFiles = [ config.sops.templates."nm-wireguard-env".path ];
        };

        sops.secrets.wireguard_privkey = {
          sopsFile = config.aln.lib.relToRoot "secrets/host/${hostName}/common.yaml";
          key = "wg_privkey";
        };
        sops.templates."nm-wireguard-env".content = ''
          WG_PRIVKEY=${config.sops.placeholder.wireguard_privkey}
        '';

        networking.firewall.allowedUDPPorts = lib.mkIf isServer [ server.port ];
      })

      # per-link DNS, so the tunnel's server answers only its own domain. NM's default mode writes one global
      # resolv.conf instead, which would send every lookup through the tunnel while it's up
      (lib.mkIf (ready && !isServer) {
        services.resolved = {
          enable = true;
          settings.Resolve.MulticastDNS = false; # not used; leaves UDP 5353 to avahi where printing enables it
        };
        networking.networkmanager.dns = "systemd-resolved";
      })
    ]
  );
}
