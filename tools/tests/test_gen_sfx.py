"""ISO-8d: the shot sounds in audio/sfx are exactly what tools/sfx_params.json makes (a pure,
seeded synth), they are short, and every param entry has a wav. Run: python3 -m unittest discover -s tools/tests"""
import json
import subprocess
import sys
import unittest
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class GenSfxTest(unittest.TestCase):
    def test_wavs_match_params(self):
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "gen_sfx.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_every_sound_is_short_mono_16bit(self):
        sounds = json.loads((ROOT / "tools" / "sfx_params.json").read_text())["sounds"]
        self.assertGreaterEqual(len(sounds), 6)
        for name in sounds:
            with wave.open(str(ROOT / "audio" / "sfx" / (name + ".wav"))) as w:
                self.assertEqual((w.getnchannels(), w.getsampwidth()), (1, 2), name)
                self.assertLess(w.getnframes() / w.getframerate(), 0.5, name)


if __name__ == "__main__":
    unittest.main()
