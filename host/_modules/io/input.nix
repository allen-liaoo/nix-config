{
  lib,
  config,
  ...
}:

let
  grp = "uinput";
  # cant simply check config.groups.uinput because hardware.uinput references it (infinite rec)
  enable = lib.elem grp config.aln.userGroups;
in
lib.mkIf config.aln.io.enable {
  hardware.uinput.enable = lib.mkIf enable true;
}
