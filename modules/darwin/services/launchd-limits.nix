# macOS default launchd soft limit is 256 open files per process
# (`launchctl limit maxfiles` -> "256 unlimited"). GUI-launched
# terminals inherit that soft limit, and nix flake evaluation opens
# hundreds of descriptors at once (tarball cache + git mirrors),
# failing with EMFILE:
#   error: opening Git repository ".../tarball-cache-v2":
#   could not open '.../config': Too many open files
# One-shot root daemon raises the system launchd limits at boot.
# One-time manual equivalent for the current boot:
#   sudo launchctl limit maxfiles 65536 524288
{
  launchd.daemons.limit-maxfiles = {
    script = ''
      exec /bin/launchctl limit maxfiles 65536 524288
    '';
    serviceConfig = {
      RunAtLoad = true;
      ProcessType = "Background";
    };
  };
}
