# Iskra rig: procedural body animation for a VRoid/VRM humanoid.
# Pose = smoothed parameter set (spring-damped, never linear) + live layers (breath, sway, look-at, gestures).
# Arms/legs are aimed by direction (in chest / hips frame), spine & head by angles; everything is converted
# to local bone rotations each frame from the bones' rest pose, so it works for any VRoid export.
class_name Rig
extends Node3D

var materials := Toon.new()

const B := {
	"hips": "J_Bip_C_Hips", "spine": "J_Bip_C_Spine", "chest": "J_Bip_C_Chest", "uchest": "J_Bip_C_UpperChest",
	"neck": "J_Bip_C_Neck", "head": "J_Bip_C_Head",
	"l_sh": "J_Bip_L_Shoulder", "l_ua": "J_Bip_L_UpperArm", "l_la": "J_Bip_L_LowerArm", "l_hand": "J_Bip_L_Hand",
	"r_sh": "J_Bip_R_Shoulder", "r_ua": "J_Bip_R_UpperArm", "r_la": "J_Bip_R_LowerArm", "r_hand": "J_Bip_R_Hand",
	"l_ul": "J_Bip_L_UpperLeg", "l_ll": "J_Bip_L_LowerLeg", "l_foot": "J_Bip_L_Foot",
	"r_ul": "J_Bip_R_UpperLeg", "r_ll": "J_Bip_R_LowerLeg", "r_foot": "J_Bip_R_Foot",
	"l_eye": "J_Adj_L_FaceEye", "r_eye": "J_Adj_R_FaceEye",
}
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]

var model: Node3D
var skel: Skeleton3D
var face: MeshInstance3D
var idx := {}                 # key -> bone index
var rest_g := {}              # bone index -> rest global Transform3D (model space)
var finger_bones := {"L": [], "R": []}   # [ [idx1, idx2, idx3] per finger ]
var springs: SpringBoneSimulator3D
var hair_springs: SpringBoneSimulator3D
var skip_hair_springs := false
var constraints := []
var height := 1.6

# ---------------------------------------------------------------- pose parameters
const HIP_ROLL := 5.0
# arm dirs are in chest frame, x = character's left (+X), y up, z forward (towards camera)
const DEFAULT := {
	"lean": 0.0, "side": 0.0, "twist": 0.0,            # spine (deg)
	"head_p": 0.0, "head_y": 0.0, "head_r": 0.0,       # head pitch (+ = look down), yaw (+ = her left), roll
	"l_ua": Vector3(0.28, -1.0, 0.02), "l_la": Vector3(0.12, -1.0, 0.16), "l_tw": 0.0, "l_hand": Vector3(0, 0, 0),
	"r_ua": Vector3(-0.28, -1.0, 0.02), "r_la": Vector3(-0.12, -1.0, 0.16), "r_tw": 0.0, "r_hand": Vector3(0, 0, 0),
	"l_curl": 0.35, "r_curl": 0.35, "l_thumb": 0.3, "r_thumb": 0.3,
	"l_sh": 0.0, "r_sh": 0.0,                         # shoulder shrug (deg)
	"knee": 0.0, "stance": 0.0, "hip_y": 0.0, "hip_x": 0.0, "legs_swing": 0.0, "toe_in": 0.0, "sit": 0.0, "dangle": 0.0, "weight": 0.75,
	"breath": 1.0, "sway": 1.0, "bob": 0.0, "shake": 0.0, "look_w": 1.0,
	"l_ix": 0.0, "l_md": 0.0, "r_ix": 0.0, "r_md": 0.0,   # 22.12 emotes: index / middle finger straightened out of the curl (point, V sign)
	"legs_hz": 1.3,                                     # leg swing speed (running emote)
}
var cur := {}
var vel := {}
var tgt := {}
var stiff := 14.0             # spring stiffness for pose transitions (~200 ms settle)

# live layers (set by Stage / Brain)
var t := 0.0
var look_target := Vector2.ZERO     # -1..1 screen-ish direction the eyes/head look at
var look_cur := Vector2.ZERO
var gesture := ""                   # extra procedural motion: wave, type, scan, nod, shake_head, cheer, sip, hum, yawn, sneeze, call, flail, stretch
var gesture_t := 0.0
var hop_y := 0.0
var hop_v := 0.0
var hop_left := 0.0
var drag_vel := Vector2.ZERO
# 23.12 music: beat clock at a fixed tempo (vibe.gd); beat = head-bob layer 0..1
var bpm := 112.0
var beat_pos := 0.0                 # beats since start (fraction = phase within the beat)
var beat := 0.0
var beat_target := 0.0
var seated := 0.0                   # 0..1 sitting on a window edge: legs forward + dangling, whatever the emotion
var seated_cur := 0.0
# 24.12 (user: "chujowo ona siedzi na tym oknie"): from the front a straight sit looked like standing in mid-air. On an edge she
# now turns ~3/4 (thighs show), face still to you, leans back a touch on hands planted on the edge, shins a bit forward.
var seat_turn := 32.0               # deg, sign = which way the knees point (main: toward the middle of the window)
var seat_turn_cur := 32.0           # eased: hopping along the edge turns her round, never snaps
var seat_hands := 0.0               # 1 = hands free to rest on the edge (calm emotions); main sets it
var seat_hands_cur := 0.0
const PLANT_UA := Vector3(0.55, -1.0, -0.35)
const PLANT_LA := Vector3(0.15, -1.0, -0.08)
const PLANT_HAND := Vector3(75, 0, -6)
var weight_side := 1.0              # contrapposto: which leg carries the weight (+1 = her left); flips now and then
var weight_cur := 0.0
var weight_flip_at := 9.0
var leg_phase := 0.0                # integrated, so changing legs_hz never makes the legs spin

func setup(m: Node3D) -> void:
	model = m
	add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh and mi.mesh.get_blend_shape_count() > 20: face = mi
	for k in B:
		var i := skel.find_bone(B[k])
		if i >= 0: idx[k] = i
	for side in ["L", "R"]:
		for f in FINGERS:
			var chain := []
			for n in [1, 2, 3]:
				var i := skel.find_bone("J_Bip_%s_%s%d" % [side, f, n])
				if i >= 0: chain.append(i)
			finger_bones[side].append(chain)
	for i in skel.get_bone_count():
		rest_g[i] = skel.get_bone_global_rest(i)
	if idx.has("head"):
		height = rest_g[idx.head].origin.y + 0.18
		# Scale at the neck joint so eyes, hair and bone attachments follow the portrait.
		skel.set_bone_pose_scale(idx.head, skel.get_bone_rest(idx.head).basis.get_scale() * 1.18)
	for k in DEFAULT:
		cur[k] = DEFAULT[k]; tgt[k] = DEFAULT[k]
		vel[k] = Vector3.ZERO if DEFAULT[k] is Vector3 else 0.0
	setup_springs()
	for c in model.get_meta("vrm_constraints", []):
		var d := skel.find_bone(c.name); var src := skel.find_bone(c.source)
		if d >= 0 and src >= 0:
			constraints.append({"type": c.type, "d": d, "s": src, "axis": _axis(c.axis), "w": c.weight})

# ---------------------------------------------------------------- spring bones (hair, skirt, ribbons)
func setup_springs() -> void:
	var data = model.get_meta("vrm_springs", null)
	if data == null: return
	# stock hair chains run in their own simulator that sleeps while the code-built curls are shown (saves CPU),
	# so a model style with straight hair still gets swinging hair
	var all: Array = data.springs
	var hair := all.filter(func(c): return String(c.joints[0].name).contains("Hair"))
	var rest := all.filter(func(c): return not String(c.joints[0].name).contains("Hair") and not String(c.joints[0].name).contains("TopsUpperArm"))
	springs = _make_springs(rest, data.colliders)
	hair_springs = _make_springs(hair, data.colliders)
	set_hair_springs(not skip_hair_springs)

func set_hair_springs(on: bool) -> void:
	if hair_springs: hair_springs.active = on

func _make_springs(chains: Array, colliders: Array) -> SpringBoneSimulator3D:
	if chains.is_empty(): return null
	var sp := SpringBoneSimulator3D.new()
	skel.add_child(sp)
	sp.set_setting_count(chains.size())
	for i in chains.size():
		var c: Dictionary = chains[i]
		var joints: Array = c.joints
		var root := skel.find_bone(joints[0].name)
		var end := skel.find_bone(joints[-1].name)
		if root < 0 or end < 0: continue
		sp.set_root_bone(i, root)
		sp.set_end_bone(i, end)
		var last_tail: bool = String(joints[-1].name).ends_with("_end")
		sp.set_extend_end_bone(i, not last_tail)
		if not last_tail:
			sp.set_end_bone_direction(i, SpringBoneSimulator3D.BONE_DIRECTION_FROM_PARENT)
			sp.set_end_bone_length(i, 0.06)
		sp.set_individual_config(i, true)
		sp.set_enable_all_child_collisions(i, true)
		var n := sp.get_joint_count(i)
		for j in n:
			var jd: Dictionary = joints[min(j, joints.size() - 1)]
			# a bit softer + floatier than VRoid defaults: anime hair that reacts to every move
			sp.set_joint_stiffness(i, j, float(jd.get("stiffness", 1.0)) * 0.85)
			sp.set_joint_drag(i, j, clampf(float(jd.get("dragForce", 0.4)) * 0.9, 0.05, 1.0))
			sp.set_joint_gravity(i, j, float(jd.get("gravityPower", 0.0)) + 0.05)
			var gd: Array = jd.get("gravityDir", [0, -1, 0])
			sp.set_joint_gravity_direction(i, j, Vector3(gd[0], gd[1], gd[2]))
			sp.set_joint_radius(i, j, float(jd.get("hitRadius", 0.02)))
	for col in colliders:
		var bi := skel.find_bone(col.name)
		if bi < 0: continue
		var shape: Dictionary = col.shape
		if shape.has("sphere"):
			var s := SpringBoneCollisionSphere3D.new()
			s.set_bone(bi)
			var o: Array = shape.sphere.offset
			s.set_position_offset(Vector3(o[0], o[1], o[2]))
			s.set_radius(float(shape.sphere.radius))
			sp.add_child(s)
		elif shape.has("capsule"):
			var cp := SpringBoneCollisionCapsule3D.new()
			cp.set_bone(bi)
			var a: Array = shape.capsule.offset; var b: Array = shape.capsule.tail
			var pa := Vector3(a[0], a[1], a[2]); var pb := Vector3(b[0], b[1], b[2])
			var r := float(shape.capsule.radius)
			cp.set_position_offset((pa + pb) * 0.5)
			var d := pb - pa
			if d.length() > 1e-4:
				cp.set_rotation_offset(Quaternion(Vector3.UP, d.normalized()))
			cp.set_radius(r)
			cp.set_height(d.length() + 2.0 * r)
			sp.add_child(cp)
	return sp

func set_wind(v: Vector3) -> void:
	for sp in [springs, hair_springs]:
		if sp: (sp as SpringBoneSimulator3D).set_external_force(v)

# ---------------------------------------------------------------- targets
func set_pose(p: Dictionary, stiffness := 14.0) -> void:
	stiff = stiffness
	for k in DEFAULT:
		tgt[k] = p.get(k, DEFAULT[k])

func hop(h := 0.035, dur := 0.32) -> void:
	hop_v = h * 4.0 / maxf(dur, 0.05) * 1.0
	hop_left = dur

# critically damped spring toward target
func _spring(k: String, dt: float) -> void:
	var w := stiff
	var x = cur[k]; var v = vel[k]; var g = tgt[k]
	var a = (g - x) * w * w - v * 2.0 * w
	v = v + a * dt
	x = x + v * dt
	cur[k] = x; vel[k] = v

# ---------------------------------------------------------------- per-frame
func tick(dt: float) -> void:
	t += dt
	dt = minf(dt, 1.0 / 20.0)
	var sub := 2 if dt > 1.0 / 50.0 else 1
	for s in sub:
		for k in cur: _spring(k, dt / sub)
	look_cur = look_cur.lerp(look_target, 1.0 - exp(-dt * 9.0))
	seated_cur = move_toward(seated_cur, seated, dt * 3.0)
	seat_hands_cur = move_toward(seat_hands_cur, seat_hands * seated, dt * 2.5)
	seat_turn_cur = move_toward(seat_turn_cur, seat_turn, dt * 80.0)
	if t > weight_flip_at: weight_flip_at = t + randf_range(7.0, 18.0); weight_side = -weight_side
	weight_cur = lerpf(weight_cur, weight_side * float(cur.get("weight", 0.0)), 1.0 - exp(-dt * 2.2))
	gesture_t += dt
	beat_pos += dt * bpm / 60.0
	if beat_pos > 4096.0: beat_pos -= 4096.0
	beat = move_toward(beat, beat_target, dt * 1.5)
	leg_phase = fmod(leg_phase + dt * TAU * float(cur.get("legs_hz", 1.3)), TAU * 100.0)
	# hop (gravity arc)
	if hop_left > 0.0 or hop_y > 0.0:
		hop_left -= dt
		hop_v -= 9.8 * 0.55 * dt
		hop_y = maxf(0.0, hop_y + hop_v * dt)
		if hop_y <= 0.0 and hop_left <= 0.0: hop_v = 0.0
	apply()
	apply_constraints()

func _q_euler_deg(p: float, y: float, r: float) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(p), deg_to_rad(y), deg_to_rad(r)))

func apply() -> void:
	_pg_cache.clear()
	var c := cur.duplicate()
	var g := gesture
	var gt := gesture_t
	var br := sin(t * TAU / 3.6)                       # breathing ~3.6 s
	var sw := sin(t * TAU / 7.3) + 0.4 * sin(t * TAU / 4.1 + 1.3)
	# -------- gesture layers (procedural motion on top of the pose)
	var l_la_add := Vector3.ZERO; var r_la_add := Vector3.ZERO
	var l_ua_add := Vector3.ZERO; var r_ua_add := Vector3.ZERO
	var l_hand_add := Vector3.ZERO; var r_hand_add := Vector3.ZERO
	var head_add := Vector3.ZERO; var lean_add := 0.0; var side_add := 0.0
	var bounce_y := 0.0; var knee_add := 0.0; var hip_r_add := 0.0
	var ph := fmod(beat_pos, 1.0)                          # 0 = on the beat
	var odd := int(beat_pos) % 2 == 1
	match g:
		"wave":
			var w := sin(gt * TAU * 1.9)
			r_la_add = Vector3(w * 0.45, 0, 0)
			r_hand_add = Vector3(0, 0, -w * 18.0)
			head_add = Vector3(0, 0, w * 2.0)
		"call":   # big wave + lean, for "I need you"
			var w := sin(gt * TAU * 2.2)
			r_la_add = Vector3(w * 0.55, 0, 0)
			r_hand_add = Vector3(0, 0, -w * 22.0)
			lean_add = 3.0 + sin(gt * TAU * 1.1) * 2.0
			side_add = w * 2.0
		"type":
			var a := sin(gt * TAU * 5.3); var b := sin(gt * TAU * 4.1 + 1.7)
			l_hand_add = Vector3(maxf(a, 0.0) * 14.0, 0, 0)
			r_hand_add = Vector3(maxf(b, 0.0) * 14.0, 0, 0)
			l_la_add = Vector3(0, seated_cur * 0.35 + maxf(a, 0.0) * 0.05, 0)
			r_la_add = Vector3(0, seated_cur * 0.35 + maxf(b, 0.0) * 0.05, 0)
			head_add = Vector3(sin(gt * 0.9) * 1.5, sin(gt * 0.37) * 4.0, 0)
		"scan":   # eyes/head follow lines of text
			var line := fmod(gt, 2.4) / 2.4
			head_add = Vector3(2.0 + floor(fmod(gt, 9.6) / 2.4) * 1.2, lerpf(8.0, -8.0, smoothstep(0.0, 0.85, line)), 0)
		"nod":
			head_add = Vector3(sin(gt * TAU * 1.6) * 6.0 * exp(-gt * 1.2), 0, 0)
		"cheer":
			var w := absf(sin(gt * TAU * 1.5))
			l_ua_add = Vector3(0, w * 0.25, 0); r_ua_add = Vector3(0, w * 0.25, 0)
			head_add = Vector3(-w * 4.0, 0, sin(gt * TAU * 0.75) * 5.0)
		"shake_head":
			head_add = Vector3(0, sin(gt * TAU * 2.4) * 9.0 * exp(-gt * 0.9), 0)
		"tremble":
			head_add = Vector3(sin(gt * 47.0) * 0.8, sin(gt * 39.0) * 1.2, 0)
			side_add = sin(gt * 31.0) * 0.6
		"panic":
			head_add = Vector3(sin(gt * 23.0) * 2.0, sin(gt * TAU * 1.8) * 12.0, sin(gt * 17.0) * 3.0)
			side_add = sin(gt * TAU * 1.8) * 3.0
		"sip":
			var s := smoothstep(0.0, 0.6, fmod(gt, 3.2)) * (1.0 - smoothstep(1.6, 2.2, fmod(gt, 3.2)))
			l_la_add = Vector3(0, s * 0.35, -s * 0.05); r_la_add = Vector3(0, s * 0.35, -s * 0.05)
			head_add = Vector3(-s * 8.0, 0, 0)
		"hum":
			head_add = Vector3(0, 0, sin(gt * TAU * 0.55) * 7.0)
			side_add = sin(gt * TAU * 0.55) * 2.5
		"yawn":
			var s := smoothstep(0.0, 0.7, gt) * (1.0 - smoothstep(1.6, 2.2, gt))
			head_add = Vector3(-s * 10.0, 0, s * 4.0); lean_add = -s * 3.0
		"sneeze":
			var s := smoothstep(0.0, 0.08, gt) * (1.0 - smoothstep(0.2, 0.6, gt))
			head_add = Vector3(s * 22.0, 0, 0); lean_add = s * 8.0
		"sneeze_pre":
			var s := smoothstep(0.0, 0.9, gt)
			head_add = Vector3(-s * 12.0, 0, 0); lean_add = -s * 4.0
		"flail":
			l_ua_add = Vector3(sin(gt * 9.0) * 0.3, sin(gt * 7.0) * 0.25, 0)
			r_ua_add = Vector3(sin(gt * 8.0 + 1.0) * 0.3, sin(gt * 6.5 + 2.0) * 0.25, 0)
		"stretch":
			var s := sin(gt * TAU * 0.4) * 0.5 + 0.5
			lean_add = -4.0 * s; side_add = sin(gt * TAU * 0.4) * 5.0
		"sleep":
			var nod := pow(maxf(0.0, sin(gt * TAU / 5.5)), 6.0)
			head_add = Vector3(nod * 9.0, 0, 0)
		"hold_head":
			head_add = Vector3(sin(gt * TAU * 0.4) * 2.0, sin(gt * TAU * 0.6) * 6.0, 0)
		"think":
			head_add = Vector3(sin(gt * 0.7) * 2.0, 0, sin(gt * 0.5) * 2.0)
		"pet":
			head_add = Vector3(0, 0, sin(gt * TAU * 0.6) * 4.0)
		# ---- 22.12 emotes
		"paw":    # nya~: paws wiggle in turn
			var w := sin(gt * TAU * 2.0)
			l_hand_add = Vector3(maxf(w, 0.0) * 28.0, 0, 0); r_hand_add = Vector3(maxf(-w, 0.0) * 28.0, 0, 0)
			l_la_add = Vector3(0, maxf(w, 0.0) * 0.12, 0); r_la_add = Vector3(0, maxf(-w, 0.0) * 0.12, 0)
			head_add = Vector3(0, 0, w * 6.0)
		"knock":  # tehe: knocks her own head twice
			var k := maxf(sin(gt * TAU * 2.6), 0.0) * (1.0 - smoothstep(0.7, 1.0, gt))
			r_la_add = Vector3(0, k * 0.25, 0); head_add = Vector3(k * 5.0, 0, 0)
		"menace":
			lean_add = sin(gt * TAU * 0.35) * 1.5; side_add = sin(gt * TAU * 0.5) * 1.0
		"charge": # energy gathering: trembles harder and harder
			var a := minf(gt / 1.6, 1.0)
			head_add = Vector3(sin(gt * 43.0) * a, sin(gt * 37.0) * a * 1.5, 0); side_add = sin(gt * 29.0) * a
		"push":
			var s := 1.0 - smoothstep(0.0, 0.25, gt)
			lean_add = -s * 6.0; head_add = Vector3(sin(gt * 51.0) * 1.2, 0, 0)
		"run":
			var r := sin(leg_phase)
			head_add = Vector3(0, 0, r * 2.0); side_add = r * 1.5
		"heart":
			head_add = Vector3(0, 0, sin(gt * TAU * 0.5) * 6.0); side_add = sin(gt * TAU * 0.5) * 2.0
		# ---- 23.12 reacting to what you do
		"dance":  # bounce on every beat, fists pump in turn, hips and head sway every two beats
			var dn := pow(1.0 - ph, 2.0)                       # sharp dip on the beat, eases back up
			var two := sin(PI * fmod(beat_pos, 2.0))            # -1..1 over two beats
			bounce_y = -dn * 0.018 * (1.0 - seated_cur * 0.7)
			knee_add = dn * 9.0 * (1.0 - seated_cur)
			var pump := sin(PI * ph)
			if odd: r_la_add = Vector3(0, pump * 0.45, 0); r_ua_add = Vector3(0, pump * 0.18, 0)
			else: l_la_add = Vector3(0, pump * 0.45, 0); l_ua_add = Vector3(0, pump * 0.18, 0)
			head_add = Vector3(dn * 7.0 - 2.0, two * 6.0, two * 7.0)
			side_add = two * 4.0; hip_r_add = -two * 5.0 * (1.0 - seated_cur)
		"groove": # eyes closed, nodding along, slow sway every two beats
			var dn := pow(1.0 - ph, 3.0)
			var two := sin(PI * fmod(beat_pos, 2.0))
			head_add = Vector3(dn * 8.0, 0, two * 6.0)
			side_add = two * 2.5; bounce_y = -dn * 0.006 * (1.0 - seated_cur)
			l_hand_add = Vector3(dn * 12.0, 0, 0)              # tapping her leg
		"munch":  # popcorn: right hand bucket -> mouth now and then, chewing nod
			var cyc := fmod(gt, 4.6)
			var s := smoothstep(0.3, 0.9, cyc) * (1.0 - smoothstep(1.5, 2.1, cyc))
			r_la_add = Vector3(-0.25, 0.6, -0.4) * s; r_ua_add = Vector3(0, 0.12, 0.05) * s
			head_add = Vector3(-s * 4.0 + sin(gt * 9.0) * 0.8 * smoothstep(1.4, 1.8, cyc) * (1.0 - smoothstep(2.6, 3.2, cyc)), 0, 0)
		"spy":    # hand over her eyes, craning toward a window
			var s := sin(gt * TAU * 0.45)
			head_add = Vector3(0, s * 4.0, s * 2.0); lean_add = 1.5 + s * 1.0
	if beat > 0.01 and g != "dance" and g != "groove":     # music on: nod along whatever she's doing
		head_add.x += pow(1.0 - ph, 3.0) * 5.0 * beat
		head_add.z += sin(PI * fmod(beat_pos, 2.0)) * 2.5 * beat
	var shake: float = c.shake
	if shake > 0.01:
		head_add += Vector3(sin(t * 41.0), sin(t * 37.0), 0) * shake * 1.5
	# -------- spine & head
	var breath: float = c.breath
	var swy: float = c.sway
	var turn := seat_turn_cur * seated_cur * seated_cur
	var hands := smoothstep(0.0, 1.0, seat_hands_cur)
	c.hip_y *= 1.0 - seated_cur; c.twist *= 1.0 - seated_cur          # the pose's own body turn would fight the edge turn
	var lean: float = c.lean + br * 0.6 * breath + lean_add - 4.0 * hands
	var wgt: float = weight_cur * (1.0 - seated_cur)
	var side: float = c.side + sw * 1.1 * swy + side_add - wgt * 3.0
	var tw: float = c.twist + sin(t * TAU / 9.0) * 1.2 * swy - turn * 0.65     # chest turns most of the way back
	var lw: float = c.look_w
	var head_p: float = c.head_p - br * 0.6 * breath + head_add.x - look_cur.y * 9.0 * lw
	var head_y: float = c.head_y + head_add.y + look_cur.x * 16.0 * lw - turn * 0.35   # face stays on you
	var head_r: float = c.head_r + head_add.z - sw * 1.6 * swy - look_cur.x * 3.0 * lw + wgt * 3.0
	var Q := {}
	# hips: weight shift / sway
	var hip_rot := _q_euler_deg(0, c.hip_y + turn + sw * 1.2 * swy + wgt * 4.0, c.hip_x - sw * 1.4 * swy + wgt * HIP_ROLL + hip_r_add)
	_set_rot("hips", hip_rot, Quaternion.IDENTITY, Q)
	var hips_pos_off := Vector3(sw * 0.006 * swy + wgt * 0.016, -absf(wgt) * 0.005 - absf(c.knee) * 0.0011 - br * 0.0015 * breath + c.bob * sin(t * TAU * 2.0) * 0.01 + hop_y + bounce_y, 0)
	if idx.has("hips"):
		skel.set_bone_pose_position(idx.hips, skel.get_bone_rest(idx.hips).origin + hips_pos_off)
	_set_rot("spine", _q_euler_deg(lean * 0.35, tw * 0.3, side * 0.35), Q.get("hips", Quaternion.IDENTITY), Q)
	_set_rot("chest", _q_euler_deg(lean * 0.35 - br * 1.2 * breath, tw * 0.35, side * 0.35), Q.get("spine", Quaternion.IDENTITY), Q)
	_set_rot("uchest", _q_euler_deg(lean * 0.3 - br * 1.0 * breath, tw * 0.35, side * 0.3), Q.get("chest", Quaternion.IDENTITY), Q)
	var chest_q: Quaternion = Q.get("uchest", Q.get("chest", Quaternion.IDENTITY))
	_set_rot("neck", _q_euler_deg(head_p * 0.35, head_y * 0.35, head_r * 0.35), chest_q, Q)
	_set_rot("head", _q_euler_deg(head_p * 0.65, head_y * 0.65, head_r * 0.65), Q.get("neck", chest_q), Q)
	# -------- shoulders + arms (aimed)
	for s in ["l", "r"]:
		var sign := 1.0 if s == "l" else -1.0
		var shq := _q_euler_deg(0, 0, sign * (c[s + "_sh"] + br * 0.8 * breath))
		_set_rot(s + "_sh", shq, chest_q, Q)
		var parent_q: Quaternion = Q.get(s + "_sh", chest_q)
		var ua_dir: Vector3 = (c[s + "_ua"] as Vector3) + (l_ua_add if s == "l" else r_ua_add)
		var la_dir: Vector3 = (c[s + "_la"] as Vector3) + (l_la_add if s == "l" else r_la_add)
		if hands > 0.0:                               # palms on the edge beside her hips
			ua_dir = ua_dir.lerp(Vector3(PLANT_UA.x * sign, PLANT_UA.y, PLANT_UA.z), hands)
			la_dir = la_dir.lerp(Vector3(PLANT_LA.x * sign, PLANT_LA.y, PLANT_LA.z), hands)
		ua_dir.x += sign * br * 0.01 * breath
		_aim(s + "_ua", s + "_la", chest_q * ua_dir, parent_q, 0.0, Q)
		_aim(s + "_la", s + "_hand", chest_q * la_dir, Q[s + "_ua"], c[s + "_tw"], Q)
		var hv: Vector3 = (c[s + "_hand"] as Vector3) + (l_hand_add if s == "l" else r_hand_add)
		if hands > 0.0: hv = hv.lerp(PLANT_HAND, hands)
		_set_rot(s + "_hand", _q_euler_deg(hv.x, hv.y * sign, hv.z * sign), Q[s + "_la"], Q)
		_fingers(s, lerpf(c[s + "_curl"], 0.15, hands), c[s + "_thumb"], Q.get(s + "_hand", Quaternion.IDENTITY), c[s + "_ix"], c[s + "_md"])
	# -------- legs
	var hip_q: Quaternion = Q.get("hips", Quaternion.IDENTITY)
	for s in ["l", "r"]:
		var sign := 1.0 if s == "l" else -1.0
		var swing: float = c.legs_swing * sin(leg_phase + (0.0 if s == "l" else PI)) * 22.0
		var knee: float = c.knee + knee_add + maxf(0.0, -swing) * 0.8
		var st: float = c.stance - wgt * HIP_ROLL * sign     # z = sign*st: same counter-roll on both legs keeps them vertical
		var free: bool = (wgt > 0.0 and s == "r") or (wgt < 0.0 and s == "l")
		if free: knee += absf(wgt) * 17.0; st += sign * absf(wgt) * 2.5
		var sit: float = maxf(c.sit, seated_cur) * 84.0
		var dangle: float = maxf(c.dangle, seated_cur) * sin(t * TAU * 0.8 + (0.0 if s == "l" else PI * 0.75)) * 13.0
		if sit > 1.0: knee *= 0.3; swing *= 0.4; st = st * 0.4 + 3.0 * (1.0 - seated_cur * 0.8)    # on an edge: knees together
		_set_rot(s + "_ul", _q_euler_deg(-knee * 0.5 + swing - sit, -c.toe_in * sign, sign * st), hip_q, Q)
		var near: bool = (s == "l") == (seat_turn_cur > 0.0)            # one shin tucked back, one forward: not two parallel sticks
		var shin := lerpf(0.88, 0.92 if near else 0.66, seated_cur)
		_set_rot(s + "_ll", _q_euler_deg(knee + sit * shin + dangle, 0, 0), Q[s + "_ul"], Q)
		_set_rot(s + "_foot", _q_euler_deg(-knee * 0.5 + absf(swing) * 0.3 * c.legs_swing, 0, -sign * st), Q[s + "_ll"], Q)
	# -------- eyes
	for e in ["l_eye", "r_eye"]:
		if idx.has(e):
			skel.set_bone_pose_rotation(idx[e], skel.get_bone_rest(idx[e]).basis.get_rotation_quaternion() *
				_q_euler_deg(-clampf(look_cur.y, -1, 1) * 8.0, clampf(look_cur.x, -1, 1) * 11.0, 0))

# Q[key] = absolute model-space rotation (relative to T-pose rest) of that bone
func _set_rot(key: String, local_q: Quaternion, parent_abs: Quaternion, Q: Dictionary) -> void:
	if not idx.has(key): Q[key] = parent_abs; return
	var abs_q := parent_abs * local_q
	Q[key] = abs_q
	_write(idx[key], abs_q)

func _aim(key: String, child_key: String, dir: Vector3, parent_abs: Quaternion, twist_deg: float, Q: Dictionary) -> void:
	if not idx.has(key) or not idx.has(child_key): Q[key] = parent_abs; return
	var i: int = idx[key]
	var rest_dir: Vector3 = (rest_g[idx[child_key]].origin - rest_g[i].origin).normalized()
	var from := (parent_abs * rest_dir).normalized()
	var to := dir.normalized()
	var arc := _arc(from, to)
	var abs_q := arc * parent_abs
	if absf(twist_deg) > 0.01:
		abs_q = Quaternion(to, deg_to_rad(twist_deg)) * abs_q
	Q[key] = abs_q
	_write(i, abs_q)

func _arc(a: Vector3, b: Vector3) -> Quaternion:
	var d := a.dot(b)
	if d > 0.99999: return Quaternion.IDENTITY
	if d < -0.99999:
		var ax := a.cross(Vector3.RIGHT)
		if ax.length() < 1e-3: ax = a.cross(Vector3.UP)
		return Quaternion(ax.normalized(), PI)
	return Quaternion(a.cross(b).normalized(), acos(clampf(d, -1.0, 1.0)))

# convert absolute model-space delta rotation to the bone's local pose rotation
func _write(i: int, abs_q: Quaternion) -> void:
	var p := skel.get_bone_parent(i)
	var g_rest: Quaternion = rest_g[i].basis.get_rotation_quaternion()
	var g_new := abs_q * g_rest
	var parent_g: Quaternion = Quaternion.IDENTITY
	if p >= 0:
		parent_g = _posed_global(p)
	skel.set_bone_pose_rotation(i, (parent_g.inverse() * g_new).normalized())
	_pg_cache[i] = g_new

var _pg_cache := {}
func _posed_global(i: int) -> Quaternion:
	# global rotation of bone i using current pose rotations (walk up the chain)
	if _pg_cache.has(i): return _pg_cache[i]
	var q := skel.get_bone_pose_rotation(i)
	var p := skel.get_bone_parent(i)
	if p >= 0: q = _posed_global(p) * q
	return q

func _fingers(s: String, curl: float, thumb: float, hand_abs: Quaternion, ix := 0.0, md := 0.0) -> void:
	var side := "L" if s == "l" else "R"
	var sign := 1.0 if s == "l" else -1.0
	var chains: Array = finger_bones[side]
	for fi in chains.size():
		var chain: Array = chains[fi]
		var parent_abs := hand_abs
		for j in chain.size():
			var bi: int = chain[j]
			var q: Quaternion
			if fi == 0:   # thumb: curls across the palm
				var a := thumb * (22.0 if j == 0 else 30.0)
				q = _q_euler_deg(0, sign * a * 0.6, -sign * a * 0.5)
			else:
				var fc := curl * (1.0 - ix) if fi == 1 else (curl * (1.0 - md) if fi == 2 else curl)
				var spread := (fi - 2.5) * 2.5 * (1.0 - fc) + (-7.0 if fi == 1 else (7.0 if fi == 2 else 0.0)) * minf(ix, md)
				var a := fc * (48.0 + fi * 4.0) * (0.75 if j == 0 else 1.0)
				q = _q_euler_deg(0, sign * spread if j == 0 else 0.0, -sign * a)
			var abs_q := parent_abs * q
			_write(bi, abs_q)
			parent_abs = abs_q

# screen helpers
func bone_world(key: String) -> Vector3:
	if not idx.has(key): return global_position
	return skel.global_transform * skel.get_bone_global_pose(idx[key]).origin

func head_top_world() -> Vector3:
	return bone_world("head") + Vector3(0, 0.16, 0)

# ---------------------------------------------------------------- VRMC_node_constraint (aim / roll / rotation)
static func _axis(a: String) -> Vector3:
	match a:
		"PositiveX", "X": return Vector3.RIGHT
		"NegativeX": return Vector3.LEFT
		"PositiveY", "Y": return Vector3.UP
		"NegativeY": return Vector3.DOWN
		"PositiveZ", "Z": return Vector3.BACK
		"NegativeZ": return Vector3.FORWARD
	return Vector3.RIGHT

func _rest_q(i: int) -> Quaternion: return skel.get_bone_rest(i).basis.get_rotation_quaternion()

func apply_constraints() -> void:
	for c in constraints:
		var d: int = c.d; var s: int = c.s
		var w: float = c.w
		var dst_rest := _rest_q(d)
		var target: Quaternion
		match c.type:
			"aim":
				var p := skel.get_bone_parent(d)
				var parent_g := skel.get_bone_global_pose(p) if p >= 0 else Transform3D.IDENTITY
				var dst_pos := parent_g * skel.get_bone_rest(d).origin
				var src_pos := skel.get_bone_global_pose(s).origin
				var from_v: Vector3 = (parent_g.basis.get_rotation_quaternion() * dst_rest) * c.axis
				var to_v := src_pos - dst_pos
				if to_v.length() < 1e-5: continue
				var ft := _arc(from_v.normalized(), to_v.normalized())
				var pq := parent_g.basis.get_rotation_quaternion()
				target = pq.inverse() * ft * pq * dst_rest
			"roll":
				var src_rest := _rest_q(s)
				var delta := src_rest.inverse() * skel.get_bone_pose_rotation(s)
				var in_parent := src_rest * delta * src_rest.inverse()
				var in_dst := dst_rest.inverse() * in_parent * dst_rest
				var to_v: Vector3 = in_dst * c.axis
				var ft := _arc(c.axis, to_v.normalized())
				target = dst_rest * ft.inverse() * in_dst
			_:
				var src_rest := _rest_q(s)
				var delta := src_rest.inverse() * skel.get_bone_pose_rotation(s)
				target = dst_rest * delta
		skel.set_bone_pose_rotation(d, dst_rest.slerp(target.normalized(), w))
