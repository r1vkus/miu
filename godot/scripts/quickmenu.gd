# Quick menu: the small card you get on right-click (on her or on the tray icon). The most used actions plus a big
# "Otwórz panel" button; everything else lives in the panel. Own always-on-top window (not a transient popup - those
# ignore always_on_top on Windows and ended up behind her). It never takes the focus: a focus-taking window showed up on the
# taskbar as "Godot", pulled the cursor out of your text field and closed itself. The helper reports clicks elsewhere -> close.
class_name QuickMenu
extends Window

var app
var accent := Color("d97757")
var live: Array[Callable] = []
var tick_t := 0.0
var card: PanelContainer
var body: VBoxContainer
var sig := ""
var opened_at := 0.0
const W := 268
# look: T3 Code / Linear - near-black card, hairline borders, muted grey text, the accent only on what is switched on
const BG := Color("111114")
const LINE := Color(1, 1, 1, 0.075)
const HOVER := Color(1, 1, 1, 0.06)
const TXT := Color("ececf1")
const DIM := Color("8b8b96")
const FAINT := Color("5d5d68")
const DANGER := Color("ef6b5a")

# Before entering the tree: changing these on an existing native window makes Windows drop its "visible" style (the menu was
# created but never seen).
func _init() -> void:
	title = "Miu – menu"
	borderless = true; transparent = false; transparent_bg = false     # opaque: GL-compat subwindows show black instead of alpha; the helper rounds the corners natively
	unresizable = true; always_on_top = true; transient = false; unfocusable = true
	wrap_controls = true

func _ready() -> void:
	accent = app.ACCENT.get(app.eff_provider(), app.ACCENT.claude)
	theme = _theme()
	card = PanelContainer.new()
	var cs := _box(BG, 0)
	cs.anti_aliasing = false
	cs.content_margin_left = 6; cs.content_margin_right = 6; cs.content_margin_top = 6; cs.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", cs)
	add_child(card)
	_rebuild()
	close_requested.connect(_close)
	app.helper_udp.put_packet("menu1".to_utf8_buffer())
	if not is_embedded():
		var hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, get_window_id())
		var bc := BG.blend(Color(1, 1, 1, 0.12))
		var colorref := int(bc.r8) | (int(bc.g8) << 8) | (int(bc.b8) << 16)
		app.helper_udp.put_packet(("round:%d:%d" % [hwnd, colorref]).to_utf8_buffer())
	_place()

func _exit_tree() -> void:
	app.helper_udp.put_packet("menu0".to_utf8_buffer())

# a mouse button went down somewhere on the screen
func outside_press(at: Vector2i) -> void:
	if Time.get_ticks_msec() / 1000.0 - opened_at > 0.35 and not Rect2i(position, size).grow(-10).has_point(at): _close_now()

func _close() -> void:
	# a click that opened us can steal focus back in the first moment; ignore that
	if Time.get_ticks_msec() / 1000.0 - opened_at < 0.15: return
	if is_instance_valid(self): queue_free()

func _process(dt: float) -> void:
	tick_t -= dt
	if tick_t > 0.0: return
	tick_t = 0.5
	for c in live: c.call()
	if _sig() != sig: _rebuild()

# layout changes only when sessions or focus mode come and go
func _sig() -> String:
	return str(app.duet.lines().size()) + str(app.duet.paired) + app.eff_provider() + str(app.brain.focus_until > app.brain.now) + str(app.settings.gdzie)

# ---------------------------------------------------------------- look
func _box(c: Color, r := 8, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = c
	s.set_corner_radius_all(r); s.anti_aliasing = true
	s.content_margin_left = 8; s.content_margin_right = 8; s.content_margin_top = 5; s.content_margin_bottom = 5
	if bw > 0: s.border_color = border; s.set_border_width_all(bw)
	return s

func _font(w := 400) -> SystemFont:
	var f := SystemFont.new(); f.font_names = PackedStringArray(["Segoe UI Variable Text", "Segoe UI", "Arial"]); f.font_weight = w
	f.antialiasing = TextServer.FONT_ANTIALIASING_LCD; f.hinting = TextServer.HINTING_LIGHT
	return f

func _theme() -> Theme:
	var th := Theme.new()
	th.default_font = _font(); th.default_font_size = 13
	th.set_color("font_color", "Label", TXT)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]: th.set_color(k, "Button", TXT)
	th.set_stylebox("normal", "Button", _box(Color(0, 0, 0, 0), 7))
	th.set_stylebox("hover", "Button", _box(HOVER, 7))
	th.set_stylebox("pressed", "Button", _box(Color(1, 1, 1, 0.09), 7))
	th.set_stylebox("hover_pressed", "Button", _box(HOVER, 7))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	return th

func _label(t: String, sz := 13, col := TXT, w := 400) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", col)
	if w != 400: l.add_theme_font_override("font", _font(w))
	l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _sep() -> void:
	var c := ColorRect.new(); c.color = LINE; c.custom_minimum_size = Vector2(0, 1); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := MarginContainer.new(); m.add_theme_constant_override("margin_top", 3); m.add_theme_constant_override("margin_bottom", 3)
	m.add_theme_constant_override("margin_left", -6); m.add_theme_constant_override("margin_right", -6)
	m.add_child(c); body.add_child(m)

func _close_now() -> void: opened_at = -10.0; _close()

# one menu row: icon, label, and on the right a hint, a switch or nothing; keep = stay open after the click
func _item(t: String, ic: String, f: Callable, keep := false, col := TXT) -> Button:
	var b := Button.new(); b.text = t; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 30); b.clip_text = true; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if ic != "": Icons.put(b, ic, col if col != TXT else DIM, 15)
	b.add_theme_constant_override("h_separation", 9)
	if col != TXT:
		for k in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(k, col)
	b.pressed.connect(func():
		f.call()
		if keep: tick_t = 0.0
		else: _close_now())
	body.add_child(b); return b

func _hint(b: Button, t: String, col := FAINT) -> Label:
	var l := _label(t, 12, col); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); l.offset_right = -9; l.offset_left = 120
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l); return l

# row with an iOS-like switch on the right, bound to a setting (inv for "quiet": the row says "Dymki" = bubbles on)
func _switch_row(t: String, ic: String, key: String, inv := false) -> void:
	var getter := func() -> bool: return bool(app.settings.get(key, false)) != inv
	var b := _item(t, ic, func(): app.apply_set(key, getter.call() == inv), true)
	var sw := Switch.new(); sw.accent = accent; sw.on = getter.call(); sw.k = 1.0 if sw.on else 0.0
	sw.anchor_left = 1.0; sw.anchor_right = 1.0; sw.anchor_top = 0.5; sw.anchor_bottom = 0.5
	sw.offset_left = -39.0; sw.offset_right = -9.0; sw.offset_top = -8.5; sw.offset_bottom = 8.5
	b.add_child(sw)
	live.append(func(): sw.on = getter.call())

# small segmented control: two choices side by side, the chosen one lifted
func _segmented(t: String, ic: String, opts: Array, cur: Callable, pick: Callable) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 9); body.add_child(h)
	var m := MarginContainer.new(); m.add_theme_constant_override("margin_left", 8); m.add_theme_constant_override("margin_right", 4); h.add_child(m)
	var lh := HBoxContainer.new(); lh.add_theme_constant_override("separation", 9); m.add_child(lh)
	var icr := TextureRect.new(); icr.texture = Icons.tex(ic, 15); icr.modulate = DIM; icr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED; lh.add_child(icr)
	var tl := _label(t, 13); tl.clip_text = false; tl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING; lh.add_child(tl)
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(spacer)
	var seg := PanelContainer.new(); var sb := _box(Color(1, 1, 1, 0.045), 7, LINE, 1)
	sb.content_margin_left = 2; sb.content_margin_right = 2; sb.content_margin_top = 2; sb.content_margin_bottom = 2
	seg.add_theme_stylebox_override("panel", sb); h.add_child(seg)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 2); seg.add_child(row)
	for o in opts:
		var key: String = o[0]
		var b := Button.new(); b.text = o[1]; b.add_theme_font_size_override("font_size", 12); b.custom_minimum_size = Vector2(0, 22)
		var on := _box(Color(1, 1, 1, 0.11), 5); on.content_margin_top = 2; on.content_margin_bottom = 2; on.content_margin_left = 9; on.content_margin_right = 9
		var off := _box(Color(0, 0, 0, 0), 5); off.content_margin_top = 2; off.content_margin_bottom = 2; off.content_margin_left = 9; off.content_margin_right = 9
		b.pressed.connect(func(): pick.call(key); tick_t = 0.0)
		row.add_child(b)
		var upd := func():
			var sel: bool = cur.call() == key
			b.add_theme_stylebox_override("normal", on if sel else off); b.add_theme_stylebox_override("hover", on if sel else _box(HOVER, 5))
			for k in ["font_color", "font_hover_color"]: b.add_theme_color_override(k, TXT if sel else DIM)
		live.append(upd)

class Switch extends Control:
	var on := false
	var k := 0.0
	var accent := Color.WHITE
	func _init() -> void: custom_minimum_size = Vector2(30, 17); size = custom_minimum_size; mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(dt: float) -> void:
		var t := 1.0 if on else 0.0
		if absf(k - t) > 0.001: k = move_toward(k, t, dt * 7.0); queue_redraw()
	func _draw() -> void:
		var e := k * k * (3.0 - 2.0 * k)
		var track := Color(1, 1, 1, 0.13).lerp(accent, e)
		draw_style_box(_cap(track), Rect2(Vector2.ZERO, size))
		draw_circle(Vector2(8.5 + e * 13.0, 8.5), 6.5, Color(1, 1, 1, 0.92 + 0.08 * e), true, -1.0, true)
	func _cap(c: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new(); s.bg_color = c; s.set_corner_radius_all(9); s.anti_aliasing = true; return s

# ---------------------------------------------------------------- content
func _rebuild() -> void:
	sig = _sig(); live.clear()
	if body: body.queue_free()
	body = VBoxContainer.new(); body.add_theme_constant_override("separation", 1)
	body.custom_minimum_size = Vector2(W - 24, 0)
	card.add_child(body)
	var b = app.brain
	# header: avatar, name, what's going on
	var hm := MarginContainer.new(); hm.add_theme_constant_override("margin_left", 6); hm.add_theme_constant_override("margin_top", 4); hm.add_theme_constant_override("margin_bottom", 4); body.add_child(hm)
	var hh := HBoxContainer.new(); hh.add_theme_constant_override("separation", 10); hm.add_child(hh)
	var av := TextureRect.new(); av.texture = Icons.avatar(app.eff_provider()); av.custom_minimum_size = Vector2(34, 34); av.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; hh.add_child(av)
	if app.duet.paired:
		var mate := av.duplicate() as TextureRect
		mate.texture = Icons.avatar("codex"); hh.add_child(mate)
	var nv := VBoxContainer.new(); nv.add_theme_constant_override("separation", -1); nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hh.add_child(nv)
	nv.alignment = BoxContainer.ALIGNMENT_CENTER
	nv.add_child(_label("Miu + Mięta" if app.duet.paired else ("Mięta" if app.eff_provider() == "codex" else app.nick), 14, TXT, 600))
	var st := _label("", 12, DIM); nv.add_child(st)
	var dot := Panel.new(); dot.custom_minimum_size = Vector2(8, 8); dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER; hh.add_child(dot)
	var dsb := StyleBoxFlat.new(); dsb.set_corner_radius_all(4); dsb.anti_aliasing = true; dot.add_theme_stylebox_override("panel", dsb)
	var dm := Control.new(); dm.custom_minimum_size = Vector2(4, 0); hh.add_child(dm)
	live.append(func():
		var bs: Array = app.current_badge()
		st.text = ("%s %s" % [bs[1], bs[2]]) if bs[0] != "" else "wszystko spokojnie"
		st.add_theme_color_override("font_color", accent.lightened(0.25) if bs[0] == "wait" else DIM)
		dsb.bg_color = accent if bs[0] == "wait" else (Color("4ade80") if bs[0] != "" else FAINT))
	# live sessions (only when there are any), click = jump to that window
	var ses: Array = app.duet.lines()
	if not ses.is_empty():
		_sep()
		for i in mini(ses.size(), 3):
			var line := String(ses[i]); var waiting := line.begins_with("!")
			var sb := _item(line.trim_prefix("!").trim_prefix("•").strip_edges(), "alert" if waiting else "term", func(): app.focus_claude(), false, accent.lightened(0.25) if waiting else TXT)
			sb.add_theme_font_size_override("font_size", 12)
			var row := i
			live.append(func():
				var current: Array = app.duet.lines()
				if row < current.size(): sb.text = String(current[row]).substr(1).strip_edges())
	_sep()
	_item("Ustawienia", "panel", func(): _close_now(); app.open_panel())
	var ft := _item("Skupienie", "focus", func():
		if b.focus_until > b.now: b.stop_focus()
		else: b.start_focus(25.0), true)
	ft.tooltip_text = "25 minut bez rozpraszaczy. Klik jeszcze raz = koniec."
	var fh := _hint(ft, "25 min")
	live.append(func():
		var on: bool = b.focus_until > b.now
		fh.text = Brain._mmss(b.focus_until - b.now) if on else "25 min"
		fh.add_theme_color_override("font_color", accent.lightened(0.2) if on else FAINT))
	var rt := _item("Przypomnij mi", "bell", func(): b.add_reminder(15.0, ""); _close_now())
	_hint(rt, "za 15 min")
	rt.tooltip_text = "Więcej opcji w ustawieniach."
	_sep()
	_switch_row("Dymki", "bubble", "quiet", true)
	_switch_row("Dźwięki", "sound", "sound")
	_segmented("Miejsce", "pin", [["czat", "W czacie"], ["wszedzie", "Wszędzie"]], func() -> String: return "czat" if app.duet.chat_mode() else "wszedzie",
		func(k: String): app.apply_set("gdzie", k))
	_sep()
	var hb := _item("Schowaj" if not app.settings.hidden else "Pokaż", "eyeoff" if not app.settings.hidden else "eye", func(): app.toggle_hidden(), false, TXT)
	hb.tooltip_text = "Wróci, gdy klikniesz skrót Miu" if app.plugin else "Wróci po kliknięciu ikony w zasobniku"
	var q := _item("Wyjście", "power", func(): app.quit_app(), false, DANGER)
	if app.plugin: q.tooltip_text = "Wyłącza ją do jutra. Wcześniej wróci po kliknięciu skrótu Miu."
	for c in live: c.call()
	child_controls_changed()
	reset_size.call_deferred()


# next to the click but never over her (so z-order between the two windows can't matter)
var want_at := Vector2i.ZERO
var avoid := Rect2i()
func setup_place(click: Vector2i, body_rect: Rect2i) -> void:
	want_at = click; avoid = body_rect
	position = Vector2i(-9000, -9000)                        # laid out off-screen first: no jump, no flash of an empty window

func _place() -> void:
	for i in 2: await get_tree().process_frame
	reset_size()
	var s := size
	var r := Rect2i()
	for i in DisplayServer.get_screen_count():
		if DisplayServer.screen_get_usable_rect(i).grow(60).has_point(want_at): r = DisplayServer.screen_get_usable_rect(i); break
	if r.size == Vector2i.ZERO: r = DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
	if app.plugin and app.docked() and app.dock_rect().size.x > s.x + 16 and app.dock_rect().size.y > s.y + 16:
		r = Rect2i(app.dock_rect()).grow(-8)                  # plugin: the menu stays in the Claude window too
	var x := avoid.end.x - 6 if r.end.x - avoid.end.x >= s.x or r.end.x - avoid.end.x > avoid.position.x - r.position.x else avoid.position.x - s.x + 6
	if avoid.size == Vector2i.ZERO: x = want_at.x - s.x / 2
	position = Vector2i(clampi(x, r.position.x, r.end.x - s.x), clampi(want_at.y - 40, r.position.y, r.end.y - s.y))
