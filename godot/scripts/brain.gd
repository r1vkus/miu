# Decides what Iskra feels/does: hook events, time of day, clicks, petting, idle micro-actions.
class_name Brain
extends RefCounted

var app            # main.gd (say, fx, rig, now)
var rng := RandomNumberGenerator.new()
var now := 0.0

var base_emo := "idle"
var transient := ""
var transient_until := 0.0
var forced := ""
var cur := ""
var cur_start := 0.0
var last_event := -1e9
var last_activity := 0.0
var err_streak := 0
var waiting := {}          # session -> time
var last_nudge := 0.0
var nudges := 0
var project := ""
var micro := ""
var micro_until := 0.0
var next_micro := 6.0
var micro_next := ""
var micro_next_at := 0.0
var clicks: Array[float] = []
var click_block_until := 0.0
var last_click_react := -10.0
var last_click_kind := ""
var last_work_say := -100.0
var last_idle_chat := 0.0
var last_night_say := -1e9
var last_pet_say := -100.0
var pet_last_x := NAN
var pet_dir := 0
var pet_flips: Array[float] = []
var dragging := false
var next_saccade := 1.0
var sac := Vector2.ZERO
var tasks_today := 0
var tasks_date := ""
var last_greet := ""
var last_event_name := ""
var fx_timer := 0.0
var reloads := 0
var last_done := -1e9
# Claude sessions: sid -> {p: project, st: work|wait|done|err, turn: turn start, took: secs, last: last event}
var sessions := {}
var model := ""
# focus mode (pomodoro): she guards it, grumbles at YouTube / LoL / Discord
var focus_until := 0.0
var focus_len := 0.0
var focus_distract := 0.0
var last_focus_nag := -1e9
var focus_done_today := 0
# day statistics (persisted in settings3d.json): tasks, Claude work time, errors, commits, green tests, focus blocks
var stats := {}
var stats_prev := {}
# foreground app awareness (category only, from iskra-helper)
var app_cat := ""
var app_since := 0.0
var app_said := {}          # category -> last time she commented on it
var last_app_say := -1e9
var yt_nudges := 0
var last_yt_nudge := -1e9
var last_break_say := -1e9
const APP_TALK := {"studio": 0.85, "godot": 0.85, "blender": 0.85, "code": 0.6, "youtube": 0.7, "browser": 0.25,
	"discord": 0.45, "lol": 0.8, "pz": 0.8, "roblox": 0.7, "term": 0.25, "music": 0.4}
const CREATIVE := ["studio", "godot", "blender", "code"]

func _init(a) -> void:
	app = a
	rng.randomize()

func _hour() -> int: return Time.get_datetime_dict_from_system().hour
func _today() -> String: return Time.get_date_string_from_system()
func night() -> bool: return _hour() >= 1 and _hour() < 5
func morning() -> bool: return _hour() >= 5 and _hour() < 11
static func working(e: String) -> bool: return e in ["think", "code", "read", "testwait"]

func say(cat: String, prio := 1, chance := 1.0, n := 0) -> void:
	if mute: return
	if chance < 1.0 and rng.randf() > chance: return
	app.say(cat, prio, n, project)

func set_transient(e: String, dur: float) -> void:
	transient = e; transient_until = now + dur

func holiday() -> String:
	var d := Time.get_datetime_dict_from_system()
	if d.month == 12 and d.day >= 24 and d.day <= 26: return "holiday"
	if (d.month == 12 and d.day == 31) or (d.month == 1 and d.day == 1): return "newyear"
	return ""

func on_start() -> void:
	stat("tasks", 0.0)
	if last_greet != _today() and not stats_prev.is_empty() and float(stats_prev.get("tasks", 0)) > 0:
		last_greet = _today(); set_transient("greet", 2.6); app.save_settings()
		if not app.settings.quiet: app.bubble.show_text(summary(stats_prev, "Wczoraj"), 2)
		return
	if morning() and last_greet != _today():
		last_greet = _today(); set_transient("greet", 2.6); say("greet_morning", 2); app.save_settings()
	elif night():
		set_transient("yawn", 2.2); say("night", 2); last_night_say = now
	else:
		set_transient("greet", 2.4); var h := holiday(); say(h if h != "" else "hello", 2)

# a Claude run inside T3 that isn't the chat in front of you: only count it, she reacts to the open chat
func on_hook_quiet(e: Dictionary) -> void:
	var ev: String = e.get("e", "")
	last_event_name = ev
	track(ev, String(e.get("s", "?")), String(e.get("p", "")), String(e.get("n", "")))
	if e.has("sim"): return
	match ev:
		"Stop": bump_tasks()
		"PostToolUse": if e.get("k", "") in ["test", "commit"]: stat(String(e.k) + "s")
		"PostToolUseFailure", "StopFailure": stat("errors")

var mute := false        # on_hook without words and alerts (the T3 data announces those)
func on_hook(e: Dictionary) -> void:
	var ev: String = e.get("e", "")
	var tool: String = e.get("t", "")
	var kind: String = e.get("k", "")
	last_event_name = ev + ("" if tool == "" else ":" + tool)
	var p: String = e.get("p", "")
	if p.strip_edges() != "": project = p
	var sid: String = e.get("s", "?")
	if sid == "": sid = "?"
	track(ev, sid, p, String(e.get("n", "")))
	var m: String = e.get("m", "")
	if m != "" and m != model:
		model = m; app.set_accent(m)
	var was_asleep := cur == "sleep" or cur == "bored"
	last_event = now; last_activity = now
	micro = ""
	if was_asleep and ev != "SessionEnd":
		set_transient("wake", 1.4); say("wake", 2, 0.85); app.fx.bang(); app.rig.hop(0.03, 0.3)
	match ev:
		"SessionStart":
			waiting.erase(sid)
			if not was_asleep:
				if morning() and last_greet != _today():
					last_greet = _today(); say("greet_morning", 2); app.save_settings()
				elif night(): say("greet_night", 2)
				else:
					var h := holiday(); say(h if h != "" else "greet", 2, 0.85)
				set_transient("greet", 2.4)
		"UserPromptSubmit":
			waiting.erase(sid)
			set_base("think", "think", 0.55)
		"PreToolUse":
			waiting.erase(sid)
			on_tool(tool, kind, sid)
		"PostToolUse":
			waiting.erase(sid)
			err_streak = 0
			if kind == "test":
				stat("tests")
				set_transient("happy", 2.8); say("success", 2); app.fx.sparkles(10); app.rig.hop(0.05, 0.36); app.sound("yay")
			elif kind == "commit":
				stat("commits")
				set_transient("commit", 3.2); say("commit", 2); app.fx.confetti(28); app.fx.sparkles(6); app.rig.hop(0.06, 0.4); app.sound("yay")
		"PostToolUseFailure", "StopFailure":
			waiting.erase(sid)
			err_streak += 1
			if not e.has("sim"): stat("errors")
			var ss: Dictionary = sessions.get(sid, {})
			if int(ss.get("errs", 0)) == 5:
				say("loop", 3); app.alert(false)     # same turn keeps failing: maybe Claude is going in circles
			if err_streak >= 5:
				set_transient("panic", 3.8); say("panic", 2); app.fx.sweat(true); app.fx.stress(3.6)
			elif err_streak >= 3:
				set_transient("stress", 3.6); say("stress", 2); app.fx.sweat(true); app.fx.stress(3.4)
			else:
				set_transient("error", 3.0); say("error", 2, 0.9); app.fx.sweat(false)
			app.sound("err")
		"PermissionRequest", "Notification":
			var nt: String = e.get("n", "")
			if ev == "Notification" and (nt == "idle_prompt" or nt == "auth_success"): return
			var already := waiting.size() > 0
			waiting[sid] = now
			if not already:
				var wp := String(sessions.get(sid, {}).get("p", project))
				if not info("%s czeka na ciebie%s" % [wp if wp != "" else "Claude", (" · zgoda: " + tool) if ev == "PermissionRequest" and tool != "" else ""], 3):
					say("waiting", 3)
				app.fx.bang(); last_nudge = now; nudges = 0; app.rig.hop(0.035, 0.3)
				app.alert(true)
		"Stop":
			waiting.erase(sid)
			err_streak = 0
			base_emo = "idle"
			if not e.has("sim"): bump_tasks()     # simulator events don't count as real tasks
			set_transient("done", 3.4)
			var n := tasks_today
			var ds: Dictionary = sessions.get(sid, {})
			var still := 0
			for o in sessions.values(): if o.st in ["work", "wait"]: still += 1
			if n in [5, 10, 15, 20, 30, 50, 75, 100]: say("milestone", 2, 1.0, n)
			elif not info("%s gotowe ✓%s%s" % [String(ds.get("p", project)), (" w " + _mmss(float(ds.get("took", 0.0)))) if float(ds.get("took", 0.0)) >= 10.0 else "", (" · jeszcze %d w toku" % still) if still > 0 else ""], 2):
				say("done", 2)
			app.fx.check(); app.fx.sparkles(7); app.rig.hop(0.04, 0.32)
			app.sound("done")
			last_done = now
			app.alert(false)
		"SubagentStart":
			say("subagent_start", 1, 0.35)
		"SubagentStop":
			if transient == "" or now > transient_until: set_transient("subagent", 1.4)
			say("subagent", 1, 0.4)
		"PreCompact":
			set_base("read", "compact", 1.0)
		"SessionEnd":
			waiting.erase(sid)
			base_emo = "idle"
			set_transient("greet", 2.0); say("bye", 1, 0.8)

# user switched apps: wake up, look at it, sometimes comment (never while Claude needs attention)
func on_app(cat: String) -> void:
	if cat == "" or cat == app_cat: return
	var prev := app_cat
	app_cat = cat; app_since = now
	if cat in ["desktop", "other", "t3"] or prev == "": return
	last_activity = now
	if cur == "sleep" or cur == "bored": set_transient("wake", 1.3); app.rig.hop(0.025, 0.28); return
	var busy := working(base_emo) or waiting.size() > 0 or (transient != "" and now < transient_until)
	if busy or not APP_TALK.has(cat): return
	if now - last_app_say < 90.0 or now - float(app_said.get(cat, -1e9)) < 1200.0: return
	if rng.randf() > APP_TALK[cat]: return
	last_app_say = now; app_said[cat] = now
	say("app_" + cat, 1)
	match cat:
		"studio", "godot", "blender", "roblox": set_transient("surprise", 1.2); app.fx.sparkles(4); app.rig.hop(0.03, 0.3)
		"youtube", "lol": set_transient("huh", 1.8); app.fx.question()
		"pz": set_transient("surprise", 1.2); app.fx.bang()
		"music": set_transient("hum", 3.0)
		_: set_transient("greet", 1.4)

# long stretches in one app: break reminder for work, gentle lock-in nudge for YouTube
func app_tick() -> void:
	var dwell := now - app_since
	if app_cat in CREATIVE and app.cursor_idle() < 60.0: last_activity = now    # user is working: watch, don't fall asleep
	if working(base_emo) or waiting.size() > 0 or not app.settings.przypomnienia: return
	if app_cat in CREATIVE and dwell > 3000.0 and now - last_break_say > 3600.0:
		last_break_say = now; say("break_long", 2); set_transient("stretch", 2.8)
	if app_cat == "youtube" and dwell > 1200.0 and now - last_yt_nudge > 1800.0 and yt_nudges < 3:
		last_yt_nudge = now; yt_nudges += 1; say("youtube_long", 2); set_transient("pout", 2.4); app.fx.anger()
	if app_cat != "youtube" and dwell > 600.0: yt_nudges = 0

func track(ev: String, sid: String, p: String, nt: String) -> void:
	if ev == "SessionEnd": sessions.erase(sid); return
	var s: Dictionary = sessions.get(sid, {"p": p, "st": "idle", "turn": now, "took": 0.0, "last": now})
	if p != "": s.p = p
	s.last = now
	match ev:
		"UserPromptSubmit": s.st = "work"; s.turn = now; s.errs = 0
		"PreToolUse", "PostToolUse", "SubagentStart", "SubagentStop", "PreCompact":
			if s.st != "work":
				if s.st != "wait": s.turn = now        # after a permission prompt the same turn continues
				s.st = "work"
		"PostToolUseFailure": s.st = "work"; s.errs = int(s.get("errs", 0)) + 1
		"PermissionRequest": s.st = "wait"
		"Notification":
			if nt != "idle_prompt" and nt != "auth_success": s.st = "wait"
		"Stop":
			s.st = "done"; s.took = now - float(s.turn)
			if not sid.begins_with("sim"): stat("secs", minf(float(s.took), 3600.0))
		"StopFailure": s.st = "err"; s.took = now - float(s.turn)
	sessions[sid] = s

# factual bubble (what happened, where, how long) instead of a random line; personality lines stay for the
# chatty level (gadatliwość 3) every other time. Returns false when the caller should fall back to say().
var info_flip := false
func info(text: String, prio: int) -> bool:
	if mute: return true
	if app.settings.quiet: return true
	if int(app.settings.gadatliwosc) >= 3:
		info_flip = not info_flip
		if info_flip: return false
	if app.bubble.busy() and app.bubble.prio > prio: return true
	app.bubble.show_text(text.left(70), prio)
	if prio >= 3 or not app.voice_on(): app.sound("call" if prio >= 3 else "pop")
	return true

# the most relevant session for the badge: waiting > error > working (longest) > freshly done
func badge_state() -> Array:
	for k in sessions.keys():
		var s: Dictionary = sessions[k]
		if now - float(s.last) > (900.0 if s.st == "work" else 600.0): sessions.erase(k)
	var best := {}; var rank := -1
	var active := 0
	for s in sessions.values():
		var r := -1
		match s.st:
			"wait": r = 4
			"err": r = 3 if now - float(s.last) < 120.0 else -1
			"work": r = 2
			"done": r = 1 if now - float(s.last) < 90.0 else -1
		if s.st in ["wait", "work"]: active += 1
		if r > rank or (r == rank and r == 2 and float(s.turn) < float(best.turn)): rank = r; best = s
	if rank < 0:
		if focus_until > now: return ["focus", "skupienie", _mmss(focus_until - now), 0]
		var nr := next_reminder()
		if not nr.is_empty() and float(nr.at) - _unix() < 600.0: return ["focus", String(nr.text), _mmss(float(nr.at) - _unix()), 0]
		return ["", "", "", 0]
	var more: int = maxi(0, active - (1 if best.st in ["wait", "work"] else 0))
	match best.st:
		"wait": return ["wait", best.p, "czeka", more]
		"err": return ["err", best.p, "błąd", more]
		"work":
			if int(best.get("errs", 0)) >= 5: return ["err", best.p, "błędy x%d" % int(best.errs), more]
			return ["work", best.p, _mmss(now - float(best.turn)), more]
		_: return ["done", best.p, _mmss(float(best.took)), more]

static func _mmss(x: float) -> String:
	var n := int(maxf(x, 0.0))
	return "%d:%02d" % [n / 60, n % 60] if n < 3600 else "%dh%02d" % [n / 3600, (n % 3600) / 60]

func session_lines() -> Array:
	var out := []
	for s in sessions.values():
		var st: String = {"wait": "czeka na ciebie", "work": "pracuje " + _mmss(now - float(s.turn)), "done": "gotowe (" + _mmss(float(s.took)) + ")",
			"err": "błąd", "idle": "bezczynna"}.get(s.st, s.st)
		out.append("%s %s - %s" % [{"wait": "!", "work": "•", "done": "✓", "err": "×"}.get(s.st, "·"), s.p if s.p != "" else "?", st])
	return out

# ---- reminders ("przypomnij mi za 20 min ...", from the panel, tray menu or Claude via tools/iskra.js)
# stored as unix time in settings, so they survive a restart; shown even with bubbles off (you asked for them)
static func _unix() -> float: return Time.get_unix_time_from_system()

func reminders() -> Array:
	if typeof(app.settings.get("reminders")) != TYPE_ARRAY: app.settings.reminders = []
	return app.settings.reminders

func add_reminder(mins: float, text: String) -> void:
	text = text.strip_edges().left(60)
	if text == "": text = "Minęło %d min." % int(mins)
	reminders().append({"at": _unix() + mins * 60.0, "text": text})
	reminders().sort_custom(func(a, b): return float(a.at) < float(b.at))
	app.save_settings()
	set_transient("greet", 1.4); app.fx.sparkles(4)
	app.bubble.show_text("Dobra, za %s: %s" % [_dur(mins * 60.0), text], 2)

func cancel_reminder(i: int) -> void:
	if i >= 0 and i < reminders().size(): reminders().remove_at(i); app.save_settings()

func next_reminder() -> Dictionary:
	return reminders()[0] if reminders().size() > 0 else {}

func reminder_tick() -> void:
	if reminders().is_empty() or float(reminders()[0].at) > _unix(): return
	if app.settings.hidden or app_cat in app.GAMES: return                         # game: wait until you're done
	var r: Dictionary = reminders().pop_front(); app.save_settings()
	app.add_notice("Przypominam: " + String(r.text), "waiting", 9.0)
	stat("reminders")

# ---- focus mode
func start_focus(mins: float) -> void:
	focus_len = mins * 60.0; focus_until = now + focus_len; focus_distract = 0.0
	last_activity = now; set_transient("greet", 1.6); app.fx.sparkles(6); say("focus_start", 2)

func stop_focus() -> void:
	if focus_until <= now: return
	focus_until = 0.0; set_transient("pout", 1.8); say("focus_stop", 2)

func focus_tick(dt: float) -> void:
	if focus_until <= 0.0: return
	if now >= focus_until:
		focus_until = 0.0; focus_done_today += 1; stat("focus")
		set_transient("commit", 3.2); app.fx.confetti(30); app.fx.sparkles(8); app.rig.hop(0.06, 0.4)
		app.add_notice("Koniec skupienia. Należy ci się przerwa!", "done", 7.0); app.sound("yay"); return
	if app_cat in ["youtube", "lol", "discord", "roblox", "pz"]:
		focus_distract += dt
		if focus_distract > 15.0 and now - last_focus_nag > 120.0:
			last_focus_nag = now; set_transient("pout", 2.6); app.fx.anger(); app.rig.hop(0.03, 0.3)
			say("focus_distract", 3); app.alert(false)
	else: focus_distract = maxf(0.0, focus_distract - dt * 2.0)

func on_tool(t: String, kind: String, sid: String) -> void:
	var emo := "think"; var cat := "think"
	match t:
		"Read", "Grep", "Glob", "LS", "NotebookRead", "ToolSearch", "ListMcpResourcesTool", "ReadMcpResourceTool":
			emo = "read"; cat = "read"
		"WebFetch", "WebSearch":
			emo = "read"; cat = "web"
		"Edit", "Write", "MultiEdit", "NotebookEdit":
			emo = "code"; cat = "code"
		"Bash", "PowerShell", "BashOutput", "Monitor":
			if kind == "test": emo = "testwait"; cat = "testwait"
			else: emo = "code"; cat = "cmd"
		"Task", "Agent":
			emo = "think"; cat = "subagent_start"
		"AskUserQuestion", "ExitPlanMode":
			var first := waiting.is_empty()
			waiting[sid] = now
			say("waiting", 3); app.fx.bang(); last_nudge = now; nudges = 0
			if first: app.alert(true)
			return
		_:
			if t.begins_with("mcp__"): emo = "code"; cat = "code"
	set_base(emo, cat, 0.6)

func set_base(emo: String, cat: String, chance: float) -> void:
	var changed := base_emo != emo
	base_emo = emo
	if changed and now - last_work_say > 7.0:
		last_work_say = now; say(cat, 1, chance)

func bump_tasks() -> void:
	if tasks_date != _today(): tasks_date = _today(); tasks_today = 0
	tasks_today += 1
	stat("tasks")
	app.save_settings()

func stat(key: String, add := 1.0) -> void:
	if stats.get("date", "") != _today():
		if stats.get("date", "") != "": stats_prev = stats.duplicate()
		stats = {"date": _today(), "tasks": float(tasks_today) if tasks_date == _today() else 0.0, "secs": 0.0, "errors": 0.0,
			"commits": 0.0, "tests": 0.0, "focus": 0.0}
	stats[key] = float(stats.get(key, 0.0)) + add

static func _dur(x: float) -> String:
	var m := int(x / 60.0)
	return "%d min" % m if m < 60 else "%dh%02d" % [m / 60, m % 60]

func summary(st: Dictionary, label: String) -> String:
	if st.is_empty() or float(st.get("tasks", 0)) + float(st.get("focus", 0)) == 0.0: return label + ": jeszcze nic. Spokojnie."
	var parts := ["%d zad." % int(st.tasks)]
	if float(st.secs) >= 60.0: parts.append("Claude " + _dur(float(st.secs)))
	if float(st.commits) > 0: parts.append("%d commit." % int(st.commits))
	if float(st.tests) > 0: parts.append("%d testów OK" % int(st.tests))
	if float(st.focus) > 0: parts.append("%d skupień" % int(st.focus))
	return label + ": " + ", ".join(parts)

func show_summary() -> void:
	stat("tasks", 0.0)
	set_transient("greet", 2.0); app.fx.sparkles(5)
	app.bubble.show_text(summary(stats, "Dziś"), 3)

func on_click(zone := "") -> void:
	if now < click_block_until: return
	clicks.append(now)
	clicks = clicks.filter(func(c): return now - c < 4.0)
	last_activity = now
	if now - last_click_react < 0.55: return
	last_click_react = now
	if cur == "sleep" or cur == "bored":
		set_transient("wake", 1.5); say("wake", 2); app.fx.bang(); app.rig.hop(0.03, 0.3); return
	# Claude needs you (or just finished): a click on her takes you straight to the Claude window
	if waiting.size() > 0 or now - last_done < 25.0:
		last_done = -1e9
		app.focus_claude(); set_transient("greet", 1.4); app.rig.hop(0.03, 0.28); say("focus", 2, 0.9)
		return
	if clicks.size() >= 5:
		click_block_until = now + 6.0; clicks.clear()
		set_transient("pout", 2.6); say("click_spam", 2); app.fx.anger()
		return
	match zone:
		"cheek":
			set_transient("pout", 2.0); app.fx.blush(2.6); app.rig.hop(0.02, 0.22); say("poke", 2, 0.9); return
		"ahoge":
			set_transient("giggle", 1.6); app.curls.aho_v += Vector2(4.0, -9.0); app.fx.sparkles(3); say("ahoge", 2, 0.85); return
		"skirt":
			set_transient("pout", 2.4); app.fx.blush(2.4); app.fx.anger(); app.rig.hop(0.03, 0.26); say("skirt", 2, 0.95); return
	var kinds := ["blush", "surprise", "giggle", "huh", "pout", "pout", "greet"]
	var k := ""
	for i in 10:
		k = kinds[rng.randi() % kinds.size()]
		if k != last_click_kind: break
	last_click_kind = k
	match k:
		"blush": set_transient("blush", 2.0); app.fx.blush(2.2); say("click_pout", 1, 0.8)
		"surprise": set_transient("surprise", 1.3); app.fx.bang(); app.rig.hop(0.035, 0.3); say("click", 1, 0.75)
		"giggle": set_transient("giggle", 1.6); app.fx.heart(1); say("click", 1, 0.6)
		"huh": set_transient("huh", 1.6); app.fx.question(); say("click", 1, 0.7)
		"pout": set_transient("pout", 2.2); app.fx.blush(2.2); app.fx.anger(); say("click_pout", 1, 0.95)
		"greet": set_transient("greet", 1.6); say("click", 1, 0.7)

# cursor hovering over the head: detect petting (back-and-forth strokes)
func on_hover(p: Vector2, over_head: bool) -> void:
	if not over_head or dragging: pet_last_x = NAN; return
	if is_nan(pet_last_x): pet_last_x = p.x; return
	var dx := p.x - pet_last_x
	if absf(dx) > 2.5:
		var d := int(signf(dx))
		if pet_dir != 0 and d != pet_dir: pet_flips.append(now)
		pet_dir = d; pet_last_x = p.x
	pet_flips = pet_flips.filter(func(t): return now - t < 1.6)
	if pet_flips.size() >= 4:
		pet_flips.clear()
		last_activity = now
		if cur != "pet": app.fx.heart(2); app.fx.blush(2.4)
		set_transient("pet", 2.4)
		if now - last_pet_say > 15.0: last_pet_say = now; say("pet", 1, 0.9)

func on_drag_start() -> void:
	dragging = true; last_activity = now; micro = ""; say("drag", 1, 0.55)

func on_drag_end(dizzy := false) -> void:
	if not dragging: return
	dragging = false; last_activity = now
	app.rig.hop(0.025, 0.3)
	if dizzy:
		set_transient("stress", 2.6); app.fx.sweat(false); app.fx.question(); say("dizzy", 2)
		return
	set_transient("surprise", 0.6)
	say("drop", 1, 0.35)

# --- windows: jumping onto / riding / being thrown (driven by main.windows_tick)
func on_jump(home := false) -> void:
	last_activity = now; micro = ""
	set_transient("drag", 0.85)
	if not home: say("perch_go", 1, 0.5)

func on_landed_perch(from_fly := false) -> void:
	last_activity = now
	app.rig.hop(0.02, 0.25)
	set_transient("giggle" if from_fly else "greet", 1.4)
	say("perch_fly" if from_fly else "perch", 1, 0.8)

func on_landed_home() -> void:
	app.rig.hop(0.02, 0.25); set_transient("surprise", 0.6)

func on_ride() -> void:
	set_transient("hold", 1.8); app.fx.bang(); say("perch_ride", 1, 0.8)

func on_thrown_land() -> void:
	last_activity = now
	app.rig.hop(0.03, 0.3)
	set_transient("pout", 2.4); app.fx.anger(); app.fx.blush(2.0); say("thrown", 2)

func on_reload() -> void:
	last_activity = now
	reloads += 1
	set_transient("surprise", 2.2); app.fx.sparkles(8); say("reload", 2)

func update(dt: float, activity := "") -> String:
	now += dt
	if app.duet.in_chat(): waiting.clear(); base_emo = "idle" if activity == "" else base_emo      # only the open chat counts
	for s in waiting.keys():
		if now - waiting[s] > 900.0: waiting.erase(s)
	var is_waiting := waiting.size() > 0
	if working(base_emo) and now - last_event > 150.0: base_emo = "idle"
	var emo: String
	if forced != "": emo = forced
	elif dragging: emo = "drag"
	elif activity != "": emo = activity
	elif transient != "" and now < transient_until: emo = transient
	elif is_waiting: emo = "waiting"
	elif base_emo != "idle": emo = base_emo
	else:
		transient = ""
		var quiet := now - maxf(last_event, last_activity)
		if quiet > 600.0: emo = "sleep"
		elif quiet > 240.0: emo = "bored"
		else: emo = idle_micro()
	if emo != cur: enter(emo)
	app_tick()
	focus_tick(dt)
	reminder_tick()
	continuous(emo, dt, is_waiting)
	look(emo)
	return emo

func idle_micro() -> String:
	var rest := "night" if night() else "idle"
	if micro_next != "" and now >= micro_next_at:
		micro = micro_next; micro_until = now + (0.9 if micro == "sneeze" else 1.2); micro_next = ""
	if micro != "" and now < micro_until: return micro
	micro = ""
	if now < next_micro: return rest
	next_micro = now + rng.randf_range(6.0, 13.0)
	var opts := [["lookL", 14.0], ["lookR", 14.0], ["hum", 10.0], ["stretch", 5.0], ["yawn", 18.0 if night() else 2.5],
		["cursor", 12.0], ["sneeze", 1.6], ["cocoa", 2.0], ["chat", 2.0], ["sway", 8.0]]
	var sum := 0.0
	for o in opts: sum += o[1]
	var x := rng.randf() * sum
	var pick := "lookL"
	for o in opts:
		x -= o[1]
		if x <= 0.0: pick = o[0]; break
	match pick:
		"lookL", "lookR": micro = pick; micro_until = now + rng.randf_range(1.3, 2.2)
		"hum": micro = "hum"; micro_until = now + 4.2; say("hum", 0, 0.3)
		"stretch": micro = "stretch"; micro_until = now + 2.8; say("stretch", 0, 0.35)
		"yawn": micro = "yawn"; micro_until = now + 2.3; say("yawn", 0, 0.3)
		"sneeze": micro = "sneeze_pre"; micro_until = now + 1.0; micro_next = "sneeze"; micro_next_at = now + 1.0
		"cocoa": micro = "cocoa"; micro_until = now + 6.5; say("cocoa", 0, 0.5)
		"chat":
			if now - last_idle_chat > (180.0 if int(app.settings.gadatliwosc) >= 3 else 420.0): last_idle_chat = now; say("idle", 0)
	return micro if micro != "" else rest

func enter(emo: String) -> void:
	var prev := cur
	cur = emo; cur_start = now
	match emo:
		"sleep": say("sleep", 0, 0.6)
		"bored": say("bored", 0, 0.7)
		"sneeze": app.fx.poof(); app.rig.hop(0.02, 0.25); say("sneeze", 1, 0.8)
	if prev == "sleep": app.fx.clear_kind("zzz")
	app.on_emotion(emo)

func continuous(emo: String, dt: float, is_waiting: bool) -> void:
	fx_timer -= dt
	if fx_timer <= 0.0:
		fx_timer = 0.5
		match emo:
			"sleep": app.fx.zzz(); fx_timer = 1.2
			"hum", "giggle": app.fx.note(); fx_timer = 0.8
			"happy", "commit": app.fx.sparkles(2); fx_timer = 0.4
			"done": app.fx.sparkles(1); fx_timer = 0.5
			"pet": app.fx.heart(1); fx_timer = 0.6
			"stress", "panic":
				if rng.randf() < 0.45: app.fx.sweat(false)
				fx_timer = 0.9
			"code":
				if rng.randf() < 0.15: app.fx.sparkles(1)
				fx_timer = 1.2
			"cocoa": app.fx.steam(); fx_timer = 0.7
			"think":
				if rng.randf() < 0.3: app.fx.dots()
				fx_timer = 1.5
	if is_waiting and emo == "waiting" and now - last_nudge > 40.0 and nudges < 3:
		last_nudge = now; nudges += 1; say("nudge", 3); app.fx.bang(); app.rig.hop(0.03, 0.3)
	if night() and emo in ["night", "idle", "code", "think"] and now - last_night_say > 1200.0:
		last_night_say = now
		say("night_late" if _hour() >= 3 else "night", 2)
		if emo == "night" or emo == "idle": set_transient("yawn", 2.3)

func look(emo: String) -> void:
	var free := emo in ["idle", "night", "greet", "huh", "surprise", "waiting", "bored", "drag", "hum", "wake", "done", "subagent", "error"]
	if not free: return
	if app.cursor_recent():
		app.rig.look_target = app.cursor_dir()
	elif emo == "idle" or emo == "night":
		var watch: bool = app_cat in CREATIVE or app_cat in ["youtube", "roblox", "pz", "lol"]
		if now > next_saccade:
			next_saccade = now + rng.randf_range(1.4, 4.0)
			sac = Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.25, 0.25))
			if watch: sac *= 0.25
			if rng.randf() < 0.4: sac = Vector2.ZERO
		app.rig.look_target = (app.dir_to_screen(app.fg_center) + sac) if watch else sac
	else:
		app.rig.look_target = Vector2.ZERO
