{ lib, ... }:
{
  services = {
    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        PermitRootLogin = "no";
      };
    };
    sshguard = {
      enable = true;
      whitelist = [
        "192.168.40.0/24"
        "10.0.0.0/8"
        "100.0.0.0/8"
      ];
    };
  };
  programs.ssh.startAgent = lib.mkOverride 999 true;
  # NO blanket 22 here (removed 2026-12-29): it overrode
  # services.openssh.openFirewall = false — the nixpkgs module already
  # opens 22 when openFirewall (default true), and internet-facing
  # hosts (mailgw) set it false for tailnet-only ssh. Keep any global
  # firewall overrides OUT of this mixin.
}
