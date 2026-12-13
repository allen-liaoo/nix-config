{ config, ... }:

let
  ssid = "TP-Link_CF39";
  dns = "1.1.1.1;1.0.0.1;8.8.8.8;8.8.4.4;"; # trailing ";"!
in
{
  # NetworkManager (nmtui/nmcli) manages all interfaces
  networking.networkmanager = {
    ensureProfiles = {
      profiles.home_uv = {
        connection = {
          id = "home_uv";
          type = "wifi";
        };
        wifi = {
          mode = "infrastructure";
          inherit ssid;
        };
        wifi-security = {
          key-mgmt = "wpa-psk";
          psk = "$PASSWD_HOME_UV";
        };
        ipv4 = {
          method = "auto";
          inherit dns;
          ignore-auto-dns = true; # use static DNS above
        };
        ipv6.method = "auto";
      };
      environmentFiles = [ config.sops.templates."nm-secrets-env".path ];
    };
  };

  # Services order after network-online
  systemd.targets.network-online.wantedBy = [ "multi-user.target" ];

  networking.firewall.enable = true;
  networking.nftables.enable = true; # aln.netns
  networking.firewall.filterForward = true; # forward only what's allowed (aln.netns, port forwards)
  networking.nat.externalInterface = "wlo1"; # uplink for aln.netns egress and port forwards

  sops.templates."nm-secrets-env".content = ''
    PASSWD_HOME_UV=${config.sops.placeholder."passwd_home"}
  '';

  sops.secrets."passwd_home" = {
    sopsFile = config.aln.lib.relToRoot "secrets/host/wifi_passwd.yaml";
    key = "home_uv";
  };
}
