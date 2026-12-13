{ config, ... }:

let
  ns = config.aln.netns.namespaces;
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.sonarr = {
    enable = true;
    config = {
      apiKey._secret = config.sops.secrets.sonarr_api_key.path;
      # no login: only reachable through caddy and the namespaces that talk to it (aln.netns)
      hostConfig = {
        bindAddress = ns.sonarr.address;
        trustedNetworks = ns.caddy.address; # X-Forwarded-For
        authenticationMethod = "external";
        username = null;
      };
    };
  };

  aln.netns.namespaces.sonarr = {
    id = 4;
    tcpPorts = [ config.nixflix.sonarr.config.hostConfig.port ];
    talksTo = [
      "prowlarr"
      "qbittorrent"
      "jellyfin" # library refresh on import ("Emby / Jellyfin" connection, from nixflix)
    ];
  };
  systemd.services.sonarr = {
    networkNamespace = "sonarr";
    # nixflix sets bindAddress only through the API (*arr-config), which can't reach an install still bound to
    # its old address, and the setting doesn't stick while this is set; so it's applied at every start
    environment.SONARR__SERVER__BINDADDRESS = ns.sonarr.address;
  };

  aln.impermanence.dirs = [ config.nixflix.sonarr.dataDir ]; # part of nixflix.stateDir

  sops.secrets.sonarr_api_key = { inherit sopsFile; };
}
