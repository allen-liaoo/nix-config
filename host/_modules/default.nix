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
      ip = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "192.168.0.174";
        description = "The host's fixed LAN IPv4 address (reserved in the router's DHCP settings), if it has one";
      };
    };
  };
}
