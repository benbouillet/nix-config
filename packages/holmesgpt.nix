{ pkgs }:
let
  # renovate: datasource=github-release-attachments depName=HolmesGPT/holmesgpt versioning=semver
  version = "0.50.0";
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "holmesgpt";
  inherit version;

  src = pkgs.fetchurl {
    url = "https://github.com/HolmesGPT/holmesgpt/releases/download/${version}/holmes-linux-amd64-${version}.zip";
    hash = "sha256:a0e1c23b8848a436e8a529dee19edb272e1fb5d1b2d0e6bb682e13901fdea6d2";
  };

  nativeBuildInputs = [
    pkgs.autoPatchelfHook
    pkgs.unzip
  ];
  buildInputs = [ pkgs.zlib ];

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec" "$out/bin"
    cp -r holmes "$out/libexec/holmes"
    ln -s ../libexec/holmes/holmes "$out/bin/holmes"
    runHook postInstall
  '';

  meta = {
    description = "CLI for the HolmesGPT SRE agent";
    homepage = "https://github.com/HolmesGPT/holmesgpt";
    license = pkgs.lib.licenses.asl20;
    mainProgram = "holmes";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
  };
}
