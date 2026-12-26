{ pkgs, config, ... }:
{
  # kmscon 26.11 API: fonts live in fonts.packages, settings in
  # services.kmscon.config (kmscon.conf(5) keys). font-name requires
  # fontconfig on the host.
  fonts = {
    fontconfig.enable = true;
    packages = [ pkgs.nerd-fonts.fira-code ];
  };

  services = {
    kmscon = {
      # Handle DRM race condition between Nvidia driver and KMSCON
      enable = !config.hardware.nvidia.modesetting.enable;
      config = {
        hwaccel = true;
        font-name = "FiraCode Nerd Font Mono";
        font-size = 14;
        xkb-layout = "us";
      };
    };
  };
}
