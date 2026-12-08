{ config, ... }:

let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.sonarr = {
    enable = true;
    config = {
      apiKey._secret = config.sops.secrets.sonarr_api_key.path;
      hostConfig = {
        # login (user "sonarr") only from outside the LAN
        authenticationRequired = "disabledForLocalAddresses";
        password._secret = config.sops.secrets.sonarr_password.path;
      };
    };
  };

  # read by root (systemd credentials, nixflix's *-config oneshots)
  sops.secrets.sonarr_api_key = { inherit sopsFile; };
  sops.secrets.sonarr_password = { inherit sopsFile; };
}
