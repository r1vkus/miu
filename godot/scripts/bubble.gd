# Speech bubble: rounded cream card with terracotta border, soft shadow and a tail pointing at her head.
# Text types in letter by letter (drives lip-sync), stays a few seconds, then fades and shrinks away.
class_name Bubble
extends Node2D

const INK := Color("3b2a2e")
const CARD := Color("fffaf3")
var BORDER := Color("d97757")      # accent (follows the Claude model in use)

var app
var text := ""
var shown := 0.0          # chars typed
var age := 0.0
var hold := 0.0
var prio := 0
var active := false
var alpha := 0.0
var pop := 0.0
var pop_v := 0.0
var lines: PackedStringArray = []
var ui := 1.0
var max_w := 200.0
var font_size := 13
var last_char := -1
var cps := 26.0          # typing speed (chars/s); follows the voice when she reads the line aloud
var typed_at := 0.0

func show_text(t: String, p: int) -> void:
	if not visible: return
	text = t; prio = p; shown = 0.0; age = 0.0; active = true; last_char = -1
	hold = 2.6 + t.length() * 0.055
	pop = 0.0; pop_v = 0.0
	cps = 26.0; typed_at = 0.0
	_wrap()
	app.speak(t)

# the voice for this line starts now and lasts dur seconds
func follow_speech(dur: float) -> void:
	cps = clampf((text.length() - shown) / maxf(0.2, dur * 0.94), 7.0, 45.0)
	var left := text.length() - shown
	hold = maxf(hold, 1.8 + (maxf(0.0, dur - left / cps) if left > 0.0 else age - typed_at + dur))     # never fade mid-sentence

var last_rect := Rect2()    # where the card was drawn (BASE units) - main.gd keeps it visible/clickable

func busy() -> bool: return active and alpha > 0.05

func _wrap() -> void:
	var f: Font = app.font
	var fs := int(font_size * ui)
	lines = PackedStringArray()
	var words := text.split(" ")
	var line := ""
	for w in words:
		var tryl := w if line == "" else line + " " + w
		if f.get_string_size(tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w * ui and line != "":
			lines.append(line); line = w
		else: line = tryl
	if line != "": lines.append(line)

func tick(dt: float) -> void:
	if not active and alpha <= 0.001: return
	age += dt
	var total := text.length()
	if shown < total:
		shown = minf(total, shown + dt * cps); typed_at = age
		var ci := int(shown) - 1
		if ci != last_char and ci >= 0 and ci < total:
			last_char = ci
			app.face.say_char(text[ci])
	if active and shown >= total and age > typed_at + hold: active = false
	alpha = lerpf(alpha, 1.0 if active else 0.0, 1.0 - exp(-dt * (14.0 if active else 7.0)))
	var g := 1.0 if active else 0.85
	pop_v += ((g - pop) * 380.0 - pop_v * 20.0) * dt
	pop += pop_v * dt
	queue_redraw()

func _draw() -> void:
	if alpha <= 0.01 or lines.is_empty(): return
	var f: Font = app.font
	var fs := int(font_size * ui)
	var lh := fs * 1.25
	var w := 0.0
	for l in lines: w = maxf(w, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var pad := Vector2(11, 7) * ui
	var size := Vector2(w, lh * lines.size()) + pad * 2.0
	var head: Vector2 = app.head_top_screen()
	var vp: Vector2 = app.screen_size()
	var center := Vector2(head.x, head.y - 22.0 * ui - size.y * 0.5)
	center.x = clampf(center.x, size.x * 0.5 + 4, vp.x - size.x * 0.5 - 4)
	center.y = maxf(center.y, size.y * 0.5 + 4)
	var sc := maxf(pop, 0.01)
	draw_set_transform(center, 0.0, Vector2(sc, sc))
	var r := Rect2(-size * 0.5, size)
	last_rect = Rect2(center - size * 0.5 * sc, size * sc).grow(4.0)
	var a := alpha
	# shadow
	_round(r.grow(1.0 * ui).grow_individual(0, 0, 0, 0).abs(), 12.0 * ui, Color(0.23, 0.12, 0.1, 0.16 * a), Vector2(0, 3) * ui)
	# tail
	var tail_x := clampf(head.x - center.x, -size.x * 0.5 + 16 * ui, size.x * 0.5 - 16 * ui)
	var tip := Vector2(clampf((head.x - center.x) * 0.6, -size.x * 0.5 + 8 * ui, size.x * 0.5 - 8 * ui), size.y * 0.5 + 10.0 * ui)
	var tri := PackedVector2Array([Vector2(tail_x - 7 * ui, size.y * 0.5 - 2 * ui), tip, Vector2(tail_x + 6 * ui, size.y * 0.5 - 2 * ui)])
	draw_colored_polygon(tri, Color(BORDER, a))
	# card
	_round(r, 12.0 * ui, Color(BORDER, a))
	_round(r.grow(-1.8 * ui), 10.5 * ui, Color(CARD, a))
	var tri2 := PackedVector2Array([Vector2(tail_x - 4.6 * ui, size.y * 0.5 - 3 * ui), tip + Vector2(0, -3.2 * ui), Vector2(tail_x + 3.8 * ui, size.y * 0.5 - 3 * ui)])
	draw_colored_polygon(tri2, Color(CARD, a))
	# text (typed)
	var left := int(shown)
	var y := -size.y * 0.5 + pad.y + fs * 0.98
	for l in lines:
		var part := l.substr(0, max(left, 0))
		left -= l.length() + 1
		var lw := f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(-lw * 0.5, y), part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, a))
		y += lh
	draw_set_transform(Vector2.ZERO)

func _round(r: Rect2, rad: float, c: Color, off := Vector2.ZERO) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(rad))
	sb.corner_detail = 8
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(r.position + off, r.size))
