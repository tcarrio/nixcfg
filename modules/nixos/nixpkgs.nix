{ lib, config, ... }:
{
  # nixpkgs.config merges with recursiveUpdate, so list values defined in
  # separate modules replace each other (last wins). Modules append here
  # instead and the aggregate is applied once.
  options.oxc.nixpkgs.permittedInsecurePackages = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Insecure packages permitted by individual modules; merged across modules";
  };

  config.nixpkgs.config.permittedInsecurePackages = config.oxc.nixpkgs.permittedInsecurePackages;
}
