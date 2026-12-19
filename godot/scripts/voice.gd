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
const VOICELESS := "ptkcsśćfhxsz"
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
# per personality: pitch, melody range, blip length, sing-song ending, how many syllables get a sound
const STYLE := {
	"iskra": {"pitch": 1.0, "range": 0.07, "len": 0.1, "lilt": 0.06, "every": 1},
	"slodka": {"pitch": 1.09, "range": 0.09, "len": 0.125, "lilt": 0.16, "every": 1},
	"rzeczowa": {"pitch": 0.95, "range": 0.03, "len": 0.08, "lilt": 0.0, "every": 2},
	"psotna": {"pitch": 1.04, "range": 0.14, "len": 0.085, "lilt": 0.1, "every": 1},
}

var timbre: Dictionary = TIMBRE.claude
var style: Dictionary = STYLE.iskra
var key := ""
var bank := {}                       # "a" / "a_s" (voiceless onset) -> AudioStreamWAV
var players: Array[AudioStreamPlayer] = []
var next_p := 0
var count := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	for i in 3:
		var p := AudioStreamPlayer.new(); p.volume_db = -15.0; add_child(p); players.append(p)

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
	count += 1
	if count % int(style.every) != 0: return
	var p := players[next_p]; next_p = (next_p + 1) % players.size()
	p.stream = _blip(v)
	p.pitch_scale = _melody(text, i)
	p.play()

func reset() -> void: count = 0

func _syllable(text: String, i: int) -> String:
	var c := text[i].to_lower()
	if not VOWELS.has(c): return ""
	if i > 0 and VOWELS.has(text[i - 1].to_lower()): return ""            # "ie", "au": one syllable
	var v: String = VOWELS[c]
	var prev := text[i - 1].to_lower() if i > 0 else " "
	return v + ("_s" if VOICELESS.contains(prev) and prev != "" else "")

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
	if not bank.has(v): bank[v] = _make(v.substr(0, 1), v.ends_with("_s"))
	return bank[v]

# additive synthesis: harmonics of f0 weighted by three formant resonances, little pitch bounce, soft envelope
func _make(vowel: String, voiceless: bool) -> AudioStreamWAV:
	var f0: float = timbre.f0
	var shift: float = timbre.shift
	var fm: Array = FORMANTS[vowel]
	var bw := [110.0, 150.0, 260.0]
	var gains := [1.0, 0.55, 0.22]
	var dur: float = style.len
	var n := int(dur * RATE)
	var onset := int(0.018 * RATE) if voiceless else 0
	var buf := PackedFloat32Array(); buf.resize(n + onset)
	var r := RandomNumberGenerator.new(); r.seed = hash(key + vowel)
	if voiceless:                                                    # soft "t/s"-like tick before the vowel
		var lp := 0.0
		for j in onset:
			var e := sin(float(j) / onset * PI)
			var w := r.randf_range(-1.0, 1.0)
			lp = w - lp * 0.6                                            # crude high-pass: brighter hiss
			buf[j] = lp * 0.12 * e
	var hmax := int(4800.0 / f0)
	var amps := PackedFloat32Array(); amps.resize(hmax + 1)
	for h in range(1, hmax + 1):
		var f := f0 * h
		var g := 0.0
		for k in 3:
			var F: float = fm[k] * shift
			g += gains[k] / (1.0 + pow((f - F) / bw[k], 2.0))
		amps[h] = g / pow(float(h), float(timbre.dark)) * (1.0 + float(timbre.rasp) * float(h % 2))
	var ph := 0.0
	var breath: float = timbre.breath
	var lpn := 0.0
	for j in n:
		var t := float(j) / RATE
		var x := float(j) / n
		var env := minf(1.0, t / 0.008) * pow(1.0 - x, 1.6)              # quick attack, smooth fall
		var f := f0 * (1.05 - 0.09 * x) * (1.0 + 0.012 * sin(t * TAU * 6.0))   # cute downward bounce + vibrato
		ph += TAU * f / RATE
		var s := 0.0
		for h in range(1, hmax + 1): s += amps[h] * sin(ph * h)
		lpn = lpn * 0.7 + r.randf_range(-1.0, 1.0) * 0.3
		buf[onset + j] = (s + lpn * breath * 6.0) * env
	var peak := 0.001
	for v in buf: peak = maxf(peak, absf(v))
	var data := PackedByteArray(); data.resize(buf.size() * 2)
	for j in buf.size(): data.encode_s16(j * 2, int(clampf(buf[j] / peak * 0.8, -1.0, 1.0) * 26000))
	var st := AudioStreamWAV.new(); st.format = AudioStreamWAV.FORMAT_16_BITS; st.mix_rate = RATE; st.data = data
	return st

# offline: the whole line as one buffer (render previews: preview/voices/*.wav), same rules as on_char at 26 chars/s
func render_line(text: String, cps := 26.0) -> AudioStreamWAV:
	rng.seed = 7; count = 0
	var total := int((text.length() / cps + 0.4) * RATE)
	var out := PackedFloat32Array(); out.resize(total)
	for i in text.length():
		var v := _syllable(text, i)
		if v == "": continue
		count += 1
		if count % int(style.every) != 0: continue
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
