# subtitle plugins
{
  config,
  lib,
  pkgs,
  ...
}:

let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";

  # latest version is the first in its stable manifest
  meiam = config.aln.sources.meiamsubtitles;
  meiamManifest = lib.importJSON meiam.extract."Plugin/manifest-stable.json";
  meiamPlugin =
    name:
    pkgs.stdenvNoCC.mkDerivation rec {
      pname = "MeiamSub.${name}"; # also the plugin dir name (<pname>_<version>)
      version =
        let
          versions = (lib.findFirst (p: p.name == "Jellyfin.${pname}") null meiamManifest).versions;
        in
        (lib.head versions).version;
      src = "${meiam.src}/Plugin/Jellyfin.${pname}_${version}.zip";
      nativeBuildInputs = [ pkgs.unzip ];
      unpackPhase = "unzip -q $src -d $out";
      dontInstall = true;
      dontFixup = true;
    };

  libraryDirs = lib.concatMap (l: l.paths) (lib.attrValues config.nixflix.jellyfin.libraries);

  # nixflix's own SubsyncStarter package is 1.0.0.0, too old (filename-guessing sweep); this one is the latest
  # release. Its zip's meta.json is `null`, so it gets one like nixflix writes for its packages
  subsync = config.aln.sources.subsync-starter;
  subsyncPlugin = pkgs.stdenvNoCC.mkDerivation {
    pname = "SubsyncStarter"; # also the plugin dir name (<pname>_<version>)
    inherit (subsync) version src;
    nativeBuildInputs = [ pkgs.unzip ];
    unpackPhase = "unzip -q $src -d $out";
    installPhase = "cp ${
      pkgs.writeText "SubsyncStarter-meta.json" (
        builtins.toJSON (
          lib.getAttrs [ "category" "description" "guid" "overview" "owner" ]
            (lib.importJSON "${config.aln.inputs.nixflix}/modules/jellyfin/plugins/plugins.json").SubsyncStarter
          // {
            name = "SubsyncStarter";
            inherit (subsync) version;
            targetAbi = "12.0.0.0"; # all 4.x releases, per its release manifest
            autoUpdate = false;
          }
        )
      )
    } $out/meta.json";
    dontFixup = true;
  };
  subsyncSidecarPort = 8420;

  subtitles = {
    subtitleDownloadLanguages = [ "eng" ]; # for chinese sub, use MeiamSub manually
    subtitleFetcherOrder = [
      "subbuzz"
      "MeiamSub.Assrt"
      "MeiamSub.Thunder"
    ];
    # otherwise only subtitles matched by file hash are downloaded, which few providers have
    requirePerfectSubtitleMatch = false;
  };
in
{
  nixflix.jellyfin = {
    libraries.Shows = subtitles;
    libraries.Movies = subtitles;

    plugins = {
      subbuzz = {
        enable = true;
        # the others need an account/API key, or are dead (Subscene)
        config = {
          EnableAddic7ed = true;
          EnablePodnapisiNet = true;
          EnableSubf2m = true;
          EnableYifySubtitles = true; # movies only
        };
      };
      # NOTE: targets Jellyfin 10.10.7-12.1 (upstream README), may break on newer Jellyfin
      "MeiamSub.Assrt" = {
        package = meiamPlugin "Assrt";
        config.AssrtApiToken._secret = config.sops.secrets.assrt_api_token.path;
      };
      "MeiamSub.Thunder".package = meiamPlugin "Thunder"; # Thunder (Xunlei) needs no key

      SubsyncStarter = {
        enable = true;
        package = subsyncPlugin;
        apiName = "Subsync";
        config = {
          SidecarUrl = "http://127.0.0.1:${toString subsyncSidecarPort}";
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
      before = [ "jellyfin.service" ];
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
          "${sidecar.src}/subsync-sidecar"
          "--host"
          "127.0.0.1"
          "--port"
          subsyncSidecarPort
        ];
        Restart = "on-failure";
        # writes the synced subtitles in place, like jellyfin's own (jellyfin:media, 644)
        User = config.nixflix.jellyfin.user;
        Group = config.nixflix.jellyfin.group;
        UMask = "0022";
        Nice = 19;
        IOSchedulingClass = "idle";
        ProtectSystem = "strict";
        ReadWritePaths = libraryDirs;
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
    };

  # https://assrt.net user panel
  sops.secrets.assrt_api_token = { inherit sopsFile; };
}
