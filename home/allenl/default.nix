{
  pkgs,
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

  aln.shell.module.tools.tmux.module = {
    configAfter = ''
      # unnamed (all-digit) sessions are killed once nothing is attached; renaming one keeps it
      set-hook -g session-created 'set -F destroy-unattached "#{?#{s/[0-9]//:session_name},off,on}"'
      set-hook -g session-renamed 'set -F destroy-unattached "#{?#{s/[0-9]//:session_name},off,on}"'
    '';
  };

  # programs.mcp.servers = {
  #   typst = {
  #     type = "local";
  #     command = lib.getExe config.aln.pkgs.aln.typst-mcp;
  #   };
  # };
}
