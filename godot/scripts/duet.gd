# Who is on stage. Two modes (settings.gdzie):
#   "czat"     like a plugin: she stands in the T3 chat you have open and is that chat's agent (Claude = Miu, ChatGPT = Mięta)
#   "wszedzie" on the desktop over everything; with both agents busy there are two of them (duet)
# The duet is two independent rigs in one transparent window, sharing the tray, UDP port and settings file.
extends RefCounted

const LABEL := {"claude": "Claude", "codex": "ChatGPT"}
const MODES := ["code", "read", "think", "waiting", "error", "done"]
const ZOOM := 0.79
var app
var open := {}          # the chat in front of you, from tools/t3_activity.py ({} = none)
var projects := []      # projects with a Claude run inside T3
var route_ok := false   # the open-chat reader works
var partner
var groups := {}
var last_packet := -100.0
var watcher := -1
var next_check := 0.0
var last_native := -1000.0
var last_dual := -1000.0
var paired := false

func _init(host) -> void:
	app = host

func monitor() -> void:
	if app.render_mode or app.t < next_check: return
	next_check = app.t + 8.0
	if watcher > 0 and OS.is_process_running(watcher): return
	var script: String = app.ROOT.path_join("tools/t3_activity.py")
	if FileAccess.file_exists(script):
		watcher = OS.create_process("pythonw.exe", ["-I", "-B", script, str(OS.get_process_id())], false)

func stop() -> void:
	if watcher > 0 and OS.is_process_running(watcher): OS.kill(watcher)
	watcher = -1
	groups.clear(); open = {}; projects = []
	next_check = 0.0
	last_packet = -100.0

func receive(packet: Dictionary) -> void:
	last_packet = app.t
	route_ok = bool(packet.get("route", false))
	open = packet.open if packet.get("open") is Dictionary and packet.open.get("provider") in app.ACCENT else {}
	projects = packet.projects if packet.get("projects") is Array else []
	if packet.get("events") is Array:
		for e in packet.events:
			if e is Dictionary and e.get("mode") in ["done", "error", "waiting"]: app.on_agent_event(e)
	var incoming = packet.get("groups", {})
	if not incoming is Dictionary: return
	for provider in LABEL:
		var row = incoming.get(provider, {})
		var old: Dictionary = groups.get(provider, {})
		if row is Dictionary and row.get("mode") in MODES:
			var count := clampi(int(row.get("count", 0)), 0, 64)
			groups[provider] = {"mode": row.mode, "count": count, "at": app.t,
				"project": str(row.get("project", old.get("project", ""))).left(40),
				"seconds": clampi(int(row.get("seconds", old.get("seconds", 0))), 0, 864000)}
		elif not old.is_empty() and (old.count > 0 or app.t - old.at > 3.5):
			groups.erase(provider)

func native_hook() -> void:
	last_native = app.t

func fresh() -> bool: return app.t - last_packet < 5.0

func chat_mode() -> bool: return app.plugin or String(app.settings.gdzie) == "czat"

# standing in a T3 chat: everything she shows is about that one chat
func in_chat() -> bool:
	return chat_mode() and fresh() and route_ok and app.dockwin.get("k", "") == "t3"

# Hook events of Claude runs inside T3 describe the same work the T3 data already covers. "rich" = they are certainly about
# the open chat (its project, the only Claude run), so the finer per-tool reactions may be used.
func hook_kind(project: String) -> String:
	if not fresh() or not project in projects: return "own"
	if not in_chat(): return "quiet"
	return "rich" if open.get("provider", "") == "claude" and open.get("mode", "") != "" and int(open.get("agents", 0)) == 1 and open.get("project", "") == project else "quiet"

func _create_partner() -> void:
	partner = app.get_script().new()
	partner.secondary = true
	partner.ROOT = app.ROOT; partner.DATA = app.DATA
	partner.settings = app.settings.duplicate(true)
	partner.settings.merge({"provider": "codex", "prov_lock": "codex", "wlosy": "auto",
		"stroj": "auto", "sound": false, "przypomnienia": false, "reminders": []}, true)
	partner.font = app.font; partner.lines = app.lines
	partner.render_mode = app.render_mode
	app.add_child(partner)
	partner.build_scene()
	partner.rig.t = 1.6
	partner.face.next_blink = 3.25
	partner.brain.last_night_say = 0.0

func sync() -> void:
	if not fresh(): groups.clear(); open = {}; projects = []
	var native := false
	if app.t - last_native < 900.0:
		for session in app.brain.sessions.values():
			if session.st in ["work", "wait"]:
				native = true
				break
	var use_pair: bool = not chat_mode() and app.settings.duet and groups.has("codex") and (groups.has("claude") or native)
	var primary := ""
	var activity := {}
	if in_chat():
		primary = String(open.get("provider", ""))
		if open.get("mode", "") != "": activity = open
		if activity.is_empty() and not app.notice.is_empty(): primary = app.notice.provider
	elif not app.notice.is_empty(): primary = app.notice.provider
	elif not chat_mode():
		if groups.has("claude") or use_pair: primary = "claude"
		elif groups.has("codex"): primary = "codex"
		activity = groups.get(primary, {})
	if app.live_provider != primary or paired != use_pair:
		app.live_provider = primary
		app.paired_theme = use_pair
		app.apply_theme()
	if use_pair and partner == null: _create_partner()
	if paired != use_pair:
		paired = use_pair
		app.props.compact = paired
		partner.props.compact = paired
		partner.view.visible = paired
		partner.screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if paired else SubViewport.UPDATE_DISABLED
		app.bubble.max_w = 136 if paired else 200
		app.bubble._wrap()
		partner.bubble.max_w = 136
		if not paired:
			app.view.scale = Vector2.ONE
			app.view.position = Vector2.ZERO
			partner.set_activity("", {})
	if paired:
		last_dual = app.t
		partner.settings.quiet = app.settings.quiet
		partner.settings.plakietka = app.settings.plakietka
		partner.rig.seated = app.rig.seated
		partner.rig.look_target = Vector2(0.1, -0.5) if partner.emo == "code" else Vector2(0.25, 0.0)
		partner.rig.drag_vel = app.rig.drag_vel
		partner.set_activity("codex", groups.codex)
	elif partner != null and app.t - last_dual > 20.0:
		partner.queue_free()
		partner = null
	# Claude hooks give richer per-tool reactions. The T3 snapshot fills gaps
	# when no hook arrived, and never creates a duplicate task or duplicate stats.
	var main: Dictionary = activity
	if primary == "claude" and not main.is_empty() and app.t - last_native < 5.0 and main.mode != "waiting":
		main = main.duplicate()
		if not app.brain.waiting.is_empty(): main.mode = "waiting"
		elif app.brain.now < app.brain.transient_until and app.brain.transient in ["error", "stress", "panic", "happy", "commit"]:
			main.mode = app.brain.transient
		elif Brain.working(app.brain.base_emo): main.mode = app.brain.base_emo
	app.set_activity(primary, main)

func layout() -> void:
	if not paired: return
	var size := Vector2(app.view.size)
	var y: float = (1.0 - ZOOM) * (app.seat_px().y if app.rig.seated > 0.5 else size.y)
	for actor in [app, partner]:
		actor.view.scale = Vector2.ONE * ZOOM
		actor.view.position = Vector2(size.x * ((0.75 if actor == app else 0.25) - ZOOM * 0.5), y + app.pres_y())
		actor.view.modulate.a = app.view.modulate.a

func step(dt: float) -> void:
	if not paired: return
	partner.t += dt
	partner.step(dt)
	layout()

func lines() -> Array:
	if in_chat() and groups.is_empty(): return []
	if groups.is_empty(): return app.brain.session_lines()
	var result := []
	for key in ["codex", "claude"]:
		if not groups.has(key):
			if key == "claude": result.append_array(app.brain.session_lines())
			continue
		var b := badge(key, groups[key])
		result.append(("!" if b[0] == "wait" else "•") + " " + b[1] + "   " + b[2] + ("  +%d" % b[3] if b[3] else ""))
	return result

func badge(key: String, data: Dictionary) -> Array:
	var kind: String = {"waiting":"wait", "done":"done", "error":"err"}.get(data.mode, "work")
	var tm: String = {"wait":"czeka", "done":"gotowe", "err":"błąd"}.get(kind, Brain._mmss(float(data.get("seconds", 0))))
	return [kind, String(data.get("project", "")).left(14) if in_chat() else LABEL.get(key, key) + " · " + String(data.get("project", "")).left(12), tm, 0 if in_chat() else maxi(0, int(data.get("count", 1)) - 1)]
