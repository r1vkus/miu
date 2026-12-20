# Iskra face: VRoid "Fcl_*" blendshapes mixed from expression presets + blink + lip-sync.
# Every weight is smoothed (exponential), so expressions cross-fade in ~150-250 ms, never snap.
class_name Face
extends RefCounted

const LID := 0.2

const EXPR := {
	"neutral": {},
	"soft": {"MTH_Fun": 0.25, "BRW_Fun": 0.15},
	"smile": {"BRW_Fun": 0.35, "EYE_Fun": 0.35, "MTH_Fun": 0.75},
	"joy": {"BRW_Joy": 0.8, "EYE_Joy": 1.0, "MTH_Joy": 0.85},
	"excited": {"BRW_Surprised": 0.45, "EYE_Spread": 0.4, "MTH_Joy": 0.7, "MTH_A": 0.3},
	"proud": {"BRW_Fun": 0.7, "EYE_Joy": 0.9, "MTH_Fun": 1.0},
	"wink": {"BRW_Fun": 0.5, "EYE_Close_R": 1.0, "MTH_Fun": 0.9},
	"focus": {"BRW_Angry": 0.3, "EYE_Angry": 0.25, "MTH_Small": 0.45},
	"think": {"BRW_Sorrow": 0.25, "BRW_Surprised": 0.2, "MTH_Small": 0.5, "MTH_Up": 0.3},
	"read": {"BRW_Surprised": 0.15, "EYE_Angry": 0.12, "MTH_Close": 0.4},
	"hope": {"BRW_Sorrow": 0.55, "EYE_Spread": 0.15, "MTH_Small": 0.55},
	"worried": {"BRW_Sorrow": 0.85, "EYE_Sorrow": 0.35, "MTH_Sorrow": 0.6},
	"sad": {"BRW_Sorrow": 1.0, "EYE_Sorrow": 0.75, "MTH_Sorrow": 0.75},
	"uwu": {"EYE_Joy": 1.0, "BRW_Joy": 0.6, "MTH_Small": 0.35, "MTH_Fun": 0.35},
	"stress": {"BRW_Sorrow": 1.0, "EYE_Surprised": 0.45, "MTH_Sorrow": 0.5, "MTH_A": 0.3},
	"panic": {"BRW_Sorrow": 1.0, "EYE_Surprised": 0.9, "MTH_Surprised": 0.7, "EYE_Spread": 0.3},
	"surprised": {"BRW_Surprised": 1.0, "EYE_Surprised": 1.0, "MTH_Surprised": 0.65},
	"call": {"BRW_Joy": 0.55, "EYE_Spread": 0.2, "MTH_A": 0.75, "MTH_Joy": 0.3},
	"pout": {"BRW_Angry": 0.65, "EYE_Angry": 0.3, "MTH_Angry": 0.55, "MTH_Small": 0.3},
	"shy": {"BRW_Sorrow": 0.45, "EYE_Joy": 0.25, "MTH_Small": 0.65},
	"giggle": {"BRW_Fun": 0.5, "EYE_Joy": 1.0, "MTH_Fun": 0.85},
	"huh": {"BRW_Surprised": 0.55, "MTH_Small": 0.35, "EYE_Spread": 0.1},
	"bored": {"BRW_Sorrow": 0.3, "EYE_Close": 0.4, "MTH_Sorrow": 0.3, "MTH_Small": 0.2},
	"sleepy": {"BRW_Sorrow": 0.25, "EYE_Close": 0.55, "MTH_Small": 0.15},
	"sleep": {"EYE_Close": 1.0, "MTH_Small": 0.25, "BRW_Fun": 0.15},
	"yawn": {"EYE_Close": 1.0, "MTH_O": 1.0, "BRW_Sorrow": 0.35},
	"hum": {"EYE_Joy": 0.85, "MTH_Small": 0.25, "BRW_Fun": 0.3},
	"bliss": {"EYE_Joy": 1.0, "MTH_Fun": 0.6, "BRW_Joy": 0.5},
	"sneeze_pre": {"EYE_Close": 0.7, "MTH_A": 0.55, "BRW_Sorrow": 0.6},
	"sneeze": {"EYE_Close": 1.0, "MTH_I": 0.8, "BRW_Angry": 0.4},
	"sip": {"EYE_Close": 0.7, "MTH_Small": 0.6, "BRW_Fun": 0.3},
}
const VOWEL := {"a": "MTH_A", "ą": "MTH_A", "e": "MTH_E", "ę": "MTH_E", "i": "MTH_I", "y": "MTH_I", "o": "MTH_O", "ó": "MTH_U", "u": "MTH_U"}

var mesh: MeshInstance3D
var map := {}          # "EYE_Close" -> blend shape index
var cur := {}          # index -> weight
var expr := "neutral"
var expr_w := {}
var blink_t := 0.0
var next_blink := 2.0
var blink_double := false
var talk_open := 0.0
var talk_shape := "MTH_A"
var rng := RandomNumberGenerator.new()
var eye_closed_by_expr := 0.0

func setup(m: MeshInstance3D) -> void:
	mesh = m
	if mesh == null: return
	for i in mesh.mesh.get_blend_shape_count():
		var n: String = mesh.mesh.get_blend_shape_name(i)
		var k: String = n.get_slice("Fcl_", 1) if n.contains("Fcl_") else n
		map[k] = i
		cur[i] = 0.0
	rng.randomize()

func set_expr(e: String) -> void:
	expr = e if EXPR.has(e) else "neutral"

func say_char(ch: String) -> void:
	var c := ch.to_lower()
	if VOWEL.has(c):
		talk_shape = VOWEL[c]; talk_open = 1.0
	elif c == " " or c == "." or c == "," or c == "!" or c == "?":
		talk_open = 0.0
	else:
		talk_open = maxf(talk_open, 0.45)

func tick(dt: float) -> void:
	if mesh == null: return
	var target := {}
	var e: Dictionary = EXPR[expr]
	for k in e:
		if map.has(k): target[map[k]] = e[k]
	eye_closed_by_expr = float(e.get("EYE_Close", 0.0)) + float(e.get("EYE_Joy", 0.0))
	# blink (random 2-6 s, sometimes double); not when eyes are already closed/smiling
	blink_t += dt
	var blink := 0.0
	if blink_t > next_blink:
		var bt := blink_t - next_blink
		blink = 1.0 - absf(bt / 0.075 - 1.0)
		if bt > 0.15:
			blink = 0.0
			if blink_double: blink_double = false; next_blink = blink_t + 0.12
			else:
				next_blink = blink_t + rng.randf_range(2.0, 6.0)
				blink_double = rng.randf() < 0.18
	blink = clampf(blink, 0.0, 1.0) * (1.0 - clampf(eye_closed_by_expr, 0.0, 1.0))
	if map.has("EYE_Close"):
		var i: int = map["EYE_Close"]
		# reference style: relaxed, slightly hooded upper lids by default (not the wide-eyed VRoid stare)
		var lid := LID * (1.0 - clampf(eye_closed_by_expr * 2.0 + float(e.get("EYE_Surprised", 0.0)) + float(e.get("EYE_Spread", 0.0)) * 2.0, 0.0, 1.0))
		target[i] = clampf(float(target.get(i, 0.0)) + lid + blink * (1.0 - lid), 0.0, 1.0)
	# lip-sync on top (mouth shapes get damped by expression mouth)
	talk_open = maxf(0.0, talk_open - dt * 7.0)
	if talk_open > 0.01 and map.has(talk_shape):
		var i: int = map[talk_shape]
		target[i] = maxf(float(target.get(i, 0.0)), talk_open * 0.75)
	var a := 1.0 - exp(-dt * 16.0)
	var a_eye := 1.0 - exp(-dt * 40.0)
	var eye_i: int = map.get("EYE_Close", -1)
	for i in cur:
		var g: float = target.get(i, 0.0)
		var w: float = cur[i]
		w = lerpf(w, g, a_eye if i == eye_i else a)
		if absf(w - cur[i]) > 0.0005 or (w == 0.0 and cur[i] != 0.0):
			mesh.set_blend_shape_value(i, w)
		cur[i] = w
