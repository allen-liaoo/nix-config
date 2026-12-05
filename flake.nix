{
  description = "NixOS Multi-Host & Multi-User Configuration";

  outputs =
    inputs:
    let
      lib = inputs.nixpkgs.lib;
      forEachSystem = lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      mkPkgs =
        pkgs: system:
        import pkgs {
          inherit system;
          config.allowUnfree = true;
        };

      alnLib = import ./lib { inherit lib; };
      inventory = import ./inventory { inherit lib alnLib; };

      # every host/<name>/ directory is a NixOS host,
      # excluding "_"-prefixed (e.g. _modules) and hidden ones (e.g. .direnv, present in path: flakes)
      hostNames = lib.attrNames (
        lib.filterAttrs (
          name: type: type == "directory" && !lib.hasPrefix "_" name && !lib.hasPrefix "." name
        ) (builtins.readDir ./host)
      );
    in
    {
      nixosConfigurations = lib.genAttrs hostNames (
        hostName:
        lib.nixosSystem {
          specialArgs = {
            inherit inputs alnLib;
          };
          # system comes from each host's nixpkgs.hostPlatform
          modules =
            (alnLib.importRecursive ./host/_modules)
            ++ (alnLib.importRecursive ./host/${hostName})
            ++ [
              inputs.disko.nixosModules.disko
              ({ config, ... }: {
                _module.args = {
                  pkgs-unstable = mkPkgs inputs.nixpkgs-unstable config.nixpkgs.hostPlatform.system;
                };
              })
            ];
        }
      );

      homeConfigurations = lib.listToAttrs (
        map (
          { userName, hostName }:
          {
            name = "${userName}@${hostName}";
            value =
              let
                pkgs = inputs.nixpkgs.legacyPackages.${system}; # configure in modules
                system = inputs.self.nixosConfigurations.${hostName}.config.nixpkgs.hostPlatform.system;
              in
              inputs.home-manager.lib.homeManagerConfiguration {
                inherit pkgs;
                extraSpecialArgs = {
                  inherit inputs alnLib;
                };
                modules =
                  (alnLib.importRecursive ./home/_modules)
                  ++ (alnLib.importRecursive ./home/${userName})
                  ++ [
                    {
                      _module.args = {
                        pkgs-unstable = mkPkgs inputs.nixpkgs-unstable system;
                        pkgs-nur = inputs.nur.legacyPackages.${system};
                        pkgs-aln = inputs.alnpkgs.legacyPackages.${system};
                      };
                    }
                  ];
              };
          }
        ) inventory.userHostPairs
      );

      devShells = forEachSystem (system: import ./shell.nix { inherit inputs lib inventory hostNames; } system);
    };

  nixConfig = {
    extra-substituters = [ "https://vicinae.cachix.org" ];
    extra-trusted-public-keys = [ "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc=" ];
  };

  inputs = {
    # also provides my nixvim config (alnpkgs.inputs.nvimx)
    # dont set nixpkgs follows, nixvim tend to break
    alnpkgs.url = "github:allen-liaoo/alnpkgs";

    dms = {
      url = "github:AvengeMedia/DankMaterialShell/stable";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    dms-plugin-registry = {
      url = "github:AvengeMedia/dms-plugin-registry";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "home-manager"; # dependency not needed for use
      inputs.home-manager.follows = "nixpkgs";
    };

    nixarr = {
      url = "github:nix-media-server/nixarr";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    # nix-minecraft = {
    #   url = "github:Infinidoge/nix-minecraft";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # dont set nixpkgs.follows or cachix cache misses
    vicinae.url = "github:vicinaehq/vicinae";

    vicinae-extensions = {
      url = "github:vicinaehq/extensions";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.vicinae.follows = "vicinae";
    };

    xremap = {
      url = "github:xremap/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
