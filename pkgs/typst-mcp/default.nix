{
  pkgs,
  sources,
}:

pkgs.python3Packages.callPackage ./typst-mcp.nix rec {
  inherit sources;
  typst = pkgs.typst;
  typst-docs = pkgs.callPackage ./typst-docs.nix {
    typst = typst;
  };
  mcp = pkgs.python3Packages.callPackage ./mcp.nix { inherit sources; };
}
