{
  config,
  lib,
  pkgs,
  ...
}:

# Libraries (Shows, Movies) are created by nixflix from Sonarr/Radarr's root folders.
# Subtitles (replacing Bazarr): Jellyfin's scheduled "Download missing subtitles" task searches the plugins
# below for every library language in `subtitleDownloadLanguages`; subbuzz for English (keyless providers only),
# MeiamSub.{Assrt,Thunder} for Chinese
let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";

  # not in nixflix's plugin repos: the release repo (nvfetcher.toml) has every released zip, the latest
  # version of each is the first in its stable manifest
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

  subtitles = {
    subtitleDownloadLanguages = [
      "eng"
      "chi"
    ];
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
    enable = true;
    apiKey._secret = config.sops.secrets.jellyfin_api_key.path;
    # created by the setup wizard on first start; hidden from the login screen (type the name)
    users.admin = {
      password._secret = config.sops.secrets.jellyfin_admin_password.path;
      policy.isAdministrator = true;
    };

    # 8096 (web/apps, smart TVs by IP), 8920, UDP 1900/7359 (client auto-discovery on LAN)
    openFirewall = true;
    network = {
      # all addresses, not only 127.0.0.1 (nixflix's default, for caddy), so LAN clients can use 8096 directly
      localNetworkAddresses = [ ];
      # address sent in auto-discovery replies (otherwise 127.0.0.1); by IP, for clients that ignore the LAN DNS
      # (e.g. Android TV); the IP is reserved in the router, see dns.nix
      publishedServerUriBySubnet = [ "all=http://192.168.0.174:8096" ];
    };

    # AMD gpu transcoding. Lucienne (Vega) VCN, per `vainfo`: no AV1, no VP8, no VP9 10-bit.
    # nixflix rewrites encoding.xml on every start (dashboard transcoding changes don't persist)
    encoding = {
      hardwareAccelerationType = "vaapi";
      hardwareDecodingCodecs = [
        "h264"
        "hevc"
        "mpeg2video"
        "vc1"
        "vp9"
      ];
      enableDecodingColorDepth10Vp9 = false;
      allowHevcEncoding = true;
    };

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
    };
  };

  hardware.graphics.enable = true;

  aln.impermanence.dirs = [
    config.nixflix.jellyfin.dataDir # part of nixflix.stateDir
    # outside nixflix.stateDir (nixflix's default); artwork/metadata, slow to refetch
    config.nixflix.jellyfin.system.metadataPath
  ];

  # read by root (nixflix's jellyfin-* oneshots, which inject the API key and configure jellyfin through its API)
  sops.secrets.jellyfin_api_key = { inherit sopsFile; };
  sops.secrets.jellyfin_admin_password = { inherit sopsFile; };
  # https://assrt.net user panel
  sops.secrets.assrt_api_token = { inherit sopsFile; };
}
