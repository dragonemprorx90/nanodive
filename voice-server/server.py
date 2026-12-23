"""Stardive's voice server: POST /hear with a WAV -> {"text": "..."}; POST /say with {"text": "..."} -> a WAV;
GET /health -> {"ok": true}. All need the key.
Nothing is saved and the sound never leaves this machine."""
import hmac
import io
import json
import os
import select
import socket
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import numpy as np
import onnxruntime
from faster_whisper import WhisperModel, decode_audio
from kokoro_onnx import Kokoro

KEY = os.environ["VOICE_KEY"]
MAX = 2_000_000  # bytes; the app stops a command at 30 s, about 1 MB
# Per language, commands so short that they get heard as other words ("stop" as "stock"): the model leans towards these.
HINTS = {"en": "Stop. Cancel. Go home. Scroll down. Scroll up. Look at this. Close your eyes. Never mind.",
         "ar": "توقف. إلغاء. شوف هذا. انزل. اصعد. الشاشة الرئيسية. واتساب. المنبه. الطقس."}
LANGS = tuple(HINTS)
BUSY = threading.Lock()  # one command at a time: each takes the whole CPU
TALKING = threading.Lock()  # its own lock, so hearing "stop" never waits for speech
RATE = 21_120  # the voice is made at 24,000 and played slower: deeper. The app expects this rate


def window(seconds: float) -> int:
    """Seconds of sound the model looks at. Whisper always takes 30; a short command needs 10, which is 3 times faster."""
    return next((w for w in (10, 15) if seconds <= w - 2), 30)


def pick(probs) -> str:
    """The likelier of LANGS: short commands get taken for other languages."""
    return max(LANGS, key=dict(probs).get)


def unsure(segment) -> bool:
    """Real commands score -0.5 or better, even with birds behind them; noise taken for words about -1."""
    return segment.avg_logprob < -0.8 or segment.compression_ratio > 2.4 or (segment.avg_logprob < -0.5 and segment.no_speech_prob > 0.3)


class Voice:
    def __init__(self):
        self.model = WhisperModel("/model", device="cpu", compute_type="int8", cpu_threads=4)
        self.encode, self.model.encode, self.last = self.model.encode, self._encode, None

    def _encode(self, features):
        """Guessing the language and writing the words share the slow first stage: do it once."""
        if self.last is None:
            self.last = self.encode(features[..., :self.window * 100])
        return self.last

    def text(self, audio, lang=None, gone=lambda: False) -> str:
        with BUSY:
            if gone():  # the app gave up while this waited; working on it would only make the next one wait too
                raise TimeoutError("nobody is waiting")
            seconds = len(audio) / 16_000
            self.window = window(seconds)
            words = lambda lang, hints=None: self.model.transcribe(audio, beam_size=1, without_timestamps=True, vad_filter=True,
                                                                   language=lang, hotwords=hints,
                                                                   # One try, of a length people can speak: on unclear sound
                                                                   # the usual five heavier tries took up to 50 s.
                                                                   temperature=0.0, max_new_tokens=int(20 + seconds * 10))
            self.last = None
            if lang not in LANGS:
                _, info = words(None)  # only guesses the language: words are written once segments are read
                lang = pick(info.all_language_probs or [(l, 0) for l in LANGS])
            said = list(words(lang, HINTS[lang])[0])
            if any(unsure(s) for s in said):  # birdsong turns into one of the hints; without them it is mostly nothing
                said = [s for s in words(lang)[0] if not unsure(s)]
            return " ".join(s.text.strip() for s in said).strip()


class Speech:
    def __init__(self):
        options = onnxruntime.SessionOptions()
        options.intra_op_num_threads = 4
        self.kokoro = Kokoro.from_session(onnxruntime.InferenceSession("/speak/kokoro-v1.0.onnx", options, providers=["CPUExecutionProvider"]),
                                          "/speak/voices-v1.0.bin")

    def wav(self, text: str) -> bytes:
        with TALKING:
            sound, _ = self.kokoro.create(text, voice="am_onyx", speed=1.0, lang="en-us")
        out = io.BytesIO()
        with wave.open(out, "wb") as w:
            w.setnchannels(1), w.setsampwidth(2), w.setframerate(RATE)
            w.writeframes((np.clip(sound, -1, 1) * 32767).astype("<i2").tobytes())
        return out.getvalue()


class Strangers:
    """Five wrong keys from one internet address and it is ignored for an hour, even with the right key."""

    def __init__(self):
        self.lock, self.wrong = threading.Lock(), {}  # address: (tries, time of the last one)

    def admits(self, caller: str, ok: bool, now: float | None = None) -> bool:
        now = time.time() if now is None else now
        with self.lock:
            tries, last = self.wrong.get(caller, (0, 0.0))
            if now - last > 3600:
                tries = 0
            if tries >= 5:
                return False
            if ok:
                self.wrong.pop(caller, None)
                return True
            if len(self.wrong) >= 10_000:
                self.wrong.clear()
            self.wrong[caller] = (tries + 1, now)
            return False


STRANGERS = Strangers()


class Handler(BaseHTTPRequestHandler):
    timeout = 15

    def answer(self, code: int, data: dict | bytes):
        sound = isinstance(data, bytes)
        body = data if sound else json.dumps(data, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("content-type", "audio/wav" if sound else "application/json")
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def allowed(self) -> bool:
        self.close_connection = True
        ok = hmac.compare_digest(self.headers.get("authorization", "").encode(), f"Bearer {KEY}".encode())
        # Tailscale's proxy sets this itself for callers from the internet; a direct tailnet call has none.
        caller = self.headers.get("x-forwarded-for")
        if caller is None:
            if not ok:
                self.answer(401, {"error": "key"})
            return ok
        return STRANGERS.admits(caller, ok)  # False: hang up without a word

    def gone(self) -> bool:
        """Whether the caller hung up."""
        try:
            return bool(select.select([self.connection], [], [], 0)[0]) and not self.connection.recv(1, socket.MSG_PEEK)
        except OSError:
            return True

    def do_GET(self):
        if self.allowed():
            self.answer(200 if self.path == "/health" else 404, {"ok": self.path == "/health"})

    def do_POST(self):
        if not self.allowed():
            return
        size = self.headers.get("content-length", "")
        if self.path == "/say":
            return self.say(size)
        if self.path != "/hear" or not size.isdecimal() or not 0 < int(size) <= MAX:
            return self.answer(400, {"error": "send a WAV of at most 30 s to /hear"})
        try:
            audio = decode_audio(io.BytesIO(self.rfile.read(int(size))))
        except Exception:  # noqa: BLE001 - whatever the decoder says, it is not sound
            return self.answer(400, {"error": "not a sound file"})
        start = time.time()
        try:
            text = VOICE.text(audio, self.headers.get("speech-language"), self.gone)
        except TimeoutError:
            return print(f"skipped {len(audio) / 16_000:.1f} s of sound: the app gave up", flush=True)
        except Exception as e:  # noqa: BLE001
            print("failed:", repr(e)[:200], flush=True)
            return self.answer(500, {"error": type(e).__name__})
        print(f"{len(audio) / 16_000:.1f} s of sound in {time.time() - start:.1f} s", flush=True)  # never the words
        self.answer(200, {"text": text})

    def say(self, size: str):
        try:
            text = json.loads(self.rfile.read(int(size)))["text"].strip() if size.isdecimal() and int(size) <= 4000 else ""
        except (ValueError, KeyError, TypeError, AttributeError):
            text = ""
        if len(text) > 500 or not any("a" <= c <= "z" for c in text.lower()):  # the voice only knows English
            return self.answer(400, {"error": 'send {"text": "up to 500 characters of English"} to /say'})
        start = time.time()
        try:
            sound = SPEECH.wav(text)
        except Exception as e:  # noqa: BLE001
            print("say failed:", repr(e)[:200], flush=True)
            return self.answer(500, {"error": type(e).__name__})
        print(f"{len(sound) / 2 / RATE:.1f} s spoken in {time.time() - start:.1f} s", flush=True)
        self.answer(200, sound)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    assert [window(s) for s in (1, 8, 9, 13, 14, 30)] == [10, 10, 15, 15, 30, 30]
    assert pick([("fa", .6), ("ar", .3), ("en", .1)]) == "ar"
    onnxruntime.disable_telemetry_events()
    VOICE = Voice()
    VOICE.text(np.zeros(16_000, np.float32))
    SPEECH = Speech()
    SPEECH.wav("Ready.")
    ThreadingHTTPServer(("0.0.0.0", 8772), Handler).serve_forever()
