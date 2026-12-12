{
  aln.host.name = "barrybenson";
  aln.host.domain = "allenl.xyz";
  aln.host.ip = "192.168.0.174"; # reserved in the router's DHCP settings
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
