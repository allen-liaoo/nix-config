{
  lib,
  pkgs,
  config,
  ...
}:

lib.mkIf config.aln.app.enable {
  programs.vesktop = {
    enable = true;
    settings = {
      tray = false;
      minimizeToTray = false;
      autoStartMinimized = false;
    };
    vencord.settings = {
      autoUpdate = false;
      autoUpdateNotification = false;
      useQuickCss = true;
      enabledThemes = lib.optionals config.programs.dank-material-shell.enable [
        "dank-discord.css" # dms managed matugen theme
      ];
    };
  };

  programs.dank-material-shell.settings.matugenTemplateVesktop = true;

  aln.de.mimeApps.custom.vesktop = {
    package = config.programs.vesktop.package;
    mimeTypes = [ "x-scheme-handler/discord" ];
  };

  # force vesktop to respect settings
  xdg.configFile."vesktop/state.json" = {
    source = pkgs.writeText "vesktop-state.json" ''
      { "firstLaunch": false }
    '';
    force = true;
  };
}
