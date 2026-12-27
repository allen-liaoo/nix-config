{
  pins ? import ./.tack, # if flake sources, raw pin group would fail to eval
}:

let
  lib = pins.nixpkgs.lib;
  # tack pins without tack's non-input attrs (__functor, _patched), but keeping _meta: each pin's lock metadata
  sources = lib.filterAttrs (name: _: name == "_meta" || !lib.hasPrefix "_" name) pins;
in
# flake compatible outputs
lib.fix (self:
  let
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
            unstable = pkgsOpt (import sources.nixpkgs-unstable {
              inherit system;
              # mirror this evaluation's nixpkgs.config (allowUnfree, permittedInsecurePackages, ...);
              # HM's nixpkgs.config defaults to null
              config = if config.nixpkgs.config == null then { } else config.nixpkgs.config;
            });
            nur = pkgsOpt sources.nur.legacyPackages.${system};
            aln = pkgsOpt (pkgsPerSystem system);
          };
          sources = lib.mkOption {
            type = lib.types.raw;
            default = sources;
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
            (self.nixosConfigurations.${hostName}
              or (throw "home/${userName}/HOST names '${hostName}', which is not a NixOS host")
            ).config;
        system = if os == null then "x86_64-linux" else os.nixpkgs.hostPlatform.system;
      in
      sources.home-manager.lib.homeManagerConfiguration {
        pkgs = sources.nixpkgs.legacyPackages.${system}; # configure in modules
        modules =
          (alnLib.importRecursive ./home/_modules)
          ++ (alnLib.importRecursive ./home/${userName})
          ++ [
            (configModule hostName)
            sources.dms.homeModules.dank-material-shell
            sources.dms-plugin-registry.homeModules.default
            sources.sops-nix.homeManagerModules.sops
            sources.vicinae.homeManagerModules.default
            sources.xremap.homeManagerModules.default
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
        pkgs = import sources.nixpkgs {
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
              sources
              ;
            wrappers = sources.nix-wrapper-modules;
          })
          // (import ./pkgs { inherit pkgs lib sources; })
          // {
            comma = sources.nix-index-database.packages.${system}.comma-with-db;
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
            sources.disko.nixosModules.disko
            sources.impermanence.nixosModules.impermanence
            sources.sops-nix.nixosModules.sops
            sources.netns-nixos.nixosModules.netns-extras
          ]
          ++ (lib.optionals (hostName == "theseus") [
            sources.nixos-hardware.nixosModules.framework-amd-ai-300-series
          ])
          ++ (lib.optionals (hostName == "barrybenson") [
            sources.nixflix.nixosModules.default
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
        inherit sources lib hostNames homeEntries; 
        alnPkgs = pkgsPerSystem system;
      } system);
  }
)
