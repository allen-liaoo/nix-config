{
  lib,
  config,
  pkgs,
  ...
}:

let
  # whose ~/.joinnow eduroam certs (scripts/securew2-joinnow) wpa_supplicant needs to see;
  eduroamUser = "allenl";
in
{
  networking.networkmanager = {
    logLevel = "INFO";
    # wifi profiles: topology/config.nix (aln wifi.nix); WireGuard tunnel to barrybenson: aln.wireguard.
    # OSU eduroam is intentionally NOT declared: it's fully managed by `scripts/securew2-joinnow` (see that
    # directory's README), which talks directly to NetworkManager over D-Bus to create/renew the connection.
    ensureProfiles.profiles.a16n.ipv6.addr-gen-mode = "default"; # phone
  };

  # wpa_supplicant.service runs with RootDirectory=/run/wpa_supplicant + ProtectHome=true,
  # so it can't see cert/key files under /home by default (fails with a misleading
  # "No such file or directory" from OpenSSL). eduroam's EAP-TLS cert/key (written by
  # scripts/securew2-joinnow into ~/.joinnow) need to be visible to it.
  #
  # ProtectHome=true mounts a shared, read-only, mode-000 placeholder over /home
  # (confirmed via /proc/<pid>/root/home). Because it's read-only, systemd can't
  # create the nested <user>/.joinnow directories needed to attach a BindReadOnlyPaths
  # mount underneath it - the bind silently never attaches, no matter how the host-side
  # directory chain is prepared. RootDirectory already isolates this unit from the real
  # filesystem almost entirely, so ProtectHome's extra masking of /home specifically is
  # redundant defense-in-depth here - turn off just that layer to unblock the bind.
  systemd.services.wpa_supplicant.serviceConfig = {
    ProtectHome = lib.mkForce false;
    ExecStartPre = [
      "+${pkgs.coreutils}/bin/mkdir -p /run/wpa_supplicant/home/${eduroamUser}/.joinnow"
      "+${pkgs.coreutils}/bin/chmod 755 /run/wpa_supplicant/home /run/wpa_supplicant/home/${eduroamUser} /run/wpa_supplicant/home/${eduroamUser}/.joinnow"
    ];
    BindReadOnlyPaths = [
      "/home/${eduroamUser}/.joinnow"
    ];
  };

  # disabled: barrybenson's services are reached as *.bb.lan (dnsmasq, over the WireGuard tunnel), not mDNS
  # # nss-mdns only resolves 2-label names (host.local) by default; allow multi-label
  # # names (e.g. sonarr.barrybenson.local) via the trailing full `mdns4` nss module
  # environment.etc."mdns.allow".text = ''
  #   .local.
  #   .local
  # '';
}
