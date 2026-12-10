# subtitles: automatically convert simplified chinese to tradtional chinese
{
  config,
  lib,
  pkgs,
  ...
}:

let

  # Traditional copies of Simplified Chinese subtitles: OpenCC config and the copies' language tag
  # (s2twp/zh-TW: Taiwan characters and vocabulary, e.g. 软件 -> 軟體; s2tw/zh-TW: characters only; s2hk/zh-HK)
  traditional = {
    config = "s2twp";
    tag = "zh-TW";
  };
in
{
  # one pass of the jellyfin-s2t.py converter over the libraries; started by jellyfin-subtitle-watch (watch.nix)
  # when Chinese subtitles change, and when it starts (catching up on changes made while it wasn't running)
  systemd.services.jellyfin-s2t =
    let
      cfg = config.nixflix.jellyfin;
      python = pkgs.python3.withPackages (p: [
        p.opencc
        p.charset-normalizer
      ]);
    in
    {
      description = "Traditional Chinese copies of Jellyfin's Chinese subtitles";
      after = [ config.systemd.services.jellyfin.name ];
      serviceConfig = {
        Type = "oneshot";
        # exits 1 when some files were skipped (logged) or Jellyfin couldn't be told
        ExecStart = lib.escapeShellArgs (
          [
            "${python}/bin/python3"
            "-I"
            ./jellyfin-s2t.py
            "--config"
            traditional.config
            "--tag"
            traditional.tag
            "--jellyfin-url"
            config.aln.jellyfin.url
          ]
          ++ config.aln.jellyfin.libraryDirs
        );
        # like jellyfin's own downloaded subtitles (jellyfin:media, 644)
        User = cfg.user;
        Group = cfg.group;
        # to tell Jellyfin about new copies (otherwise they show up on the next library scan)
        LoadCredential = "api-key:${config.sops.secrets.jellyfin_api_key.path}";
        Nice = 19;
        IOSchedulingClass = "idle";
        ProtectSystem = "strict";
        ReadWritePaths = config.aln.jellyfin.libraryDirs;
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
    };
}
