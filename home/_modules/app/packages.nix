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
}
