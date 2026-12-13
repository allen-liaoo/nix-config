{ config, lib, ... }:

# Caddy in its own namespace: Jellyfin and Seerr are public over HTTPS, the rest
# (http://<service>.bb.lan) only for WireGuard peers
# Also managed by nixflix
let
  ns = config.aln.netns.namespaces;
  wg = import (config.aln.lib.relToRoot "host/_modules/wireguard/_peers.nix");
  inherit (config.aln.host) domain;
  inherit (config.nixflix) jellyfin seerr;
in
{
  aln.netns.namespaces.caddy = {
    id = 1;
    tcpPorts = [
      80
      443
    ];
    talksTo = [
      "jellyfin"
      "seerr"
      "sonarr"
      "radarr"
      "prowlarr"
      "qbittorrent"
      "maintainerr"
    ];
  };
  systemd.services.caddy.networkNamespace = "caddy";

  # public: the router forwards 443 to the host. Not masqueraded, so caddy sees real client addresses
  networking.namespaces.caddy.portForwards = [
    {
      port = 443;
      masquerade = false;
    }
  ];

  # WireGuard peers: port 80 at the host's own addresses (where *.bb.lan points)
  networking.nftables.tables.caddy-wireguard = {
    family = "ip";
    content = ''
      chain pre {
        type nat hook prerouting priority dstnat; policy accept;
        iifname "${wg.interface}" fib daddr type local tcp dport 80 dnat to ${ns.caddy.address}
      }
    '';
  };

  services.caddy.virtualHosts = lib.mkMerge [
    # certificates from Let's Encrypt (TLS-ALPN on 443)
    (lib.mkIf (domain != null) {
      "${jellyfin.subdomain}.${domain}".extraConfig = ''
        reverse_proxy ${jellyfin.connectionAddress}:${toString jellyfin.network.internalHttpPort} {
          flush_interval -1
        }
      '';
      "${seerr.subdomain}.${domain}".extraConfig = ''
        reverse_proxy ${seerr.connectionAddress}:${toString seerr.port}
      '';
    })

    # TODO: remove once nixflix's jellyfin vhost proxies to connectionAddress (upstream PR); it hardcodes 127.0.0.1
    {
      "http://${jellyfin.subdomain}.${config.nixflix.caddy.domain}".extraConfig = lib.mkForce ''
        reverse_proxy http://${jellyfin.connectionAddress}:${toString jellyfin.network.internalHttpPort} {
          flush_interval -1
        }
      '';
    }
  ];

  aln.impermanence.dirs = [ config.services.caddy.dataDir ]; # certificates, ACME account
}
