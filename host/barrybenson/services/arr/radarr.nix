{ config, ... }:

let
  ns = config.aln.netns.namespaces;
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.radarr = {
    enable = true;
    config = {
      apiKey._secret = config.sops.secrets.radarr_api_key.path;
      # no login: only reachable through caddy and the namespaces that talk to it (aln.netns)
      hostConfig = {
        bindAddress = ns.radarr.address;
        trustedNetworks = ns.caddy.address; # X-Forwarded-For
        authenticationMethod = "external";
        username = null;
      };
    };
  };

  aln.netns.namespaces.radarr = {
    id = 5;
    tcpPorts = [ config.nixflix.radarr.config.hostConfig.port ];
    talksTo = [
      "prowlarr"
      "qbittorrent"
      "jellyfin" # library refresh on import ("Emby / Jellyfin" connection, from nixflix)
    ];
  };
  systemd.services.radarr = {
    networkNamespace = "radarr";
    environment.RADARR__SERVER__BINDADDRESS = ns.radarr.address; # see sonarr.nix
  };

  aln.impermanence.dirs = [ config.nixflix.radarr.dataDir ]; # part of nixflix.stateDir

  sops.secrets.radarr_api_key = { inherit sopsFile; };
}
