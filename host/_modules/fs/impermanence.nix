{
  lib,
  inputs,
  options,
  config,
  ...
}:

# CRITICAL ASSUMPTIONS OF THIS MODULE:
# - Root of btrfs partition (not OS root) is labeled "btrfsroot"
# - Root subvolume (mapped to /) is named "@"
# - /nix is in a toplevel subvolume

# Note:
# Impermanence only wipes the root subvolume on boot,
# any other top level subvolumes (declared in disko.nix) will persist
# - If data is large and noisy, put it in its own top level subvolume (i.e. @containers, @snapshots)
# - Otherwise, if it is meaningful for system state, put in root volume and persist (i.e. /etc/ssh, /var/lib/nixos)
# In other words, all subvolumes one wants to persist does not have the root subvolume @ as its parent (ok: another top level subvolume)
let
  disk_root = "btrfsroot";
  root_subvol = "@";
  persistOpts =  options.environment.persistence.type.getSubOptions [];
  forward = lib.modules.mkAliasAndWrapDefsWithPriority (x: x);
in
{
  imports = [
    inputs.impermanence.nixosModules.impermanence
  ];

  options.aln.impermanence = {
    enable = lib.mkEnableOption "impermanence";
    dirs  = lib.mkOption { type = persistOpts.directories.type; default = [ ]; };
    files = lib.mkOption { type = persistOpts.files.type; default = [ ]; };
  };

  config = lib.mkIf config.aln.impermanence.enable {
    # below paths shoud only contain data that are under root subvolume
    # NOTE: do not persist both a file and its parent directory
    environment.persistence."/persist" = {
      enable = true;
      hideMounts = true;
      directories = lib.mkMerge [
        (forward options.aln.impermanence.dirs)
        ([
          "/var/lib/nixos" # nixos state

          "/var/log" # system logs
          "/var/lib/systemd/coredump" # crash dumps
          "/var/lib/systemd/timers"
        ]
        ++ lib.optionals config.systemd.network.enable [
          "/var/lib/systemd/network"
        ]
        ++ (
          config.users.users
          |> lib.filterAttrs (_: u: u.createHome && lib.hasPrefix "/home/" u.home)
          |> lib.mapAttrsToList (name: u:
            {
              directory = u.home;
              user = u.name;
              group = u.group;
              mode = u.homeMode; # "700" default
            })
        ))
      ];

      files = lib.mkMerge [
        (forward options.aln.impermanence.files)
        [
          "/etc/machine-id" # stable machine identity
        ]
      ];

      # For each user using impermanence: persist specific directories
      # TODO: Not working!! Can't get home-manager state to persist for some reason,
      # and it's not trivial to widen or narrow persistence
      # also may need systemd service to auto activate home manager; not desirable
      #users = lib.mergeAttrsList (name: user: {
        #${name} = {
          #directories = [
            #{ directory = ".ssh"; mode = "0700"; }
            #{ directory = ".config/sops"; mode = "0700"; }
            #"nix-config"

            ## Supposedly these saves home manger state
            #".local/state/nix"
            #".local/state/home-manager"
          #];
          #files = [];
        #};
      #}) config.users.users);
    };

    # Reset root subvolume on boot
    # this is better than a initrd script because it allows us to specify service orders
    # https://www.notashelf.dev/posts/impermanence
    # https://www.mankier.com/7/bootup
    boot.initrd.supportedFilesystems = [ "btrfs" ];
    boot.initrd.systemd = {
      services.impermanence = {
        description = "Wipe BTRFS root subvolume on boot";
        wantedBy = [ "initrd.target" ]; # technically unnecessary as this is after sysroot.mount
        before = [
          "sysroot.mount" # before /sysroot is mounted so we can wipe

          # IMPORTANT to make impermanence work with sops-nix without forcing it to read secrets/keys from /persist
          "sops-install-secrets.service"
          "sops-install-secrets-for-users.service" # need services.userborn.enable = true (see users.nix)
        ];
        # need btrfs partition to be mounted
        after = [
          "dev-disk-by\\x2dlabel-${disk_root}.device"
          #"systemd-cryptsetup@end.service" # luks
        ];
        requires = [ "dev-disk-by\\x2dlabel-${disk_root}.device" ];
        unitConfig.DefaultDependencies = "no";
        serviceConfig.Type = "oneshot";
        script = ''
          # Mount the raw btrfs top-level somewhere temporary
          mkdir /btrfs_tmp
          mount /dev/disk/by-label/${disk_root} /btrfs_tmp

          # If a previous root subvolume exists, archive it with a timestamp
          if [[ -e /btrfs_tmp/${root_subvol} ]]; then
            mkdir -p /btrfs_tmp/old_roots
            timestamp=$(date --date="@$(stat -c %Y /btrfs_tmp/${root_subvol})" "+%Y-%m-%-d_%H:%M:%S")
            mv /btrfs_tmp/${root_subvol} "/btrfs_tmp/old_roots/$timestamp"
          fi

          # Delete archived roots older than 14 days
          for i in $(find /btrfs_tmp/old_roots/ -maxdepth 1 -mtime +14); do
            btrfs subvolume delete --recursive "$i"
          done

          # Create a fresh empty root subvolume for this boot
          btrfs subvolume create /btrfs_tmp/${root_subvol}
          umount /btrfs_tmp
          # Now NixOS mounts this fresh /root subvolume as /
        '';
      };
    };

    # Need to mark all btrfs subvolumes who are source or target of persistence bind mounts as neededForBoot
    # Otherwiswe there will be no subvolume to bind mount from/to
    fileSystems."/persist".neededForBoot = true;
  };
}
