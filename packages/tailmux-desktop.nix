{ pkgs }:
let
  inherit (pkgs)
    lib
    rustPlatform
    fetchFromGitHub
    cargo-tauri
    fetchPnpmDeps
    nodejs_22
    pnpm_10
    pnpmConfigHook
    pkg-config
    wrapGAppsHook3
    glib-networking
    libayatana-appindicator
    libsoup_3
    openssl
    webkitgtk_4_1
    makeWrapper
    ;

  version = "2.1.3";
  pnpm = pnpm_10;
  tailmux = import ./tailmux.nix { inherit pkgs; };
  src = fetchFromGitHub {
    owner = "GrowlyX";
    repo = "tailmux";
    rev = "19444d4630f864ea53b42ce91366431927e78217";
    hash = "sha256-Qi+f86StUlIQt+l9zANm0eUnbmbVo0gHjPNhaibtIFw=";
  };
in
rustPlatform.buildRustPackage {
  pname = "tailmux-desktop";
  inherit version src;

  cargoRoot = "desktop/src-tauri";
  buildAndTestSubdir = "desktop/src-tauri";
  cargoHash = "sha256-rY4a4SugMrJAvZTfZllaUHP7QM3M7zYtt6Gw/A8b9/g=";

  pnpmRoot = "desktop";
  pnpmDeps = fetchPnpmDeps {
    inherit src;
    pname = "tailmux-desktop";
    inherit version pnpm;
    postPatch = "cd desktop";
    fetcherVersion = 3;
    hash = "sha256-ypMGdKuL5GYidwBSP3NiHzICKTLKbPt8Fliz4TFPTNc=";
  };

  nativeBuildInputs = [
    cargo-tauri.hook
    nodejs_22
    pkg-config
    pnpm
    pnpmConfigHook
    wrapGAppsHook3
    makeWrapper
  ];

  buildInputs = [
    glib-networking
    libayatana-appindicator
    libsoup_3
    openssl
    webkitgtk_4_1
  ];

  postPatch = ''
    shopt -s nullglob
    libappindicatorFiles=("$cargoDepsCopy"/*/libappindicator-sys-*/src/lib.rs)
    test "''${#libappindicatorFiles[@]}" -gt 0
    for libappindicatorRs in "''${libappindicatorFiles[@]}"; do
      substituteInPlace "$libappindicatorRs" \
        --replace-fail "libayatana-appindicator3.so.1" "${libayatana-appindicator}/lib/libayatana-appindicator3.so.1"
    done

    substituteInPlace desktop/src-tauri/tauri.conf.json \
      --replace-fail '"version": "0.0.0"' '"version": "${version}"'
  '';

  postInstall = ''
    rm -f "$out/bin/tailmux"
    wrapProgram "$out/bin/tailmux-desktop" \
      --prefix PATH : ${lib.makeBinPath [ tailmux ]}
  '';

  doCheck = true;

  meta = {
    description = "Tailscale tailnet tray and dashboard for Linux";
    homepage = "https://github.com/GrowlyX/tailmux";
    license = lib.licenses.bsd3;
    mainProgram = "tailmux-desktop";
    platforms = [ "x86_64-linux" ];
  };
}
