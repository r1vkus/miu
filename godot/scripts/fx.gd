# 2D anime effects drawn over the 3D character, anchored to projected head/cheek/hand points.
# Hand-drawn style: warm dark outline, soft fills, eased pop-in, gentle float. Everything vector, crisp at any scale.
class_name Fx
extends Node2D

const INK := Color("3b2a2e")
const TERRA := Color("d97757")
const CREAM := Color("fff6ea")
const GOLD := Color("ffc95c")
const PINK := Color("ff8fa8")
const SKY := Color("8fd3ff")

var app
var parts: Array = []        # {k, p, v, age, life, s, r, c, seed}
var blush_left := 0.0
var blush_amt := 0.0
const BASE_BLUSH := 0.16     # always a little rosy, like the reference art; hatch lines only when really blushing
var glow := 0.0              # pulsing aura when waiting
var stress_left := 0.0
var rng := RandomNumberGenerator.new()
var ui := 1.0                # ui scale

func _ready() -> void:
	rng.randomize()

func _head() -> Vector2: return app.head_screen()
func _top() -> Vector2: return app.head_top_screen()

func _add(k: String, p: Vector2, v: Vector2, life: float, s := 1.0, c := Color.WHITE, r := 0.0) -> void:
	if parts.size() > 120: parts.pop_front()
	parts.append({"k": k, "p": p, "v": v, "age": 0.0, "life": life, "s": s, "r": r, "c": c, "seed": rng.randf() * 100.0})

func sparkles(n: int, tint := Color(0, 0, 0, 0)) -> void:
	var h := _head()
	for i in n:
		var a := rng.randf() * TAU
		var d := rng.randf_range(30, 70) * ui
		var c: Color = [GOLD, CREAM, TERRA, Color("ffe08a")][rng.randi() % 4]
		if tint.a > 0.0: c = [tint, tint.lightened(0.35), tint.lightened(0.6), CREAM][rng.randi() % 4]
		_add("spark", h + Vector2(cos(a), sin(a) * 0.8) * d, Vector2(cos(a), sin(a)) * rng.randf_range(10, 30) * ui + Vector2(0, -12 * ui), rng.randf_range(0.7, 1.2), rng.randf_range(0.6, 1.2), c, rng.randf() * TAU)

func confetti(n: int) -> void:
	var top := _top()
	for i in n:
		var c: Color = [TERRA, GOLD, SKY, PINK, CREAM, Color("9be3b0")][rng.randi() % 6]
		_add("conf", top + Vector2(rng.randf_range(-20, 20), 0) * ui, Vector2(rng.randf_range(-110, 110), rng.randf_range(-190, -90)) * ui, rng.randf_range(1.2, 1.9), rng.randf_range(0.7, 1.1), c, rng.randf() * TAU)

func sweat(big: bool) -> void:
	var h := _head()
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	_add("sweat", h + Vector2(side * 34, -26) * ui, Vector2(side * 4, 18) * ui, 1.3, 1.35 if big else 1.0, SKY)

func stress(dur: float) -> void:
	stress_left = dur

func bang() -> void:
	_add("bang", _top() + Vector2(26, -8) * ui, Vector2.ZERO, 1.2, 1.0, TERRA)

func question() -> void:
	_add("quest", _top() + Vector2(28, -6) * ui, Vector2.ZERO, 1.4, 1.0, SKY)

func anger() -> void:
	_add("anger", _top() + Vector2(-30, 8) * ui, Vector2.ZERO, 1.6, 1.0, Color("ff5a5a"))

func dots() -> void:
	_add("dots", _top() + Vector2(30, -4) * ui, Vector2.ZERO, 1.6, 1.0, CREAM)

func zzz() -> void:
	_add("zzz", _top() + Vector2(24, 4) * ui, Vector2(16, -22) * ui, 2.4, rng.randf_range(0.8, 1.15), Color("b9c7ff"))

func note() -> void:
	var side := 1.0 if rng.randf() < 0.6 else -1.0
	_add("note", _head() + Vector2(side * 40, -20) * ui, Vector2(side * 12, -26) * ui, 1.8, rng.randf_range(0.85, 1.1), [TERRA, PINK, SKY][rng.randi() % 3])

func heart(n: int) -> void:
	for i in n:
		_add("heart", _head() + Vector2(rng.randf_range(-40, 40), -30) * ui, Vector2(rng.randf_range(-10, 10), -30) * ui, 1.6, rng.randf_range(0.8, 1.1), PINK)

# 22.12 emotes
func menace(dur: float) -> void:     # floating "ゴ" marks, dramatic pose
	var h := _head()
	for i in 5:
		_add("menace", h + Vector2(rng.randf_range(-70, 70), rng.randf_range(-30, 50)) * ui, Vector2(0, -12) * ui, dur - i * 0.15, rng.randf_range(0.8, 1.2), Color("9b6bff"))
		parts[-1].age = -i * 0.35

func orb(dur: float) -> void:        # energy ball growing between her hands
	_add("orb", app.hands_mid(), Vector2.ZERO, dur, 1.0, Color("8fd8ff"))

func blast() -> void:                # ...released forward
	var p: Vector2 = app.hands_mid()
	_add("blast", p, Vector2.ZERO, 0.7, 1.0, Color("8fd8ff"))
	for i in 10:
		var a := rng.randf() * TAU
		_add("spark", p, Vector2(cos(a), sin(a)) * rng.randf_range(60, 160) * ui, 0.7, 0.8, Color("bfeaff"), a)

func check() -> void:
	_add("check", _top() + Vector2(0, -14) * ui, Vector2(0, -8) * ui, 1.8, 1.0, Color("5fcf8a"))

func poof() -> void:
	var h := _head() + Vector2(0, 14) * ui
	for i in 7:
		var a := rng.randf() * TAU
		_add("puff", h, Vector2(cos(a), sin(a) * 0.6) * rng.randf_range(30, 60) * ui, 0.7, rng.randf_range(0.7, 1.1), CREAM)

func steam() -> void:
	var p: Vector2 = app.mug_screen()
	if p == Vector2.ZERO: return
	_add("steam", p + Vector2(rng.randf_range(-4, 4), -6) * ui, Vector2(rng.randf_range(-3, 3), -16) * ui, 1.6, rng.randf_range(0.8, 1.1), CREAM)

func blush(dur: float) -> void:
	blush_left = maxf(blush_left, dur)

func clear_kind(k: String) -> void:
	parts = parts.filter(func(p): return p.k != k)

func tick(dt: float) -> void:
	for p in parts:
		p.age += dt
		var g := 0.0
		match p.k:
			"conf": g = 260.0 * ui; p.v *= 1.0 - dt * 0.8
			"sweat": g = 40.0 * ui
			"spark", "puff": p.v *= 1.0 - dt * 2.5
			"orb": p.p = app.hands_mid()
		p.v.y += g * dt
		p.p += p.v * dt
		p.r += dt * (6.0 if p.k == "conf" else 1.2)
	parts = parts.filter(func(p): return p.age < p.life)
	blush_left -= dt
	blush_amt = lerpf(blush_amt, 1.0 if blush_left > 0.0 else BASE_BLUSH, 1.0 - exp(-dt * 8.0))
	stress_left -= dt
	queue_redraw()

func _ease_pop(a: float) -> float:
	# 0..1 -> overshoot pop
	var x := clampf(a, 0.0, 1.0)
	return 1.0 + 2.2 * pow(x - 1.0, 3.0) + 1.2 * pow(x - 1.0, 2.0)

func _alpha(p) -> float:
	var t: float = p.age / p.life
	return clampf(t / 0.12, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, t))

func _draw() -> void:
	# blush (cheek ellipses + anime hatch lines)
	if blush_amt > 0.02:
		for cp in app.cheeks_screen():
			# reference style: barely-there flush + short thin hatch strokes (always a few, more when blushing)
			var c := Color(1.0, 0.5, 0.52, 0.28 * blush_amt)
			draw_set_transform(cp, 0.0, Vector2(1.0, 0.46))
			draw_circle(Vector2.ZERO, 5.3 * ui, c)
			draw_set_transform(Vector2.ZERO)
			var n := 3 if blush_amt < 0.5 else 4
			for i in n:
				var x := (i - (n - 1) * 0.5) * 1.55 * ui
				var la := clampf(0.24 + blush_amt * 0.5, 0.0, 0.95)
				draw_line(cp + Vector2(x + 0.5 * ui, -0.85 * ui), cp + Vector2(x - 0.25 * ui, 0.82 * ui), Color(0.78, 0.3, 0.32, la), 0.55 * ui, true)
	# stress scribble above head
	if stress_left > 0.0:
		var a := clampf(stress_left, 0.0, 1.0)
		var top := _top() + Vector2(-4, -18) * ui
		var pts := PackedVector2Array()
		var t := Time.get_ticks_msec() / 1000.0
		for i in 42:
			var u := float(i) / 41.0 * TAU * 3.0
			var rr := (9.0 + 3.0 * sin(u * 1.7 + t * 9.0)) * ui
			pts.append(top + Vector2(cos(u) * rr * 1.6 + (float(i) / 41.0 - 0.5) * 18.0 * ui, sin(u) * rr * 0.7))
		draw_polyline(pts, Color(INK, 0.8 * a), 1.6 * ui, true)
	for p in parts:
		var a := _alpha(p)
		var s: float = p.s * ui
		var pos: Vector2 = p.p
		var pop := _ease_pop(p.age / 0.25)
		match p.k:
			"spark":
				_star(pos, 9.0 * s * pop * (1.0 - p.age / p.life * 0.5), p.r, Color(p.c, a))
			"conf":
				draw_set_transform(pos, p.r, Vector2(1.0, absf(sin(p.r * 1.7)) * 0.8 + 0.2))
				draw_rect(Rect2(Vector2(-3.5, -2) * s, Vector2(7, 4) * s), Color(p.c, a))
				draw_set_transform(Vector2.ZERO)
			"sweat":
				_drop(pos, 9.0 * s * pop, Color(p.c, a))
			"bang":
				var w := 1.0 + 0.08 * sin(p.age * 18.0)
				_text_mark(pos, "!", 26.0 * s * pop * w, p.c, a)
			"quest":
				_text_mark(pos + Vector2(0, sin(p.age * 5.0) * 2.0 * ui), "?", 24.0 * s * pop, p.c, a)
			"anger":
				_anger(pos, 10.0 * s * pop * (1.0 + 0.12 * sin(p.age * 14.0)), Color(p.c, a))
			"dots":
				for i in 3:
					var on := clampf((p.age * 3.0 - i) , 0.0, 1.0)
					draw_circle(pos + Vector2(i * 8.0 * ui, 0), 3.2 * ui * on, Color(INK, a * on))
					draw_circle(pos + Vector2(i * 8.0 * ui, 0), 2.2 * ui * on, Color(CREAM, a * on))
			"zzz":
				_text_mark(pos, "z", 15.0 * s * (0.6 + p.age / p.life * 0.6), p.c, a)
			"note":
				_note(pos + Vector2(sin(p.age * 4.0 + p.seed) * 5.0 * ui, 0), 9.0 * s * pop, Color(p.c, a))
			"heart":
				_heart(pos + Vector2(sin(p.age * 3.5 + p.seed) * 4.0 * ui, 0), 8.0 * s * pop, Color(p.c, a))
			"check":
				_check(pos, 15.0 * s * pop, p.c, a)
			"puff":
				draw_circle(pos, 7.0 * s * (0.6 + p.age / p.life), Color(p.c, a * 0.8))
			"menace":
				if p.age > 0.0:
					var j := Vector2(sin(p.age * 31.0 + p.seed), cos(p.age * 27.0 + p.seed)) * 1.2 * ui
					_text_mark(pos + j, "ゴ", 22.0 * s * pop, p.c, a)
			"orb":
				var g: float = clampf(p.age / p.life, 0.0, 1.0)
				var rr := (4.0 + 11.0 * g) * ui * (1.0 + 0.08 * sin(p.age * 30.0))
				draw_circle(pos, rr * 1.9, Color(p.c, 0.18 * a))
				draw_circle(pos, rr * 1.3, Color(p.c, 0.45 * a))
				draw_circle(pos, rr, Color(1, 1, 1, 0.9 * a))
			"blast":
				var g2: float = p.age / p.life
				var rad := (14.0 + 150.0 * g2) * ui
				draw_circle(pos, rad * 0.6, Color(1, 1, 1, 0.5 * (1.0 - g2) * (1.0 - g2)))
				draw_arc(pos, rad, 0.0, TAU, 40, Color(p.c, 0.9 * (1.0 - g2)), (6.0 - 4.0 * g2) * ui, true)
			"steam":
				var w2 := sin(p.age * 3.0 + p.seed) * 4.0 * ui
				draw_arc(pos + Vector2(w2, 0), 4.5 * s, -PI * 0.5, PI * 0.6, 8, Color(1, 1, 1, a * 0.65), 1.6 * ui, true)

func _outline_poly(pts: PackedVector2Array, fill: Color, w := 1.6) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate(); closed.append(pts[0])
	draw_polyline(closed, Color(INK, fill.a * 0.85), w * ui, true)

func _star(c: Vector2, r: float, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := rot + i * TAU / 8.0
		var rr := r if i % 2 == 0 else r * 0.32
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, Color(1.0, 0.98, 0.9, col.a * 0.35))
	var inner := PackedVector2Array()
	for p in pts: inner.append(c + (p - c) * 0.8)
	draw_colored_polygon(inner, col)
	draw_circle(c, r * 0.2, Color(1, 1, 1, col.a))

func _drop(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := float(i) / 20.0 * TAU
		var y := sin(a); var x := cos(a)
		var k := 1.0 if y > 0.0 else 1.0 + y * 0.9
		pts.append(c + Vector2(x * r * 0.62 * maxf(k, 0.02), y * r * (1.0 if y > 0.0 else 1.6)))
	_outline_poly(pts, col, 1.4)
	draw_circle(c + Vector2(-r * 0.2, r * 0.15), r * 0.16, Color(1, 1, 1, col.a * 0.9))

func _heart(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 28:
		var t := float(i) / 28.0 * TAU
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts.append(c + Vector2(x, y) * r / 16.0)
	_outline_poly(pts, col, 1.3)
	draw_circle(c + Vector2(-r * 0.45, -r * 0.35), r * 0.18, Color(1, 1, 1, col.a * 0.85))

func _note(c: Vector2, r: float, col: Color) -> void:
	draw_set_transform(c, -0.35, Vector2(1.25, 0.9))
	draw_circle(Vector2.ZERO, r * 0.52, Color(INK, col.a))
	draw_circle(Vector2.ZERO, r * 0.4, col)
	draw_set_transform(Vector2.ZERO)
	draw_line(c + Vector2(r * 0.45, -r * 0.1), c + Vector2(r * 0.45, -r * 1.7), Color(INK, col.a), 1.8 * ui, true)
	draw_line(c + Vector2(r * 0.45, -r * 1.7), c + Vector2(r * 1.1, -r * 1.25), Color(INK, col.a), 1.8 * ui, true)

func _check(c: Vector2, r: float, col: Color, a: float) -> void:
	draw_circle(c, r, Color(INK, a))
	draw_circle(c, r - 1.6 * ui, Color(col, a))
	var pts := PackedVector2Array([c + Vector2(-r * 0.45, 0.0), c + Vector2(-r * 0.1, r * 0.35), c + Vector2(r * 0.5, -r * 0.35)])
	draw_polyline(pts, Color(1, 1, 1, a), 2.6 * ui, true)

func _anger(c: Vector2, r: float, col: Color) -> void:
	# anime "cross-popping vein"
	for i in 4:
		var a := i * PI * 0.5 + PI * 0.25
		var dir := Vector2(cos(a), sin(a))
		var side := Vector2(-dir.y, dir.x)
		var p0 := c + dir * r * 0.25
		var pts := PackedVector2Array([p0 + side * r * 0.32, p0 + dir * r * 0.95 + side * r * 0.12, p0 + dir * r * 0.95 - side * r * 0.12, p0 - side * r * 0.32])
		var q := pts.duplicate(); q.append(pts[0])
		draw_polyline(q, col, 2.2 * ui, true)

func _text_mark(c: Vector2, t: String, size: float, col: Color, a: float) -> void:
	var f: Font = app.font
	var fs := int(maxf(size, 4.0))
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := c + Vector2(-w * 0.5, fs * 0.35)
	draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(4 * ui), Color(INK, a))
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, a))
