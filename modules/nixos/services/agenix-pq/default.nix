# Post-quantum agenix host identity.
#
# Mirrors the NixOS auto-generated SSH host-key paradigm, but for agenix
# decryption: a hybrid ML-KEM-768 + X25519 age keypair is minted on first
# boot (age >= 1.3.0: `age-keygen -pq`), persisted under /var/lib, and
# exposed as an agenix identity. The public key lands next to it as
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
  cfg = config.oxc.services.agenix-pq;

  # Idempotent: age-keygen refuses to overwrite an existing OUTPUT file,
  # so the first invocation mints the keypair and every later run only
  # refreshes the .pub file (also repairs a missing/deleted .pub).
  keygenScript = pkgs.writeShellApplication {
    name = "agenix-pq-keygen";
    runtimeInputs = [
      cfg.package
      pkgs.coreutils
    ];
    text = ''
      umask 077
      key="${cfg.keyPath}"
      pub="''${key}.pub"
      mkdir -p "$(dirname "$key")"
      chmod 0755 "$(dirname "$key")"
      if [ ! -s "$key" ]; then
        age-keygen -pq -o "$key"
      fi
      age-keygen -y "$key" > "$pub"
      chmod 0600 "$key"
      chmod 0644 "$pub"
    '';
  };
in
{
  options.oxc.services.agenix-pq = {
    enable = lib.mkEnableOption "post-quantum age host identity for agenix";

    keyPath = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/agenix-pq/host-key";
      description = ''
        Path of the generated post-quantum age identity (hybrid
        ML-KEM-768 + X25519). Must live on persistent storage; the
        recipient is written next to it as `<keyPath>.pub`.
      '';
    };

    publicKeyPath = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      description = ''
        Path of the world-readable recipient file
        (`age-keygen -y` of the identity), for tracking in agenix rules.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.age;
      defaultText = lib.literalExpression "pkgs.age";
      description = ''
        age implementation used for key generation. Needs >= 1.3.0 for
        post-quantum keys (`age-keygen -pq`, `age1pq1...` recipients);
        agenix's own decrypt binary (`age.ageBin`) defaults to pkgs.age
        and understands these keys from 1.3.0 on. rage >= 0.13.0 also
        works and interoperates.
      '';
    };

    replaceSshIdentities = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Drop SSH host keys from age.identityPaths and use ONLY the
        post-quantum identity. Enable only after every secret the host
        consumes has been rekeyed to its age1pq1 recipient — until then
        the generated key is appended to the existing identities so
        classic-encrypted secrets keep decrypting during migration.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = (options ? age) && (options.age ? ageBin);
        message = "oxc.services.agenix-pq: the agenix NixOS module (age.* options) must be imported by the host.";
      }
      {
        assertion = lib.versionAtLeast (lib.getVersion cfg.package) "1.3.0";
        message = "oxc.services.agenix-pq: age >= 1.3.0 is required for post-quantum keys (got ${lib.getVersion cfg.package}).";
      }
    ];

    oxc.services.agenix-pq.publicKeyPath = "${cfg.keyPath}.pub";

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

    # Keygen runs ahead of agenix secret installation on both code paths
    # the agenix module uses:
    #  - activation scripts (default): agenixNewGeneration deps on our
    #    agenixPqKeygen script, so `nixos-rebuild switch` on a fresh
    #    enable mints the key before the first decrypt attempt. The
    #    agenix module only DEFINES agenixNewGeneration when age.secrets
    #    is non-empty — a secret-less host (fresh droplet, module
    #    enabled pre-secrets) has no such script, and an unconditional
    #    deps assignment would force the option and fail eval ("accessed
    #    but has no value defined"). mkIf on the same condition keeps
    #    the empty case untouched.
    #  - systemd (sysusers/userborn hosts): a sysinit oneshot ordered
    #    before agenix-install-secrets.service.
    system.activationScripts.agenixPqKeygen = {
      text = "${keygenScript}/bin/agenix-pq-keygen";
      deps = [ "specialfs" ];
    };
    system.activationScripts.agenixNewGeneration.deps =
      lib.mkIf (config.age.secrets != { }) [ "agenixPqKeygen" ];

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
        ExecStart = "${keygenScript}/bin/agenix-pq-keygen";
        RemainAfterExit = true;
      };
    };

    environment.systemPackages = [
      cfg.package
      (pkgs.writeShellApplication {
        name = "agenix-pq-pubkey";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''cat "${cfg.publicKeyPath}"'';
      })
    ];
  };
}
