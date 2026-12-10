{
  lib,
  pkgs,
  config,
  ...
}:

lib.mkIf config.aln.app.enable {
  home.packages = (with pkgs; [
    bitwarden-desktop
    nautilus # file browser
    signal-desktop
    zotero
  ]);

  aln.de.mimeApps.custom.spotify = {
    package = pkgs.spotify;
    mimeTypes = [ "x-scheme-handler/spotify" ];
  };

  aln.de.mimeApps.default = {
    imgViewer = {
      package = pkgs.loupe;
      desktop = "org.gnome.Loupe.desktop";
    };
    archiveManager = {
      package = pkgs.file-roller;
      desktop = "org.gnome.FileRoller.desktop";
    };
  };

  # needed by zotero, TODO: remove
  # https://github.com/NixOS/nixpkgs/issues/595059
  nixpkgs.config.permittedInsecurePackages = [
    "firefox-esr-140-bin-unwrapped-140.17.0esr"
  ];
}
