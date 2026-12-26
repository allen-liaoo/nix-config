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
    # https://github.com/TRaSH-Guides/Guides/blob/master/docs/json/radarr/quality-profile-groups/groups.json
    config.radarr."radarr".quality_profiles = [
      {
        # standard
        name = "WEB 1080p";
        trash_id = "e8c5acb741363a0dbda67d3978f4912f";
        min_format_score = -100; # admit the -50 formats below, still reject -10000 bans
        min_upgrade_format_score = 10000;
        # guide allows only WEB; Bluray as fallback for titles without a WEB release
        qualities = [
          { name = "WEB 1080p"; qualities = [ "WEBDL-1080p" "WEBRip-1080p" ]; }
          { name = "Bluray-1080p"; }
        ];
      }
    ];
    # trash IDs from github:TRaSH-Guides docs/json/radarr/cf/
    config.radarr."radarr".custom_formats = [
      # soften "Unwanted" bans (guide default -10000) to lose to clean releases but still be grabbed
      {
        trash_ids = [
          "f537cf427b64c38c8e36298f657e4828" # Scene
          "ae9b7c9ebde1f3bd336a8cbd1ec4c5e5" # No-RlsGroup
          "7357cf5161efbf8c4d5d0c30b4815ee2" # Obfuscated
          "5c44f52a8714fdd79bb4d98e2673be1f" # Retags
          "b6832f586342ef70d9c128d40c07b872" # Bad Dual Groups
          "cae4ca30163749b891686f95532519bd" # AV1
          "dc98083864ea246d05a42df0d05f81cc" # x265 (HD)
          "839bea857ed2c0a8e084f3cbdbd65ecb" # x265 (no HDR/DV)
          "90a6f9a284dff5103f6346090e6280c8" # LQ
          "e204b80c87be9497a8a6eaff48f72905" # LQ (Release Title)
        ];
        assign_scores_to = [ { name = "WEB 1080p"; score = -50; } ];
      }
    ];
    # https://github.com/TRaSH-Guides/Guides/blob/master/docs/json/sonarr/quality-profile-groups/groups.json
    config.sonarr."sonarr".quality_profiles = [
      {
        # standard
        name = "WEB-1080p";
        trash_id = "72dae194fc92bf828f32cde7744e51a1";
        min_format_score = -100; # admit the -50 formats below, still reject -10000 bans
        min_upgrade_format_score = 10000;
        # guide allows only WEB; Bluray/HDTV as fallback for shows without a WEB release
        qualities = [
          { name = "WEB 1080p"; qualities = [ "WEBDL-1080p" "WEBRip-1080p" ]; }
          { name = "Bluray-1080p"; }
          { name = "HDTV-1080p"; }
        ];
      }
    ];
    # trash IDs from github:TRaSH-Guides docs/json/sonarr/cf/
    config.sonarr."sonarr".custom_formats = [
      # soften "Unwanted" bans (guide default -10000) to lose to clean releases but still be grabbed
      {
        trash_ids = [
          "1b3994c551cbb92a2c781af061f4ab44" # Scene
          "82d40da2bc6923f41e14394075dd4b03" # No-RlsGroup
          "e1a997ddb54e3ecbfe06341ad323c458" # Obfuscated
          "06d66ab109d4d2eddb2794d21526d140" # Retags
          "32b367365729d530ca1c124a0b180c64" # Bad Dual Groups
          "15a05bc7c1a36e2b57fd628f8977e2fc" # AV1
          "47435ece6b99a0b477caf360e79ba0bb" # x265 (HD)
          "9b64dff695c2115facf1b6ea59c9bd07" # x265 (no HDR/DV)
          "9c11cd3f07101cdba90a2d81cf0e56b4" # LQ
          "e2315f990da2e2cbfc9fa5b7a6fcfe48" # LQ (Release Title)
        ];
        assign_scores_to = [ { name = "WEB-1080p"; score = -50; } ];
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
