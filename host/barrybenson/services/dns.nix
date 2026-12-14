# resolves wireguard server's domain to its wireguard ip
{ config, ... }:

let
  inherit (config.aln.topology) self wireguard;
  inherit (wireguard) domain;
in
{
  services.dnsmasq = {
    enable = true;
    resolveLocalQueries = false; # barrybenson itself keeps the upstream servers from network.nix
    settings = {
      address = [ "/${domain}/${self.wireguard.ip}" ]; # its tunnel address: peers need only the subnet routed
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
  networking.firewall.interfaces.${wireguard.interface} = {
    allowedUDPPorts = [ 53 ];
    allowedTCPPorts = [ 53 ];
  };

  nixflix.caddy.domain = domain;
}
