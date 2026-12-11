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
      domain = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "example.com";
        description = "Public domain whose apex and subdomains point at this host's public IP, if it has one";
      };
    };
  };
}
