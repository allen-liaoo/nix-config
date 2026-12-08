{ config, ... }:

# Sonarr/Radarr are added as Prowlarr apps automatically (nixflix.prowlarr.config.applications default)
let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.prowlarr = {
    enable = true;
    config = {
      apiKey._secret = config.sops.secrets.prowlarr_api_key.path;
      hostConfig = {
        # login (user "prowlarr") only from outside the LAN
        authenticationRequired = "disabledForLocalAddresses";
        password._secret = config.sops.secrets.prowlarr_password.path;
      };
      # public torrent indexers, by schema (display) name, see the command at the bottom
      indexers =
        map (name: { inherit name; }) [
          "Anime Tosho"
          "Knaben"
          "LimeTorrents"
          "Nyaa.si"
          "The Pirate Bay"
          "TorrentDownload"
          "Torrent Downloads"
          "YTS"
        ]
        # behind cloudflare: go through the FlareSolverr proxy (tagged "flaresolverr" by nixflix)
        ++ map
          (name: {
            inherit name;
            tags = [ "flaresolverr" ];
          })
          [
            "1337x"
            "kickasstorrents.to"
            "Magnet Cat"
          ];
    };
  };

  nixflix.flaresolverr.enable = true;

  # read by root (systemd credentials, nixflix's *-config oneshots)
  sops.secrets.prowlarr_api_key = { inherit sopsFile; };
  sops.secrets.prowlarr_password = { inherit sopsFile; };
}

# curl -s -H "X-Api-Key: $(sudo cat /run/secrets/prowlarr_api_key)" http://127.0.0.1:9696/api/v1/indexer/schema \
#   | jq -r '.[] | select(.privacy == "public" and .protocol == "torrent") | [.name, .description] | @tsv'
