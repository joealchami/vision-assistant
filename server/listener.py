"""Step 4.6 B: turn the user's spoken question into text with Whisper (faster-whisper).

Test alone:  python listener.py "C:\\path\\to\\question.m4a" ar
"""
import os
import sys
import time

import av
import numpy as np
from faster_whisper import WhisperModel

# "small" understands Arabic much better than "base", and is still OK on a CPU.
# "int8" = a lighter version of the model: about 2x faster, same quality for short questions.
# "small" is the most accurate one that still fits our 8 second limit. A slower laptop can
# choose a lighter one without touching the code:  set WHISPER_MODEL=base before starting.
MODEL_SIZE = os.getenv("WHISPER_MODEL", "small")
THREADS = os.cpu_count() or 4          # step 4.7: use every CPU core, not only 4
model = WhisperModel(MODEL_SIZE, device="cpu", compute_type="int8", cpu_threads=THREADS)


SAMPLE_RATE = 16000


def load_audio(audio):
    """Step 6.20c: the phone's recording (m4a) -> 16 kHz mono samples, read here with PyAV.
    faster-whisper 1.2.1 reads files with an option that PyAV 19 (needed by WebRTC/aiortc)
    removed, so every question failed ("400 Bad Request"). Reading it ourselves works with
    old and new PyAV, and Whisper gets the samples directly."""
    if isinstance(audio, np.ndarray):
        return audio
    if hasattr(audio, "seek"):
        audio.seek(0)
    resampler = av.audio.resampler.AudioResampler(format="s16", layout="mono", rate=SAMPLE_RATE)
    chunks = []
    with av.open(audio, mode="r") as container:
        try:
            for frame in container.decode(audio=0):
                for piece in resampler.resample(frame) or []:
                    chunks.append(piece.to_ndarray())
        except Exception:
            if not chunks:       # nothing could be read at all: a real problem
                raise
            # a broken frame at the end of the recording: keep what was read
        for piece in resampler.resample(None) or []:      # the last samples
            chunks.append(piece.to_ndarray())
    if not chunks:
        return np.zeros(SAMPLE_RATE // 10, dtype=np.float32)   # 0.1 s of silence: Whisper hears nothing
    samples = np.concatenate([c.reshape(-1) for c in chunks])
    return samples.astype(np.float32) / 32768.0


def transcribe(audio, language=None):
    """Audio (file path or bytes in a file-like object) -> (text, language Whisper heard).
    language = the app's language ("en", "ar", "fr"): a hint that makes Arabic much more accurate."""
    segments, info = model.transcribe(
        load_audio(audio),
        language=language,                 # None = Whisper guesses the language itself
        beam_size=1,                       # fastest decoding, good enough for one short question
        vad_filter=True,                   # skip the silence before and after the question
        without_timestamps=True,           # we only need the words, not when each was said
        condition_on_previous_text=False,  # one short question: nothing before it to remember
    )
    text = " ".join(s.text.strip() for s in segments).strip()
    return text, info.language


def transcribe_detect(audio):
    """Step 6.14 (voice control): Whisper guesses the language by itself.
    Returns (text, language, how sure 0..1). Used by /command to switch the app
    to the language the user speaks (for example Arabic) without any button."""
    segments, info = model.transcribe(
        load_audio(audio),
        language=None,
        beam_size=1,
        vad_filter=True,
        without_timestamps=True,
        condition_on_previous_text=False,
    )
    text = " ".join(s.text.strip() for s in segments).strip()
    return text, info.language, float(info.language_probability or 0)


def translate_to_english(audio, language=None):
    """Step 6.20d: a question in Arabic or French -> the same question in English, for the
    VLM (it only understands English). Whisper translates the speech itself."""
    segments, _ = model.transcribe(
        load_audio(audio),
        language=language,
        task="translate",
        beam_size=1,
        vad_filter=True,
        without_timestamps=True,
        condition_on_previous_text=False,
    )
    return " ".join(s.text.strip() for s in segments).strip()


def warm_up():
    """The first transcription is always slow: do one on 1 second of silence at startup."""
    segments, _ = model.transcribe(np.zeros(16000, dtype=np.float32), language="en",
                                   beam_size=1, without_timestamps=True)
    list(segments)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    path = sys.argv[1]
    lang = sys.argv[2] if len(sys.argv) > 2 else None
    transcribe(path, lang)                                   # warm-up: the first run is always slow
    start = time.time()
    text, heard = transcribe(path, lang)
    ms = round((time.time() - start) * 1000)
    print("Threads:", THREADS)
    print("Heard language:", heard)
    print("Question:", text)
    print("Time:", ms, "ms")
    with open("last_question.txt", "w", encoding="utf-8") as f:   # open it to see the Arabic in the right order
        f.write(text)