# Post-quantum agenix host identity (system-manager).
#
# For non-NixOS Linux hosts managed by numtide/system-manager (greybox
# etc.): mints the host-level hybrid ML-KEM-768 + X25519 age keypair under
# /var/lib at first apply/boot via a oneshot systemd unit. system-manager
# has no agenix secret-install machinery — the key is consumed by whatever
# the host uses it for (age CLI, manual agenix flows, or as an identity
# handed to services); pair it with the home-manager agenix-pq module for
# the user-owned counterpart.
#
# Full runbook: docs/modules/agenix-pq.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  factory = import ../shared/agenix-pq.nix { inherit lib pkgs; };
  cfg = config.oxc.services.agenix-pq;

  keygen = factory.mkKeygenScript {
    inherit (cfg) package keyPath;
  };
in
{
  options.oxc.services.agenix-pq = factory.mkOptions "/var/lib/agenix-pq/host-key";

  config = lib.mkIf cfg.enable {
    oxc.services.agenix-pq.publicKeyPath = "${cfg.keyPath}.pub";

    # multi-user.target is substituted to system-manager.target by
    # system-manager's systemd module.
    systemd.services.agenix-pq-keygen = {
      description = "Generate the post-quantum age host key for agenix";
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathExists = "!${cfg.keyPath}";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${keygen}/bin/agenix-pq-keygen";
        RemainAfterExit = true;
      };
    };

    environment.systemPackages = [
      cfg.package
      (factory.mkPubkeyCmd { inherit (cfg) publicKeyPath; })
    ];
  };
}
