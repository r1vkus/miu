# 23.12 "bardzo interactive": what she does from what you do on the computer.
#   music app (Spotify...) -> in front: dances / nods in a loop with calmer stretches; open in the background: now and then
#                             a short groove. Fixed tempo (~116 BPM): she doesn't listen to the sound at all.
#   working in Studio / code -> types along while you're busy and the mouse rests; a long stretch then a pause of 8 s+ = she stretches
#   Studio / code          -> sits on that window (when "Siada na oknach" is on), brings cocoa after ~45 min
#   YouTube                -> watches with you, popcorn in hand (sitting on the browser if it isn't maximized)
#   Discord                -> cranes over toward the window, hand over her eyes ("kto pisze?")
# Input: iskra-helper "_act" (~1 s): i = ms since the last keyboard/mouse input anywhere (GetLastInputInfo, like a screen saver).
# No keys, no sound. Music = which apps are open (the tasklist main.gd already runs for games) + the foreground category.
# Never in games (she's hidden there anyway) and off with the panel switch (then the helper doesn't send even that).
class_name Vibe
extends RefCounted

const CREATIVE := ["studio", "godot", "blender", "code"]
const COCOA_AFTER := 2700.0          # ~45 min in creative apps (short trips elsewhere don't reset it)
const BPM := 116.0

var app
var brain
var rng := RandomNumberGenerator.new()
var test := false                    # --vibetest (render mode): logic check without the helper
# from the helper / main
var idle_ms := 1e9
var act_at := -100.0
var music_open := false              # a music app is running (main.scan_games)
# derived state
var music := ""                      # "" | "front" (music app in front) | "back" (open behind other windows)
var music_t := 0.0
var typing := false
var typing_since := 0.0
var on_t := 0.0
var off_t := 0.0
var stretch_pending := false
var stretch_by := 0.0
var last_stretch := -1e9
var phase := ""                      # music: "dance" | "groove" | "" (a break: normal idle)
var phase_until := 0.0
var watch_rest := true
var watch_until := 0.0
var creative_secs := 0.0
var away_secs := 0.0
var cocoa_done := false
var last_auto_perch := -1e9
var last_spy := -1e9
var perch_visit := -1.0              # app_since of the app visit she already jumped onto (once per visit)
var last_pick := 0.0
var showing := ""                    # what pick() returned last (main.windows_tick: no sit fidgets over it)

func _init(a) -> void:
	app = a; brain = a.brain
	rng.randomize()
	app.rig.bpm = BPM

func enabled() -> bool:
	return bool(app.settings.apps) and bool(app.settings.get("aktywnosc", true)) and (test or not app.render_mode)

func on_act(j: Dictionary) -> void:
	act_at = brain.now
	idle_ms = float(j.get("i", -1))
	if idle_ms < 0.0: idle_ms = 1e9

func calm() -> bool:
	return not brain.dragging and (brain.transient == "" or brain.now >= brain.transient_until) and not app.talking() \
		and app.emote_name == "" and app.morph_t < 0.0

func reset() -> void:
	music = ""; typing = false; phase = ""; stretch_pending = false; showing = ""
	app.rig.beat_target = 0.0

# called by brain.update every frame: the activity pose she should hold right now ("" = none)
func pick(dt: float) -> String:
	if not enabled():
		if music != "" or typing or showing != "": reset()
		return ""
	var now: float = brain.now
	if now - last_pick > 1.0:                                 # she was hidden (full screen, game): start fresh, no stale stretch
		typing = false; stretch_pending = false; on_t = 0.0
		away_secs += now - last_pick
		if away_secs > 600.0: creative_secs = 0.0; cocoa_done = false
	last_pick = now
	if now - act_at > 4.0: idle_ms = 1e9                     # helper quiet (paused, old, setting just switched on)
	var helper_ok: bool = idle_ms < 1e8
	var cat: String = brain.app_cat
	# --- music: which app is open / in front (fast when it comes to the front, 5 s grace when it leaves: alt-tabbing)
	var m := "front" if cat == "music" else ("back" if music_open else "")
	if m != music:
		music_t += dt
		if music_t > (1.5 if m == "front" else 5.0):
			music_t = 0.0; music = m; phase = ""; phase_until = 0.0
	else: music_t = 0.0
	# --- busy in an editor: input in the last 2 s while the mouse rests ~ typing (no keys are read, only "something happened")
	var busy: bool = idle_ms < 2000.0 and app.cursor_idle() > 1.0
	if busy: on_t += dt; off_t = 0.0
	else: off_t += dt; on_t = 0.0
	if not typing and on_t > 1.5 and cat in CREATIVE:
		typing = true; typing_since = now; stretch_pending = false
	if typing and (off_t > 2.5 or cat not in CREATIVE):
		typing = false
		if now - typing_since > 30.0 and cat in CREATIVE: stretch_pending = true; stretch_by = now + 60.0
	if stretch_pending:
		if now > stretch_by or typing: stretch_pending = false
		elif helper_ok and idle_ms >= 8000.0 and calm():      # a real pause after a long stretch of work
			stretch_pending = false
			if now - last_stretch > 240.0:
				last_stretch = now; brain.set_transient("stretch", 2.8); brain.say("typing_stop", 0, 0.35)
	var dwell: float = now - brain.app_since
	if typing or music == "front" or (cat == "youtube" and dwell > 5.0): brain.last_activity = now     # don't nod off while things happen
	# --- creative session: cocoa after ~45 min (only time you're actually there: input in the last 5 min)
	if cat in CREATIVE and helper_ok and idle_ms < 300000.0: creative_secs += dt; away_secs = 0.0
	else:
		away_secs += dt
		if away_secs > 600.0: creative_secs = 0.0; cocoa_done = false
	if creative_secs > COCOA_AFTER and not cocoa_done and calm() and not typing:
		cocoa_done = true
		brain.set_transient("cocoa", 7.0); brain.say("cocoa_bring", 1); app.fx.sparkles(3)
	# --- sit on the window you work / watch in: once per visit (drag her off and she stays off until you come back to it)
	if (cat in CREATIVE or cat == "youtube") and app.perch == "" and dwell > 3.0 and perch_visit != brain.app_since \
			and now - last_auto_perch > 120.0 and calm() and not app.press and not app.menu_open():
		perch_visit = brain.app_since
		if app.start_perch(): last_auto_perch = now
	# --- what to show
	var show := ""
	if app.talking(): show = ""
	elif typing: show = "code"
	elif cat == "youtube" and dwell > 5.0 and brain.focus_until <= now:     # during a focus block she pouts instead
		if now >= watch_until:
			watch_rest = not watch_rest
			watch_until = now + (rng.randf_range(15.0, 30.0) if watch_rest else rng.randf_range(70.0, 130.0))
		if not watch_rest: show = "watch"
	elif music == "front": show = _music_phase(now)
	elif music == "back" and now - maxf(brain.last_event, brain.last_activity) < 200.0: show = _music_phase(now)   # not when she's dozing
	if cat != "youtube": watch_rest = true; watch_until = 0.0     # next time she starts with the popcorn right away
	# nodding layer: always with the music app in front, otherwise only while she grooves
	app.rig.beat_target = 1.0 if music == "front" or show in ["dance", "groove"] else 0.0
	showing = show
	return show

func _music_phase(now: float) -> String:
	if now < phase_until: return phase
	if music == "front":
		match phase:
			"dance": phase = "groove"; phase_until = now + rng.randf_range(25.0, 45.0)
			"groove":
				if rng.randf() < 0.45: phase = ""; phase_until = now + rng.randf_range(15.0, 30.0)
				else: phase = "dance"; phase_until = now + rng.randf_range(16.0, 26.0)
			_: phase = "dance"; phase_until = now + rng.randf_range(16.0, 26.0)
	else:      # open behind other windows: mostly nothing, now and then a little groove (it may well be paused)
		if phase == "":
			if phase_until == 0.0: phase_until = now + rng.randf_range(20.0, 60.0); return ""
			phase = "dance" if rng.randf() < 0.25 else "groove"; phase_until = now + rng.randf_range(12.0, 22.0)
		else: phase = ""; phase_until = now + rng.randf_range(90.0, 240.0)
	return phase

# the foreground app changed (brain.on_app): returns true when she reacted with her body (brain then skips its own pose)
func on_app(cat: String) -> bool:
	if not enabled() or cat != "discord" or brain.now - last_spy < 120.0 or not calm(): return false
	if app.perch != "": return false                      # sitting on a window: she hops over to it by herself
	last_spy = brain.now
	var dx: float = app.fg_center.x - app.head_screen_abs().x
	if absf(dx) < 160.0: brain.set_transient("huh", 2.0); app.fx.question()
	else: brain.set_transient("spyL" if dx > 0.0 else "spyR", 3.2)
	return true

func status() -> Array:
	return [int(minf(idle_ms, 99999.0)), music, typing, phase, int(creative_secs), music_open]
