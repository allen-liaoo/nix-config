# subtitles: automatically convert simplified chinese to tradtional chinese
{
  config,
  lib,
  pkgs,
  ...
}:

let
  libraryDirs = lib.concatMap (l: l.paths) (lib.attrValues config.nixflix.jellyfin.libraries);

  # Traditional copies of Simplified Chinese subtitles: OpenCC config and the copies' language tag
  # (s2twp/zh-TW: Taiwan characters and vocabulary, e.g. 软件 -> 軟體; s2tw/zh-TW: characters only; s2hk/zh-HK)
  traditional = {
    config = "s2twp";
    tag = "zh-TW";
  };
in
{
  # watch for relevant changes to the jellyfin library and run the jellyfin-s2t.py translator 
  systemd.services.jellyfin-s2t =
    let
      cfg = config.nixflix.jellyfin;
      python = pkgs.python3.withPackages (p: [
        p.opencc
        p.charset-normalizer
      ]);
      convert = lib.escapeShellArgs (
        [
          "${python}/bin/python3"
          "-I"
          ./jellyfin-s2t.py
          "--config"
          traditional.config
          "--tag"
          traditional.tag
          "--jellyfin-url"
          "http://127.0.0.1:${toString cfg.network.internalHttpPort}${cfg.network.baseUrl}"
        ]
        ++ libraryDirs
      );
      watch = pkgs.writeShellApplication {
        name = "jellyfin-s2t-watch";
        runtimeInputs = [ pkgs.inotify-tools ];
        text = ''
          # Chinese subtitles, Simplified (sources) or Traditional (no copies needed), written or deleted;
          # not the script's own .OpenCC. copies, or the hidden temp files those are written to
          chinese_re='\.(chi|zho|zh|zh-cn|zh-hans|zh-tw|zh-hk|zh-hant|cht|zt)(\.[^./]+)*\.(srt|ass|ssa|vtt)$'
          shopt -s nocasematch

          # the converter's exit code only says some files were skipped (logged): keep watching
          # (with -r, inotifywait also watches directories created later)
          inotifywait --monitor --recursive --quiet --format '%w%f' \
            --event close_write --event moved_to --event delete --event moved_from \
            ${lib.escapeShellArgs libraryDirs} | {
            ${convert} || true
            while read -r path; do
              [[ $path =~ $chinese_re && $path != *.OpenCC.* ]] || continue
              # until 10s without more of them (the daily task writes many in a row)
              while read -r -t 10 _; do :; done
              ${convert} || true
            done
          }
        '';
      };
    in
    {
      description = "Traditional Chinese copies of Jellyfin's Chinese subtitles";
      after = [ "jellyfin.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = lib.getExe watch;
        Restart = "on-failure"; # inotifywait exiting (pipefail)
        RestartSec = 30;
        # like jellyfin's own downloaded subtitles (jellyfin:media, 644)
        User = cfg.user;
        Group = cfg.group;
        # to tell Jellyfin about new copies (otherwise they show up on the next library scan)
        LoadCredential = "api-key:${config.sops.secrets.jellyfin_api_key.path}";
        Nice = 19;
        IOSchedulingClass = "idle";
        ProtectSystem = "strict";
        ReadWritePaths = libraryDirs;
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
    };
}
