# To add a new user, add
# username = userConfig {
#   password = "generated_password";
# };
# Then nixos-switch to create the user
# only commit after removing the generated password (fallsback to placeholder, which won't be applied)
{
  lib,
  ...
}:

let 
  userConfig = override: lib.mkMerge [
    {
      mutable = false;
      password = lib.mkDefault "PLACEHOLDER";
      policy = {
        enableLiveTvManagement = false;
        enableLyricManagement  = false;
        enableMediaConversion = false;
        enableSubtitleManagement = true;
        enableContentDownloading = false;
        loginAttemptsBeforeLockout = 10; # null: no limit
      };
    }
    override
  ];
in
{
  nixflix.jellyfin.users = {
    atina = userConfig { };
    isali = userConfig { };
    jim = userConfig { };
    kenny = userConfig { };
    guest = { 
      mutable = false;
      password = "PLACEHOLDER";
      policy = {
        enableLiveTvAccess = false;
        enableLiveTvManagement = false;
        enableLyricManagement  = false;
        enableMediaConversion = false;
        enableSubtitleManagement = false;
        syncPlayAccess = "None";
        isHidden = true;
        allowedTags = [ "guest" ];
      };
    };
  };
}
