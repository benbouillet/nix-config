{ pkgs }:
let
  version = "2.2.0";
in
pkgs.buildGoModule {
  pname = "tailmux";
  inherit version;

  src = pkgs.fetchFromGitHub {
    owner = "GrowlyX";
    repo = "tailmux";
    rev = "19444d4630f864ea53b42ce91366431927e78217";
    hash = "sha256-Qi+f86StUlIQt+l9zANm0eUnbmbVo0gHjPNhaibtIFw=";
  };

  vendorHash = "sha256-cCdGBcJhZp+8hdMaayeGDiGPw8HHarS3YevNOZdwiVc=";

  subPackages = [ "cmd/tailmux" ];
  env.CGO_ENABLED = "0";
  env.GOTOOLCHAIN = "local";
  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
    "-X main.selfUpdate=off"
  ];

  doCheck = false;

  meta = {
    description = "CLI proxy for accessing Tailnet services";
    homepage = "https://github.com/GrowlyX/tailmux";
    license = pkgs.lib.licenses.mit;
    mainProgram = "tailmux";
    platforms = [ "x86_64-linux" ];
  };
}
