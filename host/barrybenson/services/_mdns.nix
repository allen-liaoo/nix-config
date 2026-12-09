# unreliable, disabled
{
  config,
  lib,
  pkgs,
  ...
}:

# mDNS names for caddy vhosts (e.g. nixflix's http://<subdomain>.<hostname>.local, see default.nix): avahi
# publishes the hostname itself, and we publish an extra address record for every other *.local vhost name
# (avahi-alias-<name>)
let
  # caddy site address(es) -> hostnames, e.g. "http://a.local:80, b.local" -> [ "a.local" "b.local" ], ":80" -> [ ]
  hostsOf =
    address:
    lib.pipe address [
      (lib.splitString ",")
      (map (a: builtins.match "([a-z]+://)?([^:/]+).*" (lib.trim a)))
      (lib.filter (m: m != null))
      (map (m: lib.elemAt m 1))
    ];

  names = lib.pipe config.services.caddy.virtualHosts [
    (lib.mapAttrsToList (name: vhost: [ name ] ++ vhost.serverAliases))
    lib.concatLists
    (lib.concatMap hostsOf)
    (lib.filter (h: lib.hasSuffix ".local" h && h != "${config.networking.hostName}.local"))
    lib.unique
  ];
in
{
  # Advertise on the LAN
  services.avahi = {
    enable = true;
    openFirewall = true; # udp 5353
    settings = {
      publish = {
        "disable-publishing" = false;
        "disable-user-service-publishing" = false; # allow publishing over D-Bus, needed by avahi-publish (aliases below)
        "publish-addresses" = true;
      };
    };
  };

  # Re-publish aliases when the ip may have changed (new DHCP lease, reconnect)
  networking.networkmanager.dispatcherScripts = [
    {
      source = pkgs.writeShellScript "restart-avahi-aliases" ''
        case "$2" in
          up|dhcp4-change)
            ${config.systemd.package}/bin/systemctl try-restart 'avahi-alias-*.service' ;;
        esac
      '';
    }
  ];

  systemd.services = lib.listToAttrs (
    map (
      name:
      # avahi-alias-<subdomain> for <subdomain>.<hostname>.local, else avahi-alias-<name without .local>
      lib.nameValuePair "avahi-alias-${
        lib.pipe name [
          (lib.removeSuffix ".${config.networking.hostName}.local")
          (lib.removeSuffix ".local")
        ]
      }" {
        description = "Publish ${name} via mDNS";
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        after = [
          "network-online.target"
          "avahi-daemon.service"
        ];
        requires = [ "avahi-daemon.service" ];
        path = with pkgs; [
          iproute2
          gnused
          avahi
        ];
        # source ip of the default route = LAN ip, whatever the interface
        script = ''
          ip=$(ip -4 route get 1.1.1.1 | sed -n 's/.* src \([0-9.]*\).*/\1/p')
          [ -n "$ip" ] || { echo "no LAN ip yet"; exit 1; }
          exec avahi-publish --address --no-reverse "${name}" "$ip"
        '';
        serviceConfig = {
          Restart = "always";
          RestartSec = 5;
        };
      }
    ) names
  );
}
