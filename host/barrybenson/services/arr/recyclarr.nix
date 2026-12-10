{ config, ... }:

{
  nixflix.recyclarr = {
    enable = true;
    # delete every other quality profile after moving their
    # series/movies to the managed one
    cleanupUnmanagedProfiles.enable = true;
  };

  # nixpkgs hardcodes the dir, StateDirectory is the only place it's exposed
  aln.impermanence.dirs = [ "/var/lib/${config.systemd.services.recyclarr.serviceConfig.StateDirectory}" ];
}
