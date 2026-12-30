{
  config,
  lib,
  ...
}:

with lib;

let
  cfg = config.oxc.services.openssh;
in
{
  options.oxc.services.openssh = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Run sshd bound only to a Tailscale address.

        Apple Remote Login is force-disabled: its com.openssh.sshd
        launchd socket binds 0.0.0.0:22 and hands connections to
        sshd -i, so sshd_config ListenAddress cannot restrict it.
        Instead a custom LaunchDaemon runs Apple's /usr/sbin/sshd -D
        with an explicit ListenAddress.

        Bind-order caveat: if the Tailscale address does not exist yet
        when the daemon starts (Tailscale.app launches at login, not
        boot), sshd exits on bind failure and launchd KeepAlive
        respawns it until the interface is up.
      '';
    };
    listenAddress = mkOption {
      type = types.str;
      example = "100.127.161.36";
      description = "Tailscale IPv4 address sshd binds to (and nothing else).";
    };
    port = mkOption {
      type = types.port;
      default = 22;
      description = "TCP port sshd listens on.";
    };
  };

  config = mkIf cfg.enable {
    # Keep the wildcard launchd listener off.
    services.openssh.enable = false;

    # Picked up by the daemon below through /etc/ssh/sshd_config.d/
    # 100-nix-darwin.conf. Apple's sshd build is used (PAM support,
    # reads the same drop-in dir as Remote Login).
    services.openssh.extraConfig = ''
      ListenAddress ${cfg.listenAddress}
      Port ${toString cfg.port}
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      PermitRootLogin no
    '';

    launchd.daemons.sshd-tailnet = {
      serviceConfig = {
        # sshd re-execs itself via argv[0] — MUST be an absolute path
        ProgramArguments = [
          "/usr/sbin/sshd"
          "-D"
          "-f"
          "/etc/ssh/sshd_config"
        ];
        KeepAlive = true;
        RunAtLoad = true;
        ProcessType = "Background";
        StandardErrorPath = "/var/log/sshd-tailnet.log";
      };
    };
  };
}
