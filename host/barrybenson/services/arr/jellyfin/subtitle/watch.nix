# subtitles: run the subtitle jobs when subtitles in the libraries change
{
  config,
  lib,
  pkgs,
  ...
}:

let
  s2t = config.systemd.services.jellyfin-s2t.name;
  sweep = config.systemd.services.jellyfin-subsync-sweep.name;
  # the sweep alone waits libraryMonitorDelay + 30s, then syncs
  cooldown = 300;

  watch = pkgs.writeShellApplication {
    name = "jellyfin-subtitle-watch";
    runtimeInputs = [
      pkgs.inotify-tools
      config.systemd.package
    ];
    text = ''
      # subtitles Jellyfin indexes, by name. Not: jellyfin-s2t's own .OpenCC. copies (made from a source that
      # triggers both jobs anyway) or hidden temp files, the Subsync sidecar's temp/backup files
      subtitle_re='^[^.].*\.(srt|ass|ssa|vtt|sub)$'
      chinese_re='\.(chi|zho|zh|zh-cn|zh-hans|zh-tw|zh-hk|zh-hant|cht|zt)(\.[^./]+)*\.[^./]+$'
      ignore_re='\.OpenCC\.|_synced_temp\.|_original_backup\.'
      shopt -s nocasematch
      # the jobs change subtitles themselves (the sweep rewrites the ones it syncs, and Jellyfin's refresh of
      # them may download more): at most one start per cooldown, so a loop through Jellyfin can't spin
      cooldown=${toString cooldown}

      # (with -r, inotifywait also watches directories created later)
      inotifywait --monitor --recursive --quiet --format '%f' \
        --event close_write --event moved_to --event delete --event moved_from \
        ${lib.escapeShellArgs config.aln.jellyfin.libraryDirs} | {
        systemctl start --no-block ${s2t}
        last=$EPOCHSECONDS
        while read -r name; do
          changed=false chinese=false
          # until 10s without more changes (the daily download task writes many in a row), and the cooldown
          # since the last start has passed (changes meanwhile join this start)
          while :; do
            if [[ $name =~ $subtitle_re && ! $name =~ $ignore_re ]]; then
              changed=true
              [[ $name =~ $chinese_re ]] && chinese=true
            fi
            timeout=$((last + cooldown - EPOCHSECONDS))
            ((timeout < 10)) && timeout=10
            read -r -t "$timeout" name || break
          done
          # ordered by the units themselves: the sweep runs after jellyfin-s2t (After=)
          if $chinese; then
            systemctl start --no-block ${s2t} ${sweep}
            last=$EPOCHSECONDS
          elif $changed; then
            systemctl start --no-block ${sweep}
            last=$EPOCHSECONDS
          fi
        done
      }
    '';
  };
in
{
  systemd.services.jellyfin-subtitle-watch = {
    description = "Start Jellyfin subtitle jobs when subtitles change";
    after = [ config.systemd.services.jellyfin.name ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = lib.getExe watch;
      Restart = "on-failure"; # inotifywait exiting (pipefail)
      RestartSec = 30;
      # root only to start the units (systemd allows that to uid 0); no capabilities, reads names only
      CapabilityBoundingSet = "";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateNetwork = true;
    };
  };
}
