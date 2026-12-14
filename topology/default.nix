{ lib, config, ... }:

# config.aln.topology: the network described in config.nix, typed by options.nix and checked here.
# Imported for every NixOS host and Home-Manager user (flake.nix's configModule)
let
  cfg = config.aln.topology;
  wgServer = cfg.hosts.${cfg.wireguard.server} or null;
  wgIps = lib.concatMap (h: lib.optional (h.wireguard != null) h.wireguard.ip) (lib.attrValues cfg.hosts);
in
{
  imports = [ ./options.nix ];

  config = {
    aln.topology = import ./config.nix;

    assertions =
      lib.concatLists (
        lib.mapAttrsToList (
          n: h:
          [
            {
              assertion = h.lan == null || (cfg.networks.${h.lan.network}.subnet or null) != null;
              message = "aln.topology: hosts.${n}.lan.network must name a network with a subnet in topology/config.nix";
            }
          ]
          ++ map (w: {
            assertion = (cfg.networks.${w}.wifi or null) != null;
            message = "aln.topology: hosts.${n}.wifi: ${w} isn't a network with wifi in topology/config.nix";
          }) h.wifi
        ) cfg.hosts
      )
      ++ [
        {
          assertion = wgServer != null && wgServer.wireguard != null && wgServer.domain != null;
          message = "aln.topology: wireguard.server must be a host with a wireguard address and a domain (its endpoint)";
        }
        {
          assertion = lib.allUnique wgIps;
          message = "aln.topology: WireGuard addresses must be unique";
        }
      ];
  };
}
