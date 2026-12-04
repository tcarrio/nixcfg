# Post-quantum agenix host identity (nix-darwin).
#
# Same paradigm as the NixOS agenix-pq module, adapted to how agenix and
# nix-darwin run: keygen via a system activation script (runs on every
# `darwin-rebuild switch`, mints the key on first enable) plus a RunAtLoad
# launchd daemon so a fresh boot also mints it before the agenix
# activate-agenix daemon settles. agenix's darwin daemon retries while its
# script exits unsuccessful, so the unordered first-boot race converges.
#
# agenix's darwin identityPaths default is the static pair
# /etc/ssh/ssh_host_{ed25519,rsa}_key (macOS host keys); the append mode
# re-states those explicitly — an option default never merges with a
# definition.
#
# Full runbook: docs/modules/agenix-pq.md.
{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  factory = import ../../shared/agenix-pq.nix { inherit lib pkgs; };
  cfg = config.oxc.services.agenix-pq;

  keygen = factory.mkKeygenScript {
    inherit (cfg) package keyPath;
  };

  agenixPresent = (options ? age) && (options.age ? ageBin);
in
{
  options.oxc.services.agenix-pq = factory.mkOptions "/var/lib/agenix-pq/host-key";

  # `age.*` definitions must be absent (not mkIf'd) when the agenix
  # module is not imported: a definition of a NONEXISTENT option errors
  # even inside `mkIf false`. Missing agenix downgrades to a warning.
  config = lib.mkIf cfg.enable (
    {
      warnings = lib.optionals (!agenixPresent) [
        "oxc.services.agenix-pq: agenix darwin module (age.* options) not imported — generating the key, but it is NOT wired into age.identityPaths."
      ];

      assertions = [ (factory.mkVersionAssertion cfg.package) ];

      oxc.services.agenix-pq.publicKeyPath = "${cfg.keyPath}.pub";

      # Switch-time generation: runs during darwin-rebuild activation,
      # before launchd daemons are (re)loaded.
      system.activationScripts.agenixPqKeygen.text = "${keygen}/bin/agenix-pq-keygen";

      # Boot-time generation: idempotent, cheap, ordered ahead of nothing
      # (launchd has no ordering primitive) — the agenix daemon's
      # KeepAlive retry loop covers the race.
      launchd.daemons.agenix-pq-keygen = {
        script = "exec ${keygen}/bin/agenix-pq-keygen";
        serviceConfig = {
          RunAtLoad = true;
          ProcessType = "Background";
        };
      };

      environment.systemPackages = [
        cfg.package
        (factory.mkPubkeyCmd { inherit (cfg) publicKeyPath; })
      ];
    }
    // lib.optionalAttrs agenixPresent {
      age.identityPaths =
        if cfg.replaceSshIdentities then
          lib.mkForce [ cfg.keyPath ]
        else
          [
            cfg.keyPath
            "/etc/ssh/ssh_host_ed25519_key"
            "/etc/ssh/ssh_host_rsa_key"
          ];
    }
  );
}
