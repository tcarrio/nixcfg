{
  lib,
  buildGoModule,
  fetchFromGitHub,
  ...
}:

# Expects a buildGoModule bound to a Go toolchain new enough for go.mod
# (1.27.4+); see the trunk call site in pkgs/default.nix.
buildGoModule rec {
  pname = "network-doctor";
  version = "2.5.2";

  src = fetchFromGitHub {
    owner = "heymaikol";
    repo = "network-doctor";
    rev = "v${version}";
    hash = "sha256-hITm6Nuf+tlM1SdEFcKf6BgYnG1xwvpImfR6szEFZlg=";
  };

  vendorHash = "sha256-WKLOvpVtOX62xuA7+vuyBxpYvYjXWQrNIhwmZIRRrgQ=";

  subPackages = [ "." ];

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
  ];

  # The module root builds as `network-doctor`; the CLI is `netdoc`.
  postInstall = ''
    mv $out/bin/network-doctor $out/bin/netdoc
  '';

  # Acceptance tests need network namespaces and a live network.
  doCheck = false;

  meta = {
    description = "Cross-platform network troubleshooting TUI with plain-English diagnosis";
    mainProgram = "netdoc";
    homepage = "https://github.com/heymaikol/network-doctor";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ tcarrio ];
  };
}
