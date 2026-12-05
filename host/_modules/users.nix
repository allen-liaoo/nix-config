{
  lib,
  config,
  options,
  ...
}:

{
  options = {
    aln = {
      # Same type as users.users, but evaluated separately from only the definitions made here,
      # so reading it never depends on what third-party modules put into users.users
      users = lib.mkOption {
        type = options.users.users.type;
        default = { };
        description = "Accounts managed by my configs; definitions are forwarded to users.users.";
      };
      userGroups = lib.mkOption {
        type = with lib.types; listOf str;
        readOnly = true;
        description = "Every group referenced by a user (primary or extra).";
      };
    };

    # per-user defaults
    users.users = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            config.hashedPasswordFile = lib.mkIf (config.sops.secrets ? "passwd_${name}") (
              lib.mkDefault config.sops.secrets."passwd_${name}".path
            );
          }
        )
      );
    };
  };

  config = {
    # forward the raw definitions (with their priorities), not the evaluated values,
    # which would redefine every field (uid, home, shell, ...) at normal priority
    users.users = lib.modules.mkAliasAndWrapDefsWithPriority lib.id options.aln.users;

    # only from aln.users; see above
    aln.userGroups =
      config.aln.users
      |> lib.attrValues
      |> lib.concatMap (u: [ u.group ] ++ u.extraGroups)
      |> lib.filter (g: g != "")
      |> lib.unique;

    # required for sops-nix to use sops-install-secrets-for-users.service instead of an activation script
    # which is used for ordering services (i.e. with impermanence)
    services.userborn.enable = true;

    # userborn keeps UIDs/GIDs stable by reading its previous passwd/group, so they must persist.
    # Otherwise system users without a static uid are reallocated each boot and lose
    # access to their persisted state. 
    # Can't persist /etc/passwd itself: userborn umounts it to write it.
    # /var/lib/nixos is in pathsNeededForBoot, so it's bind mounted in initrd, before userborn runs
    services.userborn.passwordFilesLocation = lib.mkIf config.aln.impermanence.enable "/var/lib/nixos";

    users.mutableUsers = false;

    # ensure every group referenced by a user (primary or extra) exists
    users.groups = lib.genAttrs config.aln.userGroups (_: { });

    # account service
    services.accounts-daemon.enable = config.aln.de.enable;

    # enable sudoers to use some commands without sudo
    security.sudo = {
      enable = true;
      extraRules = [
        {
          groups = [ "wheel" ];
          commands = [
            {
              command = "/run/current-system/sw/bin/systemctl suspend";
              options = [ "NOPASSWD" ];
            }
            {
              command = "/run/current-system/sw/bin/shutdown";
              options = [ "NOPASSWD" ];
            }
            {
              command = "/run/current-system/sw/bin/reboot";
              options = [ "NOPASSWD" ];
            }
            {
              command = "/run/current-system/sw/bin/poweroff";
              options = [ "NOPASSWD" ];
            }
          ];
        }
      ];
    };
  };
}
