# oxc.waitForHttp — composable HTTP readiness gate for systemd units.
#
# WHY: `after = [ "x.service" ]` orders against unit activation, not
# against the service ANSWERING. Two live hits on the 26.11 switch
# (2026-12-27): podman-stalwart went active when conmon started (binary
# bound 443 seconds later — stalwart-apply got connection refused) and
# opencloud.service went active before the IDM/proxy answered
# (papersmith-seed got 502 through Caddy). Any unit whose job is API
# calls into another service needs a listener probe, not an ordering
# edge — this is that probe, shared instead of hand-rolled per unit.
#
# USE (ExecStartPre is the intended mount point):
#   systemd.services.foo.serviceConfig.ExecStartPre =
#     config.oxc.waitForHttp pkgs [
#       { url = "https://127.0.0.1:8443/"; insecure = true; }        # any response = ready
#       { url = "http://127.0.0.1:9200/"; status = [ 200 401 ]; }    # auth gate answers
#       { url = "http://127.0.0.1:8080/health";                      # body/JSON gates
#         json = { path = ".status"; value = "pass"; }; }
#     ];
#
# Target attrs:
#   url            (string, required) — full URL, queried with curl
#   status         (int | list int | null, default null) — acceptable
#                  response codes; null = ANY response means ready
#   bodyContains   (string | null, default null) — substring that must
#                  appear in the response body (grep -F, no regex)
#   json           ({ path, value } | null, default null) — jq path
#                  whose extracted value must equal `value` (string
#                  compare; jq -r so JSON scalars arrive unquoted)
#   insecure       (bool, default false) — pass -k (self-signed origin)
#   connectTimeout (seconds, default 2) — per-attempt curl connect cap
#   maxTime        (seconds, default 10) — per-attempt curl total cap
#
# Script-level args (third curried layer):
#   timeout  (seconds, default 120) — total wait budget before exit 1
#   interval (seconds, default 2)  — poll sleep between sweeps
#
# All targets must pass in the SAME sweep; exits 0 on the first
# fully-ready sweep, 1 (with the target list on stderr) at deadline.
# Returns a writeShellScript derivation — executable, self-contained,
# usable directly as ExecStartPre.
#
# Types.raw option (readOnly, internal) per the parseTarget precedent:
# consumed as a function by host modules in eru and nixcfg alike.
{
  lib,
  ...
}:
let
  # Target spec validation — fail at EVAL time, not 120s into a deploy.
  # `or null` accesses keep missing attrs from throwing before their
  # own check runs.
  checkTarget =
    i: t:
    let
      status = t.status or null;
      statusType = builtins.typeOf status;
      url = t.url or null;
    in
    lib.throwIfNot (t ? url) "oxc.waitForHttp target ${toString i}: url is required" (
      lib.throwIfNot (builtins.typeOf url == "string")
        "oxc.waitForHttp target ${toString i}: url must be a string"
        (
          lib.throwIfNot (status == null || statusType == "int" || statusType == "list")
            "oxc.waitForHttp target ${toString i}: status must be int, list of ints, or null"
            (
              lib.throwIfNot
                (status == null || statusType != "list" || builtins.all (s: builtins.typeOf s == "int") status)
                "oxc.waitForHttp target ${toString i}: status list must contain only ints"
                (
                  lib.throwIfNot
                    ((t.bodyContains or null) == null || builtins.typeOf (t.bodyContains or null) == "string")
                    "oxc.waitForHttp target ${toString i}: bodyContains must be a string"
                    (
                      lib.throwIfNot (
                        (t.json or null) == null || (t.json ? path && t.json ? value)
                      ) "oxc.waitForHttp target ${toString i}: json needs { path, value }"
                    )
                )
            )
        )
    );

  # One target = one bash gate block setting ready=0 on any miss. All
  # checks read the SAME response (one curl per target per sweep), so
  # status + body + json compose without extra requests.
  mkGate =
    pkgs: t:
    let
      status = t.status or null;
      statusList =
        if status == null then
          null
        else if builtins.typeOf status == "list" then
          status
        else
          [ status ];
      statusCase = lib.optionalString (statusList != null) ''
        case "$code" in
          ${lib.concatStringsSep "|" (map toString statusList)}) ;;
          *) ready=0 ;;
        esac
      '';
      bodyCheck = lib.optionalString ((t.bodyContains or null) != null) ''
        grep -qF ${lib.escapeShellArg t.bodyContains} "$body_file" || ready=0
      '';
      jsonCheck = lib.optionalString ((t.json or null) != null) ''
        [ "$(${lib.getExe pkgs.jq} -r ${lib.escapeShellArg t.json.path} "$body_file")" = ${lib.escapeShellArg t.json.value} ] || ready=0
      '';
    in
    ''
      # --- ${t.url} ---
      code="$(${lib.getExe pkgs.curl} ${
        lib.optionalString (t.insecure or false) "-k"
      } -s -o "$body_file" -w '%{http_code}' --connect-timeout ${
        toString (t.connectTimeout or 2)
      } --max-time ${toString (t.maxTime or 10)} ${lib.escapeShellArg t.url} 2>/dev/null || echo 000)"
      if [ "$code" = "000" ]; then
        ready=0
      else
        # bash rejects an empty else branch — ":" keeps targets with
        # no gates (any-response probes) syntactically valid
        :
        ${statusCase}
        ${bodyCheck}
        ${jsonCheck}
      fi
    '';
in
{
  options.oxc.waitForHttp = lib.mkOption {
    type = lib.types.raw;
    readOnly = true;
    internal = true;
    description = "HTTP readiness gate builder: pkgs -> targets -> { timeout, interval } -> ExecStartPre script derivation. See modules/shared/wait-for-http.nix header.";
  };

  config.oxc.waitForHttp =
    pkgs: targets:
    {
      timeout ? 120,
      interval ? 2,
    }:
    let
      # force validation even though checkTarget result is discarded
      # (deepSeq — seq only forces the list spine, elements stay lazy)
      _validated = builtins.deepSeq (lib.imap0 checkTarget targets) null;
      gates = lib.concatStringsSep "\n" (map (mkGate pkgs) targets);
      report = lib.concatStringsSep "\n" (map (t: "  echo '  ${t.url}' >&2") targets);
    in
    builtins.seq _validated (
      pkgs.writeShellScript "wait-for-http" ''
        set -u
        body_file="$(mktemp)"
        trap 'rm -f "$body_file"' EXIT
        deadline=$(( $(date +%s) + ${toString timeout} ))
        while :; do
          ready=1
          ${gates}
          if [ "$ready" -eq 1 ]; then
            exit 0
          fi
          if [ "$(date +%s)" -ge "$deadline" ]; then
            echo "wait-for-http: not ready after ${toString timeout}s:" >&2
            ${report}
            exit 1
          fi
          sleep ${toString interval}
        done
      ''
    );
}
