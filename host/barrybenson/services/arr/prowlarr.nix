{ config, ... }:

let
  ns = config.aln.netns.namespaces;
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";
in
{
  nixflix.prowlarr = {
    enable = true;
    config = {
      apiKey._secret = config.sops.secrets.prowlarr_api_key.path;
      # no login: only reachable through caddy and the namespaces that talk to it (aln.netns)
      hostConfig = {
        bindAddress = ns.prowlarr.address;
        trustedNetworks = ns.caddy.address; # X-Forwarded-For
        authenticationMethod = "external";
        username = null;
      };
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
        # go through the FlareSolverr proxy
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

  aln.netns.namespaces.prowlarr = {
    id = 6;
    tcpPorts = [ config.nixflix.prowlarr.config.hostConfig.port ];
    talksTo = [
      "sonarr"
      "radarr"
      "qbittorrent" # grabs from its own search (download client, from nixflix)
    ];
  };
  systemd.services.prowlarr = {
    networkNamespace = "prowlarr";
    environment.PROWLARR__SERVER__BINDADDRESS = ns.prowlarr.address; # see sonarr.nix
  };
  # with prowlarr: nixflix points it at 127.0.0.1
  systemd.services.flaresolverr.networkNamespace = "prowlarr";

  # Prowlarr tests an indexer when it's created (even with forceSave), so tagged indexers fail if created before
  # nixflix adds the FlareSolverr proxy (not ordered upstream). 
  systemd.services.prowlarr-indexers = {
    after = [ "prowlarr-indexer-proxies.service" ];
    requires = [ "prowlarr-indexer-proxies.service" ];
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "1min";
    };
    startLimitIntervalSec = 10 * 60;
    startLimitBurst = 4; # retry a few times
  };

  aln.impermanence.dirs = [ config.nixflix.prowlarr.dataDir ]; # part of nixflix.stateDir

  sops.secrets.prowlarr_api_key = { inherit sopsFile; };
}

# curl -s -H "X-Api-Key: $(sudo cat /run/secrets/prowlarr_api_key)" http://127.0.0.1:9696/api/v1/indexer/schema \
#   | jq -r '.[] | select(.privacy == "public" and .protocol == "torrent") | [.name, .description] | @tsv'
