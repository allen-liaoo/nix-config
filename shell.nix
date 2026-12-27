{
  sources,
  lib,
  hostNames,
  homeEntries,
  alnPkgs,
}:
system:
(
  let
    pkgs = sources.nixpkgs.legacyPackages.${system};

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

        nixvimPkg = sources.nvimx.makeNvimxWithModule system nvimxModule;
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
    secrets = pkgs.mkShell {
      packages = with pkgs; [
        age
        sops
        ssh-to-age
      ];
    };
    shell = pkgs.mkShell {
      # bundled tools on PATH
      packages = with lib; pipe alnPkgs.shell.configuration.tools [
        (mapAttrs (_: t: t.package))
        (filterAttrs (_: p: p != null))
        attrValues
      ];
      # only when interactive, so `nix develop -c <cmd>` still runs <cmd>
      shellHook = "[[ $- == *i* ]] && exec ${lib.getExe alnPkgs.shell}";
    };
  }
)
