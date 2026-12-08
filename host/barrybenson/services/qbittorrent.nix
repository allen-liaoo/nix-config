{
  config,
  lib,
  pkgs,
  ...
}:

# Downloads land in <downloadsDir>/torrent/<category>; Sonarr/Radarr then import (hardlink, same fs) them
# into library/{tv,movies}, which jellyfin watches. Once imported and the torrent has stopped seeding,
# *arr removes the torrent from qBittorrent (`removeCompletedDownloads` below).
# nixflix's downloadarr adds qBittorrent as the download client of every *arr (category = service name)
{
  nixflix.torrentClients.qbittorrent.enable = true;
  # outside nixflix.stateDir (nixpkgs' default)
  aln.impermanence.dirs = [ config.services.qbittorrent.profileDir ];

  # nixflix means to pin the uid, but its `mkForce { ... } // { uid = ...; }` puts uid outside the override, so
  # it's dropped (and dynamically allocated). Same priority as nixflix's mkForce, so both get merged
  users.users.qbittorrent = lib.mkForce { uid = config.nixflix.globals.uids.qbittorrent; };

  # not in nixflix's qbittorrent submodule options, so set on the nixpkgs module directly
  services.qbittorrent.serverConfig = {
    # Stop seeding at ratio 1, or after 30 min without uploading to anyone, whichever comes first
    # (ShareLimitAction defaults to Stop). *arr only removes a torrent once it has reached its seed limit and
    # is stopped
    BitTorrent.Session = {
      GlobalMaxRatio = 1;
      GlobalMaxInactiveSeedingMinutes = 30;
    };

    # No login from localhost (*arr) or the LAN; caddy is a trusted proxy, so requests through it are
    # checked against the real client ip (X-Forwarded-For) instead of 127.0.0.1
    Preferences.WebUI = {
      LocalHostAuth = false;
      AuthSubnetWhitelistEnabled = true;
      AuthSubnetWhitelist = "192.168.0.0/16, 10.0.0.0/8";
      ReverseProxySupportEnabled = true;
      TrustedReverseProxiesList = "127.0.0.1";

      AlternativeUIEnabled = true; # nicer webui
      RootFolder = "${pkgs.vuetorrent}/share/vuetorrent";
    };
  };

  nixflix.downloadarr.qbittorrent = {
    # remove from qBittorrent once imported and done seeding (deletes the copy in downloads/,
    # the hardlinked library file stays)
    removeCompletedDownloads = true;
    removeFailedDownloads = true;
  };
}
