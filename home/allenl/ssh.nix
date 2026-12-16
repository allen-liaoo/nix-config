{
  lib,
  config,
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
    "bb" = {
      hostname = "allenl.xyz";
      user = "al";
      port = 50022;
      serverAliveInterval = 60;
      serverAliveCountMax = 10;
      RequestTTY = "yes";
      RemoteCommand = "tmux attach-session || tmux new-session";
    };
    "*".identityFile = (map (key: config.sops.secrets."ssh_allenl_${key}".path) keys);
  };

  sops.secrets = lib.mergeAttrsList (
    map (key: {
      "ssh_allenl_${key}" = {
        sopsFile = config.aln.lib.relToRoot "secrets/user/allenl/ssh.yaml";
        mode = "0400";
        path = config.home.homeDirectory + "/.ssh/" + key;
        inherit key;
      };
    }) keys
  );
}
