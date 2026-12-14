{ config, lib, ... }:

let
  dns = "1.1.1.1;1.0.0.1;8.8.8.8;8.8.4.4;"; # trailing ";"!
in
{
  # NetworkManager (nmtui/nmcli) manages all interfaces; wifi profiles from topology/config.nix (aln wifi.nix),
  # with static DNS instead of the router's
  networking.networkmanager.ensureProfiles.profiles = lib.genAttrs config.aln.topology.self.wifi (_: {
    ipv4 = {
      inherit dns;
      ignore-auto-dns = true;
    };
  });

  # Services order after network-online
  systemd.targets.network-online.wantedBy = [ "multi-user.target" ];

  networking.firewall.enable = true;
  networking.nftables.enable = true; # aln.netns
  networking.firewall.filterForward = true; # forward only what's allowed (aln.netns, port forwards)
  networking.nat.externalInterface = "wlo1"; # uplink for aln.netns egress and port forwards
}
