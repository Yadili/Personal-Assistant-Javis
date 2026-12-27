import os
import sys
from pathlib import Path

import httpx

VOICE = "56bWURjYFHyYyVf490Dp"


def speak(text: str, output: Path):
    key = os.getenv("ELEVENLABS_API_KEY")
    if not key:
        raise SystemExit("ElevenLabs key missing")
    voice = os.getenv("ELEVENLABS_VOICE_ID") or VOICE
    response = httpx.post(
        f"https://api.elevenlabs.io/v1/text-to-speech/{voice}",
        headers={"xi-api-key": key},
        params={"output_format": "mp3_44100_128"},
        json={"text": text, "model_id": "eleven_v4"},
        timeout=120,
    )
    if not response.is_success:
        raise SystemExit(f"ElevenLabs HTTP {response.status_code}: {response.text[:300]}")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(response.content)
    print(output)


if __name__ == "__main__":
    speak(sys.argv[1], Path(sys.argv[2]))
