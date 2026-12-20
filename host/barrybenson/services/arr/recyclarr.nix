{
  lib,
  config,
  ...
}:

{
  nixflix.recyclarr = {
    enable = true;
    # delete every other quality profile after moving their
    # series/movies to the managed one
    cleanupUnmanagedProfiles= {
      enable = true;
      managedProfiles = [ "WEB 1080p" "WEB-1080p" ];
    };

    # override default trash guides quality profiles to be less restrictive
    # https://github.com/TRaSH-Guides/Guides/blob/ad51d41631eaafa867fdc576ecd50dab435ac194/docs/json/radarr/quality-profile-groups/groups.json
    config.radarr."radarr".quality_profiles = [
      {
        # standard
        name = "WEB 1080p";
        trash_id = "e8c5acb741363a0dbda67d3978f4912f";
        min_format_score = 50;
        min_upgrade_format_score = 10000;
      }
    ];
    # https://github.com/TRaSH-Guides/Guides/blob/ad51d41631eaafa867fdc576ecd50dab435ac194/docs/json/sonarr/quality-profile-groups/groups.json
    config.sonarr."sonarr".quality_profiles = [
      {
        # standard
        name = "WEB-1080p";
        trash_id = "72dae194fc92bf828f32cde7744e51a1";
        min_format_score = 50;
        min_upgrade_format_score = 10000;
      }
    ];
  };

  aln.netns.namespaces.recyclarr = {
    id = 9;
    talksTo = [
      "sonarr"
      "radarr"
    ];
  };
  systemd.services.recyclarr.networkNamespace = "recyclarr";
  systemd.services.recyclarr-cleanup-profiles.networkNamespace = "recyclarr";

  # nixpkgs hardcodes the dir, StateDirectory is the only place it's exposed
  aln.impermanence.dirs = [ "/var/lib/${config.systemd.services.recyclarr.serviceConfig.StateDirectory}" ];
}
