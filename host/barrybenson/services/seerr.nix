{ config, ... }:

# Logs in with jellyfin accounts (as jellyfin's admin, from nixflix.jellyfin.users); Sonarr/Radarr and the
# jellyfin libraries are linked automatically
let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.seerr = {
    enable = true;
    apiKey._secret = config.sops.secrets.seerr_api_key.path;
  };

  aln.impermanence.dirs = [ config.nixflix.seerr.dataDir ]; # part of nixflix.stateDir

  # read by root (the environment file setup, nixflix's seerr-* oneshots)
  sops.secrets.seerr_api_key = { inherit sopsFile; };
}
