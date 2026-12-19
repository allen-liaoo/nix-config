{
  config,
  lib,
  pkgs,
  ...
}:

let
  ns = config.aln.netns.namespaces;
  topo = config.aln.topology;
  inherit (topo) self;
  lanSubnet = topo.networks.${self.lan.network}.subnet;
  port = config.nixflix.jellyfin.network.internalHttpPort;
  sopsFile = config.aln.lib.relToRoot "secrets/host/barrybenson/nixflix.yaml";

  # fallback fonts for ASS/SSA subtitles in the web client, see `encoding`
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
        ' NotoSansCJKtc-Regular # tc = taiwan glyphs, includes traditional and simplified
      '';
in
{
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
        mutable = false;
        password._secret = config.sops.secrets.jellyfin_admin_password.path;
        policy = {
          isAdministrator = true;
          enableRemoteAccess = false; # IMPORTANT: only allows connecting from localNetworkSubnets
        };
      };

      # WireGuard peers through caddy (aln.netns), LAN clients directly at http://<self.lan.ip>:<port>
      network = {
        localNetworkAddresses = [ ns.jellyfin.address ];
        knownProxies = [ ns.caddy.address ]; # X-Forwarded-For
        # WireGuard peers and LAN clients are local, the rest remote
        localNetworkSubnets = [
          topo.wireguard.subnet
          lanSubnet
          # without this, seerr is treated as remote and one cannot 
          # login as admin on seerr (even lan version of seerr)
          # however, one will be able to login as admin to seerr on its public (remote) page
          "${ns.seerr.address}/32"
        ];
        autoDiscovery = false; # broadcasts don't reach the namespace
        # address sent to clients (otherwise the namespace address); first matching entry wins
        publishedServerUriBySubnet = [
          "${lanSubnet}=http://${self.lan.ip}:${toString port}"
          "all=https://${config.nixflix.jellyfin.subdomain}.${self.domain}"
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
        # "File Transformation".enable = true; # required by Intro Skipper # currently not packaged right
      };
    };

    aln.netns.namespaces.jellyfin = {
      id = 2;
      tcpPorts = [ port ];
    };
    # LAN: the host's port forwarded in from the uplink (networking.nat.externalInterface) only. Not
    # masqueraded, so jellyfin sees LAN addresses (local, per localNetworkSubnets)
    networking.namespaces.jellyfin.portForwards = [
      {
        inherit port;
        hostPort = port;
        masquerade = false;
      }
    ];
    systemd.services.jellyfin.networkNamespace = "jellyfin";

    hardware.graphics.enable = true;

    # https://jellyfin.org/docs/general/post-install/networking/advanced/fail2ban
    systemd.services.jellyfin.environment.JELLYFIN_Serilog__MinimumLevel__Default = "Information"; # logging level to info for fail2ban
    services.fail2ban.jails.jellyfin = {
      # Jellyfin sees real client addresses: address not masqueraded and caddy is a known proxy (X-Forwarded-For) to jellyfin
      # failed logins log `(IP: 1.2.3.4)`; the docs' regex expects the address quoted, so the quotes are optional here
      filter.Definition.failregex = ''Authentication request for .* has been denied \(IP: "?<ADDR>"?\)\.'';
      settings = {
        backend = "systemd"; # reads the journal instead of log files so no reload timer (for rotating log files) needed
        journalmatch = "_SYSTEMD_UNIT=jellyfin.service";
        maxretry = 3;
        findtime = 43200; # 12h
        bantime = 86400; # 24h
        # clients reach Jellyfin (and caddy) in their namespaces through the host's forward path (DNAT), not
        # input, which the default banaction hooks. Own chain: the default f2b-chain is already on the input hook
        action = "nftables-allports[name=jellyfin, chain=f2b-jellyfin, chain_hook=forward]";
        # Seerr signs its users in against Jellyfin, so their failed logins come from Seerr's address; banning
        # it cuts Seerr off from Jellyfin. The seerr jail bans the real client instead. Replaces DEFAULT's list
        ignoreip = "${config.services.fail2ban.jails.DEFAULT.settings.ignoreip} ${ns.seerr.address}";
      };
    };

    aln.impermanence.dirs = [
      config.nixflix.jellyfin.dataDir # part of nixflix.stateDir
      # outside nixflix.stateDir (nixflix's default); artwork/metadata, slow to refetch
      config.nixflix.jellyfin.system.metadataPath
    ];

    sops.secrets.jellyfin_api_key = { inherit sopsFile; };
    sops.secrets.jellyfin_admin_password = { inherit sopsFile; };
  };
}
