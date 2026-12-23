import io
import tempfile
import shutil
import subprocess
import unittest
import warnings
from pathlib import Path
from unittest import mock

import scipy.io.wavfile
import torch
import yaml
from scipy.io.wavfile import WavFileWarning
from fastapi.testclient import TestClient

import server
from server import create_app


class FakeModel:
    sample_rate = 24000

    def __init__(self):
        self.calls = []

    def generate_audio(self, voice_state, text):
        self.calls.append((voice_state, text))
        return torch.zeros(2400)


class SpeechApiTests(unittest.TestCase):
    def setUp(self):
        self.english_model = FakeModel()
        self.french_model = FakeModel()
        self.client = TestClient(
            create_app(
                {
                    "alba": (self.english_model, "alba-state"),
                    "estelle": (self.french_model, "estelle-state"),
                }
            )
        )

    def test_health(self):
        response = self.client.get("/health")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"status": "healthy"})

    def test_openai_speech_request_returns_finalized_wav(self):
        response = self.client.post(
            "/v1/audio/speech",
            json={"model": "pocket-tts", "input": "Hello", "response_format": "wav"},
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers["content-type"], "audio/wav")
        self.assertTrue(response.content.startswith(b"RIFF"))
        self.assertEqual(int.from_bytes(response.content[4:8], "little"), len(response.content) - 8)
        data_offset = response.content.index(b"data", 12)
        self.assertEqual(
            int.from_bytes(response.content[data_offset + 4 : data_offset + 8], "little"),
            len(response.content) - data_offset - 8,
        )
        with warnings.catch_warnings():
            warnings.simplefilter("error", WavFileWarning)
            sample_rate, audio = scipy.io.wavfile.read(io.BytesIO(response.content))
        self.assertEqual(sample_rate, 24000)
        self.assertEqual(len(audio), 2400)
        self.assertEqual(self.english_model.calls, [("alba-state", "Hello")])
        self.assertEqual(self.french_model.calls, [])

    def test_default_openai_format_is_mp3(self):
        response = self.client.post(
            "/v1/audio/speech", json={"model": "pocket-tts", "input": "Hello"}
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.headers["content-type"], "audio/mpeg")
        self.assertTrue(response.content.startswith(b"ID3"))

    def test_estelle_uses_french_model_and_voice_state(self):
        response = self.client.post(
            "/v1/audio/speech",
            json={
                "model": "pocket-tts",
                "input": "Bonjour",
                "voice": "estelle",
                "response_format": "wav",
            },
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.english_model.calls, [])
        self.assertEqual(self.french_model.calls, [("estelle-state", "Bonjour")])

    def test_rejects_unsupported_voice(self):
        response = self.client.post(
            "/v1/audio/speech",
            json={"model": "pocket-tts", "input": "Hello", "voice": "ff_siwis"},
        )
        self.assertEqual(response.status_code, 400)
        self.assertIn("voice must be one of: alba, estelle", response.json()["detail"])
        self.assertEqual(self.english_model.calls, [])
        self.assertEqual(self.french_model.calls, [])

    def test_rejects_unsupported_format_and_fields(self):
        response = self.client.post(
            "/v1/audio/speech",
            json={
                "model": "pocket-tts",
                "input": "Hello",
                "response_format": "json",
            },
        )
        self.assertEqual(response.status_code, 400)

        response = self.client.post(
            "/v1/audio/speech",
            json={"model": "pocket-tts", "input": "Hello", "instructions": "whisper"},
        )
        self.assertEqual(response.status_code, 422)

    def test_rejects_wrong_model(self):
        response = self.client.post(
            "/v1/audio/speech", json={"model": "other", "input": "Hello"}
        )
        self.assertEqual(response.status_code, 400)
        self.assertIn("model must be", response.json()["detail"])
        self.assertEqual(self.english_model.calls, [])
        self.assertEqual(self.french_model.calls, [])

    def test_rejects_empty_and_oversized_input(self):
        for text in ("  \n", "x" * 4097):
            with self.subTest(length=len(text)):
                response = self.client.post(
                    "/v1/audio/speech", json={"model": "pocket-tts", "input": text}
                )
                self.assertEqual(response.status_code, 400)
        self.assertEqual(self.english_model.calls, [])
        self.assertEqual(self.french_model.calls, [])

    def test_rejects_speed_outside_openai_range(self):
        response = self.client.post(
            "/v1/audio/speech",
            json={"model": "pocket-tts", "input": "Hello", "speed": 5},
        )
        self.assertEqual(response.status_code, 422)

    def test_accepts_speed_setting(self):
        response = self.client.post(
            "/v1/audio/speech",
            json={
                "model": "pocket-tts",
                "input": "Hello",
                "response_format": "wav",
                "speed": 1.5,
            },
        )
        self.assertEqual(response.status_code, 200)
        sample_rate, audio = scipy.io.wavfile.read(io.BytesIO(response.content))
        self.assertEqual(sample_rate, 24000)
        self.assertLess(len(audio), 2400)

    def test_all_supported_formats_encode_and_decode(self):
        formats = {
            "wav": "audio/wav",
            "mp3": "audio/mpeg",
            "opus": "audio/ogg",
            "aac": "audio/aac",
            "flac": "audio/flac",
            "pcm": "audio/pcm",
        }
        for output_format, content_type in formats.items():
            with self.subTest(output_format=output_format):
                response = self.client.post(
                    "/v1/audio/speech",
                    json={
                        "model": "pocket-tts",
                        "input": "Hello",
                        "response_format": output_format,
                    },
                )
                self.assertEqual(response.status_code, 200)
                self.assertEqual(response.headers["content-type"], content_type)
                input_args = (
                    ["-f", "s16le", "-ar", "24000", "-ac", "1"]
                    if output_format == "pcm"
                    else []
                )
                decoded = subprocess.run(
                    [
                        shutil.which("ffmpeg"),
                        "-v",
                        "error",
                        *input_args,
                        "-i",
                        "pipe:0",
                        "-f",
                        "null",
                        "-",
                    ],
                    input=response.content,
                    capture_output=True,
                    check=False,
                )
                self.assertEqual(decoded.returncode, 0, decoded.stderr.decode(errors="replace"))


class LocalModelLoadingTests(unittest.TestCase):
    def test_packaged_configs_reference_only_existing_local_assets(self):
        for language in ("english", "french"):
            with (server.ASSETS_DIR / f"{language}.yaml").open() as config_file:
                config = yaml.safe_load(config_file)
            self.assertNotIn("hf://", repr(config))
            self.assertTrue(Path(config["weights_path"]).is_file())
            self.assertTrue(Path(config["weights_path_without_voice_cloning"]).is_file())
            tokenizer_path = config["flow_lm"]["lookup_table"]["tokenizer_path"]
            self.assertTrue(Path(tokenizer_path).is_file())
        self.assertTrue((server.ASSETS_DIR / "alba.safetensors").is_file())
        self.assertTrue((server.ASSETS_DIR / "estelle.safetensors").is_file())

    def test_load_app_uses_only_local_packaged_assets(self):
        from pocket_tts import TTSModel

        original_enabled = torch.backends.mkldnn.enabled
        self.addCleanup(setattr, torch.backends.mkldnn, "enabled", original_enabled)
        with tempfile.TemporaryDirectory() as temporary_directory:
            assets_dir = Path(temporary_directory)
            for name in (
                "english.yaml",
                "french.yaml",
                "alba.safetensors",
                "estelle.safetensors",
            ):
                (assets_dir / name).touch()
            english_model = mock.Mock()
            french_model = mock.Mock()
            english_model.get_state_for_audio_prompt.return_value = "alba-state"
            french_model.get_state_for_audio_prompt.return_value = "estelle-state"
            expected_app = object()
            with mock.patch.object(
                TTSModel, "load_model", side_effect=[english_model, french_model]
            ) as load_model, mock.patch.object(
                server, "create_app", return_value=expected_app
            ) as create_app:
                app = server.load_app(assets_dir)

            load_model.assert_has_calls(
                [
                    mock.call(config=assets_dir / "english.yaml"),
                    mock.call(config=assets_dir / "french.yaml"),
                ]
            )
            english_model.get_state_for_audio_prompt.assert_called_once_with(
                assets_dir / "alba.safetensors"
            )
            french_model.get_state_for_audio_prompt.assert_called_once_with(
                assets_dir / "estelle.safetensors"
            )
            self.assertFalse(english_model.has_voice_cloning)
            self.assertFalse(french_model.has_voice_cloning)
            self.assertIs(app, expected_app)
            create_app.assert_called_once_with(
                {
                    "alba": (english_model, "alba-state"),
                    "estelle": (french_model, "estelle-state"),
                }
            )

    def test_load_app_disables_mkldnn_before_loading_models(self):
        from pocket_tts import TTSModel

        original_enabled = torch.backends.mkldnn.enabled
        self.addCleanup(setattr, torch.backends.mkldnn, "enabled", original_enabled)
        torch.backends.mkldnn.enabled = True
        models = [mock.Mock(), mock.Mock()]

        def load_model(**kwargs):
            self.assertFalse(torch.backends.mkldnn.enabled)
            model = models.pop(0)
            model.get_state_for_audio_prompt.return_value = "voice-state"
            return model

        with mock.patch.object(
            TTSModel,
            "load_model",
            side_effect=load_model,
        ) as load:
            server.load_app()

        self.assertEqual(load.call_count, 2)


if __name__ == "__main__":
    unittest.main()
