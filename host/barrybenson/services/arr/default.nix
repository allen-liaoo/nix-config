{ config, ... }:

{
  nixflix = {
    enable = true;
    # @media subvolume (see disko.nix)
    # downloads (downloads/) and library (library/{tv,movies}) on the same fs so *arr hardlinks instead of copying
    mediaDir = "/srv/media/library";
    downloadsDir = "/srv/media/downloads";
    stateDir = "/var/lib/nixflix";

    # reverse proxy: http://<service>.<wireguard.domain> -> service, for WireGuard peers (caddy.nix; names: host/_modules/wireguard/dns.nix)
    caddy.enable = true;
  };
  # each service in its own network namespace (aln.netns: <service>.nix, caddy.nix)
  aln.netns.enable = true;

  # nixflix's tmpfiles set the owner/mode of each service's state dir inside
  # /srv/media should NOT be listed: it's its own top-level subvolume (already persistent), and a persist bind
  # mount would shadow it (impermanence's /etc srv-media.mount overrides the fstab one from disko)
  aln.impermanence.dirs = [ config.nixflix.stateDir ];
}
