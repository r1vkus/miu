# Her "voice": cute babble like in cosy games, not real words. Every syllable typed into the bubble plays a short
# synthesized vowel blip (harmonics shaped by vowel formants), so it follows the text and the lip-sync.
# Timbre comes from the AI model she is dressed as, melody and tempo from the personality. No samples, no downloads:
# blips are built once per voice (a few ms each) and replayed with pitch_scale for the melody.
class_name Voice
extends Node

const RATE := 22050
# vowel formants F1, F2, F3 (Hz, female voice); Polish ą/ę/ó map onto a/e/u
const FORMANTS := {"a": [850.0, 1300.0, 2800.0], "e": [580.0, 2150.0, 2900.0], "i": [340.0, 2650.0, 3300.0],
	"o": [520.0, 950.0, 2700.0], "u": [380.0, 880.0, 2600.0], "y": [420.0, 1650.0, 2700.0]}
const VOWELS := {"a": "a", "ą": "o", "e": "e", "ę": "e", "i": "i", "o": "o", "ó": "u", "u": "u", "y": "y"}
# per model: base pitch, formant shift (higher = younger/cuter), breath (airy noise), darkness (harmonic roll-off), rasp
const TIMBRE := {
	"claude": {"f0": 410.0, "shift": 1.14, "breath": 0.05, "dark": 1.25, "rasp": 0.0},     # warm, soft
	"codex": {"f0": 440.0, "shift": 1.16, "breath": 0.015, "dark": 1.0, "rasp": 0.0},     # clear, crisp
	"gemini": {"f0": 420.0, "shift": 1.12, "breath": 0.03, "dark": 1.1, "rasp": 0.0},     # dreamy
	"deepseek": {"f0": 375.0, "shift": 1.1, "breath": 0.07, "dark": 1.45, "rasp": 0.0},   # sleepy little whale
	"qwen": {"f0": 470.0, "shift": 1.2, "breath": 0.025, "dark": 1.05, "rasp": 0.0},      # polite, bright
	"grok": {"f0": 345.0, "shift": 1.06, "breath": 0.06, "dark": 0.95, "rasp": 0.25},     # cool, a bit husky
	"inny": {"f0": 490.0, "shift": 1.22, "breath": 0.02, "dark": 1.0, "rasp": 0.0},       # tiny and squeaky
}
# per personality: pitch, melody range, syllable length, sing-song ending, shortest gap between syllables (s)
const STYLE := {
	"iskra": {"pitch": 1.0, "range": 0.05, "len": 0.17, "lilt": 0.06, "gap": 0.145},
	"slodka": {"pitch": 1.06, "range": 0.06, "len": 0.21, "lilt": 0.14, "gap": 0.175},
	"rzeczowa": {"pitch": 0.94, "range": 0.025, "len": 0.14, "lilt": 0.0, "gap": 0.21},
	"psotna": {"pitch": 1.03, "range": 0.11, "len": 0.15, "lilt": 0.1, "gap": 0.125},
}

var timbre: Dictionary = TIMBRE.claude
var style: Dictionary = STYLE.iskra
var key := ""
var bank := {}                       # "a" / "a_s" (voiceless onset) -> AudioStreamWAV
var players: Array[AudioStreamPlayer] = []
var next_p := 0
var last_at := -1.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	for i in 3:
		var p := AudioStreamPlayer.new(); p.volume_db = -20.0; add_child(p); players.append(p)

func configure(provider: String, persona: String) -> void:
	var k := provider + "/" + persona
	if k == key: return
	key = k; bank.clear()
	timbre = TIMBRE.get(provider, TIMBRE.claude)
	style = STYLE.get(persona, STYLE.iskra)

# one typed character of the bubble; plays a blip on each syllable (first vowel after a non-vowel)
func on_char(text: String, i: int) -> void:
	var v := _syllable(text, i)
	if v == "": return
	var now := Time.get_ticks_msec() / 1000.0
	if now - last_at < float(style.gap): return
	last_at = now
	var p := players[next_p]; next_p = (next_p + 1) % players.size()
	p.stream = _blip(v)
	p.pitch_scale = _melody(text, i)
	p.play()

func _syllable(text: String, i: int) -> String:
	var c := text[i].to_lower()
	if not VOWELS.has(c): return ""
	if i > 0 and VOWELS.has(text[i - 1].to_lower()): return ""            # "ie", "au": one syllable
	return VOWELS[c]

# pitch of this syllable: gentle declination, random wobble, questions rise, "!" jumps, sweet = sing-song ending
func _melody(text: String, i: int) -> float:
	var n := maxf(1.0, float(text.length()))
	var x := float(i) / n
	var p: float = float(style.pitch) * (1.04 - 0.08 * x) * (1.0 + rng.randf_range(-1.0, 1.0) * float(style.range))
	var end := text.strip_edges()
	if x > 0.7:
		if end.ends_with("?"): p *= 1.0 + (x - 0.7) * 0.9
		elif end.ends_with("!"): p *= 1.08
		else: p *= 1.0 + float(style.lilt) * sin((x - 0.7) / 0.3 * PI)
	return clampf(p, 0.6, 1.8)

func _blip(v: String) -> AudioStreamWAV:
	if not bank.has(v): bank[v] = _make(v)
	return bank[v]

# additive synthesis: harmonics of f0 weighted by vowel formants. The mouth opens from a hummed "m" and closes again, so
# a syllable sounds like a soft "mwa", with no hard edge at either end.
func _make(vowel: String) -> AudioStreamWAV:
	var f0: float = timbre.f0
	var shift: float = timbre.shift
	var fm: Array = FORMANTS[vowel]
	var bw := [130.0, 190.0, 300.0]
	var gains := [1.0, 0.45, 0.12]
	var n := int(float(style.len) * RATE)
	var buf := PackedFloat32Array(); buf.resize(n)
	var r := RandomNumberGenerator.new(); r.seed = hash(key + vowel)
	var hmax := int(4200.0 / f0)
	var open := PackedFloat32Array(); open.resize(hmax + 1)
	var total := 0.0
	for h in range(1, hmax + 1):
		var g := 0.12 if h == 1 else 0.0                                 # a little fundamental keeps it round
		for k in 3:
			var F: float = fm[k] * shift
			g += gains[k] / (1.0 + pow((f0 * h - F) / bw[k], 2.0))
		open[h] = g / pow(float(h), float(timbre.dark) + 0.25) * (1.0 + 0.6 * float(timbre.rasp) * float(h % 2))
		total += open[h]
	for h in range(1, hmax + 1): open[h] /= total
	var ph := 0.0
	var lpn := 0.0
	for j in n:
		var t := float(j) / RATE
		var x := float(j) / n
		var env := smoothstep(0.0, 0.022, t) * pow(cos(x * PI * 0.5), 1.3)
		var mouth := smoothstep(0.0, 0.05, t) * (1.0 - 0.75 * smoothstep(0.55, 1.0, x))
		ph += TAU * f0 * (0.97 + 0.07 * sin(x * PI * 0.8)) / RATE           # small natural rise and fall
		var s := 0.35 * (1.0 - mouth) * sin(ph)
		for h in range(1, hmax + 1): s += open[h] * (mouth if h > 1 else 1.0) * sin(ph * h)
		lpn = lpn * 0.8 + r.randf_range(-1.0, 1.0) * 0.2
		buf[j] = (s + lpn * float(timbre.breath) * 0.8 * mouth) * env
	var peak := 0.001
	for v in buf: peak = maxf(peak, absf(v))
	var data := PackedByteArray(); data.resize(buf.size() * 2)
	for j in buf.size(): data.encode_s16(j * 2, int(clampf(buf[j] / peak * 0.8, -1.0, 1.0) * 26000))
	var st := AudioStreamWAV.new(); st.format = AudioStreamWAV.FORMAT_16_BITS; st.mix_rate = RATE; st.data = data
	return st

# offline: the whole line as one buffer (render previews: preview/voices/*.wav), same rules as on_char at 26 chars/s
func render_line(text: String, cps := 26.0) -> AudioStreamWAV:
	rng.seed = 7
	var last := -1.0
	var total := int((text.length() / cps + 0.4) * RATE)
	var out := PackedFloat32Array(); out.resize(total)
	for i in text.length():
		var v := _syllable(text, i)
		if v == "": continue
		if i / cps - last < float(style.gap): continue
		last = i / cps
		var b := _blip(v)
		var pitch := _melody(text, i)
		var start := int(i / cps * RATE)
		var src := b.data.size() / 2
		var j := 0.0
		while int(j) < src and start + int(j / pitch) < total:
			out[start + int(j / pitch)] += b.data.decode_s16(int(j) * 2) / 32768.0
			j += pitch
	var data := PackedByteArray(); data.resize(total * 2)
	for k in total: data.encode_s16(k * 2, int(clampf(out[k] * 0.9, -1.0, 1.0) * 32000))
	var st := AudioStreamWAV.new(); st.format = AudioStreamWAV.FORMAT_16_BITS; st.mix_rate = RATE; st.data = data
	return st
