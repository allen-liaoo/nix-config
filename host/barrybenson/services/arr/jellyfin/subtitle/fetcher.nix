# subtitle fetcher plugins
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
  meiamManifest = lib.importJSON "${meiam}/Plugin/manifest-stable.json"; # fetched at eval, so no IFD
  meiamPlugin =
    name:
    pkgs.stdenvNoCC.mkDerivation rec {
      pname = "MeiamSub.${name}"; # also the plugin dir name (<pname>_<version>)
      version =
        let
          versions = (lib.findFirst (p: p.name == "Jellyfin.${pname}") null meiamManifest).versions;
        in
        (lib.head versions).version;
      src = "${meiam}/Plugin/Jellyfin.${pname}_${version}.zip";
      nativeBuildInputs = [ pkgs.unzip ];
      unpackPhase = "unzip -q $src -d $out";
      dontInstall = true;
      dontFixup = true;
    };

  subtitles = {
    subtitleDownloadLanguages = [
      "eng"
      "zho" # chinese
    ];
    # automatic downloads take the first result of the first fetcher that finds any 
    # Assrt first: its first result is reliably right for Chinese (English falls through to subbuzz)
    subtitleFetcherOrder = [
      "MeiamSub.Assrt"
      "subbuzz"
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
    };
  };

  # https://assrt.net user panel
  sops.secrets.assrt_api_token = { inherit sopsFile; };
}
