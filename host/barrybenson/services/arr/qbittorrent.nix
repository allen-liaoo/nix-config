{
  config,
  lib,
  pkgs,
  ...
}:

let
  ns = config.aln.netns.namespaces;
  wg = import (config.aln.lib.relToRoot "host/_modules/wireguard/_peers.nix");
in
{
  nixflix.torrentClients.qbittorrent = {
    enable = true;
    serverConfig.Preferences.WebUI.Address = ns.qbittorrent.address;
  };
  # outside nixflix.stateDir (nixpkgs' default)
  aln.impermanence.dirs = [ config.services.qbittorrent.profileDir ];

  aln.netns.namespaces.qbittorrent = {
    id = 7;
    tcpPorts = [ config.nixflix.torrentClients.qbittorrent.webuiPort ];
  };
  systemd.services.qbittorrent.networkNamespace = "qbittorrent";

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

    # outbound only: UPnP/NAT-PMP can't reach the router from the namespace, and nothing is forwarded
    Network.PortForwardingEnabled = false;

    # No login for *arr and prowlarr (connecting from their namespaces) or WireGuard peers; caddy is a trusted proxy, so
    # requests through it are checked against the real client ip (X-Forwarded-For)
    Preferences.WebUI = {
      LocalHostAuth = false;
      AuthSubnetWhitelistEnabled = true;
      AuthSubnetWhitelist = lib.concatStringsSep ", " [
        wg.subnet
        ns.sonarr.address
        ns.radarr.address
        ns.prowlarr.address
      ];
      ReverseProxySupportEnabled = true;
      TrustedReverseProxiesList = ns.caddy.address;
      UseUPnP = false;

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
