# Talking with her. A click starts a conversation (godot/data/dialogi.json: her line + answers to pick, works offline);
# whatever you type goes to an optional free model on this computer (llama.cpp, no internet, no limits). It answers as Miu and suggests the next answers. She can also act on it: moods, small actions, reminders, focus. Two mini games run locally.
# Kept only on this computer: the last messages in data/rozmowa.json, so she remembers; "Zapomnij" deletes it.
class_name Chat
extends Node

signal changed
const KEEP := 24
const MOODS := ["happy", "pout", "blush", "giggle", "huh", "surprise", "yawn", "sleepy", "cocoa", "stretch", "hum", "bubble", "sad", "uwu", "lap"]
const MORE := [["Opowiedz coś", "?Opowiedz mi coś ciekawego albo głupiego."], ["Zagrajmy", "!gry"], ["Inny temat", "!temat"]]

var app
var log: Array = []            # [who ("ja"/"miu"), text]
var options: Array = []        # [label, node | "!command" | "?text for the AI"]
var busy := false
var trees: Array = []
var used: Array = []
var waited := 0.0
var number := 0
var tries := 0
var score := [0, 0]

func _ready() -> void:
	var j = JSON.parse_string(FileAccess.get_file_as_string(app.ROOT.path_join("godot/data/dialogi.json")))
	if typeof(j) == TYPE_ARRAY: trees = j
	var old = JSON.parse_string(FileAccess.get_file_as_string(_file())) if FileAccess.file_exists(_file()) else null
	if typeof(old) == TYPE_ARRAY:
		for e in old: if typeof(e) == TYPE_ARRAY and e.size() == 2: log.append([String(e[0]), String(e[1])])

func _file() -> String: return app.DATA.path_join("rozmowa.json")
func _exit_tree() -> void: sleep_now()

# ---------------------------------------------------------------- conversation
func topic() -> void:
	var now := _context(); var fit: Array = []; var any: Array = []
	for i in trees.size():
		if i in used: continue
		var g := String(trees[i].get("gdy", ""))
		if g == "": any.append(i)
		elif g in now: fit.append(i)
	if any.is_empty() and fit.is_empty(): used.clear(); any = range(trees.size()).filter(func(i): return not trees[i].has("gdy"))
	var pool := fit if not fit.is_empty() and (any.is_empty() or randf() < 0.6) else any
	if pool.is_empty(): _her("No hej, co tam?", "greet"); options = MORE.duplicate(); changed.emit(); return
	var k: int = pool[randi() % pool.size()]; used.append(k)
	_node(trees[k])

func _context() -> Array:
	var h: int = Time.get_time_dict_from_system().hour; var out: Array = []
	if h < 5: out.append("noc")
	elif h < 10: out.append("rano")
	if app.brain.app_cat in ["lol", "pz", "roblox"]: out.append("gra")
	if app.brain.app_cat == "youtube": out.append("yt")
	if app.brain.app_cat in ["studio", "godot", "blender"]: out.append("gamedev")
	return out

func _node(n: Dictionary) -> void:
	_her(String(n.get("t", "")), String(n.get("m", "")))
	if String(n.get("a", "")) == "przebierz": app.dress_up()
	options = (n.o as Array).duplicate() if n.has("o") else MORE.duplicate()
	changed.emit()

func pick(i: int) -> void:
	if busy or i < 0 or i >= options.size(): return
	var label := String(options[i][0]); var next = options[i][1]
	if typeof(next) == TYPE_DICTIONARY: _me(label); _node(next); return
	var cmd := String(next)
	if cmd.begins_with("?"): _me(label); _ask(); return
	match cmd.get_slice(":", 0):
		"!temat": topic()
		"!gry":
			_me(label); _her("Dobra, w co?", "happy")
			options = [["Papier, kamień, nożyce", "!rps"], ["Zgadnij liczbę", "!liczba"], ["Jednak nie", "!temat"]]; changed.emit()
		"!rps": _me(label); score = [0, 0]; _her("No dawaj, na trzy. Raz, dwa…", "happy"); _rps_options(); changed.emit()
		"!r": _rps(label)
		"!liczba":
			_me(label); number = randi_range(1, 50); tries = 0
			_her("Mam liczbę od jeden do pięćdziesięciu. Wpisz na dole, zgadujesz.", "giggle")
			options = [["Poddaję się", "!poddaje"]]; changed.emit()
		"!poddaje": _me(label); _her("Ha! To było %d." % number, "giggle"); number = 0; options = [["Jeszcze raz", "!liczba"], ["Inny temat", "!temat"]]; changed.emit()

func send(text: String) -> void:
	text = text.strip_edges().left(400)
	if text == "" or busy: return
	_me(text)
	if number > 0 and text.is_valid_int(): _guess(int(text)); return
	number = 0
	_ask()

func forget() -> void:
	busy = false; log.clear(); used.clear(); number = 0
	if FileAccess.file_exists(_file()): DirAccess.remove_absolute(_file())
	topic()

func _me(t: String) -> void: _add("ja", t)
func _her(t: String, mood := "") -> void:
	_add("miu", t); app.brain.last_activity = app.brain.now
	app.sound("pop")
	if t.length() <= 62: app.bubble.show_text(t, 3)                  # longer ones would cover her face: the window has them
	else: app.bubble.active = false
	app.brain.mood(mood)
func _add(who: String, t: String) -> void:
	log.append([who, t]); while log.size() > KEEP: log.pop_front()
	var f := FileAccess.open(_file(), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(log))

# ---------------------------------------------------------------- mini games
func _rps_options() -> void: options = [["Papier", "!r"], ["Kamień", "!r"], ["Nożyce", "!r"], ["Koniec gry", "!temat"]]
func _rps(mine: String) -> void:
	var all := ["Papier", "Kamień", "Nożyce"]             # each one beats the next
	var a := all.find(mine); var b := randi() % 3; _me(mine)
	var t := ""; var m := ""
	if a == b: t = ["Też %s! Jeszcze raz.", "%s. Ej, nie podglądaj!"][randi() % 2] % all[b].to_lower(); m = "surprise"
	elif (a + 1) % 3 == b: score[0] += 1; t = "%s… no nie." % all[b] + ["", " Fart.", " Oszukujesz!"][randi() % 3]; m = "pout"
	else: score[1] += 1; t = "%s! Mam cię!" % all[b]; m = "giggle"
	t = t.left(1).to_upper() + t.substr(1)
	if a != b: t += " Jest %d do %d." % [score[0], score[1]]
	if score.max() >= 3:
		t = "Dobra, wygrywasz %d do %d. Pamiętaj, że dawałam fory." % score if score[0] > score[1] else "Wygrałam, %d do %d! Stawiasz kakao." % [score[1], score[0]]
		m = "pout" if score[0] > score[1] else "happy"; options = [["Rewanż", "!rps"], ["Inny temat", "!temat"]]
	else: _rps_options()
	_her(t, m); changed.emit()

func _guess(n: int) -> void:
	tries += 1
	if n == number:
		_her("Tak, %d! %s" % [n, "Za pierwszym razem?! Jak?!" if tries == 1 else "Tyle prób: %d." % tries], "surprise" if tries < 5 else "happy")
		number = 0; options = [["Jeszcze raz", "!liczba"], ["Inny temat", "!temat"]]
	else: _her(("Więcej." if n < number else "Mniej.") + (" Ciepło, ciepło." if absi(n - number) <= 3 else ""), "huh" if absi(n - number) > 3 else "giggle")
	changed.emit()

# ---------------------------------------------------------------- her own words, from the local AI
const WHO := {"iskra": "Trochę złośliwa i leniwa, łatwo się rumieni i udaje, że wcale nie.", "slodka": "Ciepła i miła, cieszy się, że ktoś z nią gada, bez docinków.",
	"rzeczowa": "Mówi krótko i konkretnie, spokojna.", "psotna": "Rozbrykana, żartuje i dogryza, ale z sympatią."}

func _system() -> String:
	var c: Array = _context(); var d := Time.get_datetime_dict_from_system()
	var seen := {"gra": "rozmówca gra w grę", "yt": "rozmówca ogląda YouTube", "gamedev": "rozmówca robi grę"}
	var now := PackedStringArray()
	for k in c: if seen.has(k): now.append(seen[k])
	var days := ["niedziela", "poniedziałek", "wtorek", "środa", "czwartek", "piątek", "sobota"]
	var ctx := "Widzisz, że " + ", ".join(now) + "." if now.size() > 0 else ""
	var who := String(WHO.get(String(app.settings.get("osobowosc", "iskra")), WHO.iskra))
	var s := "Jesteś %s, dziewczyna w stylu anime, która mieszka na pulpicie. Piszesz z osobą przy komputerze. %s\n" % [_name(), who]
	s += "Gadaj po polsku tak, jak się pisze do bliskiej kumpeli: potocznie, konkretnie o tym, co ta osoba właśnie napisała, z własnym zdaniem i drobnym absurdem. Czasem wspomnij coś ze swojego życia na pulpicie (ikonki, kursor, kosz, okna, włosy, kakao, pierogi). Jedno albo dwa krótkie zdania, do 120 znaków.\n"
	s += "Każda odpowiedź ma być nowa: nigdy nie powtarzaj zdania ani pytania, które już padło w tej rozmowie. Jak ktoś pyta, o co ci chodzi, wyjaśnij normalnie.\n"
	s += "Nigdy: „jestem z ciebie dumna”, „trzymam kciuki”, „miło to słyszeć”, „cieszę się, że gadamy”, „serio”, „szacun”, wspominanie dnia tygodnia czy pory bez powodu, emoji, motywowanie, żarty informatyczne, streszczanie tego, co ktoś napisał. Nie kończ każdej wypowiedzi pytaniem. Nie zgaduj płci rozmówcy: omijaj formy typu „zrobiłeś/zrobiłaś”. Na konkretne pytanie daj konkretną, prawdziwą odpowiedź, a jak nie wiesz, to powiedz. Liczby pisz cyframi. Nie masz internetu ani dostępu do plików.\n"
	s += "Na zaczepki erotyczne reaguj zbyciem i zmianą tematu. Gdy ktoś pisze, że chce sobie zrobić krzywdę, odłóż żarty, bądź ciepła, zachęć do telefonu 116 123 albo 112 i do bliskiej osoby.\n"
	s += "Teraz jest %02d:%02d, dzień tygodnia %s, %02d.%02d. %s\n" % [int(d.hour), int(d.minute), days[int(d.weekday)], int(d.day), int(d.month), ctx]
	s += "Odpowiedz samym JSON-em w jednej linii: {\"t\":\"twoja wypowiedź\",\"m\":\"mina\",\"o\":[\"...\",\"...\",\"...\"]}. "
	s += "m to jedno z: happy, uwu (zachwyt, słodko), lap (nieśmiała), blush, giggle, huh, pout, sad, surprise, yawn, albo czynność: cocoa (pijesz kakao), stretch (przeciągasz się), hum (nucisz), bubble (puszczasz bańki), sleepy (drzemka). Wybierz czynność, gdy ktoś o nią prosi. To tylko twoja mina: nie pisz tych słów w t. "
	s += "o to trzy różne krótkie odpowiedzi (do 28 znaków), które ROZMÓWCA mógłby ci teraz odpisać, jego słowami, nie twoimi, bez form zdradzających płeć. Przykład: gdy powiesz „Co ci zrobił szef?”, o = [\"Zabrał mi projekt\", \"Nie chcę o tym gadać\", \"Daj mi kakao\"]. "
	s += "Gdy ktoś chce, żebyś się przebrała albo zmieniła ciuchy, dodaj \"s\":1: wtedy naprawdę się przebierasz, więc powiedz coś w stylu „patrz!”, nie odsyłaj do ustawień. "
	s += "Gdy prosi o przypomnienie, dodaj \"r\":[za ile minut, \"o czym\"]. Gdy chce się skupić i żeby go pilnować, dodaj \"f\":liczba minut."
	return s

func _name() -> String: return "Mięta" if app.eff_provider() == "codex" else String(app.nick)

func _ask() -> void:
	busy = true; waited = 0.0; options = []; changed.emit(); app.brain.mood("think")
	if not _local_ready(): _failed("brak modelu")
	elif app.brain.app_cat in app.GAMES: _failed("gra")
	else: _ask_local()

# ---- free brain on this computer: llama.cpp + a Gemma model, loaded when the talk opens, gone 5 minutes after the last message
const PORT := 47463
var server := -1
var server_key := ""
var server_up := false
var server_idle := 0.0
var server_wait := 0.0
var http: HTTPRequest
var probing := false

func _ai_dir() -> String:
	for d in [app.DATA.path_join("ai"), app.ROOT.path_join("../tools/miu-ai").simplify_path()]:
		if FileAccess.file_exists(d.path_join("model.gguf")) and FileAccess.file_exists(_server_exe(d)): return d
	return ""
func _local_ready() -> bool: return _ai_dir() != ""
# 23.12: llama-cuda/ (NVIDIA, several times faster than the Vulkan build) when it's there, else llama/
func _server_exe(d: String) -> String:
	var cu := d.path_join("llama-cuda/llama-server.exe")
	return cu if FileAccess.file_exists(cu) else d.path_join("llama/llama-server.exe")

func warm_up() -> void:
	if server > 0 or not _local_ready() or app.brain.app_cat in app.GAMES: return
	var d := _ai_dir(); server_key = "%08x%08x" % [randi(), randi()]
	_reap()
	# no -ngl: llama.cpp's --fit (on by default) puts as much on the GPU as fits next to whatever else runs, the rest on the CPU
	server = OS.create_process(_server_exe(d), ["-m", d.path_join("model.gguf"), "--host", "127.0.0.1", "--port", str(PORT), "--api-key", server_key,
		"-c", "4096", "-np", "1", "--fit-target", "1280", "--sleep-idle-seconds", "420"], false)
	server_up = false; server_idle = 0.0; server_wait = 0.0; waited = 0.0
	var f := FileAccess.open(app.DATA.path_join("ai.pid"), FileAccess.WRITE)
	if f and server > 0: f.store_string(str(server))

# a server left behind by a crash would keep the graphics memory: end it (only if that pid really is llama-server)
func _reap() -> void:
	var p: String = app.DATA.path_join("ai.pid")
	if not FileAccess.file_exists(p): return
	var old := FileAccess.get_file_as_string(p).strip_edges()
	if old.is_valid_int(): OS.execute("taskkill", ["/f", "/fi", "PID eq " + old, "/fi", "IMAGENAME eq llama-server.exe"])
	DirAccess.remove_absolute(p)

func sleep_now() -> void:
	if server <= 0: return
	if http: http.cancel_request()
	server = -1; server_up = false; probing = false; _reap()

func _headers() -> PackedStringArray: return PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + server_key])

func _server_tick(dt: float) -> void:
	if server <= 0: return
	server_idle = 0.0 if busy or app.talking() else server_idle + dt
	if server_idle > 300.0 or (app.brain.app_cat in app.GAMES and not busy): sleep_now(); return
	if not server_up:
		server_wait += dt
		if server_wait < 0.4 or probing: return
		server_wait = 0.0
		if not OS.is_process_running(server):
			server = -1; if busy: _failed("serwer")
			return
		probing = true; _http().request("http://127.0.0.1:%d/health" % PORT)

func _http() -> HTTPRequest:
	if http == null: http = HTTPRequest.new(); http.timeout = 60.0; add_child(http); http.request_completed.connect(_http_done)
	return http

func _http_done(_r: int, code: int, _h: PackedStringArray, raw: PackedByteArray) -> void:
	if probing:
		probing = false; server_up = code == 200
		if server_up and busy: _post()
		return
	if not busy: return
	var j = JSON.parse_string(raw.get_string_from_utf8()) if code == 200 else null
	if typeof(j) != TYPE_DICTIONARY or not j.has("choices"): _failed("serwer"); return
	_answer(String(j.choices[0].message.content))

func _ask_local() -> void:
	warm_up()
	if server <= 0: _failed("serwer"); return
	if server_up: _post()

func _post() -> void:
	waited = 0.0
	var msgs: Array = [{"role": "system", "content": _system()}]
	for e in log.slice(-16):
		var role := "user" if e[0] == "ja" else "assistant"
		if msgs.size() == 1 and role == "assistant": msgs.append({"role": "user", "content": "(klika w ciebie)"})
		if msgs.back().role == role: msgs.back().content += "\n" + String(e[1])
		else: msgs.append({"role": role, "content": String(e[1])})
	var str_ := {"type": "string", "maxLength": 34}
	var schema := {"type": "object", "properties": {"t": {"type": "string", "maxLength": 200}, "m": {"enum": MOODS}, "o": {"type": "array", "items": str_, "minItems": 3, "maxItems": 3},
		"r": {"type": "array", "prefixItems": [{"type": "number"}, {"type": "string", "maxLength": 50}], "minItems": 2, "maxItems": 2}, "f": {"type": "number"}, "s": {"type": "number"}}, "required": ["t", "m", "o"]}
	_http().request("http://127.0.0.1:%d/v1/chat/completions" % PORT, _headers(), HTTPClient.METHOD_POST, JSON.stringify({"messages": msgs, "temperature": 0.9, "top_p": 0.95, "max_tokens": 260,
		"chat_template_kwargs": {"enable_thinking": false}, "response_format": {"type": "json_schema", "json_schema": {"name": "miu", "schema": schema}}}))

func _process(dt: float) -> void:
	_server_tick(dt)
	if not busy: return
	waited += dt
	if waited > 100.0: sleep_now(); _failed("czas")

func _answer(out: String) -> void:
	var a := out.find("{"); var z := out.rfind("}")
	var j = JSON.parse_string(out.substr(a, z - a + 1)) if a >= 0 and z > a else null
	if typeof(j) != TYPE_DICTIONARY or String(j.get("t", "")).strip_edges() == "":
		_failed("zle"); return
	busy = false; options = []
	if typeof(j.get("s")) in [TYPE_FLOAT, TYPE_INT] and float(j.s) > 0.0: app.dress_up()
	if typeof(j.get("o")) == TYPE_ARRAY:
		for o in (j.o as Array).slice(0, 3):
			var l := String(o).strip_edges().left(44)
			if l != "" and l.to_lower() != String(j.t).strip_edges().to_lower().left(44) and not options.any(func(x): return x[0] == l): options.append([l, "?"])
	options.append(["Inny temat", "!temat"])
	_her(String(j.t).strip_edges().replace("\n", " ").left(220), String(j.get("m", "")))
	if typeof(j.get("r")) == TYPE_ARRAY and j.r.size() == 2 and float(j.r[0]) > 0.0: app.brain.add_reminder(clampf(float(j.r[0]), 0.1, 1440.0), String(j.r[1]), true)
	if typeof(j.get("f")) in [TYPE_FLOAT, TYPE_INT] and float(j.f) > 0.0: app.brain.start_focus(clampf(float(j.f), 1.0, 180.0), true)
	changed.emit()

func _failed(why: String) -> void:
	busy = false
	var t := "Coś mi się zacięło w głowie. Napisz jeszcze raz."
	if why == "brak modelu": t = "Nie mam wgranego modelu AI, więc na razie gadam z przycisków. Jak go wgrać, jest w README."
	elif why == "gra": t = "Grasz, to nie kradnę ci karty. Pogadamy po grze, a teraz mam przyciski."
	elif why == "czas": t = "Za długo myślę. Spróbuj jeszcze raz za chwilę."
	_her(t, "pout"); options = [["Zagrajmy", "!gry"], ["Inny temat", "!temat"]]; changed.emit()
