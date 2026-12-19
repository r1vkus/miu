# Iskra – desktop companion. Window, hook events (UDP), input, tray menu, settings, render/preview mode.
extends Node

const PORT := 47391
const HELPER_PORT := 47393
const BASE := Vector2i(280, 420)
const SS := 2.0          # supersampling: render 2x, downscale -> smooth anime lines

var ROOT := ""          # towarzyszka/ folder
var DATA := ""
var settings := {"x": -1, "y": -1, "scale": 1.0, "quiet": true, "sound": false, "hidden": false,
	"tasks_today": 0, "tasks_date": "", "last_greet": "", "model": "",
	"duet": true, "gdzie": "czat", "znika": false, "powiadomienia": true, "apps": true, "okna": true, "rzut": true, "przypomnienia": true, "miga": true, "przybiega": false, "plakietka": true, "wlosy": "auto", "provider": "claude", "prov_lock": "", "theme_v": 0, "gadatliwosc": 2, "osobowosc": "iskra", "styl_claude": false, "glos": true, "kontur": true, "reminders": [], "uszka": false, "choker": true, "loki": false, "pletwy": false, "opaska": false, "fartuszek": false, "ogon": false, "eko": false, "koszulka": "krem", "spodniczka": "grafit", "nogi": "czarne", "sluchawki": false, "kokarda": false, "okulary": false, "rekawy": true, "stroj": "auto", "dock_m": "in", "dock_fx": 0.8, "dock_dx": -6.0, "dock_dy": 4.0, "stats": {}, "stats_prev": {}}

var screen: SubViewport
var view: TextureRect
var cam: Camera3D
var rig: Rig
var props: Props
var wardrobe: Wardrobe
var sock_band := Vector2.ZERO
var skin_uv := Vector2.ZERO
var sock_h := 0.12
var sleeve_x := Vector2(0.3, 0.5)
var curls: Curls
var face := Face.new()
var fx: Fx
var bubble: Bubble
var brain: Brain
var font: Font
var lines := {}
var line_last := {}
var udp := PacketPeerUDP.new()
var helper_udp := PacketPeerUDP.new()
var tray: StatusIndicator
var nick := "Miu"                     # display name, from osobowosc.json "imie"
var rng := RandomNumberGenerator.new()
var player: AudioStreamPlayer
var sounds := {}
var voice: Voice

var render_mode := false
var hidden_fs := false
var fg_center := Vector2.ZERO      # screen centre of the foreground app window (from helper)
var emo := ""
var emo_def := {}
var glow := 0.0
var events_received := 0
var frames := 0
var frame_ms := 0.0
var status_t := 0.0
var cursor_last := Vector2.ZERO
var cursor_moved_at := -100.0
var t := 0.0
# drag
var press := false
var dragging := false
var press_mouse := Vector2i.ZERO
var press_win := Vector2i.ZERO
var win_prev := Vector2.ZERO
var win_vel := Vector2.ZERO
var badge: Badge
var shake_flips: Array[float] = []
var shake_sign := 0
# windows: sitting on a window's top edge, riding it, being thrown (see "windows" section)
var fgwin := {}
var dockwin := {}           # host app window she is stuck to (T3 Code / Claude / VS Code...), from the helper
var dock_prev := Rect2()
var dock_seat := false
var dock_ping := 0.0
var perch := ""             # "" | "jump" | "sit" | "fly"
var perch_h := 0
var perch_fx := 0.6
var jump_from := Vector2.ZERO
var jump_home := false
var visit := false          # ran over to the monitor you're on because Claude needs you
var visit_to := Vector2.ZERO
var visit_t := 0.0
var jump_t := 0.0
var fly_v := Vector2.ZERO
var perch_lost := 0.0
var last_ride_say := -100.0
var last_move := -10.0
var next_sit_micro := 0.0
var next_perch_try := 240.0
var lines_mtime := 0
var lines_check := 0.0
var demo_i := -1
var demo_t := 0.0

const Duet := preload("res://scripts/duet.gd")
var duet = Duet.new(self)
var secondary := false
# Two ways to run her. App (desktop shortcut): the full thing. Plugin (started by the Claude Code plugin's hook, "-- --plugin"):
# only ever inside the Claude window, at most 30 fps, quits by itself when there's nothing to do; the next prompt starts her again.
var plugin := false
var idle_for := 0.0
var idle_mark := -1
var homeless := 0.0
var paired_theme := false
var live_provider := ""
var live_activity := {}
var live_key := ""

func set_activity(key: String, data: Dictionary) -> void:
	var changed: bool = key != live_key or data.get("mode") != live_activity.get("mode")
	live_key = key; live_activity = data
	if not changed: return
	if data.is_empty():
		if bubble.prio == 3: bubble.active = false
		return
	if data.mode == "waiting": fx.bang(); rig.hop(0.028, 0.26)
	elif data.mode == "done": fx.check(); fx.sparkles(5); rig.hop(0.04, 0.32)
	elif bubble.prio == 3: bubble.active = false

func current_badge() -> Array:
	if not notice.is_empty() and not docked_in_front(): return ["", "", "", 0]
	if live_activity.is_empty(): return ["", "", "", 0] if duet.in_chat() else brain.badge_state()
	return duet.badge(live_key, live_activity)

# ---------------------------------------------------------------- an agent finished / failed / needs you (from T3)
var notice := {}            # the one being shown: {text, mode, provider, left}
var notices := []

func on_agent_event(e: Dictionary) -> void:
	var provider := String(e.get("provider", ""))
	if not ACCENT.has(provider): provider = "inny"
	var mode := String(e.mode)
	var here: bool = bool(e.get("open", false)) and docked_in_front()
	if here:                                                   # you are looking at this very chat: she celebrates, no need for words
		if mode == "done": brain.set_transient("done", 3.6); fx.check(); fx.sparkles(7); rig.hop(0.04, 0.32); sound("done")
		elif mode == "error": brain.set_transient("error", 3.4); fx.sweat(false); sound("err")
		done_at = t
		return
	if mode != "waiting" and float(e.get("seconds", 0)) < 8.0: return        # blink-and-done runs aren't news
	alert(false)
	if not settings.powiadomienia or settings.hidden or brain.app_cat in GAMES: return
	if plugin and not docked_in_front():                                      # plugin: never outside the Claude window (its taskbar button still flashes)
		sound({"done": "done", "error": "err", "waiting": "call"}[mode]); return   # ...but you hear it
	var pr := String(e.get("project", "")).left(22)
	if pr == "": pr = Duet.LABEL.get(provider, "Agent")
	var text: String = {"done": "%s: gotowe ✓ po %s" % [pr, Brain._mmss(float(e.get("seconds", 0)))], "error": "%s: przerwane, zajrzyj" % pr, "waiting": "%s: czeka na ciebie" % pr}[mode]
	notices.append({"text": text, "mode": mode, "provider": provider, "left": 6.5, "queued": t})
	if notices.size() > 4: notices.pop_front()

func add_notice(text: String, mode: String, sec: float) -> void:
	notices.append({"text": text, "mode": mode, "provider": eff_provider(), "left": sec, "queued": t, "own": true})

func docked_in_front() -> bool: return docked() and int(dockwin.get("v", 0)) == 1

func notice_tick(dt: float) -> void:
	if notice.is_empty():
		while not notices.is_empty() and t - float(notices[0].queued) > 60.0: notices.pop_front()
		if notices.is_empty(): return
		if chat_peek_needed():
			# "w czacie" means in the chat: with another app in front she doesn't come out, she only rings once
			# and tells you when you're back in the chat window (queued notices expire after 60 s)
			var nx: Dictionary = notices[0]
			if not nx.get("rang", false):
				nx.rang = true; sound({"done": "done", "waiting": "call"}.get(nx.mode, "err"), true)
			return
		notice = notices.pop_front()
		notice.said = false; notice.wait = 0.0
		return
	if not notice.said:
		notice.wait += dt
		if hidden_fs and notice.wait > 4.0: end_notice(); return                  # full-screen app: never barge in
		if hidden_fs or pres < 0.6: return
		notice.said = true
		bubble.show_text(notice.text, 3); bubble.hold = 5.0
		brain.set_transient({"done": "happy", "error": "error", "waiting": "waiting"}[notice.mode], 4.0)
		var quiet_snd: bool = notice.get("rang", false)        # already rang while you were in another app
		if notice.mode == "done": fx.check(); fx.sparkles(7); rig.hop(0.045, 0.34); if not quiet_snd: sound("done")
		elif notice.mode == "waiting": fx.bang(); rig.hop(0.035, 0.3); if not quiet_snd: sound("call")
		else: fx.sweat(false); if not quiet_snd: sound("err")
		return
	if not (press or over_her): notice.left -= dt
	if peeking and docked_in_front(): end_notice()                                # you came back to T3 yourself
	elif notice.left <= 0.0: end_notice()

func end_notice() -> void:
	notice = {}

# in "czat" mode she lives inside the app window; with something else in front she has to peek out at the corner of the screen
func chat_peek_needed() -> bool: return not plugin and duet.chat_mode() and docked() and not docked_in_front()

# ---------------------------------------------------------------- presence: she comes when there's work and leaves when it's done
const GAMES := ["lol", "pz", "roblox"]
var pres := 0.0
var done_at := -100.0
var summon_until := 12.0     # seconds on the app clock; a short hello after the start
var peeking := false
var over_her := false
var hit_sent := false
var hit_ping := 0.0

func summon(sec := 30.0) -> void: summon_until = maxf(summon_until, t + sec)

func wanted() -> bool:
	if plugin and not docked_in_front(): return false        # plugin: the Claude window or nowhere
	if press or dragging or (quick and is_instance_valid(quick)): return true
	if peeking: return not notice.is_empty()
	if not notice.is_empty() or t < summon_until or not settings.znika: return true
	if not live_activity.is_empty(): done_at = t; return true
	if over_her: summon(4.0); return true
	if brain.focus_until > brain.now or bubble.active or perch in ["jump", "fly"]: return true
	if not duet.in_chat() and (brain.waiting.size() > 0 or Brain.working(brain.base_emo)): done_at = t; return true
	return t - done_at < 8.0

func pres_y() -> float: return (1.0 - pres) * (1.0 - pres) * 46.0 * float(settings.scale)

var pres_on := false
func presence_tick(dt: float) -> void:
	var on := wanted()
	var before := pres
	pres = clampf(pres + (dt / 0.28 if on else -dt / 0.45), 0.0, 1.0)
	# entrance: pops up with a little spring, a hop and sparkles; exit: shrinks away in a puff
	if before <= 0.0 and pres > 0.0:
		pres_on = true
		if not hidden_fs and not settings.hidden: fx.sparkles(6, ACCENT.get(eff_provider(), ACCENT.claude)); rig.hop(0.045, 0.32)
	elif before > 0.3 and pres <= 0.3 and not on:
		pres_on = false
		if not hidden_fs and not settings.hidden: fx.poof()
	if plugin and not docked_in_front(): pres = 0.0
	if pres == 0.0 and peeking and not on:
		peeking = false; helper_udp.put_packet("peek0".to_utf8_buffer()); bubble.active = false; bubble.alpha = 0.0
	view.modulate.a = pres * pres * (3.0 - 2.0 * pres)
	if not duet.paired:
		view.position = Vector2(0, pres_y())
		var k := pres
		var sc := 1.0
		if pres < 1.0:
			if pres_on:      # ease-out-back: overshoots to ~1.06 and settles
				var c := 1.9; var u := k - 1.0
				sc = lerpf(0.72, 1.0, 1.0 + (c + 1.0) * u * u * u + c * u * u)
			else:
				sc = lerpf(0.78, 1.0, k)
		view.pivot_offset = Vector2(view.size.x * 0.5, view.size.y * 0.92)
		view.scale = Vector2.ONE * sc

func gone() -> bool: return pres <= 0.0

# The window lets every click through; only while the cursor is on her body does the helper make it solid.
func hit_tick(dt: float, mp: Vector2) -> void:
	over_her = false
	if pres > 0.5 and not hidden_fs and not settings.hidden:
		var k := float(settings.scale)
		for actor in ([self, duet.partner] if duet.paired else [self]):
			if actor.on_body((mp - Vector2(get_window().position) - actor.view.position) / (k * actor.view.scale.x)): over_her = true
	var want: bool = over_her or press
	hit_ping -= dt
	if want != hit_sent or (want and hit_ping <= 0.0):
		hit_sent = want; hit_ping = 0.4
		helper_udp.put_packet(("hit1" if want else "hit0").to_utf8_buffer())

func on_body(p: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, Vector2(BASE)).has_point(p): return false
	var pos := func(b: String) -> Vector2: return _proj(rig.skel.get_bone_global_pose(rig.idx[b]).origin)
	if p.distance_to(head_screen()) < 35.0: return true
	var hips: Vector2 = pos.call("hips")
	for seg in [[pos.call("neck"), hips, 21.0], [hips, hips.lerp((pos.call("l_ll") + pos.call("r_ll")) * 0.5, 0.8), 30.0],
			[pos.call("l_ll"), pos.call("l_foot"), 11.0], [pos.call("r_ll"), pos.call("r_foot"), 11.0],
			[pos.call("l_la"), pos.call("l_hand"), 10.0], [pos.call("r_la"), pos.call("r_hand"), 10.0]]:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < seg[2]: return true
	return false

func _exit_tree() -> void:
	if not secondary: duet.stop()

func _ready() -> void:
	if secondary:
		set_process(false); set_process_input(false)
		return
	rng.randomize()
	ROOT = OS.get_executable_path().get_base_dir().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()   # exported: towarzyszka/bin/miu.exe
	DATA = ROOT.path_join("data")
	DirAccess.make_dir_recursive_absolute(DATA)
	var args := OS.get_cmdline_user_args()
	render_mode = args.has("--render") or args.has("--frames")
	if args.has("--quit"):
		var q := PacketPeerUDP.new(); q.set_dest_address("127.0.0.1", PORT)
		q.put_packet('{"e":"_quit"}'.to_utf8_buffer()); get_tree().quit(); return
	if not render_mode:
		if udp.bind(PORT, "127.0.0.1") != OK:
			# the shortcut was clicked while she already runs: call her (and turn the plugin version into the full app)
			if not args.has("--plugin"):
				var call_her := PacketPeerUDP.new(); call_her.set_dest_address("127.0.0.1", PORT)
				call_her.put_packet('{"e":"_set","k":"app","v":1}'.to_utf8_buffer())
			print("Iskra already running"); get_tree().quit(); return
	plugin = args.has("--plugin")
	if not render_mode:                                       # tells the plugin's hook (in Claude's plugin cache) where the app lives
		var la := OS.get_environment("LOCALAPPDATA").replace("\\", "/").path_join("Miu")
		DirAccess.make_dir_recursive_absolute(la)
		var rf := FileAccess.open(la.path_join("root.txt"), FileAccess.WRITE)
		if rf: rf.store_string(ROOT.replace("/", "\\"))
	if not plugin and not render_mode: DirAccess.remove_absolute(DATA.path_join("pauza"))
	helper_udp.set_dest_address("127.0.0.1", HELPER_PORT if not render_mode else 9)
	load_settings()
	load_lines()
	font = load("res://fonts/Nunito-ExtraBold.ttf")
	build_scene()
	if render_mode:
		await get_tree().process_frame
		await run_render(args)
		get_tree().quit(); return
	setup_window()
	setup_tray()
	setup_sounds()
	start_helper()
	duet.monitor()
	brain.on_start()

# ---------------------------------------------------------------- setup
func model_path() -> String:
	for p in [settings.model, ROOT.path_join("godot/model/iskra.vrm"), ROOT.path_join("godot/model/dev/vroid_sample.vrm")]:
		if p != "" and FileAccess.file_exists(p): return p
	return ""

func build_scene() -> void:
	screen = SubViewport.new()
	screen.transparent_bg = true
	screen.own_world_3d = true
	screen.msaa_3d = Viewport.MSAA_4X
	screen.size = Vector2i(Vector2(BASE) * float(settings.scale) * SS)
	screen.size_2d_override = BASE
	screen.size_2d_override_stretch = true
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(screen)
	view = TextureRect.new()
	view.texture = screen.get_texture()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new(); vm.shader = preload("res://shaders/view_premul.gdshader"); view.material = vm
	add_child(view)
	var sil_layer := CanvasLayer.new(); sil_layer.layer = -1; screen.add_child(sil_layer)
	ink_edge = ColorRect.new(); ink_edge.set_anchors_preset(Control.PRESET_FULL_RECT); ink_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new(); sm.shader = preload("res://shaders/silhouette.gdshader"); ink_edge.material = sm
	sil_layer.add_child(ink_edge)
	update_ink()
	var world := Node3D.new(); screen.add_child(world)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	world.add_child(env)
	rig = Rig.new(); world.add_child(rig)
	rig.skip_hair_springs = bool(outfit("loki")) and not OS.get_cmdline_user_args().has("--stock")
	var m := VrmLoader.load_vrm(model_path())
	if m == null:
		push_error("no model"); return
	rig.materials.convert(m)
	rig.setup(m)
	var knee_y: float = rig.rest_g[rig.idx.l_ll].origin.y
	sock_band = Vector2(knee_y + 0.15 - 0.032, knee_y + 0.15 + 0.008)
	skin_uv = Toon.add_rest_height(m, knee_y + 0.15 + 0.04)
	sock_h = float(rig.rest_g[rig.idx.l_foot].origin.y) + 0.072
	sleeve_x = Vector2(absf(float(rig.rest_g[rig.idx.l_la].origin.x)) - 0.07, absf(float(rig.rest_g[rig.idx.l_hand].origin.x)) - 0.012)
	if render_mode or OS.get_cmdline_user_args().has("--render"): print("socks: band ", sock_band, " uv ", skin_uv, " h ", sock_h)
	face.setup(rig.face)
	props = Props.new(); world.add_child(props); props.setup(rig)
	wardrobe = Wardrobe.new(); world.add_child(wardrobe); wardrobe.setup(props)
	curls = Curls.new(); world.add_child(curls); curls.setup(rig, m)
	curls.set_on(bool(settings.loki) and not OS.get_cmdline_user_args().has("--stock"))     # apply_outfit() corrects it per model
	cam = Camera3D.new(); cam.fov = 19.0; world.add_child(cam)
	place_camera()
	# inner ink lines (ink_depth.gdshader)
	var ih := BoneAttachment3D.new(); ih.bone_name = Rig.B.head; rig.skel.add_child(ih)
	var iq := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(2, 2); iq.mesh = qm
	var im := ShaderMaterial.new(); im.shader = preload("res://shaders/ink_depth.gdshader"); im.render_priority = -100
	iq.material_override = im; iq.extra_cull_margin = 16000.0; iq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ih.add_child(iq)
	fx = Fx.new(); fx.app = self; screen.add_child(fx)
	bubble = Bubble.new(); bubble.app = self; screen.add_child(bubble)
	badge = Badge.new(); badge.app = self; screen.add_child(badge)
	var hk := String(settings.wlosy)
	for a in OS.get_cmdline_user_args(): if a.begins_with("--hair="): hk = a.substr(7)
	for a in OS.get_cmdline_user_args(): if a.begins_with("--prov="): settings.provider = a.substr(7)
	set_accent(String(settings.provider))
	set_hair(hk)
	apply_outfit()
	update_ink()
	brain = Brain.new(self)
	brain.tasks_today = int(settings.tasks_today); brain.tasks_date = settings.tasks_date; brain.last_greet = settings.last_greet
	brain.stats = settings.stats if typeof(settings.stats) == TYPE_DICTIONARY else {}
	brain.stats_prev = settings.stats_prev if typeof(settings.stats_prev) == TYPE_DICTIONARY else {}
	set_ui_scale()

func place_camera() -> void:
	var h := rig.height
	var vis := h * 1.42
	var d := vis * 0.5 / tan(deg_to_rad(cam.fov * 0.5))
	var center_y := h * 0.47 + vis * 0.09
	var target := Vector3(0, center_y, 0)
	cam.position = Vector3(0, center_y + d * 0.07, d)
	cam.look_at(target, Vector3.UP)

func set_ui_scale() -> void:
	fx.ui = 1.0; bubble.ui = 1.0

func setup_window() -> void:
	var w := get_window()
	w.transparent_bg = true
	w.borderless = true
	w.always_on_top = true
	w.unfocusable = true
	w.title = "Iskra"
	if FileAccess.file_exists(ROOT.path_join("godot/icon.png")): DisplayServer.set_icon(Image.load_from_file(ROOT.path_join("godot/icon.png")))
	w.size = Vector2i(Vector2(BASE) * float(settings.scale))
	if plugin: w.position = Vector2i(-9000, -9000)            # until the helper has found the Claude window
	elif Vector2i(int(settings.x), int(settings.y)) != Vector2i(-1, -1):
		w.position = Vector2i(int(settings.x), int(settings.y))
	else:
		var r := DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
		w.position = r.position + r.size - w.size - Vector2i(24, 0)
	if not plugin: clamp_to_screen()
	win_prev = Vector2(w.position)
	Engine.max_fps = 60

func clamp_to_screen() -> void:
	var w := get_window()
	var best := -1; var best_d := 1e12
	for i in DisplayServer.get_screen_count():
		var r := DisplayServer.screen_get_usable_rect(i)
		var c := Vector2(w.position) + Vector2(w.size) * 0.5
		var d := Vector2(r.get_center()).distance_to(c)
		if r.has_point(Vector2i(c)): best = i; break
		if d < best_d: best_d = d; best = i
	var rr := DisplayServer.screen_get_usable_rect(best)
	w.position = Vector2i(clampi(w.position.x, rr.position.x - w.size.x / 3, rr.end.x - w.size.x * 2 / 3),
		clampi(w.position.y, rr.position.y - w.size.y / 10, rr.end.y - w.size.y + 10))

func start_helper() -> void:
	var exe := ROOT.path_join("helper/bin/iskra-helper.exe")
	if FileAccess.file_exists(exe):
		OS.create_process(exe, [str(OS.get_process_id())])
	helper_udp.set_dest_address("127.0.0.1", HELPER_PORT)
	if plugin: settings.hidden = false
	if settings.hidden: helper_udp.put_packet("hide".to_utf8_buffer())
	send_dock()

func leave_plugin() -> void:
	if not plugin: return
	plugin = false
	if tray == null: setup_tray()

# plugin version: nothing on screen and nothing happening for 10 min, or no Claude window at all -> leave, 0 MB
func plugin_tick(dt: float) -> void:
	if not plugin: return
	homeless = 0.0 if docked() else homeless + dt
	var busy: bool = not duet.groups.is_empty() or not live_activity.is_empty() or events_received != idle_mark or pres > 0.0 \
		or (quick and is_instance_valid(quick)) or (panel and is_instance_valid(panel)) or brain.focus_until > brain.now
	idle_mark = events_received
	idle_for = 0.0 if busy else idle_for + dt
	if idle_for > 600.0 or homeless > 30.0: save_settings(); get_tree().quit()

# plugin: not a pixel of her outside the Claude window (8 px = the invisible resize border around it)
func keep_inside(p: Vector2) -> Vector2:
	if not plugin or not docked(): return p
	var h := dock_rect(); var ws := Vector2(get_window().size)
	return Vector2(clampf(p.x, h.position.x + 8.0, maxf(h.position.x + 8.0, h.end.x - ws.x - 8.0)),
		clampf(p.y, h.position.y + 8.0, maxf(h.position.y + 8.0, h.end.y - ws.y - 8.0)))

func send_dock() -> void:
	helper_udp.put_packet(("dock2" if plugin else ("dock1" if duet.chat_mode() else "dock0")).to_utf8_buffer())

# ---------------------------------------------------------------- tray / menu
func setup_tray() -> void:
	if plugin: return                                         # the plugin version lives in the Claude window only
	# no native menu any more: right-click (tray or on her) opens the QuickMenu card, left-click on the tray hides/shows
	tray = StatusIndicator.new()
	tray.tooltip = nick
	tray.icon = Icons.avatar(eff_provider())
	add_child(tray)
	tray.pressed.connect(func(btn, pos):
		if btn == MOUSE_BUTTON_LEFT:
			if not settings.hidden and gone(): summon(45.0)      # she only left because the work is done: call her back
			else: toggle_hidden()
		elif btn == MOUSE_BUTTON_RIGHT: open_quick(Vector2i(pos), true))

var quick: QuickMenu
func open_quick(at: Vector2i, from_tray := false) -> void:
	if quick and is_instance_valid(quick): quick.queue_free()
	quick = QuickMenu.new(); quick.app = self
	quick.opened_at = Time.get_ticks_msec() / 1000.0
	var w := get_window()
	quick.setup_place(at, Rect2i() if from_tray or settings.hidden or gone() else Rect2i(w.position, w.size).grow_individual(-w.size.x / 5, 0, -w.size.x / 5, 0))
	add_child(quick)

# kept for the panel: the quick menu refreshes itself, so these just poke it
func build_menu() -> void: refresh_menu()
func refresh_menu() -> void:
	if quick and is_instance_valid(quick): quick.tick_t = 0.0

func maybe_rebuild_menu() -> void:
	if tray == null: return
	var bs: Array = current_badge()
	tray.tooltip = nick + ("" if bs[0] == "" else " - %s %s" % [bs[1], bs[2]])

const SIZES := [75, 100, 125, 150, 200]
# wardrobe: key -> [label, colour]; the first entry is the original painted look
const SHIRTS := {"krem": ["Kremowa", Color("f7efe3")], "biala": ["Biała", Color("fcfcfe")], "czarna": ["Czarna", Color("34303a")],
	"roz": ["Różowa", Color("f7c6d4")], "blekit": ["Błękitna", Color("c3dbf6")], "lawenda": ["Lawendowa", Color("d8ccf4")],
	"mieta": ["Miętowa", Color("c6ecdd")], "miod": ["Miodowa", Color("f4d898")], "granat": ["Granatowa", Color("344575")],
	"terakota": ["Terakota", Color("a84d39")], "fiolet": ["Fioletowa", Color("4a3f9a")]}
const SKIRTS := {"grafit": ["Grafit", Color("4b4456")], "granat": ["Granat", Color("2e3766")], "bordo": ["Bordo", Color("72263a")],
	"czarna": ["Czarna", Color("1f1c22")], "biala": ["Biała", Color("efebf3")], "roz": ["Różowa", Color("eaa6bd")],
	"blekit": ["Błękitna", Color("8fb4e6")], "kasztan": ["Kasztan", Color("61363b")], "fiolet": ["Fiolet", Color("3b3285")],
	"lawenda": ["Lawenda", Color("b4a3e6")], "morski": ["Morska", Color("3f9c86")], "brak": ["Szorty", Color("3a3440")]}
const LEGS := {"czarne": ["Czarne", Color("2d2830")], "biale": ["Białe", Color("f2f0f4")], "szare": ["Szare", Color("77737f")],
	"roz": ["Różowe", Color("f1b9ca")], "granat": ["Granatowe", Color("2c3460")],
	"skarpetki": ["Skarpetki", Color("f8f8fc")]}

# each AI model has its own whole look (hair style, outfit, accessories), not just colours; "stroj" = "auto" follows it,
# "wlasny" = your own picks from the panel (picking any piece switches to it, starting from the current look)
const OUTFIT_KEYS := ["rekawy", "koszulka", "spodniczka", "nogi", "sluchawki", "kokarda", "okulary", "uszka", "choker", "loki", "pletwy", "opaska", "fartuszek", "ogon"]
# every model its own outfit in one colour family, matched to how that AI talks (19.12: "żeby pasowała do osobowości AI"):
# Claude warm and bookish (terracotta dress + apron), ChatGPT clean office helper (white shirt, graphite, headphones),
# Gemini night-sky know-it-all (indigo uniform + glasses), DeepSeek deep-sea maid (whale tail), Qwen polite top student
# (all lavender + bow), Grok sarcastic rebel (black, shorts, choker), other models the curious wildcard (mint + cat ears)
const PROVIDER_STYLE := {
	"claude": {"rekawy": true, "koszulka": "terakota", "spodniczka": "kasztan", "nogi": "skarpetki", "sluchawki": false, "kokarda": false, "okulary": false, "uszka": false, "choker": false, "loki": true, "pletwy": false, "opaska": true, "fartuszek": true, "ogon": false},
	"codex": {"rekawy": true, "koszulka": "biala", "spodniczka": "grafit", "nogi": "czarne", "sluchawki": true, "kokarda": false, "okulary": false, "uszka": false, "choker": false, "loki": true, "pletwy": false, "opaska": false, "fartuszek": false, "ogon": false},
	"gemini": {"rekawy": true, "koszulka": "fiolet", "spodniczka": "fiolet", "nogi": "granat", "sluchawki": false, "kokarda": false, "okulary": true, "uszka": false, "choker": false, "loki": true, "pletwy": false, "opaska": false, "fartuszek": false, "ogon": false},
	"deepseek": {"rekawy": true, "koszulka": "granat", "spodniczka": "granat", "nogi": "skarpetki", "sluchawki": false, "kokarda": false, "okulary": false, "uszka": false, "choker": false, "loki": true, "pletwy": true, "opaska": true, "fartuszek": true, "ogon": true},
	"qwen": {"rekawy": true, "koszulka": "lawenda", "spodniczka": "lawenda", "nogi": "biale", "sluchawki": false, "kokarda": true, "okulary": false, "uszka": false, "choker": false, "loki": true, "pletwy": false, "opaska": false, "fartuszek": false, "ogon": false},
	"grok": {"rekawy": false, "koszulka": "czarna", "spodniczka": "brak", "nogi": "czarne", "sluchawki": false, "kokarda": false, "okulary": false, "uszka": false, "choker": true, "loki": true, "pletwy": false, "opaska": false, "fartuszek": false, "ogon": false},
	"inny": {"rekawy": false, "koszulka": "mieta", "spodniczka": "morski", "nogi": "skarpetki", "sluchawki": false, "kokarda": false, "okulary": false, "uszka": true, "choker": false, "loki": true, "pletwy": false, "opaska": false, "fartuszek": false, "ogon": false},
}

func outfit(k: String):
	if paired_theme: return PROVIDER_STYLE.claude[k]
	if String(settings.get("stroj", "auto")) == "auto":
		var st: Dictionary = PROVIDER_STYLE.get(eff_provider(), PROVIDER_STYLE.claude)
		return st[k]
	return settings[k]

# called before a manual change: freeze the current model look into your own settings
func own_outfit() -> void:
	if String(settings.get("stroj", "auto")) != "auto": return
	for k in OUTFIT_KEYS: settings[k] = outfit(k)
	settings.stroj = "wlasny"

func apply_outfit() -> void:
	if props == null: return
	var sh: Array = SHIRTS.get(String(outfit("koszulka")), SHIRTS.krem)
	var lg: Array = LEGS.get(String(outfit("nogi")), LEGS.czarne)
	rig.materials.set_outfit(sh[1], String(outfit("koszulka")) != "krem", lg[1], String(outfit("nogi")) != "czarne")
	var socks := String(outfit("nogi")) == "skarpetki"
	rig.materials.set_socks(socks, sock_h, sock_band, skin_uv)
	rig.materials.set_sleeves(bool(outfit("rekawy")), sleeve_x, (SHIRTS.get(String(outfit("koszulka")), SHIRTS.krem) as Array)[1])
	rig.materials.set_top_details(bool(outfit("rekawy")))
	if wardrobe:
		wardrobe.set_sleeves(bool(outfit("rekawy")), sh[1])
		wardrobe.set_parts(bool(outfit("pletwy")), bool(outfit("opaska")), bool(outfit("fartuszek")) and String(outfit("spodniczka")) != "brak", bool(outfit("ogon")), socks)
	var sk := String(outfit("spodniczka"))
	props.set_skirt(sk != "brak")
	if sk != "brak": props.set_skirt_color((SKIRTS.get(sk, SKIRTS.grafit) as Array)[1])
	props.set_ears(bool(outfit("uszka")) or OS.get_cmdline_user_args().has("--ears"))
	props.set_choker(bool(outfit("choker")))
	props.set_headphones(bool(outfit("sluchawki")))
	props.set_hairbow(bool(outfit("kokarda")))
	props.set_glasses_always(bool(outfit("okulary")))
	if curls and curls.on != (bool(outfit("loki")) and not OS.get_cmdline_user_args().has("--stock")):
		curls.set_on(not curls.on); rig.set_hair_springs(not curls.on)

const FLAGS := {11: "apps", 12: "okna", 13: "rzut", 14: "przypomnienia", 16: "miga", 17: "przybiega", 18: "plakietka", 19: "uszka", 20: "choker", 21: "loki", 22: "eko"}
# hair colour options: [label, hue shift, sat mul, val mul, outline colour, tip colour, curls base, curls streak]
const HAIR := {
	"chatgpt": ["Grafit i zieleń (styl ChatGPT)", 0.0, 0.18, 0.55, Color(0.06, 0.1, 0.09), Color(0.1, 0.76, 0.49, 0.9), Color("283d43"), Color("72ebc6")],
	"gemini": ["Błękit i fiolet (styl Gemini)", 0.6, 0.95, 1.5, Color(0.1, 0.12, 0.32), Color(0.72, 0.55, 0.94, 0.9), Color("4a7cf0"), Color("b88cf2")],
	"claude": ["Terakota i złoto (styl Claude)", -0.008, 1.15, 1.45, Color(0.3, 0.1, 0.05), Color(1.0, 0.74, 0.3, 1.0), Color("d66a42"), Color("f7bb55")],
	"deepseek": ["Głębia i błękit (styl DeepSeek)", 0.6, 0.85, 1.05, Color(0.07, 0.1, 0.3), Color(0.5, 0.82, 1.0, 0.9), Color("2e427d"), Color("91d7ff")],
	"qwen": ["Lawenda (styl Qwen)", 0.69, 0.7, 1.45, Color(0.2, 0.12, 0.36), Color(0.86, 0.8, 1.0, 0.85), Color("7b5cd6"), Color("cdbfff")],
	"grok": ["Czerń i srebro (styl Grok)", 0.0, 0.05, 0.32, Color(0.05, 0.05, 0.06), Color(0.85, 0.87, 0.92, 0.9), Color("26272b"), Color("dcdfe6")],
	"kasztan": ["Kasztan i karmel", 0.0, 1.0, 1.0, Color(0.23, 0.15, 0.17), Color(0.84, 0.55, 0.33, 0.85), Color("6e4232"), Color("c88a57")],
	"limonka": ["Zielono-złote", 0.21, 1.15, 1.7, Color(0.12, 0.25, 0.1), Color(1.0, 0.86, 0.25, 1.0), Color("74b43c"), Color("f3d743")],
	"sakura": ["Różowe sakura", -0.1, 0.75, 1.55, Color(0.42, 0.22, 0.3), Color(1.0, 0.86, 0.9, 0.7), Color("e58aa7"), Color("fbd0dc")],
	"srebro": ["Srebrne", 0.55, 0.12, 1.8, Color(0.3, 0.3, 0.36), Color(0.75, 0.82, 1.0, 0.6), Color("aab2c6"), Color("eef1f8")],
	"noc": ["Granatowa noc", 0.58, 0.7, 0.6, Color(0.1, 0.1, 0.18), Color(0.35, 0.45, 0.85, 0.8), Color("2b3466"), Color("5d77cf")],
	"miedz": ["Miedziane", -0.02, 1.3, 1.25, Color(0.35, 0.14, 0.08), Color(1.0, 0.7, 0.35, 0.8), Color("b0502a"), Color("ef9d4f")],
	"mieta": ["Miętowe", 0.4, 0.6, 1.5, Color(0.14, 0.3, 0.28), Color(0.8, 1.0, 0.95, 0.6), Color("58b9a0"), Color("c9f1e3")],
	"blond": ["Złoty blond", 0.03, 0.9, 1.9, Color(0.4, 0.3, 0.15), Color(1.0, 0.95, 0.75, 0.6), Color("e2ae48"), Color("fbe6a2")],
}
const HAIR_ORDER := ["auto", "claude", "chatgpt", "gemini", "deepseek", "qwen", "grok", "kasztan", "limonka", "sakura", "srebro", "noc", "miedz", "mieta", "blond"]
# accent colour per AI provider (hair clip, bubble border, badge, "needs you" glow) - the look itself stays the same
const ACCENT := {"claude": Color("d97757"), "codex": Color("10a37f"), "gemini": Color("4c8df6"), "deepseek": Color("4d6bfe"),
	"qwen": Color("7c6cf0"), "grok": Color("c9ced8"), "inny": Color("3fb8a0")}

# settings over UDP ({"e":"_set","k":..,"v":..}) - used by tools/iskra.js, i.e. by Claude when you ask it to change her
func apply_set(k: String, v) -> void:
	match k:
		"scale": set_scale_pct(clampi(int(v), 50, 300))
		"hidden": if bool(v) != bool(settings.hidden): toggle_hidden()
		"quiet", "sound", "apps", "okna", "rzut", "przypomnienia", "miga", "przybiega", "znika", "powiadomienia", "styl_claude", "glos", "kontur":
			settings[k] = bool(v)
			if k == "quiet": settings.gadatliwosc = 0 if settings.quiet else maxi(2, int(settings.gadatliwosc))
			save_settings()
			if k == "okna" and not settings.okna and perch != "": leave_perch()
			if k == "kontur": update_ink()
		"reload": load_lines(); brain.on_reload()
		"wlosy": if String(v) == "auto" or HAIR.has(String(v)): settings.wlosy = String(v); set_hair(settings.wlosy); save_settings()
		"plakietka", "miga", "przybiega": settings[k] = bool(v); save_settings()
		"koszulka", "spodniczka", "nogi":
			var tbl: Dictionary = {"koszulka": SHIRTS, "spodniczka": SKIRTS, "nogi": LEGS}[k]
			if tbl.has(String(v)):
				own_outfit(); settings[k] = String(v); apply_outfit(); save_settings()
				brain.set_transient("giggle", 1.2); fx.sparkles(5)
		"rekawy", "sluchawki", "kokarda", "okulary", "uszka", "choker", "loki", "pletwy", "opaska", "fartuszek", "ogon":
			own_outfit(); settings[k] = bool(v); apply_outfit(); save_settings()
			if bool(v): brain.set_transient("giggle", 1.2); fx.sparkles(5)
		"stroj":
			if String(v) == "auto" or String(v) == "wlasny": settings.stroj = String(v); apply_outfit(); save_settings()
		"model", "prov_lock":
			var pv := String(v).to_lower().replace("chatgpt", "codex").replace("openai", "codex").replace("auto", "")
			if pv == "" or ACCENT.has(pv): settings.prov_lock = pv; save_settings(); apply_theme()
		"gadatliwosc":
			settings.gadatliwosc = clampi(int(v), 0, 3); settings.quiet = settings.gadatliwosc == 0; save_settings()
		"osobowosc":
			if String(v) == "iskra" or FileAccess.file_exists(ROOT.path_join("godot/data/osobowosci/%s.json") % String(v)):
				settings.osobowosc = String(v); save_settings(); load_lines(); brain.on_reload()
		"remind": if typeof(v) == TYPE_ARRAY and v.size() >= 1: brain.add_reminder(clampf(float(v[0]), 0.1, 1440.0), String(v[1]) if v.size() > 1 else "")
		"panel": open_panel()
		"quick":
			if bool(v): open_quick(get_window().position + Vector2i(get_window().size.x / 2, 120))
			elif quick and is_instance_valid(quick): quick.queue_free()
		"duet":
			settings.duet = bool(v); duet.sync(); save_settings()
		"eko": settings.eko = bool(v); save_settings()
		"focus": if float(v) > 0: brain.start_focus(float(v))
		else: brain.stop_focus()
		"perch": start_perch(true)
		"dock":
			apply_set("gdzie", "czat" if bool(v) else "wszedzie")
		"app":                                       # the desktop shortcut was clicked
			leave_plugin(); save_settings(); send_dock(); summon(45.0)
			if settings.hidden: toggle_hidden()
			if not duet.chat_mode() and not dockwin.is_empty(): dockwin = {}; undock()
		"gdzie":
			if not String(v) in ["czat", "wszedzie"] or (String(v) == "czat") == duet.chat_mode(): return
			leave_plugin()                           # "everywhere" is what the app version is for
			settings.gdzie = String(v); save_settings(); send_dock(); summon(10.0)
			if not duet.chat_mode() and not dockwin.is_empty():
				dockwin = {}; undock()
		"summon": summon(float(v) if float(v) > 1.0 else 30.0)
		"pos":
			if typeof(v) == TYPE_ARRAY and perch == "":
				get_window().position = Vector2i(int(v[0]), int(v[1])); clamp_to_screen()
				settings.x = get_window().position.x; settings.y = get_window().position.y; save_settings()
		"summary": brain.show_summary()
		"home": if perch != "": leave_perch()
		"throw": if perch == "" and typeof(v) == TYPE_ARRAY: start_fly(Vector2(float(v[0]), float(v[1])))

# provider -> its look (hair pair, eye colour); accent colour comes from ACCENT
const PROVIDER_LOOK := {"claude": "claude", "codex": "chatgpt", "gemini": "gemini", "deepseek": "deepseek", "qwen": "qwen", "grok": "grok", "inny": "mieta"}
const IRIS := {"chatgpt": 0.36, "gemini": 0.59, "deepseek": 0.52, "qwen": 0.7, "grok": 0.55, "noc": 0.55, "mieta": 0.36, "limonka": 0.12}   # hue shift from amber

func set_hair(key: String) -> void:
	if key == "auto": key = PROVIDER_LOOK.get(eff_provider(), "claude")
	rig.materials.set_iris(float(IRIS.get(key, 0.0)))
	var h: Array = HAIR.get(key, HAIR.kasztan)
	rig.materials.set_hair(Vector3(h[1], h[2], h[3]), h[4], h[5])
	if curls: curls.set_colors(h[6], h[7], h[4])
	rig.materials.set_hair_colors(h[6], h[7], true)
	var b := Color("8d604b")                       # ears follow the hair colour (same HSV shift as the shader)
	props.set_ear_color(Color.from_hsv(fposmod(b.h + float(h[1]), 1.0), clampf(b.s * float(h[2]), 0, 1), clampf(b.v * float(h[3]), 0, 1)))

# provider detected from the hooks (or remembered); prov_lock = picked by hand in the panel
func set_accent(provider: String) -> void:
	if provider != String(settings.provider) and ACCENT.has(provider):
		settings.provider = provider; save_settings()
	apply_theme()

func eff_provider() -> String:
	if live_provider != "" and (settings.prov_lock == "" or paired_theme): return live_provider
	return String(settings.prov_lock) if String(settings.prov_lock) != "" else String(settings.provider)

# outfit details per model: acc = painted dress accent, trim/collar/hem/stripe = painted maid details, band = headdress,
# prop = clip / bow / hem / choker tag, tint = holo keyboard, clip/clip_line = star hair clip (mint = ChatGPT's flower clip)
const THEME := {
	"claude": {"acc": Color("914633"), "trim": Color("e0b352"), "collar": Color("fff0d9"), "hem": Color("633139"), "stripe": Color("733b32"), "band": Color("62353b"), "prop": Color("e2b24a"), "tint": Color("ffbc7a"), "clip": Color("ffdf8a"), "clip_line": Color("8e4924"), "mint": false},
	"codex": {"acc": Color("227566"), "trim": Color("47c5aa"), "collar": Color("344951"), "hem": Color("284249"), "stripe": Color("293880"), "band": Color("26337a"), "prop": Color("41cba5"), "tint": Color("64f0cb"), "clip": Color("9fc0ff"), "clip_line": Color("1f2e6b"), "mint": true},
	"deepseek": {"acc": Color("3f63c9"), "trim": Color("e0b352"), "collar": Color("f7f7ff"), "hem": Color("8cb8fa"), "stripe": Color("293880"), "band": Color("26337a"), "prop": Color("e2b24a"), "tint": Color("70cfff"), "clip": Color("9fc0ff"), "clip_line": Color("1f2e6b"), "mint": false},
	"gemini": {"acc": Color("5a4cc0"), "trim": Color("c9b8ff"), "collar": Color("f1edff"), "hem": Color("7b6ae0"), "stripe": Color("2a2470"), "band": Color("2e2870"), "prop": Color("b8a4ff"), "tint": Color("a9b8ff"), "clip": Color("d6c8ff"), "clip_line": Color("3b2f8f"), "mint": false},
	"qwen": {"acc": Color("8a6fe0"), "trim": Color("ffffff"), "collar": Color("fbf9ff"), "hem": Color("7b5cd6"), "stripe": Color("6a50c4"), "band": Color("5a45a8"), "prop": Color("8a6fe0"), "tint": Color("cdbfff"), "clip": Color("e6dcff"), "clip_line": Color("5a45a8"), "mint": false},
	"grok": {"acc": Color("55585f"), "trim": Color("c9ced8"), "collar": Color("2a2a30"), "hem": Color("3a3b42"), "stripe": Color("1c1c20"), "band": Color("1f1f24"), "prop": Color("c9ced8"), "tint": Color("dcdfe6"), "clip": Color("dcdfe6"), "clip_line": Color("3a3b42"), "mint": false},
	"inny": {"acc": Color("2f8f78"), "trim": Color("f2fffb"), "collar": Color("f2fffb"), "hem": Color("2d6f61"), "stripe": Color("2d6f61"), "band": Color("2d6f61"), "prop": Color("3fb8a0"), "tint": Color("8ff0d6"), "clip": Color("c9fff0"), "clip_line": Color("2d6f61"), "mint": false},
}

var morph_t := -1.0          # >= 0 while she spins into another model's outfit
var morph_swapped := false
var morph_base := 0.0
var shown_look := ""
const MORPH_TIME := 0.95

func apply_theme() -> void:
	var p := eff_provider()
	if shown_look != "" and p != shown_look and can_morph():
		if morph_t < 0.0:
			morph_t = 0.0; morph_swapped = false; morph_base = rig.model.rotation.y
			rig.hop(0.07, MORPH_TIME * 0.8); fx.sparkles(6); sound("morph")
		if not morph_swapped: return             # the swap itself happens halfway through the spin (morph_tick)
	apply_theme_now()

func can_morph() -> bool:
	return not render_mode and brain != null and t > 3.0 and not settings.hidden and not gone() and not hidden_fs and rig.model != null

func morph_tick(dt: float) -> void:
	if morph_t < 0.0: return
	morph_t += dt
	var k := clampf(morph_t / MORPH_TIME, 0.0, 1.0)
	var e := k * k * k * (k * (k * 6.0 - 15.0) + 10.0)          # smootherstep: slow start, fast middle, soft landing
	rig.model.rotation.y = morph_base + TAU * e
	if not morph_swapped and k >= 0.5:
		morph_swapped = true
		apply_theme_now(); fx.poof()
	if k >= 1.0:
		rig.model.rotation.y = morph_base; morph_t = -1.0
		fx.sparkles(10, ACCENT.get(eff_provider(), ACCENT.claude)); rig.hop(0.03, 0.25)

func apply_theme_now() -> void:
	shown_look = eff_provider()
	if tray: tray.icon = Icons.avatar(eff_provider())
	apply_outfit()
	var c: Color = ACCENT.get(eff_provider(), ACCENT.claude)
	if curls: set_hair("auto" if paired_theme else String(settings.wlosy))
	var th: Dictionary = THEME.get(eff_provider(), THEME.deepseek)
	props.set_accent(th.prop)
	props.set_palette(th)
	wardrobe.set_headband_color(th.band)
	bubble.BORDER = c; badge.accent = c
	rig.materials.set_accent(th.acc, true)
	for k in ["trim", "collar", "hem", "stripe"]: rig.materials.set_all(k + "_col", th[k])
	rig.materials.set_all("glow_color", c.lightened(0.25))

func feet_screen() -> Vector2:
	var a := _proj(rig.skel.get_bone_global_pose(rig.idx.l_foot).origin)
	var b := _proj(rig.skel.get_bone_global_pose(rig.idx.r_foot).origin)
	return (a + b) * 0.5

func toggle_hidden() -> void:
	settings.hidden = not settings.hidden
	helper_udp.put_packet(("hide" if settings.hidden else "show").to_utf8_buffer())
	if not settings.hidden: get_window().show(); summon(20.0)
	save_settings()

# black anime line on every part (shader globals, so both duet girls and all props follow); off = soft tinted lines
var ink_edge: ColorRect
func update_ink() -> void:
	for girl in [self, duet.partner]:
		if girl and girl.ink_edge: girl.ink_edge.visible = bool(settings.get("kontur", true))
	get_tree().set_group("ink_only", "visible", bool(settings.get("kontur", true)))
	RenderingServer.global_shader_parameter_set("ink_on", 1.0 if bool(settings.get("kontur", true)) else 0.0)
	RenderingServer.global_shader_parameter_set("ink_px", maxf(1.3, 1.5 * float(settings.scale)))      # render-target px (2x supersampled)

func set_scale_pct(p: int) -> void:
	settings.scale = p / 100.0
	var w := get_window()
	var bottom := w.position + w.size
	w.size = Vector2i(Vector2(BASE) * float(settings.scale))
	w.position = Vector2i(bottom.x - w.size.x, bottom.y - w.size.y)
	screen.size = Vector2i(Vector2(w.size) * SS)
	update_ink()
	if duet.partner: duet.partner.screen.size = screen.size
	if perch == "": clamp_to_screen()
	if perch == "": settings.x = w.position.x; settings.y = w.position.y
	save_settings()

const RUN_KEY := "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"
func autostart_on() -> bool:
	var out := []
	OS.execute("reg", ["query", RUN_KEY, "/v", "Iskra"], out, true)
	return out.size() > 0 and String(out[0]).contains("Iskra")

func set_autostart(on: bool) -> void:
	var out := []
	if on:
		var cmd := "\"%s\"" % ROOT.path_join("Iskra.vbs").replace("/", "\\")
		OS.execute("reg", ["add", RUN_KEY, "/v", "Iskra", "/t", "REG_SZ", "/d", "wscript.exe " + cmd, "/f"], out, true)
	else:
		OS.execute("reg", ["delete", RUN_KEY, "/v", "Iskra", "/f"], out, true)

func quit_app() -> void:
	save_settings()
	if plugin:                                                   # you closed her yourself: the plugin leaves her off until tomorrow
		var f := FileAccess.open(DATA.path_join("pauza"), FileAccess.WRITE)
		if f: f.store_string("wylaczona recznie, plugin nie wlacza do jutra")
	get_tree().quit()

# ---------------------------------------------------------------- sounds (gentle, generated, default OFF)
# Plucked-string synthesis (Karplus-Strong): each note is a short noise burst ringing through a tuned delay line, so it
# sounds like a kalimba / music box, not a beep. Small random detune, timing and loudness per note, a touch of room.
# Built on first use (sound is off by default, so most starts never pay for it).
const NOTE := {"C5": 523.25, "D5": 587.33, "E5": 659.26, "G5": 783.99, "A5": 880.0, "C6": 1046.5, "D6": 1174.66, "E6": 1318.51, "G6": 1567.98, "A4": 440.0, "F4": 349.23, "D4": 293.66}
const SOUND_SPEC := {
	"done": [["C5", 0.0, 0.8], ["E5", 0.11, 0.7], ["G5", 0.22, 0.75], ["C6", 0.36, 0.6]],
	"yay": [["G5", 0.0, 0.7], ["C6", 0.09, 0.75]],
	"call": [["E5", 0.0, 0.75], ["A5", 0.14, 0.8], ["E5", 0.42, 0.55], ["A5", 0.56, 0.6]],
	"err": [["A4", 0.0, 0.7], ["F4", 0.16, 0.6]],
	"morph": [["C5", 0.0, 0.5], ["D5", 0.05, 0.5], ["E5", 0.1, 0.55], ["G5", 0.15, 0.55], ["A5", 0.2, 0.6], ["C6", 0.25, 0.6], ["E6", 0.31, 0.55]],
}
func setup_sounds() -> void:
	player = AudioStreamPlayer.new()
	add_child(player)
	player.volume_db = -12.0
	voice = Voice.new(); voice.app = self; add_child(voice)

# she reads the bubble aloud (bubble.gd calls this for every line); same rules as sound() plus its own toggle
func voice_on() -> bool:
	return voice != null and settings.sound and bool(settings.get("glos", true)) and not render_mode and not hidden_fs and not (brain.app_cat in GAMES)
func speak(text: String) -> void:
	if voice_on(): voice.speak(text)
	elif voice: voice.stop()

func _make_sound(n: String) -> AudioStreamWAV:
	if n == "pop": return _bloop()
	var rate := 22050
	var spec: Array = SOUND_SPEC.get(n, SOUND_SPEC.yay)
	var last := 0.0
	for nt in spec: last = maxf(last, float(nt[1]))
	var total := int((last + 1.1) * rate)
	var buf := PackedFloat32Array(); buf.resize(total)
	var rng := RandomNumberGenerator.new()
	for nt in spec:
		var f: float = NOTE[nt[0]] * pow(2.0, rng.randf_range(-6.0, 6.0) / 1200.0)           # +-6 cents: not machine-perfect
		var start := int((float(nt[1]) + rng.randf_range(0.0, 0.012)) * rate)
		_pluck(buf, start, f, float(nt[2]) * rng.randf_range(0.85, 1.0), rate, rng)
	_room(buf, rate)
	return _to_wav(buf, rate)

func _pluck(buf: PackedFloat32Array, start: int, f: float, vel: float, rate: int, rng: RandomNumberGenerator) -> void:
	var period := maxi(2, int(round(rate / f)))
	var line := PackedFloat32Array(); line.resize(period)
	var prev := 0.0
	for i in period:                                     # soft, slightly low-passed excitation = rounder attack
		var x := rng.randf_range(-1.0, 1.0)
		prev = prev * 0.45 + x * 0.55
		line[i] = prev
	var n := mini(buf.size() - start, int(1.0 * rate))
	var idx := 0
	for i in n:
		var cur := line[idx]
		var nxt := line[(idx + 1) % period]
		line[idx] = (cur + nxt) * 0.5 * 0.9965          # loss: bright attack that mellows as it rings
		idx = (idx + 1) % period
		var env := minf(1.0, i / 30.0)
		buf[start + i] += (cur + sin(TAU * f * 2.0 * i / rate) * 0.08 * exp(-i / (rate * 0.08))) * env * vel * 0.5

func _room(buf: PackedFloat32Array, rate: int) -> void:
	for tap in [[0.043, 0.22], [0.071, 0.15], [0.113, 0.09]]:   # a few soft early reflections, like a small room
		var d := int(float(tap[0]) * rate)
		for i in range(buf.size() - 1, d - 1, -1): buf[i] += buf[i - d] * float(tap[1])

func _bloop() -> AudioStreamWAV:
	# a water-drop "blip": a short sine whose pitch falls quickly, no edges
	var rate := 22050
	var n := int(0.11 * rate)
	var buf := PackedFloat32Array(); buf.resize(n)
	var ph := 0.0
	for i in n:
		var tt := float(i) / rate
		var f := 520.0 + 700.0 * exp(-tt * 45.0)
		ph += TAU * f / rate
		buf[i] = sin(ph) * minf(1.0, i / 40.0) * exp(-tt * 38.0) * 0.8
	return _to_wav(buf, rate)

func _to_wav(buf: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var peak := 0.001
	for v in buf: peak = maxf(peak, absf(v))
	var g := 0.7 / peak
	var data := PackedByteArray(); data.resize(buf.size() * 2)
	var fade := int(0.05 * rate)
	for i in buf.size():
		var e := minf(1.0, float(buf.size() - i) / fade)
		data.encode_s16(i * 2, int(clampf(buf[i] * g * e, -1, 1) * 26000))
	var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = rate; s.data = data
	return s

func sound(n: String, offscreen := false) -> void:
	if not settings.sound or render_mode or (hidden_fs and not offscreen) or brain.app_cat in GAMES: return       # works with bubbles off too
	if not sounds.has(n):
		if n != "pop" and not SOUND_SPEC.has(n): return
		sounds[n] = _make_sound(n)
	player.stream = sounds[n]; player.play()

# ---------------------------------------------------------------- speech
func lines_path() -> String:
	# user override in towarzyszka/data, else the shipped godot/data file (both editable; watched for changes)
	var p := DATA.path_join("osobowosc.json")
	return p if FileAccess.file_exists(p) else ROOT.path_join("godot/data/osobowosc.json")

func load_lines() -> void:
	var j = JSON.parse_string(FileAccess.get_file_as_string(lines_path()))
	if typeof(j) != TYPE_DICTIONARY:
		push_warning("osobowosc.json is not valid JSON - keeping the previous lines")
		if lines.is_empty(): j = JSON.parse_string(FileAccess.get_file_as_string(ROOT.path_join("godot/data/osobowosc.json")))
		else: return
	lines = (j.get("linie", {}) as Dictionary).duplicate() if typeof(j) == TYPE_DICTIONARY else {}
	if typeof(j) == TYPE_DICTIONARY and String(j.get("imie", "")).strip_edges() != "": nick = String(j.imie).strip_edges().left(16)
	# personality preset = overrides of some categories on top of the base file (godot/data/osobowosci/<key>.json)
	var pk := String(settings.get("osobowosc", "iskra"))
	if pk != "iskra":
		var pj = JSON.parse_string(FileAccess.get_file_as_string(ROOT.path_join("godot/data/osobowosci/%s.json") % pk))
		if typeof(pj) == TYPE_DICTIONARY:
			for k in (pj.get("linie", {}) as Dictionary): lines[k] = pj.linie[k]

func pick_line(cat: String, n: int, proj: String) -> String:
	if not lines.has(cat): return ""
	var arr: Array = lines[cat]
	if arr.is_empty(): return ""
	var i := rng.randi() % arr.size()
	if arr.size() > 1:
		for g in 20:
			if i != int(line_last.get(cat, -1)) and arr[i] != line_last.get("_last", ""): break
			i = rng.randi() % arr.size()
	line_last[cat] = i; line_last["_last"] = arr[i]
	var pr := proj if proj.strip_edges() != "" else "projekt"
	if pr.length() > 18: pr = pr.substr(0, 17) + "…"
	return String(arr[i]).replace("{p}", pr).replace("{n}", str(n))

func say(cat: String, prio: int, n: int, proj: String) -> void:
	if settings.quiet and not render_mode: return
	# gadatliwość 1 = only important lines, 2 = normal, 3 = chatty (handled in brain: shorter idle-chat gaps)
	if int(settings.gadatliwosc) <= 1 and prio <= 1 and not render_mode and rng.randf() > 0.3: return
	if bubble.busy() and bubble.prio > prio: return
	var l := pick_line(cat, n, proj)
	if l == "": return
	bubble.show_text(l, prio)
	if prio >= 3 or not voice_on(): sound("call" if prio >= 3 else "pop")

# ---------------------------------------------------------------- emotion
func on_emotion(e: String) -> void:
	emo = e
	emo_def = Emo.get_def(e)
	rig.set_pose(emo_def.get("pose", {}), emo_def.get("stiff", 13.0))
	face.set_expr(emo_def.get("face", "soft"))
	if rig.gesture != emo_def.get("gesture", ""):
		rig.gesture = emo_def.get("gesture", ""); rig.gesture_t = 0.32 if secondary and rig.gesture == "type" else 0.0
	props.want(emo_def.get("props", []))
	rig.look_target = emo_def.get("look", Vector2.ZERO)

# ---------------------------------------------------------------- screen-space helpers (screen viewport coords, BASE units)
func _proj(p: Vector3) -> Vector2:
	if cam == null: return Vector2.ZERO
	# unproject gives coords in the viewport's visible rect (size_2d_override = BASE when set) -> normalise to BASE units
	return cam.unproject_position(rig.skel.to_global(p)) * (Vector2(BASE) / screen.get_visible_rect().size)

func head_screen() -> Vector2:
	return _proj(rig.skel.get_bone_global_pose(rig.idx.head).origin + Vector3(0, 0.08, 0.02))

# where on her body the click landed (BASE units): cheek poke, ahoge flick, skirt/tail tug, else generic
func click_zone() -> String:
	var w := get_window()
	var local := (Vector2(DisplayServer.mouse_get_position()) - Vector2(w.position) - view.position) / (float(settings.scale) * view.scale.x)
	for c in cheeks_screen(): if local.distance_to(c) < 13.0: return "cheek"
	if local.distance_to(head_top_screen()) < 16.0: return "ahoge"
	var hips := _proj(rig.skel.get_bone_global_pose(rig.idx.hips).origin)
	if local.y > hips.y + 6.0 and local.y < feet_screen().y - 40.0: return "skirt"
	return ""

func head_top_screen() -> Vector2:
	return _proj(rig.skel.get_bone_global_pose(rig.idx.head).origin + Vector3(0, 0.29, 0.0))

func cheeks_screen() -> Array:
	# from the head bone (VRoid eye bones sit off-centre, which put one blush on the eye)
	var hp: Transform3D = rig.skel.get_bone_global_pose(rig.idx.head)
	var rest: Transform3D = rig.rest_g[rig.idx.head]
	var d: Basis = hp.basis * rest.basis.inverse()          # head rotation relative to T-pose, in model axes
	return [_proj(hp.origin + d * Vector3(0.041, 0.035, 0.074)), _proj(hp.origin + d * Vector3(-0.041, 0.035, 0.074))]

func mug_screen() -> Vector2:
	if not props.items.mug.node.visible: return Vector2.ZERO
	return _proj(props.items.mug.node.position + Vector3(0, 0.05, 0))

func screen_size() -> Vector2: return Vector2(BASE)

func cursor_recent() -> bool: return not render_mode and t - cursor_moved_at < 3.0

func cursor_dir() -> Vector2:
	var w := get_window()
	var k := float(settings.scale)
	var head := Vector2(w.position) + view.position + head_screen() * k * view.scale.x
	var d := Vector2(DisplayServer.mouse_get_position()) - head
	return Vector2(clampf(d.x / 320.0, -1, 1), clampf(-d.y / 320.0, -1, 1))

func dir_to_screen(pt: Vector2) -> Vector2:
	var w := get_window()
	var head := Vector2(w.position) + head_screen() * float(settings.scale)
	var d := pt - head
	return Vector2(clampf(d.x / 600.0, -0.8, 0.8), clampf(-d.y / 600.0, -0.5, 0.5))

func cursor_idle() -> float: return t - cursor_moved_at

# ---------------------------------------------------------------- per frame
func _process(dt: float) -> void:
	if render_mode or brain == null: return
	t += dt
	var t0 := Time.get_ticks_usec()
	poll_udp()
	duet.monitor()
	duet.sync()
	notice_tick(dt)
	plugin_tick(dt)
	dock_ping -= dt
	if dock_ping <= 0.0: dock_ping = 2.0; send_dock()       # helper may start after us: keep telling it
	if hidden_fs or settings.hidden:
		brain.now += dt
		screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if duet.paired: duet.partner.screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		Engine.max_fps = 60 if quick and is_instance_valid(quick) or panel and is_instance_valid(panel) else 10
		brain.reminder_tick(); brain.focus_tick(dt)
		if docked() and not dragging and dock_rect().position.x > -20000.0:
			set_win_pos(dock_target()); dock_prev = dock_rect()
		pres = 0.0 if chat_peek_needed() else pres
		if hit_sent: hit_tick(dt, Vector2.INF)
		status_t += dt
		if status_t > 2.0: status_t = 0.0; write_status(); maybe_rebuild_menu()
		return
	presence_tick(dt)
	if gone():
		# nothing to show: no rendering, no mouse, just listen for work a few times a second
		brain.now += dt
		screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if duet.paired: duet.partner.screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
		Engine.max_fps = 60 if quick and is_instance_valid(quick) or panel and is_instance_valid(panel) else 10
		brain.reminder_tick(); brain.focus_tick(dt)
		if hit_sent: hit_tick(dt, Vector2.INF)
		if docked() and dock_rect().position.x > -20000.0: set_win_pos(dock_target()); dock_prev = dock_rect()
		status_t += dt
		if status_t > 2.0: status_t = 0.0; write_status(); maybe_rebuild_menu()
		return
	if screen.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if duet.paired: duet.partner.screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		win_prev = Vector2(get_window().position)
		win_vel = Vector2.ZERO
		rig.drag_vel = Vector2.ZERO
		dt = minf(dt, 0.05)
	var mp := Vector2(DisplayServer.mouse_get_position())
	if mp.distance_to(cursor_last) > 3.0: cursor_last = mp; cursor_moved_at = t
	hit_tick(dt, mp)
	# demo mode: cycle all emotions
	if demo_i >= 0:
		demo_t -= dt
		if demo_t <= 0.0:
			var all := ALL_EMOS
			if demo_i >= all.size(): demo_i = -1; brain.forced = ""
			else:
				brain.forced = all[demo_i]; demo_t = 3.2; demo_say(all[demo_i]); demo_i += 1
	step(dt)
	duet.step(dt)
	# petting: cursor over head
	var w := get_window()
	var k := float(settings.scale)
	for actor in ([self, duet.partner] if duet.paired else [self]):
		var local: Vector2 = (mp - Vector2(w.position) - actor.view.position) / (k * actor.view.scale.x)
		actor.brain.on_hover(local, local.distance_to(actor.head_screen()) < 34.0 and not press and pres > 0.5)
	# window velocity -> hair wind
	var wp := Vector2(w.position)
	win_vel = win_vel.lerp((wp - win_prev) / maxf(dt, 0.001), 0.3)
	win_prev = wp
	rig.set_wind(Vector3(-win_vel.x, win_vel.y, 0) * 0.00035)
	rig.drag_vel = win_vel
	if dragging and absf(win_vel.x) > 900.0:
		var sg := int(signf(win_vel.x))
		if shake_sign != 0 and sg != shake_sign: shake_flips.append(t)
		shake_sign = sg
	if docked(): dock_tick(dt)
	else: windows_tick(dt)
	lines_check -= dt
	if lines_check <= 0.0:
		lines_check = 3.0
		var mt := FileAccess.get_modified_time(lines_path())
		if lines_mtime != 0 and mt != lines_mtime: load_lines(); brain.on_reload()
		lines_mtime = mt
	# fps budget: full 60 when something moves, lower when calm / asleep
	var calm := emo in ["sleep", "bored"] and not bubble.busy() and not dragging
	# anime-style limited animation: 30 fps reads fine, 60 only while dragging (window follows the cursor)
	if plugin:
		Engine.max_fps = 60 if dragging or morph_t >= 0.0 or t - last_move < 0.5 else (30 if (bubble.busy() or emo != "idle" or cursor_recent()) else 20)
	elif not settings.eko:
		# smooth as the monitor allows (240 Hz main screen); 60 while a game is in front so it never steals its frames
		var hz := int(DisplayServer.screen_get_refresh_rate(get_window().current_screen))
		Engine.max_fps = 60 if brain.app_cat in ["lol", "pz", "roblox"] else clampi(hz if hz > 0 else 60, 60, 360)
	else:
		Engine.max_fps = 60 if (dragging or morph_t >= 0.0 or perch == "jump" or perch == "fly" or t - last_move < 0.5) else (12 if calm else (30 if (bubble.busy() or emo != "idle" or cursor_recent()) else 20))
	frames += 1
	frame_ms = frame_ms * 0.97 + (Time.get_ticks_usec() - t0) / 1000.0 * 0.03
	status_t += dt
	if status_t > 2.0: status_t = 0.0; write_status(); maybe_rebuild_menu()

func step(dt: float) -> void:
	var mode := String(live_activity.get("mode", ""))
	if brain.dragging or (brain.transient != "" and brain.now < brain.transient_until and brain.transient in ["blush", "giggle", "pet", "pout", "surprise", "huh"]): mode = ""
	var e := brain.update(dt, mode)
	if e != emo: on_emotion(e)
	morph_tick(dt)
	rig.tick(dt)
	face.tick(dt)
	var typing := 1.0 if rig.gesture == "type" else 0.0
	props.tick(dt, typing)
	if props.items.laptop.node.visible: props.items.laptop.node.get_node("screen").visible = not (props.compact and bubble.busy())
	wardrobe.tick(dt)
	curls.tick(dt)
	if emo == "waiting" or glow > 0.0:
		var pulse := (0.5 + 0.5 * sin(t * 4.0)) * 0.25 if emo == "waiting" else 0.0
		glow = lerpf(glow, pulse, 1.0 - exp(-dt * 6.0))
		if glow < 0.001: glow = 0.0
		rig.materials.set_all("glow", glow)
	fx.tick(dt)
	bubble.tick(dt)
	if badge:
		var bs: Array = current_badge() if settings.plakietka else ["", "", "", 0]
		badge.set_state(bs[0], bs[1], bs[2], bs[3]); badge.tick(dt)

func poll_udp() -> void:
	while udp.get_available_packet_count() > 0:
		var s := udp.get_packet().get_string_from_utf8()
		var j = JSON.parse_string(s)
		if typeof(j) != TYPE_DICTIONARY: continue
		var ev: String = j.get("e", "")
		if ev == "_t3": duet.receive(j); continue
		if ev == "_fs":
			hidden_fs = int(j.get("v", 0)) == 1
			continue
		if ev == "_dock":
			var was := docked()
			dockwin = j if int(j.get("n", 0)) == 1 else {}
			if was and not docked(): undock()
			continue
		if ev == "_quit": quit_app(); return
		if ev == "_emo": brain.forced = j.get("v", ""); continue
		if ev == "_set": apply_set(String(j.get("k", "")), j.get("v", 0)); continue
		if ev == "_say":
			var txt := String(j.get("v", "")).strip_edges().left(80)
			if txt != "": bubble.show_text(txt, 3); brain.last_activity = brain.now; brain.set_transient("greet", 1.6)
			continue
		if ev == "_win": fgwin = j; continue
		if ev == "_app":
			fg_center = Vector2(float(j.get("x", 0)), float(j.get("y", 0)))
			if settings.apps: brain.on_app(String(j.get("v", "")))
			else: brain.app_cat = ""
			continue
		if ev == "_released":
			if press: mouse_up()
			continue
		if ev == "_menu_press":
			if quick and is_instance_valid(quick): quick.outside_press(DisplayServer.mouse_get_position())
			continue
		events_received += 1
		match duet.hook_kind(String(j.get("p", ""))):
			"quiet": brain.on_hook_quiet(j)
			"rich": brain.mute = true; brain.on_hook(j); brain.mute = false; duet.native_hook()
			_: brain.on_hook(j); duet.native_hook()

func mouse_up() -> void:
	press = false
	if not dragging:
		if not notice.is_empty() and notice.get("said", false):
			if not notice.has("own"): focus_claude()
			notice.left = 0.6; return       # click on a notice = take me there
		summon(8.0)
		if duet.paired and DisplayServer.mouse_get_position().x < get_window().position.x + get_window().size.x / 2:
			duet.partner.brain.on_click(duet.partner.click_zone())
		else: brain.on_click(click_zone())
		return
	dragging = false
	var dizzy := shake_flips.filter(func(x): return t - x < 1.6).size() >= 4
	if peeking: brain.on_drag_end(dizzy)
	elif docked():
		brain.on_drag_end(dizzy); dock_store()
	elif settings.rzut and win_vel.length() > 1300.0 and not dizzy:
		start_fly(win_vel)
	else:
		brain.on_drag_end(dizzy); clamp_to_screen()
		settings.x = get_window().position.x; settings.y = get_window().position.y; save_settings()
		if settings.okna: try_drop_perch()

func _input(ev: InputEvent) -> void:
	if render_mode or brain == null: return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				press = true; dragging = false
				press_mouse = DisplayServer.mouse_get_position(); press_win = get_window().position
				helper_udp.put_packet("press".to_utf8_buffer())          # it tells us if the release got lost
			elif press: mouse_up()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
			open_quick(DisplayServer.mouse_get_position())
	elif ev is InputEventMouseMotion and press:
		var mpos := DisplayServer.mouse_get_position()
		if not dragging and (mpos - press_mouse).length() > 5:
			dragging = true; brain.on_drag_start(); shake_flips.clear()
			if perch != "": perch = ""; rig.seated = 0.0
			visit = false
		if dragging:
			get_window().position = Vector2i(keep_inside(Vector2(press_win + (mpos - press_mouse))))

# ---------------------------------------------------------------- windows: sit on edges, ride them, get thrown
func seat_px() -> Vector2:
	# her seat (just under the hips) in window pixels
	var hp: Vector3 = rig.skel.get_bone_global_rest(rig.idx.hips).origin
	return _proj(hp + Vector3(0, -0.075, 0.0)) * float(settings.scale)

func screen_rect_at(p: Vector2) -> Rect2i:
	for i in DisplayServer.get_screen_count():
		var r := DisplayServer.screen_get_usable_rect(i)
		if r.has_point(Vector2i(p)): return r
	return Rect2i()

func win_ok(wd: Dictionary) -> bool:
	if wd.is_empty() or int(wd.get("z", 1)) != 0: return false
	if brain and brain.app_cat in ["lol", "pz", "roblox", "youtube"]: return false     # never sit on games / videos
	var l := float(wd.l); var r := float(wd.r); var top := float(wd.t)
	if r - l < 420.0 or float(wd.b) - top < 200.0: return false
	var sr := screen_rect_at(Vector2((l + r) * 0.5, top + 8.0))
	if sr.size == Vector2i.ZERO: return false
	return top - seat_px().y > sr.position.y - 20.0          # her head must fit above the edge

func perch_pos(wd: Dictionary) -> Vector2:
	var l := float(wd.l) + 70.0; var r := float(wd.r) - 200.0     # keep clear of the min/max/close buttons
	var sp := seat_px()
	return Vector2(lerpf(l, maxf(l, r), perch_fx) - sp.x, float(wd.t) - sp.y + 4.0)

func start_perch(manual := false) -> bool:
	if docked(): return false
	if perch != "" or dragging or not settings.okna or not win_ok(fgwin): return false
	perch_h = int(fgwin.h); perch_fx = rng.randf_range(0.45, 0.85)
	var w := get_window()
	var c := Vector2(w.position) + seat_px()
	var l := float(fgwin.l) + 70.0; var r := float(fgwin.r) - 200.0
	if c.x > l and c.x < r: perch_fx = (c.x - l) / maxf(1.0, r - l)     # already above it: sit right there
	jump_from = Vector2(w.position); jump_t = 0.0; jump_home = false; perch = "jump"
	brain.on_jump(); return true

func leave_perch() -> void:
	perch_lost = 0.0
	rig.seated = 0.0
	jump_from = Vector2(get_window().position); jump_t = 0.0; jump_home = true; perch = "jump"
	brain.on_jump(true)

func try_drop_perch() -> void:
	# dropped right onto a window's top edge: sit there
	if not win_ok(fgwin): return
	var seat := Vector2(get_window().position) + seat_px()
	if absf(seat.y - float(fgwin.t)) < 45.0 and seat.x > float(fgwin.l) + 70.0 and seat.x < float(fgwin.r) - 200.0:
		perch_h = int(fgwin.h); perch_fx = (seat.x - float(fgwin.l) - 70.0) / maxf(1.0, float(fgwin.r) - float(fgwin.l) - 270.0)
		perch = "sit"; rig.seated = 1.0; brain.on_landed_perch()

# Claude finished / needs you: blink its taskbar button, maybe run over to the screen you're looking at
var last_alert := -100.0
func alert(waiting: bool) -> void:
	if brain.mute: return
	if t - last_alert < 5.0: return          # event floods: one blink is enough
	last_alert = t
	if settings.miga: helper_udp.put_packet("flash".to_utf8_buffer())
	if waiting and settings.przybiega and perch == "" and not dragging and not visit and not docked() and not hidden_fs and not settings.hidden and not (brain.app_cat in ["lol", "pz", "roblox", "other"]): start_visit()

func focus_claude() -> void:
	helper_udp.put_packet("focus".to_utf8_buffer())

func start_visit() -> void:
	var w := get_window()
	var cur := Vector2(DisplayServer.mouse_get_position())
	var sr := screen_rect_at(cur)
	var mine := screen_rect_at(Vector2(w.position) + Vector2(w.size) * 0.5)
	if sr.size == Vector2i.ZERO or sr == mine: return          # already on your screen
	var x := clampf(cur.x + 140.0, float(sr.position.x), float(sr.end.x - w.size.x))
	visit_to = Vector2(x, float(sr.end.y - w.size.y + 10))
	visit = true; visit_t = t
	jump_from = Vector2(w.position); jump_t = 0.0; jump_home = false; perch = "jump"
	brain.on_jump()

func start_fly(v: Vector2) -> void:
	perch = "fly"; fly_v = v.limit_length(4200.0); brain.dragging = true
	jump_from = Vector2(get_window().position)

func windows_tick(dt: float) -> void:
	var w := get_window()
	var pos := Vector2(w.position)
	match perch:
		"":
			if visit:
				if brain.waiting.is_empty() and t - visit_t > 6.0 and not dragging: visit_t = t; leave_perch()
				return
			if settings.okna and not dragging and not hidden_fs and t > next_perch_try:
				next_perch_try = t + rng.randf_range(360.0, 720.0)
				var calm: bool = brain.base_emo == "idle" and brain.waiting.is_empty() and not bubble.busy() and emo in ["idle", "night", "lookL", "lookR", "hum"]
				if calm and rng.randf() < 0.45: start_perch()
		"jump":
			jump_t += dt / 0.85
			var to: Vector2
			if jump_home: to = Vector2(int(settings.x), int(settings.y))
			elif visit: to = visit_to
			else:
				if int(fgwin.get("h", 0)) != perch_h: jump_home = true; rig.seated = 0.0; return
				to = perch_pos(fgwin)
			var e := clampf(jump_t, 0.0, 1.0)
			var k := e * e * (3.0 - 2.0 * e)
			var arc := clampf(jump_from.distance_to(to) * 0.25, 60.0, 220.0)
			set_win_pos(jump_from.lerp(to, k) - Vector2(0, sin(PI * e) * arc))
			if not jump_home and not visit and e > 0.7: rig.seated = 1.0
			if e >= 1.0:
				if jump_home: perch = ""; visit = false; brain.on_landed_home(); clamp_to_screen()
				elif visit: perch = ""; brain.on_landed_home()
				else: perch = "sit"; brain.on_landed_perch()
		"sit":
			var same := int(fgwin.get("h", 0)) == perch_h
			if not same or not win_ok(fgwin):
				perch_lost += dt
				if perch_lost > 1.3: leave_perch()
				return
			perch_lost = 0.0
			if t > next_sit_micro:
				next_sit_micro = t + rng.randf_range(9.0, 20.0)
				if brain.base_emo == "idle" and brain.waiting.is_empty() and (brain.transient == "" or brain.now > brain.transient_until):
					var pick: String = ["peek", "peek", "kick", "lookL", "lookR"][rng.randi() % 5]
					brain.set_transient(pick, rng.randf_range(2.2, 4.0))
			var to := perch_pos(fgwin)
			if to.distance_to(pos) > 1.5:
				if to.distance_to(pos) > 30.0 and t - last_ride_say > 25.0: last_ride_say = t; brain.on_ride()
				set_win_pos(to)
		"fly":
			fly_v.y += 2600.0 * dt
			var np := pos + fly_v * dt
			var sr := screen_rect_at(pos + Vector2(w.size) * 0.5)
			if sr.size == Vector2i.ZERO: sr = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			var minx := float(sr.position.x - w.size.x / 3); var maxx := float(sr.end.x - w.size.x * 2 / 3)
			var floor_y := float(sr.end.y - w.size.y + 10)
			if np.x < minx: np.x = minx; fly_v.x = absf(fly_v.x) * 0.5; rig.hop(0.02, 0.2)
			if np.x > maxx: np.x = maxx; fly_v.x = -absf(fly_v.x) * 0.5; rig.hop(0.02, 0.2)
			if np.y < float(sr.position.y - w.size.y / 4): np.y = float(sr.position.y - w.size.y / 4); fly_v.y = absf(fly_v.y) * 0.3
			# falling onto a window edge: land seated on it
			if settings.okna and fly_v.y > 0.0 and win_ok(fgwin):
				var s0 := pos + seat_px(); var s1 := np + seat_px()
				if s0.y <= float(fgwin.t) and s1.y >= float(fgwin.t) and s1.x > float(fgwin.l) + 70.0 and s1.x < float(fgwin.r) - 200.0:
					perch_h = int(fgwin.h); perch_fx = (s1.x - float(fgwin.l) - 70.0) / maxf(1.0, float(fgwin.r) - float(fgwin.l) - 270.0)
					perch = "sit"; rig.seated = 1.0; brain.dragging = false; brain.on_landed_perch(true)
					set_win_pos(perch_pos(fgwin)); return
			if np.y >= floor_y:
				np.y = floor_y
				if fly_v.y > 500.0: fly_v.y = -fly_v.y * 0.32; fly_v.x *= 0.7; rig.hop(0.03, 0.25)
				else:
					perch = ""; brain.dragging = false; brain.on_thrown_land()
					set_win_pos(np); settings.x = int(np.x); settings.y = int(np.y); save_settings(); return
			set_win_pos(np)

# ---------------------------------------------------------------- docked: stuck to the AI app window like a plugin
func docked() -> bool:
	return duet.chat_mode() and not dockwin.is_empty()

func dock_rect() -> Rect2:
	return Rect2(float(dockwin.l), float(dockwin.t), float(dockwin.r) - float(dockwin.l), float(dockwin.b) - float(dockwin.t))

func dock_top_ok(h: Rect2) -> bool:
	# sitting on the top edge only when the window isn't maximized and there's room above it
	if int(dockwin.get("z", 0)) == 1: return false
	var sr := screen_rect_at(h.get_center())
	if plugin: return false
	return sr.size == Vector2i.ZERO or h.position.y - seat_px().y > float(sr.position.y) - 10.0

func dock_target() -> Vector2:
	var w := get_window(); var ws := Vector2(w.size)
	var h := dock_rect()
	if peeking or chat_peek_needed():                     # a notice over another app: bottom-right corner of the T3 monitor
		dock_seat = false
		var mon := screen_rect_at(h.get_center())
		if mon.size == Vector2i.ZERO: mon = DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen())
		return Vector2(mon.end) - ws + Vector2(16.0, 10.0)
	var p: Vector2
	dock_seat = settings.dock_m == "top" and dock_top_ok(h)
	if dock_seat:
		var sp := seat_px()
		var sx := clampf(h.position.x + float(settings.dock_fx) * h.size.x, h.position.x + 50.0, h.end.x - 50.0)
		p = Vector2(sx - sp.x, h.position.y - sp.y + 4.0)
	else:
		var dx := clampf(float(settings.dock_dx), -h.size.x + ws.x * 0.5, ws.x * 0.12)
		var dy := clampf(float(settings.dock_dy), -h.size.y + ws.y * 0.6, 12.0)
		p = Vector2(h.end.x + dx - ws.x, h.end.y + dy - ws.y)
	var sr := screen_rect_at(h.get_center())
	if sr.size != Vector2i.ZERO:
		p.x = clampf(p.x, float(sr.position.x) - ws.x / 3.0, float(sr.end.x) - ws.x * 2.0 / 3.0)
		p.y = clampf(p.y, float(sr.position.y) - ws.y / 2.0, float(sr.end.y) - ws.y + 10.0)
	return keep_inside(p)

func dock_tick(dt: float) -> void:
	if perch != "": perch = ""; visit = false
	var h := dock_rect()
	if h.position.x < -20000.0: return                    # host app minimised: stay put (she's hidden anyway)
	if dragging: dock_prev = h; return
	var pos := Vector2(get_window().position)
	var to := dock_target()
	if pos.distance_to(to) > 1500.0 or pres < 0.3: set_win_pos(to); dock_prev = h; return     # e.g. restored from minimised: no fly-in streak
	rig.seated = 1.0 if dock_seat else 0.0
	if h != dock_prev and dock_prev.size != Vector2.ZERO and pos.distance_to(to - (h.position - dock_prev.position)) < 4.0:
		set_win_pos(to)                                   # the app window moved: ride along, glued
	elif pos.distance_to(to) > 1.0:
		var np := pos.lerp(to, 1.0 - exp(-dt * 9.0))
		if np.distance_to(to) < 1.5: np = to
		set_win_pos(np)
	dock_prev = h

func dock_store() -> void:
	# dropped while docked: remember where on the app window she stands (or sits on its top edge)
	var w := get_window(); var ws := Vector2(w.size)
	var pos := Vector2(w.position); var h := dock_rect()
	var seat := pos + seat_px()
	var mid := pos + ws * 0.5
	if not h.grow(40.0).has_point(mid) and not (absf(seat.y - h.position.y) < 55.0 and seat.x > h.position.x and seat.x < h.end.x):
		# dropped away from the app window: "in chat" means in chat, so she hops back inside; "everywhere" is a menu choice
		rig.hop(0.06, 0.4)
		bubble.show_text("Zostaję w czacie. „Wszędzie” jest w menu.", 3)
	if dock_top_ok(h) and absf(seat.y - h.position.y) < 55.0 and seat.x > h.position.x and seat.x < h.end.x:
		settings.dock_m = "top"; settings.dock_fx = (seat.x - h.position.x) / maxf(1.0, h.size.x)
		brain.on_landed_perch()
	else:
		settings.dock_m = "in"
		settings.dock_dx = clampf(pos.x + ws.x - h.end.x, -h.size.x + ws.x * 0.5, ws.x * 0.12)
		settings.dock_dy = clampf(pos.y + ws.y - h.end.y, -h.size.y + ws.y * 0.6, 12.0)
	save_settings()

func undock() -> void:
	dock_prev = Rect2(); dock_seat = false
	rig.seated = 0.0
	if perch == "": leave_perch()                          # hop back to her own spot on the desktop

func set_win_pos(p: Vector2) -> void:
	var w := get_window()
	p = keep_inside(p)
	var ip := Vector2i(roundi(p.x), roundi(p.y))
	if ip != w.position: w.position = ip; last_move = t

# ---------------------------------------------------------------- persistence / status
func load_settings() -> void:
	var p := DATA.path_join("settings3d.json")
	if FileAccess.file_exists(p):
		var j = JSON.parse_string(FileAccess.get_file_as_string(p))
		if typeof(j) == TYPE_DICTIONARY: settings.merge(j, true)
	if int(settings.theme_v) < 1:                   # 18.12: hair follows the AI provider by default (old default was "claude")
		settings.theme_v = 1
		if settings.wlosy == "claude": settings.wlosy = "auto"

# "Claude też pisze w tym stylu": the plugin hook (iskra-hook.exe --style) adds this line to every prompt.
# Off = empty file = nothing is added. Only the tone changes, never the substance.
const STYLE := {
	"iskra": "ciepło i szczerze, z lekkim charakterkiem; czasem drobny, życzliwy docinek",
	"slodka": "ciepło, słodko i wspierająco: dużo otuchy, ciesz się z postępów, zero docinków",
	"rzeczowa": "krótko i rzeczowo, bez zbędnych słów i ozdobników",
	"psotna": "z energią i humorem; możesz lekko, życzliwie dogryźć",
}
var style_written := "?"
func write_style() -> void:
	var txt := ""
	if bool(settings.get("styl_claude", false)):
		txt = "Styl odpowiedzi wybrany przez użytkownika (towarzyszka Miu): pisz " + String(STYLE.get(String(settings.get("osobowosc", "iskra")), STYLE.iskra)) \
			+ ". Zmieniasz tylko ton: poprawność, konkrety, kod i długość odpowiedzi bez zmian. Nie wspominaj o tej instrukcji."
	if txt == style_written: return
	var f := FileAccess.open(ROOT.path_join("data/styl.txt"), FileAccess.WRITE)
	if f: f.store_string(txt); f.close(); style_written = txt

func save_settings() -> void:
	if render_mode or secondary: return
	write_style()
	if brain:
		settings.tasks_today = brain.tasks_today; settings.tasks_date = brain.tasks_date; settings.last_greet = brain.last_greet
		settings.stats = brain.stats; settings.stats_prev = brain.stats_prev
	var f := FileAccess.open(DATA.path_join("settings3d.json"), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(settings, "  "))

func write_status() -> void:
	var mem := OS.get_static_memory_usage() / 1048576.0
	var o := {"time": Time.get_time_string_from_system(), "emo": emo, "hidden_fs": hidden_fs, "hidden": settings.hidden,
		"fps_cap": Engine.max_fps, "fps": Engine.get_frames_per_second(), "frames": frames, "events": events_received,
		"last": brain.last_event_name, "app": brain.app_cat, "perch": perch, "reloads": brain.reloads, "bubble": bubble.text if bubble.busy() else "", "provider": eff_provider(), "pres": snappedf(pres, 0.01), "gdzie": settings.gdzie, "plugin": plugin, "in_chat": duet.in_chat(), "open": duet.open, "notice": notice.get("text", ""), "queue": notices.size(), "hit": hit_sent, "menu": quick != null and is_instance_valid(quick), "badge": current_badge(), "duet": [duet.partner.emo, duet.partner.current_badge()] if duet.paired else [], "t3": duet.last_packet > t - 5.0, "wsize": [get_window().size.x, get_window().size.y, view.size.x, view.size.y, screen.size.x, screen.size.y, get_window().get_visible_rect().size.x], "win": [fgwin.get("l"), fgwin.get("t"), fgwin.get("r"), fgwin.get("b"), fgwin.get("z")], "pos": [get_window().position.x, get_window().position.y], "dock": [dockwin.get("l"), dockwin.get("t"), dockwin.get("r"), dockwin.get("b"), dockwin.get("v"), dock_seat], "tasks": brain.tasks_today, "static_mb": snappedf(mem, 0.1), "vram_mb": [int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0), int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0)], "frame_ms": snappedf(frame_ms, 0.01)}
	var f := FileAccess.open(DATA.path_join("status3d.json"), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(o))

# ---------------------------------------------------------------- demo / render
const ALL_EMOS := ["idle", "greet", "think", "code", "read", "testwait", "happy", "commit", "done", "error", "stress", "panic",
	"waiting", "bored", "sleep", "wake", "blush", "pout", "surprise", "giggle", "huh", "pet", "drag", "hum", "stretch", "yawn",
	"cocoa", "sneeze", "lookL", "night"]
const EMO_SAY := {"idle": "idle", "greet": "greet", "think": "think", "code": "code", "read": "read", "testwait": "testwait",
	"happy": "success", "commit": "commit", "done": "done", "error": "error", "stress": "stress", "panic": "panic",
	"waiting": "waiting", "bored": "bored", "sleep": "sleep", "wake": "wake", "blush": "click_pout", "pout": "click_spam",
	"surprise": "click", "giggle": "click", "huh": "click", "pet": "pet", "drag": "drag", "hum": "hum", "stretch": "stretch",
	"yawn": "yawn", "cocoa": "cocoa", "sneeze": "sneeze", "lookL": "", "night": "night"}

func demo_say(e: String) -> void:
	var cat: String = EMO_SAY.get(e, "")
	if cat != "": say(cat, 5, 7, "towarzyszka")
	match e:
		"happy", "commit": fx.sparkles(8); rig.hop(0.05, 0.36)
		"done": fx.check(); fx.sparkles(5)
		"error", "stress", "panic": fx.sweat(e != "error")
		"waiting": fx.bang()
		"blush", "pet": fx.blush(3.0)
		"pout": fx.anger(); fx.blush(3.0)
		"huh": fx.question()
		"surprise", "wake": fx.bang()
	if e == "stress" or e == "panic": fx.stress(3.0)

func run_render(args: PackedStringArray) -> void:
	get_window().size = Vector2i(1, 1); get_window().position = Vector2i(-4000, -4000)
	var out := ROOT.path_join("preview/frames/study" if args.has("--study") else "preview/3d")
	DirAccess.make_dir_recursive_absolute(out)
	if args.has("--nobubble"): bubble.visible = false
	if args.has("--avatars"):
		await render_avatars(out)
		return
	var mi := args.find("--model")
	if mi >= 0:
		apply_set("model", args[mi + 1])
		for i in 3: await RenderingServer.frame_post_draw
	var si := args.find("--set")
	if si >= 0:
		for kv in args[si + 1].split(","):
			var v: Variant = kv.get_slice("=", 1)
			if v == "1" or v == "0": v = v == "1"
			apply_set(kv.get_slice("=", 0), v)
		for i in 3: await RenderingServer.frame_post_draw
	if args.has("--duet"):
		await render_duet(out)
		return
	if args.has("--sounds"):
		DirAccess.make_dir_recursive_absolute(ROOT.path_join("preview/sounds"))
		for n in ["done", "yay", "call", "err", "morph", "pop"]:
			var t0 := Time.get_ticks_msec()
			_make_sound(n).save_to_wav(ROOT.path_join("preview/sounds/%s.wav" % n))
			print("sound ", n, " ", Time.get_ticks_msec() - t0, " ms")
		return
	if args.has("--voicetest"):
		await voice_test(); return
	if args.has("--panel"):
		await render_panel(out); return
	if args.has("--morph"):
		await render_morph(out, args); return
	if args.has("--quick"):
		await render_quick(out, args.has("--sessions")); return
	var sc := args.find("--scale")
	if sc >= 0: screen.size = Vector2i(Vector2(BASE) * float(args[sc + 1]))
	var yaw := args.find("--yaw")                             # turn her for side views (props/glasses checks)
	if yaw >= 0: rig.model.rotate_y(deg_to_rad(float(args[yaw + 1])))
	var zoom := args.find("--zoom")
	if zoom >= 0:
		cam.fov = 19.0 / float(args[zoom + 1])
		var ai := args.find("--aim")
		var hp := rig.skel.to_global(rig.skel.get_bone_global_pose(rig.idx[args[ai + 1] if ai >= 0 else "head"]).origin)
		cam.look_at(hp + Vector3(0, 0.02, 0), Vector3.UP)
	var list: Array = ALL_EMOS
	var only := args.find("--only")
	if only >= 0 and args.size() > only + 1: list = args[only + 1].split(",")
	var suffix := ""
	if args.has("--seated"): rig.seated = 1.0; rig.seated_cur = 1.0; suffix = "_sit"
	if args.has("--badge"):
		brain.sessions["demo"] = {"p": "towarzyszka", "st": "work", "turn": brain.now - 192.0, "took": 0.0, "last": brain.now}
	if args.has("--hairs"):
		list = []
		for hk in HAIR_ORDER: list.append(hk)
		for hk in list:
			set_hair(hk); suffix = "_hair_" + hk
			await render_one(out, "idle", suffix)
		return
	if args.has("--frames"):
		await render_frames(out, list); return
	for e in list:
		await render_one(out, e, suffix)

# self-test of the voice (run with --audio-driver Dummy = silent): real clips, real service, recording in preview/voices
func voice_test() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("preview/voices"))
	if voice == null: setup_sounds()
	var bus := AudioServer.bus_count; AudioServer.add_bus(bus); AudioServer.set_bus_name(bus, "test")
	var rec := AudioEffectRecord.new(); AudioServer.add_bus_effect(bus, rec); voice.player.bus = "test"
	for c in [["claude", "iskra", "Godzina roboty. Wstań na chwilę."], ["claude", "slodka", "Godzina roboty. Wstań na chwilę."], ["claude", "iskra", "Za 15 min: przerwa"],
			["claude", "iskra", "Gotowe ✓ projekt%d" % (randi() % 900)], ["claude", "iskra", "zzz…"], ["codex", "iskra", "Ej!"], ["gemini", "iskra", "Ooo, robimy grę. Lubię to."],
			["deepseek", "iskra", "Dobry commit. Serio."], ["qwen", "iskra", "Hm? Coś chcesz?"], ["grok", "iskra", "Testujesz grę? Szukaj bugów!"], ["inny", "iskra", "Hej!"]]:
		apply_set("model", c[0]); settings.osobowosc = c[1]
		rec.set_recording_active(true)
		bubble.show_text(c[2], 2); voice.speak(c[2])
		var t0 := Time.get_ticks_msec(); var last := t0; var start := -1; var stop_at := -1; var typed := -1; var mouth := 0.0; var gone := -1
		while Time.get_ticks_msec() - t0 < 12000 and gone < 0:
			await get_tree().process_frame
			var now := Time.get_ticks_msec(); var dt := (now - last) / 1000.0; last = now
			t += dt; step(dt)
			if start < 0 and voice.player.playing: start = now - t0
			if start >= 0 and stop_at < 0 and not voice.player.playing: stop_at = now - t0
			if typed < 0 and bubble.shown >= bubble.text.length(): typed = now - t0
			if not bubble.active: gone = now - t0
		rec.set_recording_active(false)
		var w := rec.get_recording()
		if w: w.save_to_wav(ROOT.path_join("preview/voices/test_%s_%s_%s.wav" % [c[0], c[1], c[2].md5_text().left(4)]))
		print("VOICE %s/%s \"%s\" start %d end %d typed %d gone %d %s" % [c[0], c[1], c[2], start, stop_at, typed, gone, "BAD" if c[2] != "zzz…" and (start < 0 or stop_at < 0 or gone < stop_at) else "ok"])

func render_duet(out: String) -> void:
	settings.duet = true; settings.gdzie = "wszedzie"; settings.prov_lock = ""; settings.plakietka = true
	settings.quiet = true; settings.stroj = "auto"; settings.wlosy = "auto"
	screen.size = BASE * 2
	var sequence := OS.get_cmdline_user_args().has("--frames")
	var stage := SubViewport.new()
	stage.transparent_bg = true; stage.size = BASE * 2
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var frame := 0
	if sequence: DirAccess.make_dir_recursive_absolute(out.path_join("duet"))
	for modes in [["waiting", "code"], ["code", "think"], ["read", "done"], ["code", "code"]]:
		duet.receive({"groups": {
			"claude": {"mode": modes[0], "project": "projekt", "count": 1, "seconds": 124 + frame / 30},
			"codex": {"mode": modes[1], "project": "moja-apka", "count": 1, "seconds": 45 + frame / 30}}})
		duet.sync()
		duet.partner.screen.size = screen.size
		if view.get_parent() != stage:
			for actor in [duet.partner, self]:
				actor.view.reparent(stage, false)
				actor.view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			for i in 35:
				step(1.0 / 60.0); duet.step(1.0 / 60.0)
		for i in 60:
			t += 1.0 / 30.0
			step(1.0 / 30.0); duet.step(1.0 / 30.0)
			if sequence or i >= 56:
				await RenderingServer.frame_post_draw
				if sequence:
					stage.get_texture().get_image().save_png(out.path_join("duet/f_%04d.png" % frame))
			frame += 1
		assert(emo == modes[0] and duet.partner.emo == modes[1])
		assert(eff_provider() == "claude" and duet.partner.eff_provider() == "codex")
		assert(on_body(head_screen()) and duet.partner.on_body(duet.partner.head_screen()) and not on_body(Vector2(6, 6)))
		stage.get_texture().get_image().save_png(out.path_join("duet_" + modes[0] + ".png"))
		if modes[0] == "waiting" and not sequence: await render_quick(out, false)
	duet.receive({"groups":{"codex":{"mode":"think","count":1}}})
	duet.sync()
	assert(not duet.paired and eff_provider() == "codex")
	t += 30.0; duet.sync()
	assert(not duet.paired and duet.partner == null and live_provider.is_empty())
	print("duet OK")

func render_one(out: String, e: String, suffix: String) -> void:
		brain.forced = e
		bubble.active = false; bubble.alpha = 0.0; bubble.queue_redraw()
		fx.parts.clear(); fx.blush_left = 0.0; fx.blush_amt = 0.0; fx.stress_left = 0.0
		var fixed := 1.0 / 60.0
		for i in 70:
			t += fixed; step(fixed)
			if i == 20 and not OS.get_cmdline_user_args().has("--nobubble"): demo_say(e)
		for i in 3:
			t += fixed; step(fixed)
			await RenderingServer.frame_post_draw
		screen.get_texture().get_image().save_png(out.path_join("emo_%s%s.png" % [e, suffix]))
		print("saved ", e, " seat ", seat_px() / float(settings.scale) * Vector2(screen.size) / Vector2(BASE))

# Draw tray portraits from the same dressed rig as the desktop window.
func render_avatars(out: String) -> void:
	screen.size = Vector2i(640, 640)
	settings.stroj = "auto"; settings.wlosy = "auto"
	bubble.visible = false; badge.visible = false
	brain.forced = "idle"; rig.set_pose({}); face.set_expr("soft")
	face.next_blink = 9999.0
	for provider in PROVIDER_LOOK:
		settings.prov_lock = provider
		apply_theme()
		rig.tick(0.016); face.tick(0.15)
		var hp := rig.skel.to_global(rig.skel.get_bone_global_pose(rig.idx.head).origin)
		var target := hp + Vector3(0, 0.105, 0)
		cam.position = target + Vector3(0, 0, 1.4)
		cam.look_at(target, Vector3.UP)
		cam.fov = 17.0
		for i in 4: await RenderingServer.frame_post_draw
		var portrait := screen.get_texture().get_image()
		if OS.get_cmdline_user_args().has("--icon"):      # raw big portrait for tools/icon.py, avatars stay as they are
			portrait.save_png(out.path_join("raw_%s.png" % provider)); continue
		var accent: Color = ACCENT[provider]
		for y in 640:
			for x in 640:
				var radius := Vector2(x - 319.5, y - 319.5).length()
				if radius > 319.0: portrait.set_pixel(x, y, Color.TRANSPARENT)
				elif radius > 298.0: portrait.set_pixel(x, y, accent)
				else: portrait.set_pixel(x, y, Color("f5f4ff").blend(portrait.get_pixel(x, y)))
		portrait.resize(160, 160, Image.INTERPOLATE_LANCZOS)
		portrait.save_png(out.path_join(provider + ".png"))

# the outfit-change spin as frames (preview/frames/morph_XX.png): --morph <from> <to>
func render_morph(out: String, args: Array) -> void:
	var i := args.find("--morph")
	var a: String = args[i + 1] if args.size() > i + 2 else "claude"
	var b: String = args[i + 2] if args.size() > i + 2 else "codex"
	settings.stroj = "auto"; settings.wlosy = "auto"; settings.prov_lock = a; apply_theme_now()
	brain.forced = "idle"; bubble.visible = false
	var fixed := 1.0 / 30.0
	for k in 10:
		t += fixed; step(fixed); await RenderingServer.frame_post_draw
	settings.prov_lock = b
	morph_t = 0.0; morph_swapped = false; morph_base = rig.model.rotation.y
	rig.hop(0.07, MORPH_TIME * 0.8); fx.sparkles(6)
	DirAccess.make_dir_recursive_absolute(out.path_join("frames"))
	for k in 40:
		t += fixed; step(fixed)
		await RenderingServer.frame_post_draw
		screen.get_texture().get_image().save_png(out.path_join("frames/morph_%02d.png" % k))
	print("morph frames 40")

func render_frames(out: String, list: Array) -> void:
	# short frame sequence for GIF: each emotion for N frames at 30 fps
	var n := 0
	var fixed := 1.0 / 30.0
	DirAccess.make_dir_recursive_absolute(out.path_join("frames"))
	for e in list:
		brain.forced = e
		for i in 75:
			if i == 6 and bubble.visible: demo_say(e)
			t += fixed; step(fixed)
			await RenderingServer.frame_post_draw
			screen.get_texture().get_image().save_png(out.path_join("frames/f_%04d.png" % n)); n += 1
	print("frames ", n)

# ---------------------------------------------------------------- settings panel (own normal window, opened from the menu)
var panel: IskraPanel
func open_panel() -> void:
	if panel and is_instance_valid(panel):
		panel.grab_focus(); return
	panel = IskraPanel.new(); panel.app = self
	add_child(panel)
	var r := DisplayServer.screen_get_usable_rect(get_window().current_screen)
	panel.position = r.position + (r.size - panel.size) / 2
	panel.show(); panel.grab_focus()

# panel screenshots without opening a real window: embed the panel in an offscreen viewport
func render_panel(out: String) -> void:
	var vp := SubViewport.new(); vp.size = Vector2i(760, 900 if OS.get_cmdline_user_args().has("--tall") else 560); vp.gui_embed_subwindows = true
	vp.transparent_bg = false; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var p := IskraPanel.new(); p.app = self
	vp.add_child(p)
	p.position = Vector2i.ZERO; p.borderless = true; p.show(); p.size = vp.size
	for key in ["model", "look", "persona", "behave", "remind", "today"]:
		p._show_page(key); p.tick_t = 0.0
		for i in 4: await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("panel_%s.png" % key))
		print("panel ", key)


# quick menu screenshot, same trick as the panel (optionally with two fake sessions to see that layout)
func render_quick(out: String, with_sessions: bool) -> void:
	if with_sessions:
		brain.sessions["a"] = {"st": "work", "p": "moja-apka", "last": brain.now, "turn": brain.now - 32.0, "took": 0.0}
		brain.sessions["b"] = {"st": "wait", "p": "gierka", "last": brain.now, "turn": brain.now - 90.0, "took": 0.0}
	var vp := SubViewport.new(); vp.size = Vector2i(340, 560); vp.gui_embed_subwindows = true
	vp.transparent_bg = false; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var bg := ColorRect.new(); bg.color = Color("2a2b30"); bg.size = Vector2(340, 560); vp.add_child(bg)
	var q := QuickMenu.new(); q.app = self; q.opened_at = 1e9
	vp.add_child(q); q.position = Vector2i.ZERO; q.show()
	for i in 6: await RenderingServer.frame_post_draw
	var name := "quick_%s%s.png" % [eff_provider() if eff_provider() != "" else "auto", "_ses" if with_sessions else ""]
	vp.get_texture().get_image().save_png(out.path_join(name))
	print("quick ", name, " ", q.size)
	for row in [["Dymki", "quiet"], ["Dźwięki", "sound"]]:            # self-test: each switch must flip on every click
		for b in q.find_children("*", "Button", true, false):
			if b.text != row[0]: continue
			var v0 := bool(settings[row[1]]); b.pressed.emit(); var v1 := bool(settings[row[1]]); b.pressed.emit()
			print("switch %s %s" % [row[0], "OK" if v1 != v0 and bool(settings[row[1]]) == v0 else "BROKEN"])
