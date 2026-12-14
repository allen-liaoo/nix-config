# The network as data: what's where, and how hosts reach each other. Plain data only (no config, no functions,
# no imports); read it through config.aln.topology (options.nix types it, default.nix checks it), and derive
# everything else from it rather than restating it in modules.
{
  # by name, which is also the NetworkManager profile name of its wifi (host/_modules/wifi.nix).
  # wifi.psk: the password's key in secrets/host/wifi_passwd.yaml; null for an open network
  networks = {
    home = {
      subnet = "192.168.0.0/24"; # the router's LAN
      wifi = {
        ssid = "TP-Link_CF39";
        psk = "home_uv";
      };
    };
    a16n.wifi = {
      # phone hotspot
      ssid = "a16n";
      psk = "hotspot_a16n";
    };
  };

  # known hosts; every field is optional
  hosts = {
    barrybenson = {
      wifi = [ "home" ];
      lan = {
        network = "home";
        ip = "192.168.0.174"; # reserved in the router's DHCP settings
      };
      domain = "allenl.xyz"; # apex and every subdomain kept pointed at the home IP by cloudflare-ddns
      wireguard = {
        ip = "10.100.0.1";
        # `wg pubkey` of the host's wg_privkey (secrets/host/<host>/common.yaml); null until set
        publicKey = "m3Qh4j2PLnkshOKRjUhFxWUTfzUBh6WlU4710BOToAw=";
      };
    };

    theseus = {
      wifi = [
        "home"
        "a16n"
      ]; # eduroam is managed imperatively, by scripts/securew2-joinnow
      wireguard = {
        ip = "10.100.0.2";
        publicKey = "yc7h4BJQtOntyn4Hfg14U8mqXuP0ZMnmi+0pitmc0SU=";
      };
    };

    a16n.wireguard = {
      ip = "10.100.0.3";
      publicKey = "5/AHyalzOWBtCpzk/GFFa4n37FbOCTelaAUx7KHweUo=";
    };
  };

  # one server; every other host with a wireguard address is a client of it (host/_modules/wireguard).
  # Clients reach the server at its domain, and route only the subnet through the tunnel
  wireguard = {
    server = "barrybenson";
    domain = "bb.lan"; # served to peers by its dnsmasq (host/barrybenson/services/dns.nix), resolving to its wireguard.ip
    subnet = "10.100.0.0/24";
    interface = "wg0";
    port = 51820; # the router forwards UDP 51820 to the server
  };
}
