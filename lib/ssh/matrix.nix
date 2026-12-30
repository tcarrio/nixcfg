let
  manualKeys = {
    yubikeyFido = "sk-ecdsa-sha2-nistp256@openssh.com AAAAInNrLWVjZHNhLXNoYTItbmlzdHAyNTZAb3BlbnNzaC5jb20AAAAIbmlzdHAyNTYAAABBBHd1Depf72rUBC6FCZ06ziB5SRik7FRfYaCDMoju2HkoWRT1X5655144waK0hUQ2ptgvqffDwX0YINiN2xZWFK0AAAAEc3NoOg== tom@carrio.dev";
    # herdr SSH client on motorola-razr-plus-2024-1
    herdrMobile = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINi7KqBFVQYh3/0ZG4HzBX2S7Ftc7RHznMMiT7nx94S8 herdr-mobile";
  };
in
rec {
  # exports the system definitions directly
  systems = import ./systems.nix;

  # collect logical groupings of systems
  groups = rec {
    remote_build_clients = with systems; [
    ];

    privileged_users = with systems; [
      gokin.tcarrio
      gokin.noprompt
      obsidian.host
      obsidian.tcarrio
      manualKeys.yubikeyFido
    ];

    users =
      with systems;
      [
        void.tcarrio
      ]
      ++ privileged_users;

    # Keys from personal mobile devices — grant on a per-host basis
    # (gokin tailnet sshd), NOT via privileged_users (that group lands
    # in authorized_keys on every NIXOS host pulling the matrix).
    mobile_keys = [
      manualKeys.herdrMobile
    ];

    deploy_keys = with systems; [
    ];

    backup_keys = [
    ];
  };
}
