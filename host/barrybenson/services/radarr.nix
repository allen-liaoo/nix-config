{ config, ... }:

let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.radarr = {
    enable = true;
    config = {
      apiKey._secret = config.sops.secrets.radarr_api_key.path;
      # no login: listens on 127.0.0.1, so only reachable through caddy (see default.nix)
      hostConfig = {
        authenticationMethod = "external";
        username = null;
      };
    };
  };

  aln.impermanence.dirs = [ config.nixflix.radarr.dataDir ]; # part of nixflix.stateDir

  # read by root (systemd credentials, nixflix's *-config oneshots)
  sops.secrets.radarr_api_key = { inherit sopsFile; };
}
