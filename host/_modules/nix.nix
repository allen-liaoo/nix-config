{
  lib,
  config,
  ...
}:

{
  nix = {
    settings = {
      experimental-features = [
        "flakes"
        "nix-command"
        "pipe-operators"
        "recursive-nix"
      ];
      auto-optimise-store = true;
      trusted-users = [
        "root"
        "@wheel"
      ];
    };
    gc = {
      automatic = lib.mkDefault true;
      options = lib.mkDefault "--delete-older-than 14d";
      dates = lib.mkDefault "weekly";
      persistent = true;
    };
    # Below snippets make nix path use flake inputs
    # flake pins only: fetch and fixed pins (the tack raw group) are plain store paths, and _meta is lock metadata
    registry = lib.mapAttrs (_: value: { flake = value; }) (lib.filterAttrs (n: v: n != "_meta" && lib.isAttrs v) config.aln.sources);
    nixPath = lib.mapAttrsToList (key: value: "${key}=${value.to.path}") config.nix.registry;
    channel.enable = false;
  };

  nixpkgs.config.allowUnfree = true;
}
