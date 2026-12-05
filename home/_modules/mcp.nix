{
  lib,
  pkgs,
  ...
}:

{
  programs.mcp = {
    enable = true;
    servers = {
      nix = {
        type = "local";
        command = lib.getExe pkgs.mcp-nixos;
      };
    };
  };
}
