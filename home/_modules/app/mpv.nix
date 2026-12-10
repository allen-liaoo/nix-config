{
  lib,
  pkgs,
  config,
  ...
}:

lib.mkIf config.aln.app.enable {
  programs.mpv = {
    enable = true;
    scripts = with pkgs.mpvScripts; [
      autosub
      autosubsync-mpv
      modernz
      mpris
    ];
    scriptOpts = {
      modernz = {
        layout = "compact";
        icon_style = "outline";
        jump_buttons = "no";
        playlist_button = "no";
        ontop_button = "no";
      };
    };
  };

  aln.de.mimeApps.default = {
    vidViewer = config.programs.mpv.finalPackage;
    audioPlayer = config.programs.mpv.finalPackage;
  };

  aln.niri.configFile."mpv" = {
    enable = true;
    content = ''
      window-rule {
        match app-id=r#"mpv"#
        open-fullscreen true
      }
    '';
  };

  # TODO: Wait for Tampermonkey support: https://github.com/Tampermonkey/tampermonkey/issues/2002#issuecomment-2000358691
  # home.packages = [
  #   pkgs.mpv-handler
  # ];
}
