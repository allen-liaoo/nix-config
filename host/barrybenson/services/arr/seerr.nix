{ config, ... }:

let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.seerr = {
    enable = true;
    apiKey._secret = config.sops.secrets.seerr_api_key.path;
  };

  aln.impermanence.dirs = [ config.nixflix.seerr.dataDir ]; # part of nixflix.stateDir

  sops.secrets.seerr_api_key = { inherit sopsFile; };
}
