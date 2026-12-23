{
  pkgs,
  ...
}:

{
  home.packages = [
    pkgs.antigravity-cli
    pkgs.concord-tui
  ];
}
