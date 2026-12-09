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
      # no login: listens on 127.0.0.1, so only reachable through caddy (see default.nix)
      hostConfig = {
        authenticationMethod = "external";
        username = null;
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
            # "Magnet Cat" # failing cloudflare
          ];
    };
  };

  nixflix.flaresolverr.enable = true;

  # Prowlarr tests an indexer when it's created (even with forceSave), so tagged indexers fail if created before
  # nixflix adds the FlareSolverr proxy (not ordered upstream). Cloudflare also sometimes rejects FlareSolverr,
  # so retry a few times before giving up
  systemd.services.prowlarr-indexers = {
    after = [ "prowlarr-indexer-proxies.service" ];
    requires = [ "prowlarr-indexer-proxies.service" ];
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "1min";
    };
    startLimitIntervalSec = 10 * 60;
    startLimitBurst = 4;
  };

  aln.impermanence.dirs = [ config.nixflix.prowlarr.dataDir ]; # part of nixflix.stateDir

  # read by root (systemd credentials, nixflix's *-config oneshots)
  sops.secrets.prowlarr_api_key = { inherit sopsFile; };
}

# curl -s -H "X-Api-Key: $(sudo cat /run/secrets/prowlarr_api_key)" http://127.0.0.1:9696/api/v1/indexer/schema \
#   | jq -r '.[] | select(.privacy == "public" and .protocol == "torrent") | [.name, .description] | @tsv'
