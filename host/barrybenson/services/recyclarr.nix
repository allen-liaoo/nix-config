{ config, ... }:

# Syncs TRaSH Guides quality profiles/custom formats into Sonarr/Radarr (daily, recyclarr.timer).
# nixflix fills in base_url/api_key and the profiles (WEB-1080p (Alternative), SQP-1 (1080p))
{
  nixflix.recyclarr = {
    enable = true;
    # delete every other quality profile (Sonarr/Radarr's built-in Any, HD-1080p, ...), after moving their
    # series/movies to the managed one
    cleanupUnmanagedProfiles.enable = true;
  };

  # guide git clones + the cache of which custom formats recyclarr created (needed by nixflix's
  # delete_old_custom_formats). nixpkgs hardcodes the dir, StateDirectory is the only place it's exposed
  aln.impermanence.dirs = [ "/var/lib/${config.systemd.services.recyclarr.serviceConfig.StateDirectory}" ];
}
