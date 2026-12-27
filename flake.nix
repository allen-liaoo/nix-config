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

      alnLib = import ./lib { inherit lib; };

      # subdirectories of dir, excluding "_"-prefixed (e.g. _modules) and hidden ones (e.g. .direnv, present in path: flakes)
      subdirs =
        dir:
        lib.attrNames (
          lib.filterAttrs (
            name: type: type == "directory" && !lib.hasPrefix "_" name && !lib.hasPrefix "." name
          ) (builtins.readDir dir)
        );

      # every host/<name>/ is a NixOS host
      hostNames = subdirs ./host;

      # every home/<user>/ is a Home-Manager user.
      # home/<user>/HOST (a NixOS host name) ties the user to that host: config is named <user>@<host>.
      # Without it, the user is generic (e.g. for non-NixOS machines): config is named <user>.
      homeEntries = map (
        userName:
        let
          hostFile = ./home + "/${userName}/HOST";
          hostName = if builtins.pathExists hostFile then lib.trim (builtins.readFile hostFile) else null;
        in
        {
          inherit userName hostName;
          name = if hostName == null then userName else "${userName}@${hostName}";
        }
      ) (subdirs ./home);

      # hostName: the NixOS host the config belongs to (a Home-Manager user's HOST), or null
      configModule =
        hostName:
        { config, pkgs, ... }:
        let
          system = pkgs.stdenv.hostPlatform.system;
        in
        {
          # config.aln.topology: the network (topology/config.nix)
          imports = [ ./topology ];
          config.aln.topology = { inherit hostName; };

          options.aln = {
            lib = lib.mkOption {
              type = lib.types.raw;
              default = alnLib;
              readOnly = true;
            };
            pkgs = let
              pkgsOpt = val: lib.mkOption {
                type = lib.types.raw;
                default = val;
                readOnly = true;
              };
            in {
              unstable = pkgsOpt (import inputs.nixpkgs-unstable {
                inherit system;
                # mirror this evaluation's nixpkgs.config (allowUnfree, permittedInsecurePackages, ...);
                # HM's nixpkgs.config defaults to null
                config = if config.nixpkgs.config == null then { } else config.nixpkgs.config;
              });
              nur = pkgsOpt inputs.nur.legacyPackages.${system};
              aln = pkgsOpt (pkgsPerSystem system);
            };
            inputs = lib.mkOption {
              type = lib.types.raw;
              default = inputs;
              readOnly = true;
            };
            # nvfetcher-managed sources (nvfetcher.toml -> _sources/), e.g. aln.sources.<name>.src
            sources = lib.mkOption {
              type = lib.types.raw;
              default = pkgs.callPackage ./_sources/generated.nix { };
              readOnly = true;
            };
          };
        };

      mkHome =
        { userName, hostName, ... }:
        let
          os =
            if hostName == null then
              null
            else
              (inputs.self.nixosConfigurations.${hostName}
                or (throw "home/${userName}/HOST names '${hostName}', which is not a NixOS host")
              ).config;
          system = if os == null then "x86_64-linux" else os.nixpkgs.hostPlatform.system;
        in
        inputs.home-manager.lib.homeManagerConfiguration {
          pkgs = inputs.nixpkgs.legacyPackages.${system}; # configure in modules
          modules =
            (alnLib.importRecursive ./home/_modules)
            ++ (alnLib.importRecursive ./home/${userName})
            ++ [
              (configModule hostName)
              inputs.dms.homeModules.dank-material-shell
              inputs.dms-plugin-registry.homeModules.default
              inputs.sops-nix.homeManagerModules.sops
              inputs.vicinae.homeManagerModules.default
              inputs.xremap.homeManagerModules.default
              {
                home.username = userName;

                assertions = lib.optional (os != null) {
                  assertion = os.aln.users ? ${userName};
                  message = "home/${userName}/HOST is '${hostName}', but that host has no aln.users.${userName}";
                };
              }
            ];
        };

      # all packages (including wrapeprs) shipped here
      pkgsPerSystem = (
        system:
        let
          pkgs = import inputs.nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          lib = pkgs.lib;
          # fixpoint: packages can reference each other through alnPkgs
          alnPkgs =
            (import ./wrappers {
              inherit
                pkgs
                lib
                alnPkgs
                inputs
                ;
              wrappers = inputs.wrappers;
            })
            // (import ./pkgs { inherit pkgs lib; })
            // {
              comma = inputs.nix-index-database.packages.${system}.comma-with-db;
            };
        in
        alnPkgs
      );

      # only expose packages supported on the system
      availablePkgsPerSystem =
        system: lib.filterAttrs (_: p: lib.meta.availableOn { inherit system; } p) (pkgsPerSystem system);
    in
    {
      nixosConfigurations = lib.genAttrs hostNames (
        hostName:
        lib.nixosSystem {
          # system comes from each host's nixpkgs.hostPlatform
          modules =
            (alnLib.importRecursive ./host/_modules)
            ++ (alnLib.importRecursive ./host/${hostName})
            ++ [
              (configModule hostName)
              inputs.disko.nixosModules.disko
              inputs.impermanence.nixosModules.impermanence
              inputs.sops-nix.nixosModules.sops
              inputs.netns-nixos.nixosModules.netns-extras
            ]
            ++ (lib.optionals (hostName == "theseus") [
              inputs.nixos-hardware.nixosModules.framework-amd-ai-300-series
            ])
            ++ (lib.optionals (hostName == "barrybenson") [
              inputs.nixflix.nixosModules.default
            ]);
        }
      );

      homeConfigurations = homeEntries |> map (e: lib.nameValuePair e.name (mkHome e)) |> lib.listToAttrs;

      packages = forEachSystem availablePkgsPerSystem;
      apps = forEachSystem (
        system:
        (
          lib.pipe system [
            availablePkgsPerSystem
            (lib.filterAttrs (_: p: p ? meta && p.meta ? mainProgram))
            (lib.mapAttrs (
              n: p: {
                type = "app";
                program = "${p}/bin/${p.meta.mainProgram}";
              }
            ))
          ]
        )
      );

      devShells = forEachSystem (system: 
        import ./shell.nix {
          inherit inputs lib hostNames homeEntries; 
          alnPkgs = pkgsPerSystem system;
        } system);
    };

  nixConfig = {
    extra-substituters = [ "https://vicinae.cachix.org" ];
    extra-trusted-public-keys = [ "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc=" ];
  };

  inputs = {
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

    netns-nixos = {
      url = "github:allen-liaoo/netns-nixos";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixflix = {
      url = "github:kiriwalawren/nixflix";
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

    nvimx = {
      url = "github:allen-liaoo/nvimx";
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

    wrappers = {
      url = "github:BirdeeHub/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    xremap = {
      url = "github:xremap/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
