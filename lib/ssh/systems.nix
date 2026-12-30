# NOTE 2026-12-04: three keys in this file carried single-character
# transcription corruption (inserted/dropped chars mid-blob — they
# failed `ssh-keygen -lf` and silently broke authorized_keys on every
# host pulling the matrix). gokin.tcarrio + obsidian.tcarrio were
# restored from authoritative copies (live agent / eru key mirror).
# void.host (root@t510-headless) is STILL UNPARSEABLE — no source of
# truth at hand; fix or drop it when the void laptop is relevant again.
#
# IMPORTANT: This file is programmatically managed, so you must adhere to certain limitations
# with the library being utilized. Currently this is `nix-converter` which does not
# seem to support nested properties inline, e.g. `glass.host = "..."` is not interpreted
# as a nested object, and it drops the "host" element completely and results in `glass = "..."`.
#
# Hosts not managed by this repo anymore live in their consuming repos:
#   - orca, nuc0-9, mailgw, pilot: eru (github:tcarrio/eru) carries their keys
#   - glass, phoenix: decommissioned
{
  gokin = {
    tcarrio = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBMraFs21gOnLAfu27wDvjdR5Z9xEDFetHeTKNjVA89HkM/8LGSS3Zch26/nEMZKqFPYNxhb7MoWVWUGsckOimeY= Secured-TouchID-Key@secretive.gokin.local";
    # TouchID key above: Secretive refuses non-interactive signing —
    # BatchMode ssh (nix copy, unattended nixos-rebuild) can never use
    # it. noprompt is the automation/deploy half (same agent, no user
    # interaction); baked into the droplet bootstrap image, added here
    # 2026-12-30 so steady-state root deploy login (wrasse — no ts-ssh
    # by doctrine) can run unattended.
    noprompt = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEcwjBDRXg5VsSheH3SX0mx+LIO0LYwS64APlxF0pW68Xl2K2r/+CjmkZjVFS1IgZXjyDot8qZgMVXIMAnjydcM= GitHub-NoPrompt-Gokin@secretive.gokin.local";
  };

  # Obsidian desktop
  obsidian = {
    host = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCjGeJn0nLBrJMLR3RNOiIotDURUw5NDPL23UtnnltaHYyInudreuJUdht1wiSu1CZeuyko0oawS+0w9kYz9OPJMobaYfnXrCMqsvJ8PB7B1Ddo4JPA2OqRCeWB4n+3Ez8n7RXDeEx0ms3xerotsGMFR+g2cQ5tw8si9co/PmrLJu+VRKUSEgaZN18D2LZlAG/+6uu/qXGWbIkM8Nodv4ZiBhGvaXLTWwWCHTIm1xW15009UIkVSituVvrACBQXjoM6CeBWfH9NbrZPogMWVpiF4kgvnAHTAu0Oe3k62vmyTlB71p2srXif4zJRWVdpqgjO3YLDLtgwrrakNe7twzhWoRmviKU1ZZyxZm7NKw917ZzsTaE2ZHZ5JRFFAC/t9SrGcT/PoeYMgUk6vWvJc3igX5WHcEMzIaBLhemKaPo3XpskWhg4bSYwig54CZ99uYhFINb8AhYTU6+//205jVB0JCTSIcKIsI5Jbq72pt3D7+9yeaDXR/dQbf5CBCStGwFw8RvInDUpf4Qvyj4mnUZKpICXghVuR8swdNX7mXEJVSIkohEuu2iWnebvnx1bbZJqvHQB8gCQY4Ss8vUuiSEGYMoHQhEh4LpHo8n2xTr9SrbJFYhjto+E/6npAf+P7cR1Y5QeMJYGvEfJMcLoUcCxTyLULMuIfrgAaGNo9+S2Qw== root@obsidian";
    tcarrio = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDe7xvr45OB0rHkLy9EWSxGGe/OpmMqawr90+d/RXTP2F9H/X7DDByLuH1VMNtjYAltnRO4zQW6vod90EptfuiTOl6B1lipg2abkRg8yFe+BWSzgNdtzmaKp0UEA6+EbeQft/zGEaPcibcJT8OFEeGdYeMthq5bXiFowgBgdIaMxNo5wn7SButgvT6Jo9VXyWUbMG/HkIKpNzNP1bfMhYcrGGWVfiu3Lyvulj2lJ4OkbEXMQN+sPE+Ti5rUX07zc0sqAvohRxTwAeSJM7RndD4+rEb/tj8bpHYbvcZwmvmVculh/5+vDnWRXJCjbuj6gMnvn2Njbz7Mu6xRZx+ev4SdXpO5vdvd2BBV08fvrWx3iMAqGNppqS0h4UadtApWkx1TjMMuvyk+SZmAtv8OQ662SauS3pIUpr+o8D7BjS8my1mQP5MMW7M3rvpBJ5TlKf2RecDR43R1MZdKzgtKmTLtlarna30Xt4phDXhpyW7C5L9DruZ9MV1Gc4820juIplmN2/WGcwvLGxu+YMiN7jm26T/2bogr039Bpcb3aPLTTm1dkC4qowcFQ7Eww3QH5ECRg8e8b/BaQgA0CUXOZxDSIH3X3c0LdEUCuXVrCc9bHK8U8XFijbMkosIQabudqPiXBXDsrKDSu0qI//T315EfNeXGCocmM5Ujb2P7a2zZFQ== tom@carrio.dev";
  };

  # Void laptop
  void = {
    host = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQC9TxciSqBZXPjnHYlv1+2D1tjKYR2jLUigtANtdS34YESWveh0eiaYp7hHVi2BedVJOe/vKI6JllnX/CeNGtMI+PowVBniov5WvPkOTbS9p8fsGJP1OqPxlFR6jq7te6/KzLDbMMk91miFOTx27qZ2kWk01K7AGqNQ8BotBRojsAONB9M1JAv42CSuZmB/nKe2zWCpWoMhMGzqOD/TzrO3qLZ1rLUHkXV8cIWoDaWRngAV/sLMrrQglRvXz9GkNPq98JsXM0XL0GrEnEUz8rPx+kS7hF3Ysq2MNawd0CeaG8aeCoNwGep74nPTqfV/nAs9xYa9M53fFAOO/Hoi0yxmZIe1324ure7QKgNLDiRIxPfIvf1LNvdNoxWjKKyaoTwRLh8E2Nn5dx94kzRfPaeMK6uMSNhoLu2blqI0omTmKi9OKgmmZpB1+2vK7C24HJQ2xQU4UR63SlwvTT+u38cewXg9nJOiMERBbj0U24hPRsh9ed9b38vAwdpACmx0diL+Qyr7Q3MnMNuPC9PuvMoLLrzxGbQmaxLToaEbGsm9ah5vTSku6OYD3ek7qnfJpRY0/dMoDtwkBsF4ZU54Hql3ks9BScG8d1JmU6ExQjQhvzMn6CIlf/ivgVubNlTf9wKqtKqpxQrKMCRdcuPbWw57tvmUA/bKCcjEfRFwlAwY2tQ== root@t510-headless";
    tcarrio = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG/YX263nli8x0brqKtktwAaqmChPVyYcPqCKY5RDzZl tcarrio@t510";
  };
}
