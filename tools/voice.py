# Miu's real voice: reads bubble lines word for word with Supertonic 3 (local ONNX model, CPU, no internet).
#   python tools/voice.py serve            -> UDP 127.0.0.1:47461, {"v":"F2","t":"text"} => data/glos/F2/<md5>.ogg, quits after 4 min idle
#   python tools/voice.py build            -> every fixed line for every voice into glos/ (shipped with the release)
#   python tools/voice.py one F2 "tekst" out.wav
# Model: ../tools/supertonic3 or data/supertonic3 (Supertone/supertonic-3, OpenRAIL-M). Needs: onnxruntime, numpy, ffmpeg.
import sys, os, json, glob, hashlib, re, socket, subprocess, time
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import supertonic_helper as H
import onnxruntime as ort
MODEL = next((p for p in [os.path.join(ROOT, "data", "supertonic3"), os.path.join(ROOT, "..", "tools", "supertonic3")] if os.path.isdir(p)), None)
VOICES = ["F2", "F4", "F1", "F5"]      # those used in godot/scripts/voice.gd
NOWIN = getattr(subprocess, "CREATE_NO_WINDOW", 0)

# the same words, only spelled the way a Pole says them
SAY = [(r"\bmin\b\.?", "minut"), (r"Ctrl\+S", "kontrol es"), (r"\bUV\b", "u fał"), (r"\b3D\b", "trzy de"), (r"(?i)\bok\b", "okej"),
    (r"(?i)\broblox(?=a?\b)", "Robloks"), (r"(?i)\bcommit", "komit"), (r"\bARAM\b", "aram"), (r"\bClaude\b", "Klod"), (r"(?i)\bresearch\b", "riserdż"),
    (r"(?i)\bplaylist", "plejlist"), (r"(?i)\bwow\b", "łał"), (r"(?i)\baww+\b", "ooo"), (r"(?i)\bwhe+\b", "łiii"), (r"(?i)\bpsst\b", "pst"),
    (r"(?i)\b(z{3,}|chr+|pf+)\b", ""), (r"\bZGODA\b", "zgoda")]

def spoken(t):
    """what is read aloud: no symbols, no snoring; empty = she stays quiet"""
    t = re.sub(r"[✓•„”\"♪—]", "", t).replace("…", "...")
    for a, b in SAY: t = re.sub(a, b, t)
    t = re.sub(r"^[\s.,]+", "", re.sub(r"\s+", " ", t)).strip()
    return t if re.search(r"\w", t) else ""

class Tts:
    def __init__(self, threads=4):
        o = ort.SessionOptions(); o.intra_op_num_threads = threads; o.log_severity_level = 3
        d = os.path.join(MODEL, "onnx")
        self.m = H.TextToSpeech(H.load_cfgs(d), H.load_text_processor(d), *H.load_onnx_all(d, o, ["CPUExecutionProvider"]))
        self.st = {}
    def say(self, voice, text, steps=6, speed=0.92):
        if voice not in self.st: self.st[voice] = H.load_voice_style([os.path.join(MODEL, "voice_styles", voice + ".json")])
        np.random.seed(int(hashlib.md5((voice + text).encode()).hexdigest()[:8], 16))
        w, d = self.m(spoken(text), "pl", self.st[voice], steps, speed)
        w = w[0][: int(float(np.ravel(d)[0]) * self.m.sample_rate)]
        return trim(w, self.m.sample_rate), self.m.sample_rate

def trim(w, sr):
    """cut silence at both ends, level the loudness, soft fades"""
    n = sr // 100; e = np.sqrt(np.convolve(w * w, np.ones(n) / n, "same")); on = np.where(e > max(0.012, e.max() * 0.04))[0]
    if len(on): w = w[max(0, on[0] - sr // 40): on[-1] + sr // 12]
    w = w * min(0.12 / (np.sqrt((w * w).mean()) + 1e-6), 0.9 / (abs(w).max() + 1e-6))
    f = min(len(w) // 4, sr // 100); w[:f] *= np.linspace(0, 1, f); w[-f:] *= np.linspace(1, 0, f)
    return w

def save(w, sr, path):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    tmp = path + ".part"
    fmt = ["-f", "ogg", "-c:a", "libvorbis", "-q:a", "1", "-ar", "32000"] if path.endswith(".ogg") else ["-f", "wav"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", "-", *fmt, tmp], input=w.astype("<f4").tobytes(), check=True, creationflags=NOWIN)
    os.replace(tmp, path)

def be_quiet(prio=0x40):
    """background work: lowest CPU priority, never in the way of a game"""
    if os.name == "nt":
        import ctypes; k = ctypes.windll.kernel32; k.GetCurrentProcess.restype = ctypes.c_void_p
        k.SetPriorityClass(ctypes.c_void_p(k.GetCurrentProcess()), prio)

def key(t): return hashlib.md5(t.encode("utf-8")).hexdigest()

def lines():
    s = set()
    for f in [os.path.join(ROOT, "godot/data/osobowosc.json")] + glob.glob(os.path.join(ROOT, "godot/data/osobowosci/*.json")):
        for v in json.load(open(f, encoding="utf-8"))["linie"].values(): s |= {x for x in v if "{" not in x and spoken(x)}
    return sorted(s | {"Ten projekt? Dobra, kibicuję po cichu."})      # the public copy says this instead of one private line

def build():
    todo = [(v, t, p) for v in VOICES for t in lines() for p in [os.path.join(ROOT, "glos", v, key(t) + ".ogg")] if not os.path.exists(p)]
    print(len(todo), "clips"); be_quiet(); m = Tts(2); t0 = time.time()
    for i, (v, t, p) in enumerate(todo):
        save(*m.say(v, t), p)
        if i % 200 == 199: print(i + 1, "%.0f s" % (time.time() - t0), flush=True)

def serve():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try: s.bind(("127.0.0.1", 47461))
    except OSError: return                                        # one is already running
    s.settimeout(240); be_quiet(0x4000); m = Tts(2)
    while True:
        try: j = json.loads(s.recv(4096).decode("utf-8"))
        except (TimeoutError, socket.timeout): return
        except Exception: continue
        v, t = j.get("v"), str(j.get("t", ""))[:200]
        if v not in VOICES or not spoken(t): continue
        p = os.path.join(ROOT, "data", "glos", v, key(t) + ".ogg")
        try:
            if not os.path.exists(p): save(*m.say(v, t), p)
        except Exception as e: open(os.path.join(ROOT, "data", "glos_error.txt"), "w").write(repr(e))

if __name__ == "__main__":
    c = sys.argv[1] if len(sys.argv) > 1 else ""
    if MODEL is None and c: sys.exit("no model")
    if c == "serve": serve()
    elif c == "build": build()
    elif c == "one": save(*Tts().say(sys.argv[2], sys.argv[3]), sys.argv[4])
    else: print(open(__file__, encoding="utf-8").read().split("import sys")[0])
