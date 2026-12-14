# The server's DNS for its peers: wireguard.domain (and its subdomains) resolves to its wireguard ip; everything
# else is forwarded upstream
{
  lib,
  config,
  ...
}:

let
  topo = config.aln.topology;
  inherit (topo.wireguard) domain interface server;
  serverIp = topo.hosts.${server}.wireguard.ip;
  tld = lib.last (lib.splitString "." domain);
  privateTlds = [
    "lan"
    "internal"
    "home"
  ];
in
{
  config = lib.mkIf (config.aln.wireguard.enable && config.aln.host.name == server && domain != null) {
    services.dnsmasq = {
      enable = true;
      resolveLocalQueries = false; # the server itself keeps its own upstream DNS
      settings = {
        address = [ "/${domain}/${serverIp}" ]; # its tunnel address: peers need only the subnet routed
        local =
          # a private TLD's other names: answer NXDOMAIN, never forward (a public one's are left to upstream)
          lib.optional (lib.elem tld privateTlds) "/${tld}/"
          ++ [ "/${domain}/" ]; # AAAA for <domain> names: "no IPv6 address" instead of NXDOMAIN or forwarding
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
    networking.firewall.interfaces.${interface} = {
      allowedUDPPorts = [ 53 ];
      allowedTCPPorts = [ 53 ];
    };
  };
}
