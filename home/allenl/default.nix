{
  pkgs,
  config,
  lib,
  ...
}:

{
  aln.user.canDeployNixConfig = true;
  aln.app.enable = true;
  aln.de.enable = true;

  home.packages = [
    pkgs.texliveBasic
  ];

  xdg.userDirs.enable = true;

  services.xremap.config.modmap = [
    {
      name = "Swap alt and ctrl on fw13 keyboard";
      remap = {
        "LEFTALT" = "LEFTCTRL";
        "LEFTCTRL" = "LEFTALT";
        "RIGHTALT" = "RIGHTCTRL";
        "RIGHTCTRL" = "RIGHTALT";
      };
      device.only = "AT Translated Set 2 keyboard";
    }
  ];

  # programs.mcp.servers = {
  #   typst = {
  #     type = "local";
  #     command = lib.getExe config.aln.pkgs.aln.typst-mcp;
  #   };
  # };
}
