{
  aln.host.name = "theseus";
  aln.de = {
    enable = true;
    greeter.configFollowsUser = "allenl";
  };
  aln.io.enable = true;
  aln.wireguard.enable = true; # client
  aln.fs.btrfs.rootVolume.subvolume = {
    "@" = { };
    "@home" = { };
  };

  aln.users.allenl = {
    isNormalUser = true;
    group = "allenl";
    extraGroups = [ "wheel" "i2c" "input" "uinput" ];
  };
}
