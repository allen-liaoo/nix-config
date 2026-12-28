{
  lib,
  pkgs,
  config,
  ...
}:

let
  modulePath = [
    "programs"
    "firefox"
  ];
in
{
  imports = [
    (lib.modules.importApply ./_firefox/mkModule { inherit modulePath; })
    (lib.modules.importApply ./_firefox/config {
      inherit modulePath;
      profile = "default";
    })
  ];

  config = lib.mkIf config.aln.app.enable {
    programs.firefox = {
      enable = true;
      configPath = "${config.xdg.configHome}/mozilla/firefox";
      pywalfox.enable = true;
      profiles.default.wavefox.enable = true;
    };

    programs.dank-material-shell.settings = {
      matugenTemplateFirefox = true;
      matugenTemplatePywalfox = true;
    };

    # setup DMS managed matugen theme
    home.file.".cache/wal/colors.json".source = config.lib.file.mkOutOfStoreSymlink (
      config.home.homeDirectory + "/.cache/wal/dank-pywalfox.json"
    );

    aln.de.mimeApps.default.browser = {
      package = config.programs.firefox.finalPackage;
    };

    aln.niri.configFile."firefox" = {
      enable = true;
      content = ''
        binds {
          Mod+B hotkey-overlay-title="Open a browser instance" {
            spawn "${lib.getExe config.programs.firefox.package}";
          }
        }
        window-rule { 
          match app-id=r#"firefox"#
          open-maximized true 
          open-maximized-to-edges true
        }
      '';
    };
  };

}
