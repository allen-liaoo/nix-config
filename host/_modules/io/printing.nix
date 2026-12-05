{
  lib,
  config,
  ...
}:

lib.mkIf (config.aln.io.enable) {
  # enable CUPS
  services.printing = {
    enable = true;
    browsing = true;
  };

  # automatic printer discovery
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  aln.impermanence.dirs = [
    "/var/lib/cups"
  ];
}
