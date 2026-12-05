{
  lib,
  config,
  pkgs,
  ...
}:

let
  grp = "i2c";
  # cant simply check config.groups.i2c because hardware.i2c references it (infinite rec)
  enable =  lib.elem grp config.aln.userGroups;
in
lib.mkIf config.aln.io.enable {
  hardware.i2c = {
    enable = lib.mkIf enable true;
    group = grp; # give this group access
  };

  environment.systemPackages = lib.mkIf enable (with pkgs; [
    ddcutil
    brightnessctl
  ]);
}
# users of dms's brightness plugin need: i2c access and dducutil, brightnessctl in PATH
