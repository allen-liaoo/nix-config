# subsync plugin, http server, and sweep service
{
  config,
  lib,
  pkgs,
  ...
}:

let

  # nixflix's own SubsyncStarter package is 1.0.0.0, too old, so packaging here
  # Its zip's meta.json is `null`, so it gets one like nixflix writes for its packages
  subsync = config.aln.sources.subsync-starter;
  subsyncVersion = config.aln.sources._meta.subsync-starter.version;
  subsyncPlugin = pkgs.stdenvNoCC.mkDerivation {
    pname = "SubsyncStarter"; # also the plugin dir name (<pname>_<version>)
    version = subsyncVersion;
    src = subsync;
    nativeBuildInputs = [ pkgs.unzip ];
    unpackPhase = "unzip -q $src -d $out";
    installPhase = "cp ${
      pkgs.writeText "SubsyncStarter-meta.json" (
        builtins.toJSON (
          lib.getAttrs [ "category" "description" "guid" "overview" "owner" ]
            (lib.importJSON "${config.aln.sources.nixflix}/modules/jellyfin/plugins/plugins.json").SubsyncStarter
          // {
            name = "SubsyncStarter";
            version = subsyncVersion;
            targetAbi = "12.0.0.0"; # all 4.x releases, per its release manifest
            autoUpdate = false;
          }
        )
      )
    } $out/meta.json";
    dontFixup = true;
  };
  # where the sidecar listens, and the plugin finds it
  sidecarHost = "127.0.0.1";
  sidecarPort = 8420;
in
{
  nixflix.jellyfin.plugins.SubsyncStarter = {
    enable = true;
    package = subsyncPlugin;
    apiName = "Subsync";
    config = {
      SidecarUrl = "http://${sidecarHost}:${toString sidecarPort}";
      # same paths on both sides. The plugin's page matches these to libraries by id, which isn't known
      # here, so it shows every library as off: saving that page clears them (until jellyfin restarts)
      LibraryPathMappings = lib.mapAttrsToList (name: library: {
        LibraryName = name;
        Enabled = true;
        PathMappings = map (path: {
          JellyfinPath = path;
          SidecarPath = path;
        }) library.paths;
      }) config.nixflix.jellyfin.libraries;
    };
  };

  # ffsubsync behind HTTP, for the SubsyncStarter plugin
  systemd.services.jellyfin-subsync-sidecar =
    let
      sidecar = config.aln.sources.subsync-sidecar;
      python = pkgs.python3.withPackages (p: [
        p.fastapi
        p.uvicorn
        p.pydantic
      ]);
    in
    {
      description = "ffsubsync service for Jellyfin's Subsync plugin";
      networkNamespace = "jellyfin"; # the plugin calls it on 127.0.0.1
      before = [ config.systemd.services.jellyfin.name ];
      wantedBy = [ "multi-user.target" ];
      path = [
        pkgs.ffsubsync
        pkgs.ffmpeg-headless # audio extraction, ffprobe
      ];
      environment = {
        # the plugin sends one job at a time (its MaxParallelJobs)
        MAX_PARALLEL_JOBS = "1";
        # added to every ffsubsync run, e.g. --split-penalty for subtitles that drift partway (cut releases)
        FFSUBSYNC_EXTRA_ARGS = "";
        PYTHONDONTWRITEBYTECODE = "1";
      };
      serviceConfig = {
        ExecStart = lib.escapeShellArgs [
          "${python}/bin/python3"
          "-m"
          "uvicorn"
          "app:app"
          "--app-dir"
          "${sidecar}/subsync-sidecar"
          "--host"
          sidecarHost
          "--port"
          sidecarPort
        ];
        Restart = "on-failure";
        # writes the synced subtitles in place, like jellyfin's own (jellyfin:media, 644)
        User = config.nixflix.jellyfin.user;
        Group = config.nixflix.jellyfin.group;
        UMask = "0022";
        Nice = 19;
        IOSchedulingClass = "idle";
        ProtectSystem = "strict";
        ReadWritePaths = config.aln.jellyfin.libraryDirs;
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
    };

  # Subsync's sweep, started by jellyfin-subtitle-watch when subtitles change, after
  # jellyfin-s2t so new Traditional copies are made from the unsynced source first (a synced source then gets its
  # copy rewritten, which needs no sync of its own). Cheap: the sweep skips subtitles it already synced
  systemd.services.jellyfin-subsync-sweep =
    let
      cfg = config.nixflix.jellyfin;
      sweep = pkgs.writeShellApplication {
        name = "jellyfin-subsync-sweep";
        runtimeInputs = [
          pkgs.curl
          pkgs.jq
        ];
        text = ''
          url=${lib.escapeShellArg config.aln.jellyfin.url}
          key=$(<"$CREDENTIALS_DIRECTORY/api-key")
          api() {
            # the key through stdin, not the command line
            printf 'Authorization: MediaBrowser Token="%s"\n' "$key" | curl --silent --show-error --fail -H @- "$@"
          }

          # the sweep only sees subtitles Jellyfin has indexed: files reported to it (jellyfin-s2t's copies) are
          # indexed after the library monitor delay. Changes meanwhile join this start (the unit is activating)
          sleep ${toString (cfg.system.libraryMonitorDelay + 30)}

          id=$(api "$url/ScheduledTasks" | jq -r '.[] | select(.Key == "SubsyncLibrarySweep") | .Id')
          if [[ -z $id ]]; then
            echo "Subsync's sweep task not found" >&2
            exit 1
          fi
          # Jellyfin drops a start while the task runs (e.g. the sweep's own rewrites triggered this)
          while [[ $(api "$url/ScheduledTasks/$id" | jq -r .State) != Idle ]]; do
            sleep 30
          done
          api -X POST "$url/ScheduledTasks/Running/$id"
          echo "started Subsync's sweep"
        '';
      };
    in
    {
      description = "Start Subsync's subtitle sync sweep in Jellyfin";
      networkNamespace = "jellyfin"; # calls jellyfin as a non-root user (aln.netns.hostOriginUsers)
      after = [
        config.systemd.services.jellyfin.name
        config.systemd.services.jellyfin-s2t.name
      ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = lib.getExe sweep;
        DynamicUser = true;
        LoadCredential = "api-key:${config.sops.secrets.jellyfin_api_key.path}";
        CapabilityBoundingSet = "";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
        ];
      };
    };
}
