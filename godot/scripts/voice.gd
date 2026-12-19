# Her voice: reads the bubble word for word (Polish, Supertonic 3, made by tools/voice.py, no internet).
# Fixed lines are ready-made clips in glos/<voice>/<md5 of the text>.ogg. Lines with a project name or a time are made on
# the spot by the local speech service (python + the model, when installed) and kept in data/glos. Neither there = silent.
# Which voice and how high: the AI model she is dressed as; the personality nudges pitch and tempo.
class_name Voice
extends Node

const VOICES := {"claude": ["F2", 1.12], "codex": ["F4", 1.12], "gemini": ["F1", 1.14], "deepseek": ["F1", 1.05],
	"qwen": ["F4", 1.18], "grok": ["F5", 1.1], "inny": ["F2", 1.2]}
const STYLE := {"iskra": 1.0, "slodka": 1.035, "rzeczowa": 0.97, "psotna": 1.02}
const PORT := 47461

var app
var player: AudioStreamPlayer
var udp := PacketPeerUDP.new()
var service := -1
var want := ""                       # clip we are waiting for
var want_text := ""
var want_voice := ""
var waited := 0.0
var poll := 0.0

func _ready() -> void:
	player = AudioStreamPlayer.new(); player.volume_db = -9.0; add_child(player)
	udp.set_dest_address("127.0.0.1", PORT)

static func clip(root: String, v: String, text: String) -> String:
	return root.path_join("glos/%s/%s.ogg" % [v, text.md5_text()])

static var _noise := RegEx.create_from_string("(?i)\\b(z{3,}|chr+|pf+)\\b|[^\\p{L}\\p{N}]")

func speak(text: String) -> void:
	stop()
	if _noise.sub(text, "", true) == "": return                        # snoring: nothing to read
	var v: Array = VOICES.get(app.eff_provider(), VOICES.claude)
	player.pitch_scale = float(v[1]) * float(STYLE.get(String(app.settings.get("osobowosc", "iskra")), 1.0))
	for root in [app.ROOT, app.DATA]:
		var p := clip(root, v[0], text)
		if FileAccess.file_exists(p): _play(p); return
	want = clip(app.DATA, v[0], text); want_text = text; want_voice = v[0]; waited = 0.0; poll = 0.0
	if service <= 0 or not OS.is_process_running(service):
		var script: String = app.ROOT.path_join("tools/voice.py")
		service = OS.create_process("pythonw.exe", [script, "serve"], false) if FileAccess.file_exists(script) and _has_model() else -1
	if service <= 0: want = ""

func _has_model() -> bool:
	return DirAccess.dir_exists_absolute(app.DATA.path_join("supertonic3")) or DirAccess.dir_exists_absolute(app.ROOT.path_join("../tools/supertonic3"))

func stop() -> void:
	want = ""
	if player: player.stop()

func _process(dt: float) -> void:
	if want == "": return
	waited += dt; poll -= dt
	if app.bubble.text == want_text: app.bubble.hold += dt          # the bubble waits for its voice
	if poll > 0.0: return
	poll = 0.1
	if FileAccess.file_exists(want):
		var p := want; want = ""
		if app.bubble.active and app.bubble.text == want_text: _play(p)
		return
	if waited > 8.0: want = ""; return
	if fmod(waited, 0.5) < 0.12:                                       # the service may still be loading: ask again
		udp.put_packet(JSON.stringify({"v": want_voice, "t": want_text}).to_utf8_buffer())

func _play(path: String) -> void:
	var st := AudioStreamOggVorbis.load_from_file(path)
	if st == null: return
	player.stream = st; player.play()
	app.bubble.follow_speech(st.get_length() / player.pitch_scale)      # text and mouth keep pace with the voice
