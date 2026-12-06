{
  lib,
  config,
  ...
}:

{
  aln.user = {
    canDeployNixConfig = true;
  };

  aln.shell.module.tools.starship = config.aln.pkgs.aln.starship.wrap {
    settings.nix_shell.symbol = lib.mkForce "❄️"; # cannot display nerd-font glyph
  };
}
