# The WireGuard network: one server, the hosts that connect to it as clients.
# publicKey: `wg pubkey` of the host's wg_privkey (secrets/host/<host>/common.yaml); null until set
{
  subnet = "10.100.0.0/24";
  interface = "wg0";

  server = {
    host = "barrybenson";
    ip = "10.100.0.1";
    lanDomain = "bb.lan"; # served by barrybenson's dnsmasq (services/dns.nix); the only DNS clients tunnel
    lanIp ="192.168.0.174"; # what *.bb.lan resolves to (aln.host.ip), routed through the tunnel too
    endpoint = "allenl.xyz"; # aln.host.domain, kept pointed at the home IP by cloudflare-ddns
    port = 51820; # router forwards UDP 51820 to the server
    publicKey = "m3Qh4j2PLnkshOKRjUhFxWUTfzUBh6WlU4710BOToAw=";
  };

  clients = {
    theseus = {
      ip = "10.100.0.2";
      publicKey = "yc7h4BJQtOntyn4Hfg14U8mqXuP0ZMnmi+0pitmc0SU=";
    };
  };
}
