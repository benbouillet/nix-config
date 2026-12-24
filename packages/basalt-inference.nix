{
  lib,
  stdenvNoCC,
  fetchurl,
  gnutar,
  gzip,
  makeWrapper,
  patchelf,
  addDriverRunpath,
  python312,
  cudaPackages_13,
  stdenv,
}:
let
  version = "0.11.0";
  python = python312.withPackages (ps: [
    ps.jinja2
    ps.markupsafe
    ps.numpy
    ps.pillow
    ps.psutil
    ps.pypdf
    ps.pyyaml
    ps.regex
    ps.tqdm
  ]);
in
stdenvNoCC.mkDerivation {
  pname = "basalt-inference";
  inherit version;

  src = fetchurl {
    url = "https://github.com/jesdga95/basalt/releases/download/v${version}/basalt-v${version}-linux-x64.tar.gz";
    hash = "sha256-OTJQ0MIOd+ZIZ/se3BG5cD1dMdTqEpNDtQAHBRWFT9w=";
  };

  nativeBuildInputs = [
    gnutar
    gzip
    makeWrapper
    patchelf
    addDriverRunpath
  ];

  sourceRoot = "basalt-v${version}-linux-x64";

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/basalt" "$out/bin"
    cp -a bin data docs serve tools LICENSE README.md THIRD_PARTY_LICENSES pyproject.toml uv.lock "$out/share/basalt/"

    runtimeLibs="${
      lib.makeLibraryPath [
        cudaPackages_13.cuda_cudart
        cudaPackages_13.libcublas
        stdenv.cc.cc.lib
      ]
    }"
    for executable in "$out/share/basalt/bin/basalt" "$out/share/basalt/bin/basalt-vision"; do
      patchelf --set-interpreter "${stdenv.cc.bintools.dynamicLinker}" "$executable"
      patchelf --set-rpath "$runtimeLibs" "$executable"
    done

    makeWrapper "$out/share/basalt/bin/basalt" "$out/bin/basalt" \
      --prefix PATH : "${python}/bin" \
      --prefix LD_LIBRARY_PATH : "$runtimeLibs" \
      --run "cd '$out/share/basalt'"

    runHook postInstall
  '';

  dontStrip = true;

  postFixup = ''
    addDriverRunpath "$out/share/basalt/bin/basalt"
    addDriverRunpath "$out/share/basalt/bin/basalt-vision"
  '';

  meta = {
    description = "Local NVIDIA Blackwell inference engine and OpenAI-compatible server";
    homepage = "https://github.com/jesdga95/basalt";
    license = lib.licenses.mit;
    mainProgram = "basalt";
    platforms = [ "x86_64-linux" ];
  };
}
