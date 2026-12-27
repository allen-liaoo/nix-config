{
  pkgs,
  lib,
  sources, # tack pins (see default.nix), also the `sources` callPackage arg; sources._meta.<name> holds lock metadata
}:

let
  callPackage = pkgs.newScope { inherit sources; };
in
lib.pipe ./. [
  builtins.readDir
  (lib.filterAttrs (n: t: t == "directory" || (n != "default.nix" && lib.hasSuffix ".nix" n)))
  (lib.mapAttrs' (
    n: t:
    if t == "directory" then
      {
        name = n;
        value = import ./${n} { inherit pkgs sources; };
      }
    else 
      {
        name = lib.removeSuffix ".nix" n;
        value = callPackage ./${n} { };
      }
  ))
]
