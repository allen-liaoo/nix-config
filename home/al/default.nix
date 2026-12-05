{
  lib,
  pkgs-aln,
  ...
}:

{
  home.username = "al";
  aln.user = {
    canDeployNixConfig = true;
  };

  aln.shell.module.tools.starship = pkgs-aln.starship.wrap {
    settings.nix_shell.symbol = lib.mkForce "❄️"; # cannot display nerd-font glyph
  };
}
