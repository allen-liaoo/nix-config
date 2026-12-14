{
  aln.host.name = "barrybenson";
  aln.impermanence.enable = true;
  aln.wireguard.enable = true; # server
  aln.fs.btrfs.rootVolume.subvolume = {
    "@containers" = { };
  };

  aln.users.al = {
    isNormalUser = true;
    group = "al";
    extraGroups = [
      "wheel"
      "input"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPevSDBLs3jQWYE8sq2Dx6S2qQ4VzpKn5RvS1zXkGfiW wcliaw610@gmail.com" # allenl can remote into al
    ];
  };
}
