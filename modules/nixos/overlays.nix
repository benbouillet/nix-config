{
  nixpkgs.overlays = [
    (_: prev: {
      llama-cpp =
        let
          version = "1.2.0";
          src = prev.fetchFromGitHub {
            owner = "ggml-org";
            repo = "llama.cpp";
            rev = "7b923e60af99239b876f33c192b736623ab573cf";
            hash = "sha256-lXTHl74vx6vzPJnHvajH0CCKd9y0rUM7KJZzZm7UmmM=";
          };
          buildNumber = "13368";
          buildCommit = "7b923e6";
          npmDepsHash = "sha256-DTRhawes52okfj8z8F5fhrU7KeAOUoxyAcb1xaaRyiw=";
        in
        prev.llama-cpp.overrideAttrs (old: {
          inherit version src;

          npmRoot = "ui/apps/chat";
          inherit npmDepsHash;
          npmDeps = prev.fetchNpmDeps {
            name = "llama-cpp-${version}-npm-deps";
            inherit src;
            patches = old.patches or [ ];
            preBuild = ''
              pushd ui/apps/chat
            '';
            hash = npmDepsHash;
          };

          buildInputs = old.buildInputs ++ prev.lib.optionals (
            builtins.elem "-DGGML_CUDA:BOOL=TRUE" old.cmakeFlags
          ) [ (prev.lib.getOutput "include" prev.cudaPackages.cuda_nvml_dev) ];

          preConfigure = ''
            pushd ui/apps/chat
            LLAMA_BUILD_NUMBER=${buildNumber} npm run build
            popd
          '';

          cmakeFlags =
            builtins.filter (
              flag:
              !(prev.lib.hasPrefix "-DLLAMA_BUILD_NUMBER:" flag)
              && !(prev.lib.hasPrefix "-DLLAMA_BUILD_COMMIT:" flag)
            ) old.cmakeFlags
            ++ [
              "-DLLAMA_BUILD_NUMBER:STRING=${buildNumber}"
              "-DLLAMA_BUILD_COMMIT:STRING=${buildCommit}"
            ];
        });
    })
    # (final: prev: {
    #   bambu-studio =
    #     let
    #       pname = "bambu-studio";
    #       version = "02.06.01.55";
    #       ubuntu_version = "ubuntu24.04-v${version}-20260429100944";
    #       src = prev.fetchurl {
    #         url = "https://github.com/bambulab/BambuStudio/releases/download/v${version}/BambuStudio_${ubuntu_version}.AppImage";
    #         hash = "sha256-TEFQeN2Wy3IlhzDM61w299CusvJLYpEiFpQndIvFbDw=";
    #       };
    #     in
    #     prev.appimageTools.wrapType2 {
    #       name = "BambuStudio";
    #       inherit pname version src;
    #
    #       profile = ''
    #         export SSL_CERT_FILE="${prev.cacert}/etc/ssl/certs/ca-bundle.crt"
    #         export GIO_MODULE_DIR="${prev.glib-networking}/lib/gio/modules/"
    #       '';
    #
    #       extraPkgs =
    #         pkgs: with pkgs; [
    #           cacert
    #           glib
    #           glib-networking
    #           gst_all_1.gst-plugins-bad
    #           gst_all_1.gst-plugins-base
    #           gst_all_1.gst-plugins-good
    #           webkitgtk_4_1
    #         ];
    #
    #       extraInstallCommands =
    #         let
    #           contents = prev.appimageTools.extractType2 { inherit pname version src; };
    #         in
    #         ''
    #           install -Dm444 ${contents}/BambuStudio.desktop $out/share/applications/BambuStudio.desktop
    #           substituteInPlace $out/share/applications/BambuStudio.desktop \
    #             --replace-warn 'Exec=AppRun' 'Exec=bambu-studio'
    #           cp -r ${contents}/usr/share/icons $out/share/
    #         '';
    #     };
    # })
  ];
}
