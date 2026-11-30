{
  lib,
  pkgs,
  config,
  ...
}:

lib.mkIf config.aln.app.enable {
  home.packages = (with pkgs; [
    bitwarden-desktop
    loupe # image viewer
    nautilus # file browser
    file-roller # archive manager
    signal-desktop
    spotify
    zotero
  ]);
  # needed by zotero, TODO: remove
  # https://github.com/NixOS/nixpkgs/issues/595059
  nixpkgs.config.permittedInsecurePackages = [
    "firefox-esr-140-bin-unwrapped-140.17.0esr"
  ];
}
