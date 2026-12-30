{
  lib,
  pkgs,
  config,
  ...
}:

lib.mkIf config.aln.app.enable {
  aln.de.mimeApps.custom.qbittorrent = {
    package = pkgs.qbittorrent;
    desktop = "org.qbittorrent.qBittorrent.desktop";
    mimeTypes = [ "x-scheme-handler/magnet" ];
  };

  # xdg.dataFile."qBittorrent/nova3/engines/jackett.json".source =
  #   config.lib.file.mkOutOfStoreSymlink config.sops.templates.qbit_jackett_settings.path;

  # sops.templates.qbit_jackett_settings.content = ''
  #   {
  #     "api_key": "${config.sops.placeholder.jackett_api_key}",
  #     "url": "https://jackett.allenl.me:443",
  #     "tracker_first": false,
  #     "thread_count": 20
  #   }
  # '';
  #
  # sops.secrets.jackett_api_key = {
  #   sopsFile = config.aln.lib.relToRoot "secrets/user/allenl/common.yaml";
  #   key = "jackett_api_key";
  # };
}
