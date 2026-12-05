{
  lib,
  config,
  alnLib,
  ...
}:

let
  keys = [
    "personal"
    "liao0144"
  ];
in
{
  programs.ssh.settings = {
    "ionobro" = {
      hostname = "allenl.me";
      user = "allenliao"; # TODO: Change to al
    };
    "barrybenson" = {
      hostname = "barrybenson.local"; # mDNS, same LAN
      user = "al";
      serverAliveInterval = 60;
      serverAliveCountMax = 10;
    };
    "*".identityFile = (map (key: config.sops.secrets."ssh_allenl_${key}".path) keys);
  };

  sops.secrets = lib.mergeAttrsList (
    map (key: {
      "ssh_allenl_${key}" = {
        sopsFile = alnLib.relToRoot "secrets/user/allenl/ssh.yaml";
        mode = "0400";
        path = config.home.homeDirectory + "/.ssh/" + key;
        inherit key;
      };
    }) keys
  );
}
