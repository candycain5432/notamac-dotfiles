#!/usr/bin/env python3
"""Voice for the AI panel: hears you (Whisper) and answers as GLaDOS. All on this computer.

AiSpeech.qml starts this on the first click on the microphone and talks to it in JSON
lines. It exits by itself after a few idle minutes, to give its memory back.

  in   {"cmd": "listen"}                start recording; ends by itself when you stop talking
       {"cmd": "done"}                  stop recording now and use what was said
       {"cmd": "cancel"}                drop the recording and stop speaking
       {"cmd": "feed", "text": "..."}   a piece of the reply (raw markdown, as it streams in)
       {"cmd": "finish"}                the reply is complete
       {"cmd": "hush"}                  stop speaking
  out  {"ev": "state", "state": "idle" | "listening" | "transcribing"}
       {"ev": "heard", "text": "..."}   what you said ("" = nothing)
       {"ev": "speaking", "on": true | false}
       {"ev": "error", "code": "..."}   mic | stt | voice-missing | voice

Set up by setup.sh, next to this file.
"""

import argparse
import fcntl
import json
import os
import queue
import re
import subprocess
import sys
import threading
import time
import unicodedata

HOME = os.path.expanduser("~")
DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share"), "lickintosh/voice")
GLADOS = os.environ.get("GLADOS_TTS_DIR") or "/data/glados-tts"
# PipeWire/PulseAudio device names, to use something else than the default ones.
MIC = os.environ.get("LICKINTOSH_VOICE_MIC", "")
SPEAKER = os.environ.get("LICKINTOSH_VOICE_SPEAKER", "")

MIC_RATE = 16000
VOICE_RATE = 22050
END_SILENCE = 1.1       # seconds of quiet that mean you have finished
NO_SPEECH = 7.0         # give up when nothing is said for this long
MAX_RECORDING = 60.0
IDLE_EXIT = 300.0       # the loaded models take several hundred MB
F_SETPIPE_SZ = 1031

_out_lock = threading.Lock()


def emit(ev, **fields):
    with _out_lock:
        sys.stdout.write(json.dumps({"ev": ev, **fields}) + "\n")
        sys.stdout.flush()


def log(*args):
    print(*args, file=sys.stderr, flush=True)


# ── From markdown to something that can be said ──────────────────────────────

ABBREVIATION = re.compile(r"(?:\b(?:e\.g|i\.e|etc|vs|mr|mrs|ms|dr|st|no|approx)|\b[A-Za-z])\.$", re.I)
SENTENCE_END = re.compile(r"[.!?…]+[\"'”’)*_`]*(?=\s)")
FENCE = re.compile(r"\s{0,3}(```+|~~~+)")
LIST_MARKER = re.compile(r"\s*(?:(?:[-*+]|\d{1,3}[.)])\s+|#{1,6}\s+|>\s?)+")
LONG = 170


def _clock(m):
    """6:09 is "6 oh 9", not "6, 9"."""
    hour, minute, half = m[1], m[2], m[3] or ""
    if minute == "00":
        return hour + (half or " o'clock")
    return f"{hour} {'oh ' + minute[1] if minute[0] == '0' else minute}{half}"


def speakable(text):
    """One sentence of markdown as plain words, or "" when there is nothing to say."""
    text = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", text)
    text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"<?https?://\S+", "", text)
    text = re.sub(r"</?[a-zA-Z][^>]*>", "", text)
    if re.fullmatch(r"[\s|:\-=*_]*", text):         # table rule, horizontal line
        return ""
    if text.lstrip().startswith("|"):
        text = ", ".join(c.strip() for c in text.strip().strip("|").split("|") if c.strip())
    text = re.sub(r"[*`]+|~~|\$\$|\$(?!\d)|(?<!\w)_+|_+(?!\w)", "", text)
    text = text.replace("_", " ")
    text = re.sub(r"\s*(?:→|⇒|->|=>)\s*", ", ", text)
    text = re.sub(r"[~≈]\s*(?=\d)", "about ", text)
    text = re.sub(r"\b(\d{1,2}):(\d\d)(?::\d\d)?\b(\s*[ap]\.?m\b)?", _clock, text, flags=re.I)
    text = re.sub(r"(?<=[\doO])\s*\b([ap])\.?m\b\.?", lambda m: f" {m[1].upper()} M", text, flags=re.I)
    text = re.sub(r"(?<=\d)\s*°", " °", text)
    text = re.sub(r"°(?![CFcf]\b)", " degrees", text)
    text = re.sub(r"(?<=\d)\s*[–—-]\s*(?=\d)", " to ", text)
    text = re.sub(r"\s+[–—-]+\s+|—", ", ", text)
    # Emoji and other pictures; the degree sign is one of these too, but is read out.
    text = "".join(c for c in text if c == "°" or unicodedata.category(c) not in ("So", "Sk", "Cs", "Co", "Cn", "Cf")
                   and not 0xFE00 <= ord(c) <= 0xFE0F)
    text = re.sub(r"\bglados\b", "Gladoss", text, flags=re.I)      # she read it as "jee-la-doss"
    text = re.sub(r"\s+", " ", text).strip(" ,;:")
    return text if re.search(r"\w", text) else ""


def pieces(sentence):
    """Cut a very long sentence at commas, so that she starts talking sooner."""
    while len(sentence) > LONG:
        cuts = [m.end() for m in re.finditer(r"[,;:]\s", sentence) if 60 <= m.end() <= LONG]
        if not cuts:
            break
        yield sentence[:cuts[-1]].rstrip(" ,;:") + ","
        sentence = sentence[cuts[-1]:]
    yield sentence


class Script:
    """Turns a streamed markdown reply into sentences. Code blocks are not read out."""

    def __init__(self):
        self.reset()

    def reset(self):
        self.buf = ""
        self.fence = ""
        self.line_start = True

    def feed(self, text, final=False):
        self.buf += text
        while self.buf:
            if self.line_start:
                line, newline, rest = self.buf.partition("\n")
                complete = bool(newline) or final
                if self.fence:
                    if not complete:
                        return
                    if line.strip().startswith(self.fence) and not line.strip().strip(self.fence[0]):
                        self.fence = ""
                    self.buf = rest
                    continue
                opening = FENCE.match(line)
                if opening:
                    if not complete:
                        return
                    self.fence = opening.group(1)
                    self.buf = rest
                    continue
                # Too little to tell a fence or a "1." from text yet.
                if not complete and len(line.strip()) < 5:
                    return
                marker = LIST_MARKER.match(line)
                if marker:
                    self.buf = self.buf[marker.end():]
                self.line_start = False
                continue

            newline = self.buf.find("\n")
            line = self.buf if newline < 0 else self.buf[:newline + 1]
            cut = None
            for m in SENTENCE_END.finditer(line):
                if not ABBREVIATION.search(line[:m.end()]):
                    cut = m.end()
                    break
            if cut is not None:
                sentence, self.buf = self.buf[:cut], self.buf[cut:].lstrip(" \t")
            elif newline >= 0:
                sentence, self.buf = self.buf[:newline], self.buf[newline + 1:]
                self.line_start = True
            elif final:
                sentence, self.buf = self.buf, ""
            else:
                return
            if self.buf.startswith("\n"):
                self.buf = self.buf[1:]
                self.line_start = True
            said = speakable(sentence)
            if said:
                yield from pieces(said)
        if final:
            self.reset()


# ── Ears ─────────────────────────────────────────────────────────────────────

class Ears:
    def __init__(self, model, language):
        self.model_name = model
        self.language = language
        self.model = None
        self.vad = None
        self.ready = threading.Event()
        self.failed = ""
        self.session = 0            # a newer recording, or cancel, makes older ones stop
        self.finish_now = False
        self.busy = False

    def load(self):
        try:
            t = time.time()
            from faster_whisper import WhisperModel
            from faster_whisper.vad import VadOptions, get_speech_timestamps
            options = VadOptions(min_silence_duration_ms=300, speech_pad_ms=0)
            self.vad = lambda audio: get_speech_timestamps(audio, options)
            self.model = WhisperModel(self.model_name, device="cpu", compute_type="int8",
                                      cpu_threads=os.cpu_count() or 4, download_root=os.path.join(DATA, "models"))
            log(f"ears ready in {time.time() - t:.1f}s")
        except Exception as err:
            self.failed = str(err)
            log("ears:", err)
        self.ready.set()

    def listen(self):
        self.session += 1
        self.finish_now = False
        self.busy = True
        threading.Thread(target=self._record, args=(self.session,), daemon=True).start()

    def cancel(self):
        self.session += 1
        self.busy = False

    def _record(self, session):
        try:
            text = self._hear(session)
        except Exception as err:
            log("recording:", err)
            text = None
            if session == self.session:
                emit("error", code="mic" if isinstance(err, OSError) else "stt")
        if session != self.session:
            return
        self.busy = False
        emit("state", state="idle")
        if text is not None:
            emit("heard", text=text)

    def _hear(self, session):
        cmd = ["parec", "--raw", "--format=s16le", f"--rate={MIC_RATE}", "--channels=1", "--latency-msec=60",
               "--client-name=AI panel", "--stream-name=Listening"]
        if MIC:
            cmd.append("--device=" + MIC)
        # Started before the slow imports, so that it hears the first word.
        rec = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        try:
            try:
                fcntl.fcntl(rec.stdout, F_SETPIPE_SZ, 1 << 20)
            except OSError:
                pass
            emit("state", state="listening")
            raw = self._until_silence(rec, session)
        finally:
            rec.kill()
            rec.wait()
        if raw is None or session != self.session:
            return None

        emit("state", state="transcribing")
        self.ready.wait()
        if self.model is None:
            raise RuntimeError(self.failed)
        import numpy as np
        audio = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
        if not self.vad(audio):
            return ""
        t = time.time()
        segments, _ = self.model.transcribe(audio, language=self.language or None, beam_size=5, vad_filter=True,
                                            condition_on_previous_text=False, without_timestamps=True)
        text = " ".join(s.text.strip() for s in segments).strip()
        log(f"transcribed {len(audio) / MIC_RATE:.1f}s in {time.time() - t:.1f}s")
        return text if re.search(r"\w", text) else ""

    def _until_silence(self, rec, session):
        """Record until you stop talking. None = cancelled."""
        raw = bytearray()
        step = MIC_RATE * 2 // 10
        checked = 0
        started = None              # when silence can first be judged
        while session == self.session:
            chunk = rec.stdout.read(step)
            if not chunk:
                raise OSError("the microphone stopped")
            raw += chunk
            if self.finish_now:
                return bytes(raw)
            seconds = len(raw) / 2 / MIC_RATE
            if seconds >= MAX_RECORDING:
                return bytes(raw)
            if self.vad is None:
                if self.ready.is_set():
                    raise RuntimeError(self.failed)
                continue
            if started is None:
                started = seconds
            if len(raw) - checked < step * 3:
                continue
            checked = len(raw)
            import numpy as np
            window = np.frombuffer(bytes(raw[-MIC_RATE * 2 * 15:]), dtype=np.int16).astype(np.float32) / 32768.0
            speech = self.vad(window)
            if speech:
                if (len(window) - speech[-1]["end"]) / MIC_RATE >= END_SILENCE:
                    return bytes(raw)
            elif seconds - started >= NO_SPEECH:
                return bytes(raw)
        return None


# ── Mouth ────────────────────────────────────────────────────────────────────

class Mouth:
    def __init__(self):
        self.ready = threading.Event()
        self.missing = False
        self.synth = None
        self.sentences = queue.Queue()      # (generation, sentence), or (generation, None) at the end
        self.audio = queue.Queue()
        self.generation = 0                 # hush() makes everything queued before it stale
        self.speaking = False
        self.player = None
        self.lock = threading.Lock()
        self.complained = False
        threading.Thread(target=self._synth_loop, daemon=True).start()
        threading.Thread(target=self._play_loop, daemon=True).start()

    def load(self):
        try:
            t = time.time()
            if not os.path.isfile(os.path.join(GLADOS, "models/glados.pt")):
                self.missing = True
                log("mouth: no GLaDOS voice in", GLADOS)
                return
            sys.path.append(GLADOS)
            import numpy as np
            import torch
            from utils.tools import prepare_text
            # The profiling executor makes the first sentences many times slower.
            torch._C._jit_set_profiling_executor(False)
            torch._C._jit_set_profiling_mode(False)
            tacotron = torch.jit.load(os.path.join(GLADOS, "models/glados.pt"))
            vocoder = torch.jit.load(os.path.join(GLADOS, "models/vocoder-cpu-lq.pt"), map_location="cpu")
            gap = bytes(int(VOICE_RATE * 0.12) * 2)

            def synth(sentence):
                with torch.no_grad():
                    mel = tacotron.generate_jit(prepare_text(sentence))["mel_post"]
                    wave = vocoder(mel).squeeze().numpy()
                return (np.clip(wave, -1, 1) * 32767).astype(np.int16).tobytes() + gap

            synth("Hello.")
            self.synth = synth
            log(f"mouth ready in {time.time() - t:.1f}s")
        except Exception as err:
            log("mouth:", err)
        finally:
            self.ready.set()

    def say(self, sentence):
        self.sentences.put((self.generation, sentence))

    def finish(self):
        self.sentences.put((self.generation, None))

    def hush(self):
        with self.lock:
            self.generation += 1
            if self.player:
                self.player.kill()
        self._set_speaking(False)

    @property
    def busy(self):
        return self.speaking or not self.sentences.empty() or not self.audio.empty()

    def _set_speaking(self, on):
        if on != self.speaking:
            self.speaking = on
            emit("speaking", on=on)

    def _synth_loop(self):
        while True:
            gen, sentence = self.sentences.get()
            if gen != self.generation:
                continue
            if sentence is None:
                self.audio.put((gen, None))
                continue
            self.ready.wait()
            if self.synth is None:
                if not self.complained:
                    self.complained = True
                    emit("error", code="voice-missing" if self.missing else "voice")
                continue
            try:
                t = time.time()
                pcm = self.synth(sentence)
                log(f"said {len(pcm) / 2 / VOICE_RATE:.1f}s in {time.time() - t:.1f}s: {len(sentence)} chars")
                self.audio.put((gen, pcm))
            except Exception as err:
                log("synth:", err)

    def _play_loop(self):
        cmd = ["pacat", "--playback", "--raw", "--format=s16le", f"--rate={VOICE_RATE}", "--channels=1",
               "--latency-msec=120", "--client-name=GLaDOS", "--stream-name=AI panel"]
        if SPEAKER:
            cmd.append("--device=" + SPEAKER)
        while True:
            gen, pcm = self.audio.get()
            with self.lock:
                if gen != self.generation:
                    self._drop_player()
                    if pcm is None or gen < self.generation:
                        continue
                if pcm is not None and self.player is None:
                    self.player = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL,
                                                   stderr=subprocess.DEVNULL)
                player = self.player
            if player is None:
                continue
            try:
                if pcm is not None:
                    self._set_speaking(True)
                    player.stdin.write(pcm)
                    player.stdin.flush()
                else:
                    player.stdin.close()        # plays what is left, then exits
                    player.wait()
            except OSError:
                pass                            # hushed
            with self.lock:
                if pcm is None or gen != self.generation:
                    self._drop_player()
            if pcm is None and gen == self.generation:
                self._set_speaking(False)

    def _drop_player(self):
        if self.player:
            self.player.kill()
            self.player.wait()
            self.player = None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default="base.en")
    ap.add_argument("--lang", default="en")
    args = ap.parse_args()

    ears, mouth, script = Ears(args.model, args.lang), Mouth(), Script()
    loading = threading.Event()

    def load():
        ears.load()     # first: it is needed first
        mouth.load()

    commands = queue.Queue()

    def read():
        for line in sys.stdin:
            commands.put(line)
        commands.put(None)

    threading.Thread(target=read, daemon=True).start()

    last = time.time()
    while True:
        try:
            line = commands.get(timeout=20)
        except queue.Empty:
            if ears.busy or mouth.busy:
                last = time.time()
            elif time.time() - last > IDLE_EXIT:
                break
            continue
        if line is None:
            break
        last = time.time()
        try:
            msg = json.loads(line)
        except ValueError:
            continue
        cmd = msg.get("cmd")
        if cmd == "listen":
            mouth.hush()
            script.reset()
            ears.listen()
        elif cmd == "done":
            ears.finish_now = True
        elif cmd == "cancel":
            ears.cancel()
            mouth.hush()
            script.reset()
            emit("state", state="idle")
        elif cmd == "feed":
            for sentence in script.feed(msg.get("text", "")):
                mouth.say(sentence)
        elif cmd == "finish":
            for sentence in script.feed("", final=True):
                mouth.say(sentence)
            mouth.finish()
        elif cmd == "hush":
            mouth.hush()
            script.reset()
        # After the command, so that recording starts before the slow imports.
        if not loading.is_set():
            loading.set()
            threading.Thread(target=load, daemon=True).start()

    ears.cancel()
    mouth.hush()
    sys.stdout.flush()
    os._exit(0)         # the model threads don't need a tidy goodbye


if __name__ == "__main__":
    main()
