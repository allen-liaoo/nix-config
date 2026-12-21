{
  config,
  pkgs,
  lib,
  ...
}:

let
  dataDir = "/tmp/bazarr/data";
in
{
  users.users.bazarr = { group = "bazarr"; isSystemUser = true; };
  users.groups.bazarr = { };
  systemd.tmpfiles.settings."10-bazarr" = {
    "${dataDir}".d = {
      # inherit (cfg) user group;
      user = "bazarr";
      group = "bazarr";
      mode = "0700";
    };
  };

  systemd.services.bazarr = {
    enable = true;
    wantedBy = [ "multi-user.target" ];
    # after = config.nixflix.serviceDependencies;
    # requires = config.nixflix.serviceDependencies;
    serviceConfig = {
      Type = "simple";
      User = "bazarr";
      Group = "bazarr";
      ExecStart = pkgs.writeShellScript "bazarr-start" ''
        exec ${lib.getExe pkgs.bazarr} --debug ${
          lib.cli.toCommandLineShellGNU { } {
            config = dataDir;
            no-update = true;
          }
        }      '';
      Restart = "on-failure";
      KillSignal = "SIGINT";
      SuccessExitStatus = "0 156";
    };
    environment = {
      # lowercase so the key lands as auth.apikey (not auth.APIKEY) in a fresh config.yaml.
      # no string casting is possible: dynaconf re-parses env values as TOML when bazarr's
      # validators fill in sibling auth.* defaults, dropping @str/quotes. the key must not
      # look like a TOML number (any hex key containing a-d or f is safe).
      "DYNACONF_auth__apikey" = "3+487828888881330000000000000000";
    };
  };
}
