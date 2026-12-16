{
  config,
  ...
}:

let
  topo = config.aln.topology;
in
{
  services.fail2ban = {
    enable = true;
    ignoreIP = [ topo.wireguard.subnet ];
  };
  aln.impermanence.dirs = [ "/var/lib/fail2ban" ]; # ban database, so bans survive reboots
}
