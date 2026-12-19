# "Panel Iskry": a normal window with everything you can change - AI model look, appearance, personality,
# behaviour, reminders, today's stats. Every control writes through main.apply_set (the same path Claude uses
# over UDP), so the panel, the tray menu and `tools/iskra.js` always agree.
class_name IskraPanel
extends Window

var app
# look: T3 Code / Linear - near-black, hairline borders, grey text, the accent only on what is chosen or switched on
const BG := Color("0d0d10")
const SIDE := Color("111114")
const CARD := Color("131316")
const LINE := Color(1, 1, 1, 0.075)
const TILE := Color(1, 1, 1, 0.03)
const TILE_HI := Color(1, 1, 1, 0.06)
const TXT := Color("ececf1")
const DIM := Color("8b8b96")
var accent := Color("d97757")
var head_font: Font

var pages := {}
var nav_btn := {}
var live: Array[Callable] = []          # refreshed every 0.5 s
var tick_t := 0.0
var size_pending := -1.0
var size_val := 100
var rem_sig := ""
var rem_list: VBoxContainer

const PRESETS := [
	["iskra", "Domyślna", "Miękka tsundere jak Claude: ciepła, szczera, z charakterkiem. Udaje, że pochwały jej nie ruszają."],
	["slodka", "Słodka", "Ciepła i wspierająca. Dużo otuchy, zero docinków, cieszy się z każdego kroku."],
	["rzeczowa", "Rzeczowa", "Krótko i konkretnie, jak asystentka. Mało gadania, same ważne rzeczy."],
	["psotna", "Psotna", "Energiczna, więcej żartów i docinków. Dla tych, co lubią, jak ktoś im dogryza."],
]
const MODELS := [["", "Auto", ""], ["claude", "Claude", ""], ["codex", "ChatGPT", ""], ["gemini", "Gemini", ""],
	["deepseek", "DeepSeek", ""], ["qwen", "Qwen", ""], ["grok", "Grok", ""], ["inny", "Inny (Kimi, GLM…)", ""]]   # no colours here: each look is a surprise
const MODEL_NAMES := {"claude": "Claude", "codex": "ChatGPT / Codex", "gemini": "Gemini", "deepseek": "DeepSeek", "qwen": "Qwen", "grok": "Grok", "inny": "Inny model"}
const TALK := ["Cicha: bez dymków, sama mimika i plakietka", "Rzadko: tylko ważne rzeczy (gotowe, czeka, błąd)", "Normalnie", "Gaduła: częściej zagaduje"]

func _ready() -> void:
	title = app.nick + " – panel"
	size = Vector2i(760, 560); min_size = Vector2i(640, 460)
	transparent = false
	wrap_controls = false
	accent = app.ACCENT.get(app.eff_provider(), app.ACCENT.claude)
	head_font = _font(600)
	theme = _theme()
	close_requested.connect(queue_free)
	_build()
	_show_page("model")

func _process(dt: float) -> void:
	tick_t -= dt
	if tick_t <= 0.0:
		tick_t = 0.5
		for c in live: c.call()
	if size_pending >= 0.0:
		size_pending -= dt
		if size_pending < 0.0: app.set_scale_pct(size_val); app.refresh_menu()

# ---------------------------------------------------------------- look
func _box(c: Color, r := 8, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = c
	s.set_corner_radius_all(r); s.anti_aliasing = true
	s.content_margin_left = 12; s.content_margin_right = 12; s.content_margin_top = 7; s.content_margin_bottom = 7
	if bw > 0: s.border_color = border; s.set_border_width_all(bw)
	return s

func _font(w := 400) -> SystemFont:
	var f := SystemFont.new(); f.font_names = PackedStringArray(["Segoe UI Variable Text", "Segoe UI", "Arial"]); f.font_weight = w
	f.antialiasing = TextServer.FONT_ANTIALIASING_LCD; f.hinting = TextServer.HINTING_LIGHT
	return f

func _sel_box() -> StyleBoxFlat:
	var c := accent; c.a = 0.10
	return _box(c, 8, Color(accent, 0.75), 1)

func _theme() -> Theme:
	var th := Theme.new()
	th.default_font = _font(); th.default_font_size = 13
	th.set_color("font_color", "Label", TXT)
	for b in ["Button", "CheckButton"]:
		th.set_color("font_color", b, TXT); th.set_color("font_hover_color", b, TXT); th.set_color("font_pressed_color", b, TXT)
		th.set_color("font_hover_pressed_color", b, TXT); th.set_color("font_focus_color", b, TXT)
	th.set_stylebox("normal", "Button", _box(TILE, 8, LINE, 1))
	th.set_stylebox("hover", "Button", _box(TILE_HI, 8, Color(1, 1, 1, 0.12), 1))
	th.set_stylebox("pressed", "Button", _sel_box())
	th.set_stylebox("hover_pressed", "Button", _sel_box())
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]: th.set_stylebox(k, "CheckButton", StyleBoxEmpty.new())
	th.set_stylebox("normal", "LineEdit", _box(Color(1, 1, 1, 0.035), 7, LINE, 1)); th.set_stylebox("focus", "LineEdit", _box(Color(1, 1, 1, 0.035), 7, Color(accent, 0.8), 1))
	th.set_color("font_color", "LineEdit", TXT); th.set_color("font_placeholder_color", "LineEdit", DIM); th.set_color("caret_color", "LineEdit", accent)
	var tr := _box(Color(1, 1, 1, 0.1), 2); tr.content_margin_top = 2; tr.content_margin_bottom = 2
	th.set_stylebox("slider", "HSlider", tr)
	var area := _box(accent, 2); area.content_margin_top = 2; area.content_margin_bottom = 2
	th.set_stylebox("grabber_area", "HSlider", area); th.set_stylebox("grabber_area_highlight", "HSlider", area)
	th.set_stylebox("panel", "PopupMenu", _box(SIDE, 8, LINE, 1)); th.set_color("font_color", "PopupMenu", TXT)
	th.set_stylebox("panel", "TooltipPanel", _box(SIDE, 6, LINE, 1)); th.set_color("font_color", "TooltipLabel", TXT)
	for sb in ["VScrollBar", "HScrollBar"]:
		var gr := _box(Color(1, 1, 1, 0.12), 3); gr.content_margin_left = 3; gr.content_margin_right = 3; gr.content_margin_top = 3; gr.content_margin_bottom = 3
		var gh := _box(Color(1, 1, 1, 0.22), 3); gh.content_margin_left = 3; gh.content_margin_right = 3; gh.content_margin_top = 3; gh.content_margin_bottom = 3
		var tr0 := StyleBoxEmpty.new(); tr0.content_margin_left = 3; tr0.content_margin_right = 3
		th.set_stylebox("scroll", sb, tr0); th.set_stylebox("grabber", sb, gr); th.set_stylebox("grabber_highlight", sb, gh); th.set_stylebox("grabber_pressed", sb, gh)
	th.set_constant("separation", "HSeparator", 12); th.set_stylebox("separator", "HSeparator", _line())
	return th

func _line() -> StyleBoxLine:
	var l := StyleBoxLine.new(); l.color = LINE; l.thickness = 1; return l

func _label(t: String, sz := 14, col := TXT, head := false, wrap := false) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", col)
	if head: l.add_theme_font_override("font", head_font)
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _card(parent: Control, t := "", desc := "") -> VBoxContainer:
	var cb := _box(CARD, 10, LINE, 1); cb.content_margin_left = 16; cb.content_margin_right = 16; cb.content_margin_top = 12; cb.content_margin_bottom = 14
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", cb)
	parent.add_child(pc)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, 0)
	pc.add_child(m)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 9); m.add_child(v)
	if t != "": v.add_child(_label(t, 14, TXT, true))
	if desc != "": v.add_child(_label(desc, 12, DIM, false, true))
	return v

func _dot(c: Color, d := 14) -> Panel:
	var p := Panel.new(); p.custom_minimum_size = Vector2(d, d); p.size_flags_vertical = Control.SIZE_SHRINK_CENTER; p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var s := StyleBoxFlat.new(); s.bg_color = c; s.set_corner_radius_all(d / 2); s.border_color = Color(0, 0, 0, 0.35); s.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", s); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _ignore(n: Node) -> void:
	if n is Control: (n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children(): _ignore(ch)

# selectable tile: title, small description, colour dots; is_on() decides the highlight (refreshed live)
func _tile(parent: Control, t: String, desc: String, dots: Array, on_press: Callable, is_on: Callable, minw := 150) -> Button:
	var b := Button.new(); b.toggle_mode = true; b.custom_minimum_size = Vector2(minw, 64 if desc != "" else 42)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := MarginContainer.new(); m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: m.add_theme_constant_override("margin_" + side, 10)
	for side in ["top", "bottom"]: m.add_theme_constant_override("margin_" + side, 6)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 2); m.add_child(v)
	if desc == "": v.alignment = BoxContainer.ALIGNMENT_CENTER
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 4); v.add_child(h)
	for c in dots: h.add_child(_dot(c))
	var tl := _label(t, 13, TXT, true); h.add_child(tl)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true; tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; tl.tooltip_text = t
	if dots.size() > 0: tl.add_theme_constant_override("margin_left", 4)
	if desc != "": v.add_child(_label(desc, 11, DIM, false, true))
	b.add_child(m); _ignore(m)
	b.pressed.connect(func(): on_press.call(); _refresh_now())
	parent.add_child(b)
	live.append(func(): b.set_pressed_no_signal(bool(is_on.call())))
	b.set_pressed_no_signal(bool(is_on.call()))
	return b

func _toggle(parent: Control, t: String, desc: String, key: String) -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); parent.add_child(h)
	var v := VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation", 0); h.add_child(v)
	v.add_child(_label(t, 14)); if desc != "": v.add_child(_label(desc, 11, DIM, false, true))
	var cb := Button.new(); cb.toggle_mode = true; cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER; cb.custom_minimum_size = Vector2(34, 20)
	for k in ["normal", "hover", "pressed", "hover_pressed"]: cb.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	var sw := QuickMenu.Switch.new(); sw.accent = accent; sw.position = Vector2(2, 1.5); cb.add_child(sw)
	cb.toggled.connect(func(on: bool): sw.on = on)
	h.add_child(cb)
	var getter := func() -> bool: return app.autostart_on() if key == "autostart" else app.duet.chat_mode() if key == "czat" else (bool(app.outfit(key)) if app.OUTFIT_KEYS.has(key) else bool(app.settings.get(key, false)))
	cb.set_pressed_no_signal(getter.call()); sw.on = cb.button_pressed; sw.k = 1.0 if sw.on else 0.0
	cb.toggled.connect(func(on: bool):
		if key == "autostart": app.set_autostart(on)
		elif key == "czat": app.apply_set("gdzie", "czat" if on else "wszedzie")
		else: app.apply_set(key, on)
		app.refresh_menu())
	live.append(func(): cb.set_pressed_no_signal(getter.call()); sw.on = cb.button_pressed)

func _btn(parent: Control, t: String, f: Callable, acc := false) -> Button:
	var b := Button.new(); b.text = t
	if acc:
		b.add_theme_stylebox_override("normal", _box(accent, 8)); b.add_theme_stylebox_override("hover", _box(accent.lightened(0.12), 8))
		b.add_theme_stylebox_override("pressed", _box(accent.darkened(0.1), 8))
		b.add_theme_color_override("font_color", Color("111114")); b.add_theme_color_override("font_hover_color", Color("111114"))
	b.pressed.connect(func(): f.call(); _refresh_now())
	parent.add_child(b); return b

func _refresh_now() -> void: tick_t = 0.0

# ---------------------------------------------------------------- layout
func _build() -> void:
	var bg := PanelContainer.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bgs := StyleBoxFlat.new(); bgs.bg_color = BG; bg.add_theme_stylebox_override("panel", bgs)
	add_child(bg)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 0); bg.add_child(row)
	# sidebar
	var sbx := _box(SIDE, 0); sbx.border_color = LINE; sbx.border_width_right = 1
	sbx.content_margin_left = 10; sbx.content_margin_right = 10; sbx.content_margin_top = 14; sbx.content_margin_bottom = 12
	var sidep := PanelContainer.new(); sidep.add_theme_stylebox_override("panel", sbx); row.add_child(sidep)
	var side := VBoxContainer.new(); side.custom_minimum_size = Vector2(178, 0); side.add_theme_constant_override("separation", 2)
	sidep.add_child(side)
	var hdr := HBoxContainer.new(); hdr.add_theme_constant_override("separation", 9); side.add_child(hdr)
	var av := TextureRect.new(); av.custom_minimum_size = Vector2(30, 30); av.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; hdr.add_child(av)
	var dot := _dot(accent, 1); dot.visible = false; hdr.add_child(dot)
	var hv := VBoxContainer.new(); hv.add_theme_constant_override("separation", -2); hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hdr.add_child(hv)
	hv.add_child(_label(app.nick, 14, TXT, true))
	var st := _label("", 11, DIM); st.clip_text = true; st.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; hv.add_child(st)
	live.append(func():
		var bs: Array = app.brain.badge_state()
		var p := String(MODEL_NAMES.get(app.eff_provider(), "Claude"))
		st.text = p + (" · " + String(bs[1]) + " " + String(bs[2]) if bs[0] != "" else " · spokojnie")
		av.texture = Icons.avatar(app.eff_provider()))
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 12); side.add_child(gap)
	var group := ButtonGroup.new()
	for p in [["model", "Model AI", "spark"], ["look", "Wygląd", "shirt"], ["persona", "Osobowość", "heart"], ["behave", "Zachowanie", "panel"], ["remind", "Przypomnienia", "bell"], ["today", "Dziś", "chart"]]:
		var b := Button.new(); b.text = " " + p[1]; b.toggle_mode = true; b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(0, 32)
		var nb := _box(Color(0, 0, 0, 0), 7); nb.content_margin_left = 9
		var nh := _box(Color(1, 1, 1, 0.045), 7); nh.content_margin_left = 9
		var np := _box(Color(1, 1, 1, 0.08), 7); np.content_margin_left = 9
		b.add_theme_stylebox_override("normal", nb); b.add_theme_stylebox_override("hover", nh)
		b.add_theme_stylebox_override("pressed", np); b.add_theme_stylebox_override("hover_pressed", np)
		b.add_theme_font_override("font", _font(500)); b.add_theme_font_size_override("font_size", 13)
		for k in ["font_color", "font_hover_color"]: b.add_theme_color_override(k, DIM.lightened(0.15))
		Icons.put(b, p[2], DIM, 16)
		for k in ["icon_pressed_color", "icon_hover_pressed_color"]: b.add_theme_color_override(k, TXT)
		var key: String = p[0]
		b.pressed.connect(func(): _show_page(key))
		side.add_child(b); nav_btn[key] = b
	var sp := Control.new(); sp.size_flags_vertical = Control.SIZE_EXPAND_FILL; side.add_child(sp)
	var hide_b := _btn(side, "", func(): app.toggle_hidden(); app.refresh_menu())
	live.append(func(): hide_b.text = ("Pokaż " if app.settings.hidden else "Schowaj ") + app.nick)
	side.add_child(_label("Zmiany zapisują się od razu.", 11, DIM.darkened(0.2), false, true))
	# pages
	var cm := MarginContainer.new(); cm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for sd in [["left", 28], ["right", 8], ["top", 22], ["bottom", 16]]: cm.add_theme_constant_override("margin_" + sd[0], sd[1])
	row.add_child(cm)
	var scroll := ScrollContainer.new(); scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cm.add_child(scroll)
	var sm := MarginContainer.new(); sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sm.add_theme_constant_override("margin_right", 14); scroll.add_child(sm)
	var stack := VBoxContainer.new(); stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sm.add_child(stack)
	_page_model(_page(stack, "model", "Model AI", "Kto teraz pracuje i jak ma przez to wyglądać."))
	_page_look(_page(stack, "look", "Wygląd", "Fryzura, kolory, dodatki, rozmiar i płynność."))
	_page_persona(_page(stack, "persona", "Osobowość", "Charakter, gadatliwość i własne teksty."))
	_page_behave(_page(stack, "behave", "Zachowanie", "Co robi sama z siebie. Wszystko da się wyłączyć."))
	_page_remind(_page(stack, "remind", "Przypomnienia i skupienie", "Pilnuje czasu, a ty robisz swoje."))
	_page_today(_page(stack, "today", "Dziś", "Co dziś zrobiliście razem z Claude'em."))

func _page(stack: Control, key: String, t: String, sub: String) -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hv := VBoxContainer.new(); hv.add_theme_constant_override("separation", 2); v.add_child(hv)
	hv.add_child(_label(t, 20, TXT, true)); hv.add_child(_label(sub, 13, DIM, false, true))
	var g := Control.new(); g.custom_minimum_size = Vector2(0, 4); v.add_child(g)
	stack.add_child(v); pages[key] = v
	return v

func _show_page(key: String) -> void:
	for k in pages: (pages[k] as Control).visible = k == key
	for k in nav_btn: (nav_btn[k] as Button).set_pressed_no_signal(k == key)

# ---------------------------------------------------------------- pages
func _page_model(p: VBoxContainer) -> void:
	var c := _card(p, "Teraz")
	var big := _label("", 20, TXT, true); c.add_child(big)
	var info := _label("", 13, DIM, false, true); c.add_child(info)
	var ses := _label("", 13, TXT, false, true); c.add_child(ses)
	live.append(func():
		var det := String(app.settings.provider)
		var lock := String(app.settings.prov_lock)
		big.text = String(MODEL_NAMES.get(app.eff_provider(), "Claude"))
		big.add_theme_color_override("font_color", app.ACCENT.get(app.eff_provider(), accent).lightened(0.15))
		info.text = ("Wybrany ręcznie. " if lock != "" else "Automatycznie z hooków. ") + "Ostatnio wykryty: " + String(MODEL_NAMES.get(det, det)) + "."
		var lines: Array = app.brain.session_lines()
		ses.text = "Brak aktywnych sesji Claude Code." if lines.is_empty() else "Sesje:\n" + "\n".join(lines))
	var c2 := _card(p, "Wygląd według modelu", "Każdy model ma swoją wersję Miu. Jaką? Niespodzianka. Auto przełącza się sam.")
	var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); c2.add_child(g)
	for m in MODELS:
		var key: String = m[0]
		_tile(g, m[1], m[2], [], func(): app.apply_set("model", key), func(): return String(app.settings.prov_lock) == key)
	c2.add_child(_label("W trybie Auto Miu korzysta z lokalnych stanów T3 i hooków Claude Code.", 11, DIM, false, true))

func _page_look(p: VBoxContainer) -> void:
	var ck := _card(p, "Styl")
	_toggle(ck, "Czarny kontur jak w anime", "Ostra czarna kreska na włosach, ubraniu i ciele. Wyłącz = miękka, w kolorze.", "kontur")
	var c := _card(p, "Fryzura")
	_toggle(c, "Warstwowe fale", "Asymetryczna grzywka i podkręcone pasma. Wyłącz, by wrócić do prostszej fryzury.", "loki")
	var c2 := _card(p, "Kolor włosów")
	var g := GridContainer.new(); g.columns = 3; g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); c2.add_child(g)
	for key in app.HAIR_ORDER:
		var k: String = key
		var nm: String = "Wg modelu AI" if k == "auto" else String(app.HAIR[k][0]).get_slice(" (", 0)
		var dots: Array = [] if k == "auto" else [app.HAIR[k][6], app.HAIR[k][7]]
		_tile(g, nm, "", dots, func(): app.apply_set("wlosy", k), func(): return app.settings.wlosy == k, 120)
	var cs := _card(p, "Strój", "Każdy model AI ma swój styl: fryzurę, ciuszki i dodatki. Zmień dowolną rzecz, a przejdzie na twój własny zestaw.")
	var gm := HBoxContainer.new(); gm.add_theme_constant_override("separation", 8); cs.add_child(gm)
	_tile(gm, "Według modelu AI", "Claude, ChatGPT, Gemini… każdy inaczej", [], func(): app.apply_set("stroj", "auto"), func(): return String(app.settings.get("stroj", "auto")) == "auto")
	_tile(gm, "Mój zestaw", "To, co wybierzesz niżej", [], func(): app.own_outfit(); app.apply_set("stroj", "wlasny"), func(): return String(app.settings.get("stroj", "auto")) != "auto")
	_toggle(cs, "Długie rękawy", "Rozkloszowane rękawy z mankietami i marynarski kołnierz.", "rekawy")
	for part in [["koszulka", "Koszulka", app.SHIRTS], ["spodniczka", "Spódniczka", app.SKIRTS], ["nogi", "Podkolanówki", app.LEGS]]:
		cs.add_child(_label(part[1], 13, DIM, true))
		var gg := GridContainer.new(); gg.columns = 4; gg.add_theme_constant_override("h_separation", 6); gg.add_theme_constant_override("v_separation", 6); cs.add_child(gg)
		var tbl: Dictionary = part[2]; var pk: String = part[0]
		for key in tbl:
			var kk: String = key
			var t := _tile(gg, String(tbl[kk][0]), "", [tbl[kk][1]], func(): app.apply_set(pk, kk), func(): return String(app.outfit(pk)) == kk, 96)
			t.custom_minimum_size.y = 40
	var c3 := _card(p, "Dodatki")
	_toggle(c3, "Słuchawki z kocimi uszkami", "Świecący pierścień w kolorze modelu AI.", "sluchawki")
	_toggle(c3, "Duża kokarda we włosach", "", "kokarda")
	_toggle(c3, "Okulary na stałe", "Domyślnie zakłada je przy myśleniu i pisaniu kodu.", "okulary")
	_toggle(c3, "Płetwy wieloryba zamiast uszu", "Styl oceaniczny (DeepSeek).", "pletwy")
	_toggle(c3, "Opaska pokojówki", "Biała falbanka na granatowej opasce.", "opaska")
	_toggle(c3, "Fartuszek z kokardą", "Biały, z falbanką, duża kokarda z tyłu.", "fartuszek")
	_toggle(c3, "Ogon wieloryba", "Macha nim leniwie, mocniej przy przeciąganiu.", "ogon")
	_toggle(c3, "Kocie uszka", "Strzyże nimi co jakiś czas.", "uszka")
	_toggle(c3, "Choker z zawieszką", "Zawieszka w kolorze modelu AI.", "choker")
	_toggle(c3, "Plakietka statusu pod stopami", "Co robi Claude, ile to trwa, czy czeka.", "plakietka")
	var c4 := _card(p, "Rozmiar")
	var h := HBoxContainer.new(); c4.add_child(h)
	var sl := HSlider.new(); sl.min_value = 50; sl.max_value = 200; sl.step = 5; sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value = roundi(float(app.settings.scale) * 100.0); h.add_child(sl)
	var vl := _label("%d%%" % int(sl.value), 14, TXT, true); vl.custom_minimum_size = Vector2(52, 0); h.add_child(vl)
	sl.value_changed.connect(func(v: float): vl.text = "%d%%" % int(v); size_val = int(v); size_pending = 0.35)
	var c5 := _card(p, "Płynność")
	var g2 := HBoxContainer.new(); g2.add_theme_constant_override("separation", 8); c5.add_child(g2)
	var hz := int(DisplayServer.screen_get_refresh_rate(app.get_window().current_screen))
	_tile(g2, "Jak monitor", "Do %d FPS. Najładniej, ok. 15%% CPU przy 240 Hz." % maxi(hz, 60), [], func(): app.apply_set("eko", false), func(): return not bool(app.settings.eko))
	_tile(g2, "Oszczędna", "12-60 FPS zależnie od ruchu, ok. 1-2% CPU.", [], func(): app.apply_set("eko", true), func(): return bool(app.settings.eko))

func _page_persona(p: VBoxContainer) -> void:
	var c := _card(p, "Charakter")
	for pr in PRESETS:
		var k: String = pr[0]
		_tile(c, pr[1], pr[2], [], func(): app.apply_set("osobowosc", k), func(): return String(app.settings.get("osobowosc", "iskra")) == k, 300).custom_minimum_size.y = 74
	var cs := _card(p, "Claude też tak pisze", "Odpowiedzi Claude'a dostają ton wybranego charakteru (np. Słodka = ciepło i z otuchą). Treść, kod i poprawność bez zmian.")
	_toggle(cs, "Claude pisze w stylu Miu", "Działa od następnej wiadomości, w Claude Code i T3.", "styl_claude")
	cs.add_child(_label("⚠ Zużywa tokeny: wtyczka dopisuje Claude'owi do każdej twojej wiadomości krótką instrukcję (ok. 60 tokenów), więc limit schodzi trochę szybciej. Odpowiedzi mogą być odrobinę dłuższe. Domyślnie wyłączone.", 12, Color("e0a56a"), false, true))
	var c2 := _card(p, "Gadatliwość", "Ile mówi w dymkach. Mimika, plakietka i reakcje działają zawsze.")
	var sl := HSlider.new(); sl.min_value = 0; sl.max_value = 3; sl.step = 1; sl.tick_count = 4; sl.ticks_on_borders = true
	sl.value = int(app.settings.gadatliwosc) if not app.settings.quiet else 0
	c2.add_child(sl)
	var tl := _label(TALK[int(sl.value)], 13, TXT, false, true); c2.add_child(tl)
	sl.value_changed.connect(func(v: float): tl.text = TALK[int(v)]; app.apply_set("gadatliwosc", int(v)); app.refresh_menu())
	var c3 := _card(p, "Własne teksty", "Wszystkie jej teksty są w jednym pliku. Zapisz go, a wczyta zmiany sama w ok. 3 s.")
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); c3.add_child(h)
	_btn(h, "Otwórz plik z tekstami", func(): OS.shell_open(app.lines_path()))
	_btn(h, "Wczytaj ponownie", func(): app.apply_set("reload", 1))
	c3.add_child(_label("Najprościej: napisz do Claude'a np. „zmień Miu charakter na bardziej sarkastyczny” albo „dodaj jej tekst o kawie”. Skill iskra zrobi to za ciebie.", 12, DIM, false, true))

func _page_behave(p: VBoxContainer) -> void:
	var c := _card(p, "Agenci")
	_toggle(c, "Mieszka w czacie", "Jak wtyczka: stoi w otwartym czacie T3 i jest jego agentem. W czacie z ChatGPT jest Mięta, z Claude'em Miu. Wyłączone = jest wszędzie, na pulpicie.", "czat")
	_toggle(c, "Znika, gdy skończy", "Nie ma jej = agent skończył. Klik w ikonę w zasobniku woła ją z powrotem.", "znika")
	_toggle(c, "Mówi, gdy coś skończy się w tle", "Wszędzie: wychyla się na 6 sekund z nazwą projektu. W czacie: tylko dźwięk, dymek gdy wrócisz. Nie w grach i nie na pełnym ekranie.", "powiadomienia")
	_toggle(c, "Duet", "Tylko w trybie wszędzie: gdy pracują ChatGPT i Claude, są obie naraz.", "duet")
	_toggle(c, "Miga oknem T3, gdy gotowe albo czeka", "Pasek zadań mruga: można wracać.", "miga")
	_toggle(c, "Przybiega na twój ekran, gdy Claude czeka", "Tylko w trybie wszędzie. Nie przy grach.", "przybiega")
	var c2 := _card(p, "Ekran i aplikacje")
	_toggle(c2, "Reaguje na aplikacje", "Inaczej w Godocie, Studio, Blenderze, na YouTube… Widzi tylko kategorię okna, nie treść.", "apps")
	_toggle(c2, "Przypomnienia o przerwie i YouTube", "Po 50 min w kreatywnej apce albo 20 min YouTube'a.", "przypomnienia")
	_toggle(c2, "Siada na oknach", "Czasem przysiądzie na krawędzi okna i macha nogami.", "okna")
	_toggle(c2, "Można nią rzucać", "Złap, rozpędź i puść.", "rzut")
	var c3 := _card(p, "Inne")
	_toggle(c3, "Dźwięki", "Dzwonek, gdy gotowe, czeka albo coś padło.", "sound")
	_toggle(c3, "Głos", "Słodkie gaworzenie przy dymkach. Barwa zależy od modelu AI, melodia od charakteru. Działa, gdy dźwięki są włączone.", "glos")
	_toggle(c3, "Uruchamiaj z Windows", "", "autostart")

func _page_remind(p: VBoxContainer) -> void:
	var c := _card(p, "Nowe przypomnienie")
	var txt := LineEdit.new(); txt.placeholder_text = "O czym przypomnieć? (np. pranie, telefon do mamy)"; txt.max_length = 60
	c.add_child(txt)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); c.add_child(h)
	h.add_child(_label("Za", 14))
	var mins := SpinBox.new(); mins.min_value = 1; mins.max_value = 1440; mins.value = 20; mins.suffix = "min"; h.add_child(mins)
	var add := func(m: float):
		app.apply_set("remind", [m, txt.text]); txt.text = ""
	_btn(h, "Dodaj", func(): add.call(mins.value), true)
	var h2 := HBoxContainer.new(); h2.add_theme_constant_override("separation", 6); c.add_child(h2)
	h2.add_child(_label("Szybko:", 12, DIM))
	for m in [5, 15, 30, 60, 120]:
		var mm: int = m
		_btn(h2, ("%d min" % mm) if mm < 60 else ("%d h" % (mm / 60)), func(): add.call(float(mm)))
	txt.text_submitted.connect(func(_t: String): add.call(mins.value))
	var c2 := _card(p, "Aktywne")
	rem_list = VBoxContainer.new(); rem_list.add_theme_constant_override("separation", 6); c2.add_child(rem_list)
	live.append(_refresh_reminders)
	var c3 := _card(p, "Skupienie", "Licznik na plakietce. Marudzi, jak uciekniesz na YouTube'a albo do gry.")
	var h3 := HBoxContainer.new(); h3.add_theme_constant_override("separation", 8); c3.add_child(h3)
	_btn(h3, "25 min", func(): app.brain.start_focus(25.0); app.build_menu())
	_btn(h3, "50 min", func(): app.brain.start_focus(50.0); app.build_menu())
	_btn(h3, "Zakończ", func(): app.brain.stop_focus(); app.build_menu())
	var fl := _label("", 13, TXT); h3.add_child(fl)
	live.append(func():
		var b = app.brain
		fl.text = ("  zostało " + Brain._mmss(b.focus_until - b.now)) if b.focus_until > b.now else "")
	c3.add_child(_label("Claude też umie ustawiać przypomnienia: napisz mu „przypomnij mi za 20 min o …”.", 12, DIM, false, true))

func _refresh_reminders() -> void:
	var rs: Array = app.brain.reminders()
	var sig := str(rs)
	var now := Time.get_unix_time_from_system()
	if sig == rem_sig and rem_list.get_child_count() > 0:
		for i in rs.size():
			var row := rem_list.get_child(i)
			if row and row.get_child_count() > 0: (row.get_child(0) as Label).text = _when(float(rs[i].at), now)
		return
	rem_sig = sig
	for ch in rem_list.get_children(): ch.queue_free()
	if rs.is_empty():
		rem_list.add_child(_label("Nic nie czeka.", 13, DIM)); return
	for i in rs.size():
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10)
		var w := _label(_when(float(rs[i].at), now), 13, app.ACCENT.get(app.eff_provider(), accent).lightened(0.2), true)
		w.custom_minimum_size = Vector2(150, 0); row.add_child(w)
		row.add_child(_label(String(rs[i].text), 14, TXT, false, true))
		var idx: int = i
		_btn(row, "Usuń", func(): app.brain.cancel_reminder(idx); rem_sig = "")
		rem_list.add_child(row)

static func _when(at: float, now: float) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(at + Time.get_time_zone_from_system().bias * 60))
	return "%02d:%02d (za %s)" % [d.hour, d.minute, Brain._mmss(at - now)]

func _page_today(p: VBoxContainer) -> void:
	var c := _card(p, "")
	var big := _label("", 40, TXT, true); c.add_child(big)
	var s1 := _label("", 14, TXT, false, true); c.add_child(s1)
	var s2 := _label("", 13, DIM, false, true); c.add_child(s2)
	live.append(func():
		var b = app.brain
		b.stat("tasks", 0.0)
		big.text = "%d zadań" % int(b.tasks_today)
		s1.text = b.summary(b.stats, "Dziś")
		s2.text = b.summary(b.stats_prev, "Wczoraj") if not b.stats_prev.is_empty() else "")
	var h := HBoxContainer.new(); c.add_child(h)
	_btn(h, "Pokaż w dymku", func(): app.brain.show_summary())
