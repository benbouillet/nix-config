import io
import os
import struct
import subprocess
import threading
from pathlib import Path

import scipy.io.wavfile
import torch
from fastapi import FastAPI, HTTPException
from fastapi.responses import Response
from pydantic import BaseModel, ConfigDict, Field

ASSETS_DIR = Path(os.environ.get("POCKET_TTS_ASSETS_DIR", Path(__file__).parent / "assets"))
SUPPORTED_FORMATS = {
    "wav": ("audio/wav", ["-f", "wav"]),
    "mp3": ("audio/mpeg", ["-f", "mp3", "-codec:a", "libmp3lame"]),
    "opus": ("audio/ogg", ["-f", "ogg", "-codec:a", "libopus"]),
    "aac": ("audio/aac", ["-f", "adts", "-codec:a", "aac"]),
    "flac": ("audio/flac", ["-f", "flac", "-codec:a", "flac"]),
    "pcm": ("audio/pcm", ["-f", "s16le", "-codec:a", "pcm_s16le"]),
}


class SpeechRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    model: str
    input: str
    voice: str = "alba"
    response_format: str = "mp3"
    speed: float = Field(default=1.0, ge=0.25, le=4.0)


def wav_bytes(audio: torch.Tensor, sample_rate: int) -> bytes:
    output = io.BytesIO()
    scipy.io.wavfile.write(output, sample_rate, audio.detach().cpu().numpy())
    return output.getvalue()


def encode_audio(audio: bytes, response_format: str, speed: float) -> bytes:
    _, format_args = SUPPORTED_FORMATS[response_format]
    if response_format == "wav" and speed == 1.0:
        return audio

    filters = []
    remaining = speed
    while remaining < 0.5:
        filters.append("atempo=0.5")
        remaining /= 0.5
    while remaining > 2.0:
        filters.append("atempo=2.0")
        remaining /= 2.0
    if remaining != 1.0:
        filters.append(f"atempo={remaining:.8g}")

    command = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", "pipe:0"]
    if filters:
        command.extend(["-filter:a", ",".join(filters)])
    command.extend(["-f", "wav"] if response_format == "wav" else format_args)
    command.append("pipe:1")
    result = subprocess.run(command, input=audio, capture_output=True, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors="replace"))
    output = bytearray(result.stdout)
    if response_format == "wav":
        data_chunk = output.find(b"data", 12)
        if not output.startswith(b"RIFF") or data_chunk < 0:
            raise RuntimeError("ffmpeg returned an invalid WAV file")
        struct.pack_into("<I", output, 4, len(output) - 8)
        struct.pack_into("<I", output, data_chunk + 4, len(output) - data_chunk - 8)
    return bytes(output)


def create_app(voice_models: dict[str, tuple]) -> FastAPI:
    app = FastAPI(title="Pocket TTS OpenAI API")
    lock = threading.Lock()

    @app.get("/health")
    def health():
        return {"status": "healthy"}

    @app.post("/v1/audio/speech")
    def speech(request: SpeechRequest):
        if request.model != "pocket-tts":
            raise HTTPException(status_code=400, detail="model must be 'pocket-tts'")
        if not request.input.strip():
            raise HTTPException(status_code=400, detail="input must not be empty")
        if len(request.input) > 4096:
            raise HTTPException(status_code=400, detail="input must be 4096 characters or fewer")
        if request.voice not in voice_models:
            raise HTTPException(
                status_code=400,
                detail=f"voice must be one of: {', '.join(voice_models)}",
            )
        if request.response_format not in SUPPORTED_FORMATS:
            raise HTTPException(
                status_code=400,
                detail=f"response_format must be one of: {', '.join(SUPPORTED_FORMATS)}",
            )

        with lock:
            model, voice_state = voice_models[request.voice]
            audio = model.generate_audio(voice_state, request.input)
        try:
            encoded = encode_audio(
                wav_bytes(audio, model.sample_rate), request.response_format, request.speed
            )
        except (OSError, RuntimeError) as error:
            raise HTTPException(status_code=500, detail="audio encoding failed") from error

        return Response(encoded, media_type=SUPPORTED_FORMATS[request.response_format][0])

    return app


def load_app(assets_dir: Path = ASSETS_DIR):
    from pocket_tts import TTSModel

    # MKLDNN JIT needs executable mappings, denied by the llama-swap service sandbox.
    torch.backends.mkldnn.enabled = False
    voice_models = {}
    for voice, language in (("alba", "english"), ("estelle", "french")):
        model = TTSModel.load_model(config=assets_dir / f"{language}.yaml")
        model.has_voice_cloning = False
        voice_state = model.get_state_for_audio_prompt(assets_dir / f"{voice}.safetensors")
        voice_models[voice] = (model, voice_state)
    return create_app(voice_models)


def main():
    import argparse

    import uvicorn

    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=int(os.environ.get("PORT", "8000")))
    args = parser.parse_args()
    uvicorn.run(load_app(), host="127.0.0.1", port=args.port)


if __name__ == "__main__":
    main()
