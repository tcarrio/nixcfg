{
  config,
  pkgs,
  lib,
  ...
}:
{
  options.oxc.console.atuin = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to enable the Atuin terminal history";
    };
    sync = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to enable Atuin terminal history syncing";
    };
  };

  config = lib.mkIf config.oxc.console.atuin.enable {
    # Atuin owns Ctrl-R (up-arrow stays plain fish, see flags below).
    # HM 26.11 warns when fzf's fish history widget binds it too.
    programs.fzf.historyWidget.fish.command = lib.mkDefault "";

    programs.atuin = {
      enable = true;
      enableBashIntegration = true;
      enableFishIntegration = true;
      flags = [
        "--disable-up-arrow"
      ];
      package = pkgs.atuin;
      settings = {
        auto_sync = config.oxc.console.atuin.sync;
        dialect = "us";
        show_preview = true;
        style = "compact";
        sync_frequency = "1h";
        sync_address = "https://api.atuin.sh";
        update_check = false;
      };
    };
  };
}
