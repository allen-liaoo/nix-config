{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    nh
    wl-clipboard
  ];
}
