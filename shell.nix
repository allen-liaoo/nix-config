{
  inputs,
  lib,
  hostNames,
  homeEntries,
}:
system:
(
  let
    pkgs = inputs.nixpkgs.legacyPackages.${system};

    # Build a nixvim shell for a given host/system
    mkDevShell =
      {
        hostName,
        hmName ? "", # homeConfigurations attribute name
      }:
      let
        nvimxModule = {
          nvimx.preset.nix = {
            enable = true;
            nixd = {
              nixpkgsName = "nixpkgs";
              nixosConfKey = hostName; # would like to disable this but nixd does not support it
              hmConfKey = hmName;
            };
          };
          nvimx.preset.configs.enable = true;
        };

        nixvimPkg = inputs.alnpkgs.inputs.nvimx.makeNvimxWithModule system nvimxModule;
      in
      pkgs.mkShell {
        packages = [ nixvimPkg ];
      };

    # NixOS host shells: dev-hostname
    nixosShells = lib.listToAttrs (
      map (hostName: {
        name = "dev-${hostName}";
        value = mkDevShell { inherit hostName; };
      }) hostNames
    );

    # Home-manager user shells: dev-<user>@<host>, or dev-<user> for generic users
    homeShells = lib.listToAttrs (
      map (
        { name, hostName, ... }:
        {
          name = "dev-${name}";
          value = mkDevShell {
            # generic users have no host; nixd still needs some NixOS config key
            hostName = if hostName != null then hostName else lib.head hostNames;
            hmName = name;
          };
        }
      ) homeEntries
    );
  in
  nixosShells
  // homeShells
  // {
    default = pkgs.mkShell {
      packages = with pkgs; [
        age
        sops
        ssh-to-age
        nvfetcher
      ];
    };
  }
)
