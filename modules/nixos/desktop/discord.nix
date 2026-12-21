{
  lib,
  config,
  pkgs,
  ...
}:
{
  options.oxc.desktop.discord = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to enable the Discord chat application";
    };

    krisp = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to enable the Krisp noise cancelling";
    };
  };

  config = lib.mkIf config.oxc.desktop.discord.enable {
    # discord-krisp came from the Chaotic Nyx overlay, which no longer ships
    # it; fall back to plain discord when the attribute is absent.
    environment.systemPackages =
      if config.oxc.desktop.discord.krisp && pkgs ? discord-krisp then
        [ pkgs.discord-krisp ]
      else
        [ pkgs.discord ];
  };
}
