{
  lib,
  config,
  pkgs,
  ...
}:

lib.mkIf config.aln.app.enable {
  home.packages = [
    pkgs.prismlauncher
  ];

  aln.niri.configFile."prismlauncher" = {
    enable = true;
    content = ''
      window-rule {
        match app-id=r#"^Minecraft.*"#
        open-fullscreen true
      }
    '';
  };
}
