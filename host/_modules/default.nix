{
  lib,
  ...
}:

{
  options.aln = {
    host = {
      name = lib.mkOption {
        type = lib.types.str;
      };
      # network facts (LAN address, domains, WireGuard): topology/config.nix, read as config.aln.topology.self
    };
  };
}
