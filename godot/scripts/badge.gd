# Status badge under/next to Iskra: what Claude is doing right now, readable even with speech bubbles off.
#   working: clock + project + mm:ss of the current turn   waiting: pulsing "!" + project   done: check + project + took mm:ss
#   focus mode: target + remaining mm:ss.  "+N" = more Claude sessions active.  Drawn in BASE units in the screen viewport.
class_name Badge
extends Node2D

const INK := Color("3b2a2e")
const CARD := Color("fffaf3")
var accent := Color("d97757")
var app
var kind := ""          # "", work, wait, done, err, focus
var label := ""
var timer := ""
var extra := 0
var alpha := 0.0
var t := 0.0
var last_rect := Rect2()

func set_state(k: String, l: String, tm: String, more: int) -> void:
	kind = k; label = l; timer = tm; extra = more

func tick(dt: float) -> void:
	t += dt
	alpha = move_toward(alpha, 1.0 if kind != "" else 0.0, dt * 4.0)
	queue_redraw()

func _draw() -> void:
	last_rect = Rect2()
	if alpha <= 0.01 or kind == "": return
	var f: Font = app.font
	var fs := 11
	var name_part := label.left(22)
	var suffix := ""
	if timer != "": suffix += "  " + timer
	if extra > 0: suffix += "  +%d" % extra
	var limit := 135.0 if app.props.compact else 228.0
	while name_part.length() > 5 and f.get_string_size(name_part + suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > limit:
		name_part = name_part.left(-1)
	var txt := name_part + suffix
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := 20.0
	var w := tw + 30.0
	var feet: Vector2 = app.feet_screen()
	var c := Vector2(clampf(140.0 if app.props.compact else feet.x, w * 0.5 + 3, 280.0 - w * 0.5 - 3), minf(feet.y + 27.0, 420.0 - h * 0.5 - 2))
	var r := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	last_rect = r.grow(3.0)
	var a := alpha
	var col := accent
	if kind == "wait": col = Color("e0533d").lerp(Color("f39a52"), 0.5 + 0.5 * sin(t * 6.0))
	elif kind == "err": col = Color("c9483a")
	elif kind == "done": col = Color("4f9d69")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CARD, 0.94 * a); sb.border_color = Color(col, a)
	sb.set_border_width_all(2); sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0.2, 0.1, 0.1, 0.18 * a); sb.shadow_size = 3; sb.shadow_offset = Vector2(0, 2)
	draw_style_box(sb, r)
	# icon
	var ic := r.position + Vector2(12, h * 0.5)
	match kind:
		"work":
			draw_arc(ic, 5.5, 0, TAU, 20, Color(col, a), 1.6, true)
			var ang := t * 2.0
			draw_line(ic, ic + Vector2(cos(ang), sin(ang)) * 4.0, Color(col, a), 1.6, true)
			draw_line(ic, ic + Vector2(0, -3.2), Color(col, a), 1.6, true)
		"wait", "err":
			draw_circle(ic, 6.0, Color(col, a), true, -1.0, true)
			draw_line(ic + Vector2(0, -3.4), ic + Vector2(0, 0.8), Color(CARD, a), 1.8, true)
			draw_circle(ic + Vector2(0, 3.0), 1.0, Color(CARD, a), true, -1.0, true)
		"done":
			draw_circle(ic, 6.0, Color(col, a), true, -1.0, true)
			draw_polyline(PackedVector2Array([ic + Vector2(-3, 0), ic + Vector2(-0.8, 2.4), ic + Vector2(3.2, -2.4)]), Color(CARD, a), 1.8, true)
		"focus":
			draw_arc(ic, 5.5, 0, TAU, 20, Color(col, a), 1.6, true)
			draw_arc(ic, 2.6, 0, TAU, 14, Color(col, a), 1.6, true)
			draw_circle(ic, 0.9, Color(col, a), true, -1.0, true)
	draw_string(f, Vector2(r.position.x + 22, c.y + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, a))
