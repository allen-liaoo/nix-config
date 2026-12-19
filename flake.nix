{
  description = "allen-liaoo's NixOS, Home Manager, and Wrapper Modules Configuration";

  outputs = _: import ./. { };

  nixConfig = {
    extra-substituters = [ "https://vicinae.cachix.org" ];
    extra-trusted-public-keys = [ "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc=" ];
  };

  inputs = {
    # make flake inputs overridable by downstream flakes
    empty = {
      url = "file:///dev/null"; # no fetching
      flake = false;
    };

    dms.follows = "empty";

    dms-plugin-registry.follows = "empty";

    disko.follows = "empty";

    home-manager.follows = "empty";

    impermanence.follows = "empty";

    netns-nixos.follows = "empty";

    nix-index-database.follows = "empty";

    nixflix.follows = "empty";

    nixos-hardware.follows = "empty";

    nixpkgs.follows = "empty";

    nixpkgs-unstable.follows = "empty";

    nur.follows = "empty";

    nvimx.follows = "empty";

    sops-nix.follows = "empty";

    vicinae.follows = "empty";

    vicinae-extensions.follows = "empty";

    nix-wrapper-modules.follows = "empty";

    xremap.follows = "empty";
  };
}
