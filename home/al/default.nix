{
  lib,
  ...
}:

{
  aln.user = {
    canDeployNixConfig = true;
  };

  aln.shell.module.tools = {
    starship.module = {
      settings.nix_shell.symbol = lib.mkForce "❄️"; # cannot display nerd-font glyph
    };
    tmux.module = {
      env.TERM = "xterm-color";
    };
  };
}
