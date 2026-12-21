{
  lib,
  config,
  pkgs,
  ...
}:
{
  options.oxc.desktop.ente = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to enable the Ente photo management application";
    };
  };

  config = lib.mkIf config.oxc.desktop.ente.enable {
    environment.systemPackages = with pkgs; [
      ente-cli
      ente-desktop
    ];

    # ente-desktop is built on an EOL Electron; drop once nixpkgs bumps it
    oxc.nixpkgs.permittedInsecurePackages = [ "electron-41.10.7" ];
  };
}
