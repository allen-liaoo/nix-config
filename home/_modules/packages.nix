{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    nh
    rom
    wl-clipboard
  ];
}
