{
  lib,
  config,
  pkgs,
  ...
}:

lib.mkIf config.aln.de.enable {
  programs.niri = {
    enable = true;
    package = pkgs.niri;
  };
  hardware.graphics.enable = true;
}
