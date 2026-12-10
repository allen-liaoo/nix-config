{
  config,
  lib,
  pkgs,
  ...
}:

let
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";

  # fallback fonts for ASS/SSA subtitles in the web client, see `encoding`. TC: Taiwan glyph forms, for the
  # Traditional copies (every Noto CJK face has all CJK characters, Simplified included)
  fallbackFonts =
    pkgs.runCommand "jellyfin-fallback-fonts"
      {
        nativeBuildInputs = [
          (pkgs.python3.withPackages (p: [
            p.fonttools
            p.brotli
          ]))
        ];
        ttc = "${pkgs.noto-fonts-cjk-sans-static}/share/fonts/opentype/noto-cjk/NotoSansCJK-Regular.ttc";
      }
      ''
        mkdir $out
        python3 -c '
        import os, sys
        from fontTools.ttLib import TTCollection
        font = next(f for f in TTCollection(os.environ["ttc"]) if f["name"].getDebugName(6) == sys.argv[1])
        font.flavor = "woff2"
        font.save(os.environ["out"] + "/" + sys.argv[1] + ".woff2")
        ' NotoSansCJKtc-Regular
      '';

in
{
  # derived from nixflix's settings, for the subtitle jobs (subtitle/)
  options.aln.jellyfin = {
    # for local clients of jellyfin's API; built like nixflix's own oneshots build it
    url = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default =
        let
          cfg = config.nixflix.jellyfin;
        in
        "http://${cfg.connectionAddress}:${toString cfg.network.internalHttpPort}"
        + lib.optionalString (cfg.network.baseUrl != "") "/${cfg.network.baseUrl}";
      description = "Jellyfin's URL on this host, without a trailing slash";
    };
    libraryDirs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      default = lib.concatMap (l: l.paths) (lib.attrValues config.nixflix.jellyfin.libraries);
      description = "Every Jellyfin library's folders";
    };
  };

  config = {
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
        # (e.g. Android TV); the IP is reserved in the router (aln.host.ip)
        publishedServerUriBySubnet = [
          "all=http://${config.aln.host.ip}:${toString config.nixflix.jellyfin.network.internalHttpPort}"
        ];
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

        enableFallbackFont = true;
        fallbackFontPath = "${fallbackFonts}"; # a directory
      };

      libraries.Shows = { };
      libraries.Movies = { };

      plugins = {
        "Intro Skipper".enable = true;
        # "File Transformation".enable = true; # required by Intro Skipper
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
  };
}
