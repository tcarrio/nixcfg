let
  sshMatrix = import ../lib/ssh/matrix.nix;

  inherit (sshMatrix) groups systems;

  mapSetValues = f: set: map f (map (key: set.${key}) (builtins.attrNames set));

  allSystemHostKeys =
    systems |> mapSetValues (system: system.host or null) |> builtins.filter (host: host != null);

  matches = pattern: string: string |> builtins.match pattern |> builtins.isList;

  # Various key type matchers
  isAgeKey = matches "age[0-9a-z]+";
  isRsaKey = matches "ssh-rsa[[:space:]].*";
  isEd25519 = matches "ssh-ed25519[[:space:]].*";
  # 'sk-' prefixed keys require security key confirmation
  isEcdsaKey = matches "(|sk-)ecdsa-sha2-nistp256(@openssh\\.com)?[[:space:]].*";

  matcherMap = {
    age = isAgeKey;
    rsa = isRsaKey;
    ed25519 = isEd25519;
    ecdsa = isEcdsaKey;
    enclave = isEcdsaKey;
    yubikey = isEcdsaKey;
  };

  # Determine matcher function by the key type.
  # TODO: More extensive checking, right now this incorporates only what matters for my repo
  matcherByKeyType = type: (matcherMap."${type}" or (_: true));

  filterByKeyType =
    keyTypes: keys:
    let
      keyInKeyTypes = key: (builtins.any (keyType: matcherByKeyType keyType key) keyTypes);
    in
    builtins.filter keyInKeyTypes keys;

  agenixSupportedKeyTypes = [
    "age"
    "rsa"
    "ed25519"
  ];
  agenixSupportedKeyFilter = filterByKeyType agenixSupportedKeyTypes;

  autoMeshSystems = allSystemHostKeys;

  ageKeys = {
    backup = "age1f2xkvt5q7qq4yhgya6qagpd02ffyzyp793pm2jq7fxqru3m054dqfpgf2c";
    # macOS host-specific keys
    # gokin = TODO
  };

  backupKeys = with ageKeys; [
    backup
  ];

  base = groups.privileged_users ++ backupKeys ++ groups.backup_keys;

  mkPublicKeys = extraKeys: { publicKeys = agenixSupportedKeyFilter (base ++ extraKeys); };
in
{
  "users/tcarrio/ssh.age" = mkPublicKeys [ ];
  "services/netbird/token.age" = mkPublicKeys autoMeshSystems;
  "services/tailscale/token.age" = mkPublicKeys autoMeshSystems;
  # orca's service secrets now live in the eru repo (eru/secrets);
  # hosts migrating to eru carry their secrets there. autoMeshSystems
  # shrank with the fleet move — the .age files below still carry the
  # OLD (larger) recipient sets until the next `agenix -r` rekey with a
  # decrypt identity (backup-age or obsidian); rules are the source of
  # truth for every future edit/rekey.
  "services/hoarder/env.age" = mkPublicKeys [ ];

  "network-shares/ds418/smb.conf.age" = mkPublicKeys [ ];

  # NUC host-key placeholders (empty recipient sets) dropped with the
  # nuc0-9 migration to eru; re-add there when the fleet reprovisions.

  # spotify + mopidy
  "services/spotify/client.age" = mkPublicKeys groups.users;
}
