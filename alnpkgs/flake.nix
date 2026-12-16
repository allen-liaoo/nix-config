{
  outputs =
    {
      self,
      nixpkgs,
      wrappers,
      nix-index-database,
      ...
    }@inputs:
    let
      forAllSystems = with nixpkgs.lib; genAttrs platforms.all;
      pkgsPerSystem = (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          lib = pkgs.lib;
          # fixpoint: packages can reference each other through alnPkgs
          alnPkgs =
            (import ./wrappers {
              inherit
                wrappers
                pkgs
                lib
                alnPkgs
                inputs
                ;
            })
            // (import ./pkgs { inherit pkgs lib; })
            // {
              comma = nix-index-database.packages.${system}.comma-with-db;
            };
        in
        alnPkgs
      );
    in
    {
      packages = forAllSystems pkgsPerSystem;
      legacyPackages = forAllSystems pkgsPerSystem;
      # add tools bundled in wrapped shell to dev env
      devShells = forAllSystems (
        system:
        let
          shell = (pkgsPerSystem system).shell;
        in
        {
          default = nixpkgs.legacyPackages.${system}.mkShell {
            # bundled tools on PATH
            packages = with nixpkgs.lib; pipe shell.configuration.tools [
              (mapAttrs (_: t: t.package))
              (filterAttrs (_: p: p != null))
              attrValues
            ];
            # only when interactive, so `nix develop -c <cmd>` still runs <cmd>
            shellHook = "[[ $- == *i* ]] && exec ${nixpkgs.lib.getExe shell}";
          };
        }
      );
      apps = forAllSystems (
        system:
        (
          with nixpkgs.lib;
          pipe system [
            pkgsPerSystem
            (filterAttrs (_: p: p ? meta && p.meta ? mainProgram))
            (mapAttrs (
              n: p: {
                type = "app";
                program = "${p}/bin/${p.meta.mainProgram}";
              }
            ))
          ]
        )
      );
    };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    wrappers = {
      url = "github:BirdeeHub/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nvimx = {
      url = "github:allen-liaoo/nvimx";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
