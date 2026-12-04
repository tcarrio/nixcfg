# Post-quantum agenix user identity (home-manager).
#
# User-owned counterpart of the NixOS/darwin agenix-pq modules: a hybrid
# ML-KEM-768 + X25519 age keypair minted into the user's XDG data home on
# first `home-manager switch` (home.activation), refreshed for launchd
# (darwin) or the systemd user manager (Linux), and appended to
# age.identityPaths of agenix's home-manager module.
#
# Useful wherever agenix secrets decrypt in user scope — standalone
# home-manager on any distro (greybox), or user-level secrets on
# NixOS/darwin hosts whose SYSTEM-level identity is separate. The key is
# owned by the user; host-level identities belong to the NixOS, darwin, or
# system-manager variants.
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

  agenixPresent = (options ? age) && (options.age ? identityPaths);
in
{
  options.oxc.services.agenix-pq = factory.mkOptions "${config.xdg.dataHome}/agenix-pq/key";

  # `age.*` definitions must be absent (not mkIf'd) when the agenix HM
  # module is not imported: a definition of a NONEXISTENT option errors
  # even inside `mkIf false`. Missing agenix downgrades to a warning.
  config = lib.mkIf cfg.enable (
    {
      warnings = lib.optionals (!agenixPresent) [
        "oxc.services.agenix-pq: agenix home-manager module (age.* options) not imported — generating the key, but it is NOT wired into age.identityPaths."
      ];

      assertions = [ (factory.mkVersionAssertion cfg.package) ];

      oxc.services.agenix-pq.publicKeyPath = "${cfg.keyPath}.pub";

      # Switch-time generation: activation runs before agents/units reload.
      home.activation.agenixPqKeygen = lib.hm.dag.entryAnywhere "${keygen}/bin/agenix-pq-keygen";

      # Boot/login-time generation, mirroring agenix HM's own dual path.
      systemd.user.services.agenix-pq-keygen = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        Unit = {
          Description = "Generate the post-quantum age user key for agenix";
          Before = [ "agenix.service" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = "${keygen}/bin/agenix-pq-keygen";
          RemainAfterExit = true;
        };
        Install.WantedBy = [ "default.target" ];
      };

      launchd.agents.agenix-pq-keygen =
        lib.mkIf (pkgs.stdenv.hostPlatform.isDarwin && (options ? launchd))
          {
            enable = true;
            config = {
              ProgramArguments = [ "${keygen}/bin/agenix-pq-keygen" ];
              RunAtLoad = true;
              ProcessType = "Background";
            };
          };

      home.packages = [
        cfg.package
        (factory.mkPubkeyCmd { inherit (cfg) publicKeyPath; })
      ];
    }
    // lib.optionalAttrs agenixPresent {
      # agenix HM default identities are ~/.ssh/id_ed25519 + id_rsa;
      # re-state them explicitly in append mode (option defaults never
      # merge with definitions).
      age.identityPaths =
        if cfg.replaceSshIdentities then
          lib.mkForce [ cfg.keyPath ]
        else
          [
            cfg.keyPath
            "${config.home.homeDirectory}/.ssh/id_ed25519"
            "${config.home.homeDirectory}/.ssh/id_rsa"
          ];
    }
  );
}
