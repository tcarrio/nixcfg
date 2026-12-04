# Shared surface for the per-platform agenix-pq modules (NixOS, nix-darwin,
# home-manager, system-manager): option definitions plus keygen/pubkey
# helper builders. NOT a module itself — platforms import this factory with
# their own lib/pkgs and wire the platform-specific execution
# (activation scripts, systemd, launchd, home.activation) around it.
#
# Key facts baked into the descriptions: age >= 1.3.0 provides hybrid
# ML-KEM-768 + X25519 keys (`age-keygen -pq`, `age1pq1...` recipients);
# agenix's stock age binaries understand them from that version on;
# rage >= 0.13.0 inter-operates.
{ lib, pkgs }:
let
  keygenText = keyPath: ''
    umask 077
    key="${keyPath}"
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
in
{
  # Option set shared verbatim across platforms; only the keyPath default
  # differs (host-persistent path vs user XDG data home).
  mkOptions = defaultKeyPath: {
    enable = lib.mkEnableOption "post-quantum age identity for agenix";

    keyPath = lib.mkOption {
      type = lib.types.str;
      default = defaultKeyPath;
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
        agenix's own decrypt binaries understand these keys from 1.3.0
        on. rage >= 0.13.0 also works and interoperates.
      '';
    };

    replaceSshIdentities = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Drop SSH identities from age.identityPaths and use ONLY the
        post-quantum identity. Enable only after every secret the host
        (or user) consumes has been rekeyed to its age1pq1 recipient —
        until then the generated key is appended to the existing
        identities so classic-encrypted secrets keep decrypting during
        migration.
      '';
    };
  };

  # Idempotent keygen: age-keygen refuses to overwrite an existing OUTPUT
  # file, so the first invocation mints the keypair and every later run
  # only refreshes the .pub file (also repairs a missing/deleted .pub).
  mkKeygenScript =
    {
      name ? "agenix-pq-keygen",
      package,
      keyPath,
    }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        package
        pkgs.coreutils
      ];
      text = keygenText keyPath;
    };

  mkPubkeyCmd =
    {
      name ? "agenix-pq-pubkey",
      publicKeyPath,
    }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [ pkgs.coreutils ];
      text = ''cat "${publicKeyPath}"'';
    };

  mkVersionAssertion = package: {
    assertion = lib.versionAtLeast (lib.getVersion package) "1.3.0";
    message = "oxc.services.agenix-pq: age >= 1.3.0 is required for post-quantum keys (got ${lib.getVersion package}).";
  };
}
