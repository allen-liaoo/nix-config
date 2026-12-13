{ config, ... }:

let
  ns = config.aln.netns.namespaces;
  cfg = config.nixflix.seerr;
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.seerr = {
    enable = true;
    apiKey._secret = config.sops.secrets.seerr_api_key.path;
    bindAddress = ns.seerr.address;
  };

  aln.netns.namespaces.seerr = {
    id = 3;
    tcpPorts = [ cfg.port ];
    talksTo = [
      "jellyfin"
      "sonarr"
      "radarr"
    ];
  };
  systemd.services.seerr.networkNamespace = "seerr";

  aln.impermanence.dirs = [ cfg.dataDir ]; # part of nixflix.stateDir

  sops.secrets.seerr_api_key = { inherit sopsFile; };
}
