{
  pkgs,
  config,
  ...
}:

{
  home.packages = (with pkgs; [
    wl-clipboard
  ]) ++ (with config.aln.pkgs.unstable; [
    nh
    rom
    tack
  ]);
}
