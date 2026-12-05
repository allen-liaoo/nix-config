{
  lib,
  ...
}:

{
  options.aln.user = {
    canDeployNixConfig = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
  };
}
