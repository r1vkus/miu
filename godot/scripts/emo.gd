# Emotion table: body pose (Rig params), face preset, procedural gesture, props, transition stiffness.
# Arm directions are for her LEFT arm (x = outward); the right arm uses the same with x mirrored, via _mir().
class_name Emo
extends RefCounted

static func v(x: float, y: float, z: float) -> Vector3: return Vector3(x, y, z)

# arm presets (left side values)
const RELAX := [Vector3(0.44, -1.0, 0.04), Vector3(0.15, -1.0, 0.32)]
const LIMP := [Vector3(0.40, -1.0, 0.05), Vector3(0.12, -1.0, 0.23)]
const HIP := [Vector3(0.8, -0.75, -0.2), Vector3(-0.75, -0.55, 0.15)]
const WAVE_UP := [Vector3(0.8, 0.3, 0.25), Vector3(0.05, 1.0, 0.15)]
const CHIN := [Vector3(0.12, -1.0, 0.45), Vector3(-0.3, 1.0, 0.3)]
const CHEEK := [Vector3(0.25, -1.0, 0.35), Vector3(-0.1, 1.0, 0.25)]
const ACROSS := [Vector3(0.15, -1.0, 0.35), Vector3(-1.0, 0.1, 0.35)]
const CROSSED := [Vector3(0.2, -1.0, 0.42), Vector3(-1.0, 0.2, 0.3)]
const TYPE := [Vector3(0.32, -1.0, 0.44), Vector3(-0.36, -0.22, 1.0)]
const CHEER := [Vector3(0.55, 0.8, 0.15), Vector3(0.05, 1.0, 0.15)]
const V_UP := [Vector3(0.35, 1.0, 0.15), Vector3(0.05, 1.0, 0.05)]
const HEAD := [Vector3(0.85, 0.5, 0.2), Vector3(-0.7, 0.55, -0.25)]
const CLASP := [Vector3(0.15, -1.0, 0.35), Vector3(-0.8, 0.5, 0.45)]
const MOUTH := [Vector3(0.1, -1.0, 0.35), Vector3(-0.35, 1.0, 0.35)]
const STRETCH := [Vector3(0.15, 1.0, -0.05), Vector3(-0.2, 1.0, 0.0)]
const LENS := [Vector3(0.3, -0.55, 0.75), Vector3(-0.2, 0.8, 0.7)]
const MUG := [Vector3(0.15, -1.0, 0.25), Vector3(-0.6, 0.45, 0.75)]
const SHY := [Vector3(0.27, -1.0, 0.44), Vector3(-0.61, -0.6, 0.62)]
const OPEN := [Vector3(0.5, -0.65, 0.3), Vector3(0.25, 0.15, 0.8)]
const EDGE := [Vector3(0.42, -1.0, 0.2), Vector3(0.15, -1.0, 0.28)]
const GRAB := [Vector3(0.55, -1.0, 0.32), Vector3(0.12, -1.0, 0.42)]
const FLAIL := [Vector3(0.75, 0.45, 0.05), Vector3(0.3, 0.8, 0.25)]

static func arms(l: Array, r: Array, extra := {}) -> Dictionary:
	var d := {"l_ua": l[0], "l_la": l[1], "r_ua": _mir(r[0]), "r_la": _mir(r[1])}
	d.merge(extra, true)
	return d

static func _mir(x: Vector3) -> Vector3: return Vector3(-x.x, x.y, x.z)

static func get_def(name: String) -> Dictionary:
	match name:
		"idle":
			return {"pose": arms(RELAX, [v(0.42, -1, 0.35), v(-0.70, 0.60, 0.84)], {"twist": -10.0, "side": 2.0, "head_r": -5.0, "head_y": 13.0,
				"head_p": -3.0, "hip_y": -5.0, "toe_in": 6.0, "stance": 1.5, "r_curl": 0.34, "l_curl": 0.28}), "face": "soft"}
		"night":
			return {"pose": arms(LIMP, LIMP, {"head_p": 6.0, "side": 2.0}), "face": "sleepy"}
		"greet":
			return {"pose": arms(RELAX, WAVE_UP, {"head_r": -6.0, "r_curl": 0.1, "r_tw": -80.0, "r_thumb": 0.1, "side": -2.0}), "face": "smile", "gesture": "wave"}
		"think":
			return {"pose": arms(ACROSS, CHIN, {"head_p": -6.0, "head_r": 7.0, "head_y": 6.0, "r_curl": 0.55, "r_hand": v(-25, 0, 0), "lean": -2.0}),
				"face": "think", "gesture": "think", "props": ["glasses"]}
		"code":
			return {"pose": arms(TYPE, TYPE, {"lean": 5.0, "twist": -6.0, "head_y": -4.0, "head_p": 9.0, "l_tw": 35.0, "r_tw": -35.0, "l_curl": 0.25, "r_curl": 0.25, "look_w": 0.15}),
				"face": "focus", "gesture": "type", "props": ["glasses", "laptop"], "look": Vector2(0, -0.6)}
		"read":
			return {"pose": arms(RELAX, LENS, {"lean": 6.0, "head_p": 6.0, "r_curl": 0.75, "look_w": 0.2}), "face": "read", "gesture": "scan", "props": ["magnifier"]}
		"testwait":
			return {"pose": arms(CLASP, CLASP, {"l_curl": 0.85, "r_curl": 0.85, "head_p": -3.0, "l_sh": 4.0, "r_sh": 4.0}), "face": "hope", "gesture": "tremble"}
		"happy":
			return {"pose": arms(CHEER, CHEER, {"l_curl": 1.0, "r_curl": 1.0, "l_thumb": 0.9, "r_thumb": 0.9, "head_p": -5.0}), "face": "excited", "gesture": "cheer", "stiff": 18.0}
		"commit":
			return {"pose": arms(HIP, V_UP, {"r_curl": 0.0, "head_r": -8.0, "side": -3.0, "l_curl": 0.6}), "face": "wink", "gesture": "nod", "stiff": 16.0}
		"done":
			return {"pose": arms(HIP, HIP, {"lean": -3.0, "head_p": -4.0, "l_curl": 0.7, "r_curl": 0.7, "stance": 4.0}), "face": "proud", "gesture": "nod"}
		"subagent":
			return {"pose": arms(RELAX, RELAX, {"head_r": 5.0}), "face": "smile", "gesture": "nod"}
		"error":
			return {"pose": arms(ACROSS, CHEEK, {"head_r": -9.0, "head_p": 4.0, "r_curl": 0.4}), "face": "worried"}
		"stress":
			return {"pose": arms(HEAD, HEAD, {"lean": 9.0, "head_p": 10.0, "l_curl": 0.55, "r_curl": 0.55, "knee": 8.0, "l_sh": 6.0, "r_sh": 6.0}), "face": "stress", "gesture": "hold_head"}
		"panic":
			return {"pose": arms(HEAD, HEAD, {"lean": 5.0, "head_p": 4.0, "l_curl": 0.7, "r_curl": 0.7, "knee": 10.0, "l_sh": 8.0, "r_sh": 8.0}), "face": "panic", "gesture": "panic", "stiff": 18.0}
		"waiting":
			return {"pose": arms(MOUTH, WAVE_UP, {"lean": 3.0, "head_r": -5.0, "r_curl": 0.05, "r_tw": -80.0, "l_curl": 0.5}), "face": "call", "gesture": "call", "stiff": 16.0}
		"wake":
			# 22.12: was arms spread like a mannequin (looked like a broken rig); now still sleepy, rubbing one eye
			return {"pose": arms(RELAX, [v(0.1, -1.0, 0.3), v(-0.42, 1.0, 0.22)], {"r_curl": 0.6, "l_curl": 0.3, "head_r": 7.0, "head_p": 5.0, "sway": 0.8}), "face": "sleepy", "stiff": 9.0}
		"sleep":
			return {"pose": arms(LIMP, LIMP, {"head_p": 20.0, "head_r": 9.0, "lean": 4.0, "breath": 1.4, "sway": 0.5, "knee": 4.0, "l_curl": 0.5, "r_curl": 0.5}), "face": "sleep", "gesture": "sleep", "stiff": 6.0}
		"bored":
			return {"pose": arms(LIMP, LIMP, {"head_r": 11.0, "head_p": 6.0, "side": 4.0, "sway": 1.8, "hip_x": 4.0}), "face": "bored", "stiff": 8.0}
		"blush":
			return {"pose": arms(SHY, SHY, {"head_y": -18.0, "head_p": 9.0, "l_curl": 0.6, "r_curl": 0.6, "toe_in": 10.0, "look_w": 0.0}), "face": "shy", "look": Vector2(-0.7, -0.4)}
		"pout":
			return {"pose": arms(CROSSED, CROSSED, {"head_y": 22.0, "head_p": -6.0, "l_curl": 0.8, "r_curl": 0.8, "look_w": 0.0, "stance": 3.0}), "face": "pout", "look": Vector2(0.8, 0.1)}
		"surprise":
			# 22.12: was arms spread like a mannequin; now a startled flinch, both hands up in front of her chest
			return {"pose": arms([v(0.3, -1.0, 0.35), v(-0.32, 1.0, 0.55)], [v(0.3, -1.0, 0.35), v(-0.32, 1.0, 0.55)], {"l_curl": 0.35, "r_curl": 0.35, "head_p": -3.0, "lean": -4.0, "l_sh": 6.0, "r_sh": 6.0}), "face": "surprised", "stiff": 22.0}
		"giggle":
			return {"pose": arms(RELAX, MOUTH, {"head_r": 8.0, "head_p": 3.0, "r_curl": 0.55}), "face": "giggle", "gesture": "hum"}
		"huh":
			return {"pose": arms(RELAX, RELAX, {"head_r": 15.0, "head_y": -5.0}), "face": "huh"}
		"pet":
			return {"pose": arms(SHY, SHY, {"head_r": 9.0, "head_p": 4.0, "l_curl": 0.6, "r_curl": 0.6, "look_w": 0.0}), "face": "bliss", "gesture": "pet"}
		"drag":
			return {"pose": arms(FLAIL, FLAIL, {"legs_swing": 0.45, "head_p": -4.0, "l_curl": 0.2, "r_curl": 0.2, "breath": 0.5}), "face": "excited", "gesture": "flail", "stiff": 18.0}
		"sad":
			return {"pose": arms([v(0.2, -1, 0.3), v(-0.5, 0.42, 0.62)], [v(0.2, -1, 0.3), v(-0.5, 0.42, 0.62)], {"l_curl": 0.85, "r_curl": 0.85, "head_p": 13.0, "head_r": 7.0, "lean": 4.0, "toe_in": 12.0, "l_sh": 3.0, "r_sh": 3.0, "look_w": 0.0}), "face": "sad", "look": Vector2(0.1, 0.35), "stiff": 8.0}
		"uwu":    # both hands on her cheeks
			return {"pose": arms(CHEEK, CHEEK, {"l_curl": 0.35, "r_curl": 0.35, "head_r": 9.0, "head_p": 2.0, "toe_in": 10.0, "look_w": 0.0}), "face": "uwu"}
		"lap":    # sitting, hands on her lap, shy
			return {"pose": arms(SHY, SHY, {"head_r": 8.0, "head_p": 4.0, "toe_in": 9.0, "l_curl": 0.5, "r_curl": 0.5}), "face": "shy"}
		# --- 22.12 emotes (anime gesture tropes, own poses; played by main.play_emote)
		"e_kira":   # V sign at her eye + wink
			return {"pose": arms(HIP, [v(0.6, -0.2, 0.45), v(-0.45, 1.0, 0.15)], {"r_curl": 0.95, "r_ix": 1.0, "r_md": 1.0, "r_thumb": 0.9, "l_curl": 0.6, "head_r": -10.0, "head_y": 6.0, "hip_x": 6.0, "knee": 6.0, "lean": -2.0}), "face": "wink", "stiff": 20.0}
		"e_nyan":   # cat paws by her cheeks
			return {"pose": arms([v(0.4, -0.85, 0.5), v(-0.18, 1.0, 0.3)], [v(0.4, -0.85, 0.5), v(-0.18, 1.0, 0.3)], {"l_curl": 0.9, "r_curl": 0.9, "l_thumb": 0.7, "r_thumb": 0.7, "l_hand": v(65, 0, 0), "r_hand": v(65, 0, 0), "head_r": 9.0, "toe_in": 12.0, "knee": 5.0}), "face": "uwu", "gesture": "paw", "stiff": 18.0}
		"e_tehe":   # fist on her head, wink
			return {"pose": arms(RELAX, [v(0.85, 0.45, 0.25), v(-0.75, 0.6, -0.1)], {"r_curl": 1.0, "r_thumb": 0.8, "head_r": 11.0, "head_p": 3.0, "toe_in": 8.0, "hip_x": -4.0}), "face": "wink", "gesture": "knock", "stiff": 20.0}
		"e_jojo":   # dramatic twisted pose, hand over her face
			return {"pose": arms([v(0.3, -0.55, 0.65), v(-0.7, 0.85, 0.35)], HIP, {"l_curl": 0.05, "l_thumb": 0.0, "r_curl": 0.6, "twist": 24.0, "lean": -7.0, "side": 7.0, "head_y": -14.0, "head_p": -7.0, "head_r": -6.0, "stance": 9.0, "hip_x": 7.0, "knee": 7.0, "look_w": 0.0}), "face": "proud", "gesture": "menace", "stiff": 16.0}
		"e_ninja":  # running with her arms straight back
			return {"pose": arms([v(0.2, -0.7, -0.7), v(0.2, -0.6, -0.8)], [v(0.2, -0.7, -0.7), v(0.2, -0.6, -0.8)], {"l_curl": 0.15, "r_curl": 0.15, "lean": 24.0, "head_p": -14.0, "legs_swing": 1.5, "legs_hz": 3.2, "knee": 16.0, "bob": 1.0, "breath": 0.3, "sway": 0.2, "look_w": 0.0, "weight": 0.0}), "face": "focus", "gesture": "run", "stiff": 18.0}
		"e_fala1":  # gathering energy at her side
			return {"pose": arms([v(0.05, -1.0, 0.45), v(-1.0, -0.45, 0.45)], [v(0.4, -1.0, -0.1), v(0.15, -0.55, 0.6)], {"l_curl": 0.55, "r_curl": 0.55, "twist": -22.0, "lean": 7.0, "knee": 15.0, "stance": 11.0, "head_y": 12.0, "look_w": 0.0, "weight": 0.0}), "face": "focus", "gesture": "charge", "stiff": 12.0}
		"e_fala2":  # ...and push it forward
			return {"pose": arms([v(0.12, -0.05, 1.0), v(0.08, 0.05, 1.0)], [v(0.12, -0.05, 1.0), v(0.08, 0.05, 1.0)], {"l_curl": 0.1, "r_curl": 0.1, "l_thumb": 0.1, "r_thumb": 0.1, "l_hand": v(-55, 0, 0), "r_hand": v(-55, 0, 0), "lean": 8.0, "knee": 12.0, "stance": 11.0, "look_w": 0.0, "weight": 0.0}), "face": "excited", "gesture": "push", "stiff": 26.0}
		"e_serce":  # heart with both arms above her head
			return {"pose": arms([v(0.55, 0.8, 0.1), v(-0.65, 0.65, 0.25)], [v(0.55, 0.8, 0.1), v(-0.65, 0.65, 0.25)], {"l_curl": 0.5, "r_curl": 0.5, "head_r": 6.0, "toe_in": 6.0}), "face": "joy", "gesture": "heart", "stiff": 14.0}
		# --- 23.12 reacting to what you do on the computer (vibe.gd)
		"dance":    # music playing: fists up, bouncing on the beat (rig gesture "dance")
			return {"pose": arms([v(0.55, -0.75, 0.3), v(-0.15, 0.85, 0.5)], [v(0.55, -0.75, 0.3), v(-0.15, 0.85, 0.5)], {"l_curl": 0.9, "r_curl": 0.9, "l_thumb": 0.7, "r_thumb": 0.7, "lean": 2.0, "stance": 4.0, "weight": 0.0, "breath": 0.5, "sway": 0.2, "look_w": 0.3}), "face": "joy", "gesture": "dance", "stiff": 18.0}
		"groove":   # music, calmer: eyes closed, nodding, tapping her leg
			return {"pose": arms([v(0.4, -1, 0.1), v(0.12, -1.0, 0.3)], [v(0.42, -1, 0.35), v(-0.70, 0.60, 0.84)], {"r_curl": 0.34, "l_curl": 0.5, "head_p": 2.0, "weight": 0.3, "sway": 0.4, "look_w": 0.2, "toe_in": 6.0}), "face": "hum", "gesture": "groove"}
		"watch":    # YouTube: popcorn bucket in her left hand, right hand to her mouth now and then
			return {"pose": arms([v(0.2, -1.0, 0.3), v(-0.5, 0.4, 0.8)], [v(0.2, -1.0, 0.3), v(-0.35, 0.3, 0.85)], {"l_curl": 0.8, "r_curl": 0.7, "r_thumb": 0.6, "l_tw": -30.0, "head_p": 4.0, "look_w": 0.8, "weight": 0.4}), "face": "soft", "gesture": "munch", "props": ["popcorn"]}
		"spyL", "spyR":   # Discord: hand over her eyes, craning toward the window ("L" = her left = screen right)
			var sg := 1.0 if name == "spyL" else -1.0
			var brow := [v(0.8, 0.3, 0.3), v(-0.55, 0.55, 0.5)]
			var p := arms(RELAX if sg > 0 else brow, brow if sg > 0 else RELAX, {"head_y": 26.0 * sg, "head_p": -4.0, "head_r": -4.0 * sg, "side": 6.0 * sg, "twist": 8.0 * sg, "lean": 3.0, "hip_x": 4.0 * sg,
				("r_hand" if sg > 0 else "l_hand"): v(-55, 0, 0), ("r_curl" if sg > 0 else "l_curl"): 0.1, ("r_thumb" if sg > 0 else "l_thumb"): 0.1, "look_w": 0.0})
			return {"pose": p, "face": "huh", "gesture": "spy", "look": Vector2(0.9 * sg, 0.05), "stiff": 12.0}
		# --- sitting on a window edge
		"peek":   # leans over the edge, looks down at what you're doing
			return {"pose": arms(EDGE, EDGE, {"lean": 13.0, "head_p": 20.0, "l_curl": 0.7, "r_curl": 0.7}), "face": "huh", "look": Vector2(0.0, -0.8)}
		"kick":   # happy leg swinging
			return {"pose": arms(EDGE, EDGE, {"dangle": 2.2, "head_r": 5.0, "l_curl": 0.7, "r_curl": 0.7}), "face": "hum"}
		"hold":   # window is moving: grabs the edge
			return {"pose": arms(GRAB, GRAB, {"lean": 6.0, "l_curl": 1.0, "r_curl": 1.0, "head_p": -4.0}), "face": "surprised", "stiff": 24.0}
		"lookL":
			return {"pose": arms(RELAX, RELAX, {"head_y": 24.0, "head_r": -3.0}), "face": "neutral", "look": Vector2(0.9, 0.0)}
		"lookR":
			return {"pose": arms(RELAX, RELAX, {"head_y": -24.0, "head_r": 3.0}), "face": "neutral", "look": Vector2(-0.9, 0.0)}
		"hum":
			return {"pose": arms(RELAX, RELAX, {"l_curl": 0.3}), "face": "hum", "gesture": "hum"}
		"stretch":
			return {"pose": arms(STRETCH, STRETCH, {"lean": -7.0, "head_p": -10.0, "l_curl": 0.5, "r_curl": 0.5, "l_sh": 8.0, "r_sh": 8.0}), "face": "bliss", "gesture": "stretch", "stiff": 9.0}
		"yawn":
			return {"pose": arms(RELAX, MOUTH, {"r_curl": 0.4}), "face": "yawn", "gesture": "yawn", "stiff": 10.0}
		"sneeze_pre":
			return {"pose": arms(RELAX, MOUTH, {"r_curl": 0.3}), "face": "sneeze_pre", "gesture": "sneeze_pre"}
		"sneeze":
			return {"pose": arms(RELAX, MOUTH, {"r_curl": 0.3}), "face": "sneeze", "gesture": "sneeze", "stiff": 26.0}
		"cocoa":
			return {"pose": arms(MUG, MUG, {"l_curl": 0.75, "r_curl": 0.75, "head_p": 5.0, "l_tw": -40.0, "r_tw": 40.0}), "face": "sip", "gesture": "sip", "props": ["mug"]}
		"bubble":
			return {"pose": arms(RELAX, RELAX, {"head_p": -12.0, "head_y": 8.0}), "face": "excited", "look": Vector2(0.3, 0.8)}
	return get_def("idle")
