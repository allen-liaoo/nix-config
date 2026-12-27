{
  pkgs,
  inputs,
}:

pkgs.python3Packages.callPackage ./typst-mcp.nix rec {
  inherit inputs;
  typst = pkgs.typst;
  typst-docs = pkgs.callPackage ./typst-docs.nix {
    typst = typst;
  };
  mcp = pkgs.python3Packages.callPackage ./mcp.nix { inherit inputs; };
}
