# The talk window next to her: what was said, answers to click, a field to type in. Same look as the quick menu.
# Unlike the menu it takes the keyboard (you opened it to write) and stays until Esc, the X or another click on her.
class_name ChatBox
extends QuickMenu

var chat: Chat
var scroll: ScrollContainer
var list: VBoxContainer
var opts: VBoxContainer
var field: LineEdit
var shown := 0
var dots: Label
var dots_t := 0.0
const CW := 320

func _init() -> void:
	super(); title = "Miu"; unfocusable = false

func _ready() -> void:
	accent = app.ACCENT.get(app.eff_provider(), app.ACCENT.claude)
	theme = _theme()
	theme.set_stylebox("normal", "LineEdit", _box(Color(1, 1, 1, 0.045), 8, LINE, 1)); theme.set_stylebox("focus", "LineEdit", _box(Color(1, 1, 1, 0.045), 8, Color(accent, 0.8), 1))
	theme.set_color("font_color", "LineEdit", TXT); theme.set_color("font_placeholder_color", "LineEdit", DIM); theme.set_color("caret_color", "LineEdit", accent)
	card = PanelContainer.new(); var cs := _box(BG, 0); cs.anti_aliasing = false
	cs.content_margin_left = 12; cs.content_margin_right = 12; cs.content_margin_top = 10; cs.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", cs); add_child(card)
	body = VBoxContainer.new(); body.add_theme_constant_override("separation", 8); body.custom_minimum_size = Vector2(CW - 24, 0); card.add_child(body)
	_head()
	scroll = ScrollContainer.new(); scroll.custom_minimum_size = Vector2(0, 190); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; body.add_child(scroll)
	list = VBoxContainer.new(); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.alignment = BoxContainer.ALIGNMENT_END; list.add_theme_constant_override("separation", 6); scroll.add_child(list)
	opts = VBoxContainer.new(); opts.add_theme_constant_override("separation", 4); body.add_child(opts)
	field = LineEdit.new(); field.placeholder_text = "Albo napisz coś od siebie…"; field.max_length = 400; field.custom_minimum_size = Vector2(0, 34)
	field.tooltip_text = "Odpowiada darmowe AI na tym komputerze. Nic nie wychodzi do internetu."
	field.text_submitted.connect(func(t: String):
		if chat.busy: return
		field.clear(); chat.send(t))
	body.add_child(field)
	close_requested.connect(queue_free)
	if not is_embedded():
		var hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, get_window_id()); var bc := BG.blend(Color(1, 1, 1, 0.12))
		app.helper_udp.put_packet(("round:%d:%d" % [hwnd, int(bc.r8) | (int(bc.g8) << 8) | (int(bc.b8) << 16)]).to_utf8_buffer())
	chat.changed.connect(refresh)
	refresh(); _place()
	field.call_deferred("grab_focus")

func _exit_tree() -> void: pass
func _rebuild() -> void: pass
func outside_press(_at: Vector2i) -> void: pass

func _head() -> void:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 9); body.add_child(h)
	var av := TextureRect.new(); av.texture = Icons.avatar(app.eff_provider()); av.custom_minimum_size = Vector2(28, 28); av.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; h.add_child(av)
	var nm := _label(chat._name(), 14, TXT, 600); nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(nm)
	var fg := Button.new(); fg.text = "Zapomnij"; fg.tooltip_text = "Kasuje całą rozmowę z tego komputera"
	fg.pressed.connect(func(): _clear(); chat.forget()); h.add_child(fg)
	var x := Button.new(); x.text = "✕"; x.tooltip_text = "Zamknij (Esc)"; x.pressed.connect(queue_free); h.add_child(x)
	for b in [fg, x]: b.focus_mode = Control.FOCUS_NONE; b.add_theme_color_override("font_color", DIM); b.add_theme_font_size_override("font_size", 12)
	h.gui_input.connect(func(e: InputEvent):                          # the header drags the window
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and not is_embedded(): start_drag())

func _clear() -> void:
	for c in list.get_children(): list.remove_child(c); c.queue_free()
	shown = 0; last_entry = null

var last_entry = null
func refresh() -> void:
	# the log is a sliding window: add everything after the entry we drew last
	var from := 0
	if last_entry != null:
		for i in range(chat.log.size() - 1, -1, -1):
			if is_same(chat.log[i], last_entry): from = i + 1; break
	for i in range(from, chat.log.size()): _say(chat.log[i]); last_entry = chat.log[i]
	while list.get_child_count() > 40: var o := list.get_child(0); list.remove_child(o); o.queue_free()
	if dots: dots.get_parent().queue_free(); dots = null
	if chat.busy: dots = _say(["miu", "…"]); dots_t = 0.0
	for c in opts.get_children(): opts.remove_child(c); c.queue_free()
	for i in chat.options.size():
		var b := Button.new(); b.text = String(chat.options[i][0]); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(0, 30); b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var quiet := typeof(chat.options[i][1]) == TYPE_STRING and String(chat.options[i][1]) == "!temat"
		b.add_theme_stylebox_override("normal", _box(Color(1, 1, 1, 0.0 if quiet else 0.05), 8, LINE, 0 if quiet else 1))
		b.add_theme_stylebox_override("hover", _box(Color(accent, 0.22), 8, Color(accent, 0.6), 1))
		if quiet: b.add_theme_color_override("font_color", DIM)
		b.pressed.connect(chat.pick.bind(i)); opts.add_child(b)
	_fit()

func _say(e: Array) -> Label:
	var me := String(e[0]) == "ja"
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_END if me else BoxContainer.ALIGNMENT_BEGIN; list.add_child(row)
	var p := PanelContainer.new(); var sb := _box(Color(accent, 0.28) if me else Color(1, 1, 1, 0.07), 10); sb.content_margin_left = 10; sb.content_margin_right = 10
	p.add_theme_stylebox_override("panel", sb); row.add_child(p)
	var l := Label.new(); l.text = String(e[1]); l.add_theme_font_size_override("font_size", 13)
	var w := _font().get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 4.0
	if w > 220.0: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; w = 220.0
	l.custom_minimum_size = Vector2(w, 0); p.add_child(l)
	return l

func _fit() -> void:
	for i in 2:
		await get_tree().process_frame
		if not is_inside_tree(): return
	reset_size(); scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	if is_embedded() or position.y < -5000: return
	var r := DisplayServer.screen_get_usable_rect(current_screen)     # more answers = taller: never off the bottom
	if position.y + size.y > r.end.y - 6: position = Vector2i(position.x, maxi(r.position.y, r.end.y - 6 - size.y))

func _process(dt: float) -> void:
	if dots:
		dots_t += dt; dots.text = [".", "..", "..."][int(dots_t * 3.0) % 3]

func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE: queue_free()
