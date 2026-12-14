{ config, lib, ... }:

let
  inherit (config.aln.topology.self) domain;
  # cloudflare_api_token: Zone:DNS:Edit on this domain's zone only
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/ddns.yaml";
in
{
  config = lib.mkIf (domain != null) {
    # keeps the whole domain (apex and every subdomain) pointed at the dynamic public IP; creates the records
    services.cloudflare-ddns = {
      enable = true;
      credentialsFile = config.sops.templates."cloudflare-ddns.env".path;
      domains = [
        domain
        "*.${domain}"
      ];
      provider.ipv6 = "none"; # no global IPv6 on this host: A records only
      proxied = "false"; # no cloudflare proxy
    };

    sops.templates."cloudflare-ddns.env".content = ''
      CLOUDFLARE_API_TOKEN=${config.sops.placeholder.cloudflare_api_token}
    '';
    sops.secrets.cloudflare_api_token = { inherit sopsFile; };
  };
}
