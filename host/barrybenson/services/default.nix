{ config, ... }:

# Media stack, managed by nixflix: it creates the users (static uids), the "media" group,
# state dirs, media dirs, reverse proxy vhosts, and configures the services (and their links to each other)
# through their APIs.
# API keys/passwords are sops secrets in secrets/host/barrybenson/nixflix.yaml (see each service)
{
  nixflix = {
    enable = true;
    # @media subvolume (see disko.nix)
    # downloads (downloads/) and library (library/{tv,movies}) on the same fs so *arr hardlinks instead of copying
    mediaDir = "/srv/media/library";
    downloadsDir = "/srv/media/downloads";
    stateDir = "/var/lib/nixflix";

    # LAN reverse proxy: http://<service>.<hostname>.local -> service on localhost (names via mDNS, see mdns.nix)
    caddy = {
      enable = true;
      domain = "${config.networking.hostName}.local";
    };
  };
  networking.firewall.allowedTCPPorts = [ 80 ];

  # nixflix's tmpfiles set the owner/mode of each service's state dir inside
  # /srv/media should NOT be listed: it's its own top-level subvolume (already persistent), and a persist bind
  # mount would shadow it (impermanence's /etc srv-media.mount overrides the fstab one from disko)
  aln.impermanence.dirs = [ config.nixflix.stateDir ];
}
