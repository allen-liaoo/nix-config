{
  config,
  lib,
  pkgs,
  ...
}:

# Caddy in its own namespace: Jellyfin and Seerr over HTTPS (https://<service>.<domain>), the rest over HTTP
# (http://<service>.<wireguard.domain>); WireGuard peers only, unless `public`
# Also managed by nixflix
let
  ns = config.aln.netns.namespaces;
  inherit (config.aln.topology) self wireguard;
  inherit (self) domain;
  inherit (config.nixflix) jellyfin seerr;
  # true: also reachable from outside (forward TCP 443 on the router to self.lan.ip); false: WireGuard peers only
  public = true;
  publicNames = map (s: "${s.subdomain}.${domain}") [ jellyfin seerr ];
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
  nixflix.caddy.domain = wireguard.domain; # make nixflix serve all its services on http://<service>.<wireguard.domain> (thru its caddy configs)

  # public only: the router forwards 443 to the host. Not masqueraded, so caddy sees real client addresses
  networking.namespaces.caddy.portForwards = lib.optionals public [
    {
      port = 443;
      masquerade = false;
    }
  ];

  # Add public virtual hosts (jellyfin, seerr): https://<subdomain>.<public_domain>
  services.caddy.virtualHosts = lib.mkMerge [
    # one wildcard certificate (hostnames stay out of CT logs), by DNS-01 through Cloudflare: no inbound port
    (lib.mkIf (domain != null) {
      "*.${domain}".extraConfig = ''
        tls {
          dns cloudflare {env.CLOUDFLARE_API_TOKEN}
        }
        @jellyfin host ${jellyfin.subdomain}.${domain}
        handle @jellyfin {
          reverse_proxy ${jellyfin.connectionAddress}:${toString jellyfin.network.internalHttpPort} {
            flush_interval -1
          }
        }
        @seerr host ${seerr.subdomain}.${domain}
        handle @seerr {
          reverse_proxy ${seerr.connectionAddress}:${toString seerr.port}
        }
        handle {
          abort
        }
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

  # WireGuard peers: ports 80 and 443 at the host's own addresses (where *.<wireguard.domain> and publicNames point)
  networking.nftables.tables.caddy-wireguard = {
    family = "ip";
    content = ''
      chain pre {
        type nat hook prerouting priority dstnat; policy accept;
        iifname "${wireguard.interface}" fib daddr type local tcp dport { 80, 443 } dnat to ${ns.caddy.address}
      }
    '';
  };

  # WireGuard peers (the only dnsmasq clients) reach the public names over the tunnel
  services.dnsmasq.settings.address = lib.mkIf (domain != null) (map (n: "/${n}/${self.wireguard.ip}") publicNames);

  services.caddy = {
    package = pkgs.caddy.withPlugins {
      # version: nvfetcher (caddy-dns-cloudflare). After a bump, set hash from the mismatch error of a build
      plugins = [ "github.com/caddy-dns/cloudflare@${config.aln.sources.caddy-dns-cloudflare.version}" ];
      hash = "sha256-rpvV/CHi6aqTqJbMtoSDuOUIENkhOdXwbOiXtOkJEmw=";
    };
    environmentFile = config.sops.templates."caddy.env".path;
  };
  # the ddns token (Zone:DNS:Edit) also creates the DNS-01 TXT records
  sops.templates."caddy.env".content = ''
    CLOUDFLARE_API_TOKEN=${config.sops.placeholder.cloudflare_api_token}
  '';

  aln.impermanence.dirs = [ config.services.caddy.dataDir ]; # certificates, ACME account
}
