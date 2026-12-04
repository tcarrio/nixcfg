# Post-quantum agenix host identity (NixOS).
#
# Mirrors the NixOS auto-generated SSH host-key paradigm, but for agenix
# decryption: a hybrid ML-KEM-768 + X25519 age keypair is minted on first
# boot/activation (age >= 1.3.0: `age-keygen -pq`), persisted under /var/lib,
# and exposed as an agenix identity. The public key lands next to it as
# `<key>.pub` (world-readable, like /etc/ssh/ssh_host_*_key.pub) so it can
# be tracked in the consuming repo's agenix rules and used as a recipient
# for encrypt/rekey operations.
#
# End state: agenix decryption needs no RSA/ECC SSH host key at all —
# set oxc.services.agenix-pq.replaceSshIdentities = true once every
# secret for the host is rekeyed to the age1pq1 recipient.
#
# Full runbook (rollout, rekey, SSH-recipient removal):
# docs/modules/agenix-pq.md.
{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  factory = import ../../../shared/agenix-pq.nix { inherit lib pkgs; };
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
        "oxc.services.agenix-pq: agenix NixOS module (age.* options) not imported — generating the key, but it is NOT wired into age.identityPaths."
      ];

      assertions = [ (factory.mkVersionAssertion cfg.package) ];

      oxc.services.agenix-pq.publicKeyPath = "${cfg.keyPath}.pub";

      # Keygen runs ahead of agenix secret installation on both code paths
      # the agenix module uses:
      #  - activation scripts (default): agenixNewGeneration deps on our
      #    agenixPqKeygen script, so `nixos-rebuild switch` on a fresh
      #    enable mints the key before the first decrypt attempt. The
      #    agenix module only DEFINES agenixNewGeneration when age.secrets
      #    is non-empty — a secret-less host (fresh droplet, module
      #    enabled pre-secrets) has no such script. Even a mkIf'd deps
      #    assignment instantiates the submodule and leaves `text`
      #    undefined, so the stub carries mkDefault "" (loses to agenix's
      #    real text whenever that exists) and the deps edge is gated on
      #    the same condition agenix uses.
      #  - systemd (sysusers/userborn hosts): a sysinit oneshot ordered
      #    before agenix-install-secrets.service.
      system.activationScripts.agenixPqKeygen = {
        text = "${keygen}/bin/agenix-pq-keygen";
        deps = [ "specialfs" ];
      };
      system.activationScripts.agenixNewGeneration = {
        text = lib.mkDefault "";
        deps = lib.mkIf (config.age.secrets != { }) [ "agenixPqKeygen" ];
      };

      systemd.services.agenix-pq-keygen = {
        description = "Generate the post-quantum age host key for agenix";
        wantedBy = [ "sysinit.target" ];
        after = [ "systemd-remount-fs.service" ];
        before = [ "agenix-install-secrets.service" ];
        unitConfig = {
          ConditionPathExists = "!${cfg.keyPath}";
          DefaultDependencies = "no";
        };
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
    }
    // lib.optionalAttrs agenixPresent {
      # agenix decrypts with every readable identity and skips the rest,
      # so appending during migration is safe: not-yet-rekeyed secrets
      # still resolve via the SSH host keys, rekeyed ones via the PQ key.
      # The append case must re-state the SSH host-key paths explicitly:
      # an option default never merges with a definition, so a bare
      # `identityPaths = [ key ]` would silently drop them.
      age.identityPaths =
        if cfg.replaceSshIdentities then
          lib.mkForce [ cfg.keyPath ]
        else
          [ cfg.keyPath ]
          ++ lib.optionals (config.services.openssh.enable or false) (
            map (e: e.path) (
              lib.filter (e: e.type == "rsa" || e.type == "ed25519") config.services.openssh.hostKeys
            )
          );
    }
  );
}
