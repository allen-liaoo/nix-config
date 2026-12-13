{ config, ... }:

let
  inherit (config.aln.host) ip;
  domain = "bb.lan";
  wg = import (config.aln.lib.relToRoot "host/_modules/wireguard/_peers.nix");
in
{
  services.dnsmasq = {
    enable = true;
    resolveLocalQueries = false; # barrybenson itself keeps the upstream servers from network.nix
    settings = {
      address = "/${domain}/${ip}"; # the host and every *.<domain>
      local = [
        "/lan/" # other .lan names: answer NXDOMAIN, never forward
        "/${domain}/" # AAAA for <domain> names: "no IPv6 address" instead of NXDOMAIN (inherited from /lan/)
      ];
      server = [
        "1.1.1.1"
        "1.0.0.1"
      ];
      no-resolv = true; # only the servers above, not /etc/resolv.conf
      domain-needed = true; # don't forward single-label names
      bogus-priv = true; # don't forward reverse lookups of private ranges
      local-service = true; # only answer clients on directly attached subnets
      cache-size = 1000;
    };
  };
  # only for WireGuard peers
  networking.firewall.interfaces.${wg.interface} = {
    allowedUDPPorts = [ 53 ];
    allowedTCPPorts = [ 53 ];
  };

  nixflix.caddy.domain = domain;
}
