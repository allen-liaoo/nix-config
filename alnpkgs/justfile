nix_config := "NIX_CONFIG=\"extra-experimental-features = nix-command flakes\""

dir := justfile_directory()

[private]
default:
    @just --list

# Update nvfetcher sources (nvfetcher.toml -> _sources/); pass e.g. `-f typst-mcp` to update only matching ones
update-sources *args:
    cd {{dir}} && {{nix_config}} \
    nix shell --inputs-from {{dir}} nixpkgs#nvfetcher -c nvfetcher {{args}}
