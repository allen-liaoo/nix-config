# NOTE: xremaps keys across user boundaries
# Dont move to system module because system xremap service on Niri is untested
# SHOULD NOT LAUNCH PROGRAMS with xremap; use WM
# as program launches as same user as xremap (except xremap as system socket service)
{
  inputs,
  config,
  ...
}:

# users of xremap need to be in groups input (read devices) and uinput (write virtual device) and wheel
{
  imports = [
    inputs.xremap.homeManagerModules.default
  ];

  services.xremap = {
    enable = config.aln.de.enable; # not guarding the whole module to prevent warning
    withNiri = true;
    watch = true; # watch for devices
    mouse = true; # watch for mouse

    # Modmap for single key rebinds
    config.modmap = [
      {
        name = "Space as meta";
        remap."SPACE" = {
          held = "LEFTMETA";
          alone = "SPACE";
          free_hold = true; # when released, treat as alone
        };
        application.not = [ "/Minecraft*/" ];
      }
      {
        name = "Capslock as esc";
        remap."CAPSLOCK" = {
          held = "CAPSLOCK";
          alone = "ESC";
          alone_timeout_millis = 200; # if held for this ms or longer, then treat as held
        };
      }
    ];

    config.keymap = [
      {
        name = "Shift+capslock as capslock";
        remap."SHIFT-CAPSLOCK" = "CAPSLOCK";
      }
    ];
  };
}
