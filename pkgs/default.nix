{
  pkgs,
  lib,
  inputs, # tack inputs, also the `inputs` callPackage arg (inputs._meta.<name> holds a pin's lock metadata)
}:

let
  callPackage = pkgs.newScope { inherit inputs; };
in
lib.pipe ./. [
  builtins.readDir
  (lib.filterAttrs (n: t: t == "directory" || (n != "default.nix" && lib.hasSuffix ".nix" n)))
  (lib.mapAttrs' (
    n: t:
    if t == "directory" then
      {
        name = n;
        value = import ./${n} { inherit pkgs inputs; };
      }
    else 
      {
        name = lib.removeSuffix ".nix" n;
        value = callPackage ./${n} { };
      }
  ))
]
