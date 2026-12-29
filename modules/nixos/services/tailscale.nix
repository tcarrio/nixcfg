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
      # extraSetFlags, NOT extraUpFlags: extraUpFlags only run at
      # authkey enrollment — hosts with persisted /var/lib/tailscale
      # never re-run `up` and silently drift (observed 2026-12-04:
      # mailgw enrolled before oxc services.tailscale.ssh existed,
      # RunSSH stayed false across every deploy).
      extraSetFlags =
        lib.optionals cfg.exitNode.enable [ "--advertise-exit-node" ]
        ++ lib.optionals (cfg.advertiseRoutes != [ ]) [
          "--advertise-routes=${lib.concatStringsSep "," cfg.advertiseRoutes}"
        ]
        # EXPLICIT false, not omission: `tailscale set` leaves omitted
        # flags at their LIVE value, so merely dropping "--ssh" never
        # clears a pref set earlier (RunSSH persisted on mailgw,
        # 2026-12-29 — tailscaled kept intercepting :22 after
        # ssh.enable went false).
        ++ lib.optionals cfg.ssh.enable [ "--ssh" ]
        ++ lib.optionals (!cfg.ssh.enable) [ "--ssh=false" ]
        ++ lib.optionals cfg.acceptRoutes [ "--accept-routes" ];
    };

    # Flag changes self-apply on deploy: this nixpkgs pin applies
    # extraSetFlags via a SEPARATE oneshot (tailscaled-set.service,
    # Wants of tailscaled). A plain oneshot goes INACTIVE after
    # running, and switch-to-configuration never restarts inactive
    # units — a flag change alone left the new script on disk
    # unexecuted (observed 2026-12-28: advertise-routes present in
    # the deployed unit, prefs stayed null until manual start).
    # RemainAfterExit keeps the oneshot active(exited) after its
    # first run, so a changed script gets restarted — re-running
    # `tailscale set` — WITHOUT touching the daemon: no mesh blip.
    # First deploy of this behavior still needs one manual
    # `systemctl start tailscaled-set` (the unit is inactive until
    # then); boots are covered by the Wants= pull.
    #
    # tailscale serve units (below) merge into the same attrset.
    systemd.services =
      lib.mkMerge (
        [
          {
            tailscaled-set = {
              serviceConfig.RemainAfterExit = true;
              # ExecStart (the generated script path) is the trigger:
              # it changes exactly when the flags change. Real NixOS
              # resolves it to a single string; lib.toList also
              # tolerates a list. GUARD: with every extraSetFlag off
              # (no ssh/routes/exit-node/accept-routes) the nixpkgs
              # module omits ExecStart entirely and the bare reference
              # fails eval ("attribute 'ExecStart' missing", mailgw
              # 2026-12-29) — no flags means nothing to restart on.
              restartTriggers = lib.optionals
                (config.systemd.services.tailscaled-set.serviceConfig ? ExecStart)
                (lib.toList config.systemd.services.tailscaled-set.serviceConfig.ExecStart);
            };
          }
        ]
        ++ map serveUnit cfg.services
      );

    # Forwarding roles (exitNode, advertiseRoutes) need kernel IP
    # forwarding — host-base already sets net.ipv4.ip_forward and
    # net.ipv6.conf.all.forwarding on EVERY host, so no sysctl here
    # (a duplicate definition made orca's eval fail with "defined
    # multiple times"; fixed 2026-12-28). If host-base ever scopes
    # those away, re-add them here guarded by forwardingRoles.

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
