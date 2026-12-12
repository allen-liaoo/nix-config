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
    a client gets an on-demand tunnel (`nmcli connection up ${interface}`) to the server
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
                    # barrybenson's dnsmasq: resolves *.bb.lan, forwards the rest. Ahead of other connections'
                    # DNS (default priority 100) while the tunnel is up
                    dns = "${server.ip};";
                    dns-priority = "10";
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
    ]
  );
}
