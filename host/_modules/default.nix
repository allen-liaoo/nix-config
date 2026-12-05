{
  lib,
  ...
}:

{
  options.aln = {
    host = {
      name = lib.mkOption {
        type = lib.types.str;
      };
    };
  };
}
