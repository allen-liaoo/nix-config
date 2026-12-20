{
  config,
  lib,
  pkgs,
  ...
}:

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
    settings = {
      users = {
        defaultPermissions = 160; # auto approved non-4K request
        localLogin = false;
        defaultQuotas = {
          movie.quotaDays = 7; # reset every n days
          movie.quotaLimit = 7;
          tv.quotaDays = 7;
          tv.quotaLimit = 3;
        };
      };
    };

    # see recyclarr.nix
    radarr = lib.mkOptionDefault { # in submodule, so doesn't merge if not in same priority
      "Radarr".activeProfileName = "WEB 1080p";
    };
    sonarr = lib.mkOptionDefault {
      "Sonarr".activeProfileName = "WEB-1080p";
    };
  };

  nixflix.notif.webpush.seerr.enable = true;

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
  systemd.services.seerr.after = [ "jellyfin.service" ]; # prevent race condition with jellyfin

  # fail2ban: Seerr is reached only through caddy (no port forward into its namespace), so it needs "Enable
  # Proxy Support" (settings.json network.trustProxy; nixflix has no option for it) to log X-Forwarded-For
  # instead of caddy's address. Caddy overwrites any client-sent X-Forwarded-For, so it can't be spoofed.
  # Set before every start: Seerr reads it only at startup. The file is missing until Seerr's first start.
  # https://docs.seerr.dev/extending-seerr/fail2ban/
  systemd.services.seerr.preStart = ''
    f=${cfg.dataDir}/settings.json
    if [ -f "$f" ]; then
      ${lib.getExe pkgs.jq} '.network.trustProxy = true' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
    fi
  '';
  # failed sign-ins are logged at warn, debug is Seerr's default
  systemd.services.seerr.environment.LOG_LEVEL = "info"; 
  services.fail2ban.jails.seerr = {
    # the journal has the console log, colorized: `[\e[33mwarn\e[39m]`
    # Jellyfin rejecting a sign-in with 403 (account disabled, e.g. locked out after failed logins, or remote
    # access disabled, e.g. admin) isn't logged as a failed sign-in, only as the Jellyfin API error: guessing
    # those accounts' passwords would otherwise go unnoticed
    filter.Definition.failregex = lib.concatStringsSep "\n    " [
      ''\[(?:\x1b\[\d+m)?warn(?:\x1b\[\d+m)?\]\[(?:API|Auth)\]: Failed sign-in attempt.*"ip":"<HOST>"''
      ''\[(?:\x1b\[\d+m)?error(?:\x1b\[\d+m)?\]\[Jellyfin API\]: Something went wrong while authenticating with the Jellyfin server: Request failed with status code 403 .*"ip":"<HOST>"''
    ];
    settings = {
      backend = "systemd";
      journalmatch = "_SYSTEMD_UNIT=seerr.service";
      maxretry = 5;
      findtime = 900; # 15min
      bantime = 3600; # 1h
      # clients reach caddy's namespace through the host's forward path (see the jellyfin jail)
      action = "nftables-allports[name=seerr, chain=f2b-seerr, chain_hook=forward]";
    };
  };

  aln.impermanence.dirs = [ cfg.dataDir ]; # part of nixflix.stateDir

  sops.secrets.seerr_api_key = { inherit sopsFile; };
}
