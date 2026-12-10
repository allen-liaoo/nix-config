{ config, ... }:

{
  nixflix = {
    enable = true;
    # @media subvolume (see disko.nix)
    # downloads (downloads/) and library (library/{tv,movies}) on the same fs so *arr hardlinks instead of copying
    mediaDir = "/srv/media/library";
    downloadsDir = "/srv/media/downloads";
    stateDir = "/var/lib/nixflix";

    # LAN reverse proxy: http://<service>.<hostname>.lan -> service on localhost (domain and names: dns.nix)
    caddy.enable = true;
  };
  networking.firewall.allowedTCPPorts = [ 80 ];

  # nixflix's tmpfiles set the owner/mode of each service's state dir inside
  # /srv/media should NOT be listed: it's its own top-level subvolume (already persistent), and a persist bind
  # mount would shadow it (impermanence's /etc srv-media.mount overrides the fstab one from disko)
  aln.impermanence.dirs = [ config.nixflix.stateDir ];
}
