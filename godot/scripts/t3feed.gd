# 23.12 (user: she should show up when a project thread in T3 Code writes; "bo ja nie wiem, kiedy coś gotowe jest albo czy
# coś robić mam"). tools/t3_watch.py reads T3's local database READ-ONLY and sends "_t3n" (a reply that is done / waits for
# you) and "_t3c" (you answered there). Here they are glued into ONE notice:
#   "GOTOWE · <project> <thread>: <what>"      ~9 s, click opens the thread
#   "TWÓJ RUCH · <project> <thread>: <what>"   stays until you click her (click opens the thread) or answer in T3
# Never during a game / full screen / while you hid her: they wait and show afterwards, glued together.
# T3 in front: "done" ones are dropped (you see them there), "your move" waits until you leave T3.
# A reminder / focus notice may cut in: the "your move" steps aside and comes back after it.
class_name T3Feed
extends RefCounted

const GLUE := 2.5              # wait this long after the first event: several threads finishing together = one bubble
const DONE_SEC := 9.0
const MAX_AGE := 7200.0        # older than 2 h when she can finally show it: not news any more
const NAMES := 3               # "Gotowe: a, b, c +2"

var app
var pid := 0                   # reader process; -1 = could not start (no Python): retried when the setting changes
var started_with := ""
var restarts := 0
var check_t := 0.0
var pending := []              # {k, proj, th, tid, txt, env, at}
var first_at := -1.0
var parked := {}               # a "your move" that stepped aside for a reminder
var test := false              # --render --t3test: no reader, no T3 database, opening a thread only noted
var opened := ""

func _init(a) -> void: app = a

func db_path() -> String: return OS.get_environment("USERPROFILE").path_join(".t3/userdata/statev2.sqlite")

func available() -> bool: return FileAccess.file_exists(db_path())

func wanted() -> bool: return bool(app.settings.get("t3", false)) and (test or not app.render_mode and available())

# start / stop / restart the reader to match the settings (on start, and with retry=true when "t3"/"t3_projekty" change)
func sync(retry := false) -> void:
	var proj := String(app.settings.get("t3_projekty", ""))
	if retry: restarts = 0
	if pid < 0 and retry: pid = 0
	if pid > 0 and (not wanted() or proj != started_with): stop()
	if wanted() and pid == 0 and not test:
		var script: String = app.ROOT.path_join("tools/t3_watch.py")
		if not FileAccess.file_exists(script): pid = -1; return
		started_with = proj
		pid = OS.create_process("pythonw", ["-I", "-B", script, str(OS.get_process_id()), proj])
		if pid <= 0: pid = -1
	if not wanted():
		pending.clear(); first_at = -1.0; parked = {}
		if is_ours(app.notice): app.end_notice()

func stop() -> void:
	if pid > 0 and OS.is_process_running(pid): OS.kill(pid)   # the real pythonw behind the WindowsApps launcher stops too: it watches its parent
	pid = 0

static func is_ours(n: Dictionary) -> bool: return n.get("t3", false)

func on_event(j: Dictionary) -> void:
	if not wanted(): return
	if String(j.get("e", "")) == "_t3c":
		var tid := String(j.get("tid", ""))
		var not_it := func(x): return not (x.k == "move" and x.tid == tid)
		pending = pending.filter(not_it)
		for n in app.notices:
			if is_ours(n) and n.moves.has(tid):
				n.events = n.events.filter(not_it); n.moves = n.moves.filter(func(x): return x != tid)
		app.notices = app.notices.filter(func(n): return not is_ours(n) or not n.moves.is_empty() or not n.sticky)
		if not parked.is_empty():
			parked.events = parked.events.filter(not_it)
			if parked.events.filter(func(x): return x.k == "move").is_empty(): parked = {}
		if is_ours(app.notice) and app.notice.moves.has(tid):
			var rest: Array = app.notice.events.filter(not_it)
			if rest.filter(func(x): return x.k == "move").is_empty(): app.end_notice()      # answered in T3: nothing left for you
			else: reshow(app.notice, build(rest), false)
		return
	var k := String(j.get("k", ""))
	if k != "done" and k != "move": return
	if k == "done" and in_t3(): return
	var ev := {"k": k, "proj": String(j.get("proj", "")).left(20), "th": String(j.get("th", "")).left(28),
		"tid": String(j.get("tid", "")), "txt": String(j.get("txt", "")).left(120), "env": String(j.get("env", "")), "at": app.t}
	if pending.is_empty(): first_at = app.t
	pending.append(ev)

func in_t3() -> bool: return app.brain != null and app.brain.app_cat == "t3"

func blocked() -> bool: return app.hidden_fs or app.game_on or app.settings.hidden or app.gone()

# a reminder wants the bubble: our sticky one steps aside (called from main.notice_tick)
func park(n: Dictionary) -> void: parked = n

func tick() -> void:
	check_t -= 1.0 / maxf(1.0, Engine.get_frames_per_second())
	if check_t <= 0.0 and not test:                            # reader died (odd data, Python updated...): start it again
		check_t = 30.0
		if pid > 0 and not OS.is_process_running(pid):
			pid = 0
			if restarts < 5: restarts += 1; sync()
	if not parked.is_empty() and app.notice.is_empty() and app.notices.is_empty() and not blocked():
		var back := parked; parked = {}
		back.said = false; back.wait = 0.0; back.again = true; back.queued = app.t    # back after the reminder, no second fanfare
		app.notices.push_front(back)
		return
	if pending.is_empty(): return
	if app.t - first_at < GLUE or blocked(): return
	pending = pending.filter(func(x): return app.t - float(x.at) < MAX_AGE)
	if in_t3():
		pending = pending.filter(func(x): return x.k == "move")
		if pending.is_empty(): first_at = -1.0
		return
	if pending.is_empty(): first_at = -1.0; return
	var cur: Dictionary = app.notice
	if not cur.is_empty() and not is_ours(cur): return             # a reminder is on: after it
	if not parked.is_empty(): return                               # ours is waiting behind a reminder: glued in when it's back
	var fresh_move := pending.any(func(x): return x.k == "move")
	var evs: Array = pending.duplicate()
	pending.clear(); first_at = -1.0
	if is_ours(cur):
		reshow(cur, build(cur.events + evs), fresh_move)          # still showing ours: one bubble with everything
	else:
		app.notices.push_front(build(evs))

func reshow(cur: Dictionary, n: Dictionary, fanfare: bool) -> void:
	cur.merge(n, true); cur.said = false; cur.wait = 0.0; cur.again = not fanfare; cur.left = DONE_SEC

# newest per thread wins, except that a "done" never hides a "your move" of the same thread: only answering it does
static func squash(evs: Array) -> Array:
	var by := {}
	for e in evs:
		if by.has(e.tid) and by[e.tid].k == "move" and e.k == "done": continue
		by.erase(e.tid); by[e.tid] = e                            # erase first: keeps them in arrival order
	return by.values()

static func where(e: Dictionary) -> String:
	return (String(e.proj) + " " + String(e.th)).strip_edges()

static func names(evs: Array) -> String:
	var s := ", ".join(evs.slice(0, NAMES).map(func(e): return where(e)))
	return s + (" +%d" % (evs.size() - NAMES) if evs.size() > NAMES else "")

func build(evs: Array) -> Dictionary:
	var all := squash(evs)
	var moves := all.filter(func(e): return e.k == "move")
	var dones := all.filter(func(e): return e.k == "done")
	var text := ""
	var main_ev: Dictionary
	if not moves.is_empty():
		main_ev = moves[-1]
		text = "TWÓJ RUCH · %s: %s" % [where(main_ev), main_ev.txt]
		if moves.size() > 1: text += " Czeka też: " + names(moves.slice(0, -1))
		if not dones.is_empty(): text += " Gotowe: " + names(dones)
	elif dones.size() == 1:
		main_ev = dones[0]
		text = "GOTOWE · %s: %s" % [where(main_ev), main_ev.txt]
	else:
		main_ev = dones[-1]
		text = "GOTOWE · " + names(dones)
	return {"text": text, "mode": "waiting" if not moves.is_empty() else "done", "provider": app.eff_provider(),
		"left": DONE_SEC, "queued": app.t, "own": true, "t3": true, "sticky": not moves.is_empty(),
		"moves": moves.map(func(e): return e.tid), "events": all, "open": main_ev}

# click on her while our notice is up: open that thread in T3 (t3code://threads/<environment>/<thread>)
func open_thread(n: Dictionary) -> void:
	var e: Dictionary = n.get("open", {})
	if String(e.get("tid", "")) == "" or String(e.get("env", "")) == "": return
	if test: opened = String(e.tid); return
	OS.shell_open("t3code://threads/%s/%s" % [String(e.env).uri_encode(), String(e.tid).uri_encode()])

func status() -> Array: return [pid, pending.size(), app.notice.get("sticky", false), not parked.is_empty()]
