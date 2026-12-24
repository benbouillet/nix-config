{ pkgs, ... }:
let
  revision = "f3ff3571791e39611d31c381e3a41a3af07b4987";
  model = pkgs.fetchurl {
    url = "https://huggingface.co/hexgrad/Kokoro-82M/resolve/${revision}/kokoro-v1_0.pth";
    hash = "sha256-SW26EY0aWPXz2y78iNvcIW4Eg/yJ/m5H7h8sU/GK0eQ=";
  };
  config = pkgs.fetchurl {
    url = "https://huggingface.co/hexgrad/Kokoro-82M/resolve/${revision}/config.json";
    hash = "sha256-WrsB4kA7ByvwPQT94WBEPiCdeg2tSaQjvhUZa5tDwX8=";
  };
  voice =
    filename: hash:
    pkgs.fetchurl {
      url = "https://huggingface.co/hexgrad/Kokoro-82M/resolve/${revision}/voices/${filename}.pt";
      inherit hash;
    };
  englishVoice = voice "af_heart" "sha256-CrVwm4/6sZv9hJzRHZj3W2CvdzMlOtDWexI4KhAstP8=";
  frenchVoice = voice "ff_siwis" "sha256-gHO/LSxLlUOpDy8P0hRN5O0Vfi1Led3rDVEjBmFx+8k=";
in
{
  virtualisation.oci-containers.containers.kokoro = {
    image = "ghcr.io/remsky/kokoro-fastapi-cpu:v0.11.0@sha256:e4a6c05b7d751236a71c00d14d9345e27e0dcae599d28de557dd6a80d4c5cd49";
    ports = [ "127.0.0.1:18880:8880" ];
    volumes = [
      "${model}:/app/api/src/models/v1_0/kokoro-v1_0.pth:ro"
      "${config}:/app/api/src/models/v1_0/config.json:ro"
      "${englishVoice}:/app/api/src/voices/v1_0/af_heart.pt:ro"
      "${frenchVoice}:/app/api/src/voices/v1_0/ff_siwis.pt:ro"
    ];
    environment = {
      DEFAULT_VOICE = "af_heart";
      DOWNLOAD_MODEL = "false";
      HF_HUB_OFFLINE = "1";
      MODEL_AUTO_UNLOAD_TIMEOUT_SECONDS = "0";
      TRANSFORMERS_OFFLINE = "1";
      USE_GPU = "false";
    };
  };
}
