{
  lib,
  stdenvNoCC,
  python3,
  makeWrapper,
  ffmpeg,
  fetchurl,
  runCommand,
}:
let
  cpuPython = python3.override {
    packageOverrides = _: prev: {
      torch = prev.torch.override {
        cudaSupport = false;
        tritonSupport = false;
      };
    };
  };
  python = cpuPython.withPackages (ps: [
    ps.pocket-tts
    ps.httpx
  ]);
  assets = runCommand "pocket-tts-openai-assets" { nativeBuildInputs = [ python ]; } ''
    mkdir -p "$out"
    python - "$out" \
      ${
        fetchurl {
          name = "pocket-tts-english-model.safetensors";
          url = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve/a7056f505a4a8ca72d8b5fb1440071d6f1a35739/languages/english/model.safetensors";
          hash = "sha256-TFbL0XHGPoom6mH11IuKDNjzxR9GUsCrmhm/zO2Mkx0=";
        }
      } \
      ${
        fetchurl {
          name = "pocket-tts-french-model.safetensors";
          url = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve/1e08e6a23401048648a9fdcfde2f89348215c2a7/languages/french/model.safetensors";
          hash = "sha256-VjZs/tbCW/zTv0xh5m4G769S54pdBuHcreHFiElbxpk=";
        }
      } \
      ${
        fetchurl {
          name = "pocket-tts-english-tokenizer.json";
          url = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve/00eac05ed3d16bdc3f6b5d598874019c34a89214/languages/english/tokenizer.json";
          hash = "sha256-9JhCjh6v7lBJL3vhPcm/r8/BLlCM0OsbAckuzV2MZoc=";
        }
      } \
      ${
        fetchurl {
          name = "pocket-tts-french-tokenizer.json";
          url = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve/8843db76457a91db32077edf8dfcd1c0e3e755fd/languages/french/tokenizer.json";
          hash = "sha256-YhGs/+nLlRcvcfAFHxjibqMFsrMuoAszHul2VRxwiH8=";
        }
      } \
      ${
        fetchurl {
          name = "pocket-tts-alba.safetensors";
          url = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve/a7056f505a4a8ca72d8b5fb1440071d6f1a35739/languages/english/embeddings/alba.safetensors";
          hash = "sha256-WFD0FwKPsr9t4x5eOV5W7nohrA5S7zGuvUpqKEfXLpw=";
        }
      } \
      ${
        fetchurl {
          name = "pocket-tts-estelle.safetensors";
          url = "https://huggingface.co/kyutai/pocket-tts-without-voice-cloning/resolve/a7056f505a4a8ca72d8b5fb1440071d6f1a35739/languages/french/embeddings/estelle.safetensors";
          hash = "sha256-2e/VVlf3S6lIPK7CP5/R0VXhIbBY/u+Grzdg1U6oqhU=";
        }
      } <<'PY'
    import re
    import shutil
    import sys
    from pathlib import Path

    configs_dir = next(
        Path(entry) / "pocket_tts/config"
        for entry in sys.path
        if (Path(entry) / "pocket_tts/config/english.yaml").is_file()
    )

    out = Path(sys.argv[1])
    paths = [Path(path) for path in sys.argv[2:]]
    english_model, french_model, english_tokenizer, french_tokenizer, alba, estelle = paths
    replacements = {
        "english": {
            "weights_path": str(english_model),
            "weights_path_without_voice_cloning": str(english_model),
            "tokenizer_path": str(english_tokenizer),
        },
        "french": {
            "weights_path": str(french_model),
            "weights_path_without_voice_cloning": str(french_model),
            "tokenizer_path": str(french_tokenizer),
        },
    }
    for language, values in replacements.items():
        text = (configs_dir / f"{language}.yaml").read_text()
        text, primary_weight_count = re.subn(
            r"(?m)^weights_path: [^\n]+$",
            f"weights_path: {values['weights_path']}",
            text,
        )
        text, fallback_weight_count = re.subn(
            r"(?m)^weights_path_without_voice_cloning: [^\n]+$",
            f"weights_path_without_voice_cloning: {values['weights_path_without_voice_cloning']}",
            text,
        )
        text, tokenizer_count = re.subn(
            r"(?m)^    tokenizer_path: [^\n]+$",
            f"    tokenizer_path: {values['tokenizer_path']}",
            text,
        )
        if primary_weight_count != 1 or fallback_weight_count != 1 or tokenizer_count != 1:
            raise SystemExit(f"Unexpected Pocket TTS {language} config structure")
        if "hf://" in text:
            raise SystemExit(f"Unexpected remote asset in Pocket TTS {language} config")
        (out / f"{language}.yaml").write_text(text)
    shutil.copyfile(alba, out / "alba.safetensors")
    shutil.copyfile(estelle, out / "estelle.safetensors")
    PY
  '';
in
stdenvNoCC.mkDerivation {
  pname = "pocket-tts-openai";
  version = "1.0.0";
  src = ./.;

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    PATH="${lib.makeBinPath [ ffmpeg ]}:$PATH" \
      POCKET_TTS_ASSETS_DIR="${assets}" \
      PYTHONPATH="$src" ${python}/bin/python -m unittest discover -s "$src/tests" -v
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 "$src/server.py" "$out/libexec/server.py"
    ln -s ${assets} "$out/libexec/assets"
    install -Dm644 "$src/MODEL-NOTICE" "$out/share/doc/pocket-tts-openai/MODEL-NOTICE"
    makeWrapper ${python}/bin/python "$out/bin/pocket-tts-openai" \
      --add-flags "$out/libexec/server.py" \
      --set-default POCKET_TTS_ASSETS_DIR "$out/libexec/assets" \
      --prefix PATH : "${lib.makeBinPath [ ffmpeg ]}"
    runHook postInstall
  '';

  meta = {
    description = "OpenAI-compatible HTTP adapter for Kyutai Pocket TTS";
    homepage = "https://github.com/kyutai-labs/pocket-tts";
    license = lib.licenses.cc-by-40;
    mainProgram = "pocket-tts-openai";
    platforms = lib.platforms.linux;
  };

}
