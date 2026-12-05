{
  lib,
  config,
  ...
}:

{
  options.aln.de.greeter = {
    configFollowsUser = lib.mkOption {
      type = with lib.types; nullOr str; 
      default = null;
      description = "User name of the user that the greeter should sync config from.";
    };
  };

  config = lib.mkIf config.aln.de.enable {
    services.displayManager.dux-greeter = {
      enable = true;
      compositor.name = "niri";
      # copies settings.json/session.json/dms-colors.json from this user's
      # live DMS config at every greetd start, so the greeter always shows
      # the current theme/wallpaper
      configHome = let
        u = config.aln.de.greeter.configFollowsUser;
      in lib.mkIf (u != null) config.users.users.${u}.home;
      logs = {
        save = true;
        path = "/tmp/dms-greeter.log";
      };
    };

    # the greeter must own /var/lib/dms-greeter (and everything under) or it exits
    systemd.tmpfiles.settings."10-dms-greeter"."/var/lib/dms-greeter".Z = { # recursively
      user = "dms-greeter";
      group = "dms-greeter";
    };
  };
}
