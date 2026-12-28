{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.oxc.services.tailscale;

  # tailscale serve config is registered INTO tailscaled (state in
  # /var/lib/tailscale), not held by the unit — so the unit is a
  # declarative oneshot that (re)applies and (on stop) removes the
  # serve binding. --bg returns immediately; tailscaled keeps serving.
  serveUnit = s: {
    "tailscale-serve-${s.name}" = {
      description = "tailscale serve: ${s.name} (tailnet${lib.optionalString s.funnel " + public funnel"})";
      after = [
        "network-online.target"
        "tailscaled.service"
      ];
      wants = [ "network-online.target" ];
      bindsTo = [ "tailscaled.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script =
        if s.funnel
        then ''
          ${pkgs.tailscale}/bin/tailscale funnel --bg ${s.path}
        ''
        else ''
          ${pkgs.tailscale}/bin/tailscale serve --bg ${s.path}
        '';
      # serve off removes the binding; funnel off likewise.
      preStop =
        if s.funnel
        then ''
          ${pkgs.tailscale}/bin/tailscale funnel --${s.path} off || true
        ''
        else ''
          ${pkgs.tailscale}/bin/tailscale serve --${s.path} off || true
        '';
    };
  };

  # Any forwarding role (exit node or subnet router) needs the kernel
  # to forward packets between tailscale0 and the LAN/ISP interfaces.
  forwardingRoles = cfg.exitNode.enable || cfg.advertiseRoutes != [ ];
in
{
  options.oxc.services.tailscale = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable the Tailscale mesh network service";
    };

    ssh = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable the Tailscale SSH override for Tailnet hosts";
      };
    };

    exitNode = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Allow the Tailscale service to serve as an exit node";
      };
    };

    advertiseRoutes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "192.168.1.0/24" ];
      description = ''
        Subnet routes to advertise (subnet router role). The tailnet
        ACL autoApprovers.routes section must approve the route (or a
        tailnet admin approves it in the console) before clients can
        use it. Implies IP forwarding.
      '';
    };

    acceptRoutes = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Accept routes advertised by OTHER tailnet nodes (client role)";
    };

    services = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "Unit label (tailscale-serve-<name>)";
            };
            path = lib.mkOption {
              type = lib.types.str;
              example = "127.0.0.1:8097";
              description = "Serve path — what tailscaled proxies to. Full tailscale serve/funnel syntax.";
            };
            funnel = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Expose publicly via funnel instead of tailnet-only serve";
            };
          };
        }
      );
      default = [ ];
      description = ''
        Services to expose on the tailnet from this host via tailscale
        serve (or funnel). Each entry becomes a declarative
        tailscale-serve-<name> oneshot unit; the serve binding itself
        lives in tailscaled state and survives the unit.
        Terranix note: the tailscale terraform provider does NOT
        manage serve/funnel config — the ACL grant for the served
        port (tailscale/tailnet.json in eru) is the IaC-side piece.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # tailscale CLI
    environment.systemPackages = [ pkgs.tailscale ];

    # tailscale service

    services.tailscale = {
      enable = true;
      # extraSetFlags, NOT extraUpFlags: the nixpkgs module embeds set
      # flags in the tailscaled unit's ExecStartPost `tailscale set`, so
      # any flag variance changes the unit -> restart -> prefs reapply.
      # extraUpFlags only run at authkey enrollment — hosts with
      # persisted /var/lib/tailscale never re-run `up` and silently
      # drift (observed 2026-12-04: mailgw enrolled before oxc
      # services.tailscale.ssh existed, RunSSH stayed false across
      # every deploy).
      extraSetFlags =
        lib.optionals cfg.exitNode.enable [ "--advertise-exit-node" ]
        ++ lib.optionals (cfg.advertiseRoutes != [ ]) [
          "--advertise-routes=${lib.concatStringsSep "," cfg.advertiseRoutes}"
        ]
        ++ lib.optionals cfg.ssh.enable [ "--ssh" ]
        ++ lib.optionals cfg.acceptRoutes [ "--accept-routes" ];
    };

    # Forwarding roles need kernel IP forwarding — nixpkgs' tailscale
    # module does not set it (exitNode hosts worked because their
    # configs set it elsewhere; subnet routers fail without it).
    boot.kernel.sysctl = lib.mkIf forwardingRoles {
      "net.ipv4.ip_forward" = 1;
      "net.ipv6.conf.all.forwarding" = 1;
    };

    # tailscale serve units
    systemd.services = lib.mkMerge (map serveUnit cfg.services);

    # firewall integration
    networking = {
      firewall = {
        checkReversePath = "loose";
        allowedUDPPorts = [ config.services.tailscale.port ];
        trustedInterfaces = [ "tailscale0" ];
      };
    };
  };
}
