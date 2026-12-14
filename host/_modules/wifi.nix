{
  lib,
  config,
  ...
}:

# A NetworkManager profile for each wifi network this host connects to (hosts.<host>.wifi in topology/config.nix),
# named after the network. Hosts add to a profile from their own config, e.g.
# `networking.networkmanager.ensureProfiles.profiles.<network>.ipv4.ignore-auto-dns = true;`
#
# Below profiles are generated as .nmconnection files in /run/NetworkManager/system-connections (or /etc/NetworkManager/system-connections?)
# Reference: https://networkmanager.dev/docs/api/latest/nm-settings-keyfile.html
# NM setting reference: https://networkmanager.dev/docs/api/latest/nm-settings-nmcli.html
# Note that .nmconnection files, and hence below attrSets, should use aliases:
# 802-3-ethernet = ethernet
# 802-11-wireless = wifi
# 802-11-wireless-security = wifi-security
# (nm setting key = .nmconnection key)
# NOTE: trailing ":" is important in "list of ..." fields
let
  topo = config.aln.topology;
  networks = lib.genAttrs (topo.hosts.${topo.hostName}.wifi or [ ]) (n: topo.networks.${n}.wifi);
  secured = lib.filterAttrs (_: w: w.psk != null) networks;

  secret = w: "passwd_${w.psk}";
  envVar = w: "PASSWD_${lib.toUpper w.psk}";
in
{
  config = lib.mkIf (networks != { }) {
    networking.networkmanager.ensureProfiles = {
      profiles = lib.mapAttrs (
        name: w:
        {
          connection = {
            id = name;
            type = "wifi";
          };
          wifi = {
            mode = "infrastructure";
            inherit (w) ssid;
          };
          ipv4.method = "auto";
          ipv6.method = "auto";
        }
        // lib.optionalAttrs (w.psk != null) {
          wifi-security = {
            key-mgmt = "wpa-psk";
            psk = "$" + envVar w; # defined in environmentFiles
          };
        }
      ) networks;

      # Fine to use env vars since the generated .nmconnection files are not in store
      #
      # NOTE: DO NOT RECOMMEND USING ensureProfiles.secrets (which uses nm-file-secret-agent)
      # as it is unreliable especially if nmcli is called with a different user than the one who runs the agent (root)
      # See: https://github.com/lilioid/nm-file-secret-agent/issues/4
      #
      # To use it: set flags indicate field is agent owned (i.e. wifi-security.psk-flags = 1)
      # And it runs a systemd service "nm-file-secret-agent"
      # Note that in ensureProfiles.secrets, match names dont use aliases like above
      environmentFiles = lib.mkIf (secured != { }) [ config.sops.templates."nm-wifi-env".path ];
    };

    sops.secrets = lib.mapAttrs' (
      _: w:
      lib.nameValuePair (secret w) {
        sopsFile = config.aln.lib.relToRoot "secrets/host/wifi_passwd.yaml";
        key = w.psk;
      }
    ) secured;

    sops.templates."nm-wifi-env" = lib.mkIf (secured != { }) {
      content = lib.concatMapStrings (w: "${envVar w}=${config.sops.placeholder.${secret w}}\n") (
        lib.attrValues secured
      );
    };
  };
}
