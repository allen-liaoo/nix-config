{ config, ... }:

let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.radarr = {
    enable = true;
    config = {
      apiKey._secret = config.sops.secrets.radarr_api_key.path;
      hostConfig = {
        # login (user "radarr") only from outside the LAN
        authenticationRequired = "disabledForLocalAddresses";
        password._secret = config.sops.secrets.radarr_password.path;
      };
    };
  };

  # read by root (systemd credentials, nixflix's *-config oneshots)
  sops.secrets.radarr_api_key = { inherit sopsFile; };
  sops.secrets.radarr_password = { inherit sopsFile; };
}
