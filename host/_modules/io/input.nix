{
  lib,
  config,
  ctx,
  ...
}:

let
  # cant simply check config.groups.uinput because hardware.uinput references it (infinite rec)
  enable = ctx.host.users |> map (u: u.groups) |> lib.flatten |> builtins.elem "uinput";
in
lib.mkIf config.aln.io.enable {
  hardware.uinput.enable = enable;
}
