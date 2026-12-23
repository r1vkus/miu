"""Miu: tells you when a T3 Code thread is done or waits for you. Reads ~/.t3/userdata/statev2.sqlite READ-ONLY.

Started by Miu (setting "t3") as:  pythonw -I -B t3_watch.py <miu pid> "<project prefix>,<project prefix>"
Empty prefix list = every project. Sends to Miu over UDP 127.0.0.1:47391 only (never the internet):
  {"e":"_t3n","k":"done"|"move","proj":..,"th":..,"tid":..,"txt":..,"env":..}   one finished reply / one question for you
  {"e":"_t3c","tid":..}                                                         you answered there: drop its "your move"
Only main threads (not helpers/reviewers). Thread-to-thread chatter ("still waiting", "passed it on") is skipped.
"""
import ctypes
import json
import os
import re
import socket
import sqlite3
import sys
import time
from datetime import datetime
from pathlib import Path

USERDATA = Path.home() / ".t3" / "userdata"
DB = USERDATA / "statev2.sqlite"
SAY = ("completed", "failed")                                   # finished runs worth a word
ACTIVE = ("queued", "preparing", "starting", "running", "waiting")
STILL_OPEN = 7200.0                                             # at start: unanswered asks younger than this are shown again

# ---------------------------------------------------------------- what a reply means for you
_IMP = (r"wybierz|kliknij|zagraj|przetestuj|zerknij|odpisz|potwierdź|zdecyduj|odpal|uruchom|zrestartuj|wejdź|otwórz|"
        r"sprawdź\s+(w\s+grze|w\s+play|w\s+studio|sam|proszę|u\s+siebie|czy)")
STRONG = re.compile(                                            # you have to do something
    r"(napisz\s+„?tak|powiedz\s+„?tak|daj\s+„?tak|czekam\s+na\s+(twoj|twoją|twój|twoje)\s+„?(tak|decyzj|zgod|odpowied|ok)|"
    r"decyzja\s+(jest\s+)?twoja|twoja\s+decyzja|do\s+twojej\s+decyzji|potrzebuję\s+(od\s+ciebie|twoj)|"
    r"potrzebuję\s+(twojej\s+)?zgody|czeka\s+na\s+(twoją\s+)?zgodę|potrzebna\s+(jest\s+)?(twoja\s+)?zgoda|twój\s+ruch|"
    r"(^|[,;:]\s*|\b(i|to|więc|potem|a|teraz|najpierw)\s+)(" + _IMP + r")\b)",    # an imperative opens a clause, not „Wybierz” in quotes
    re.I)
WEAK = re.compile(r"(czekam\s+na\s+(ciebie|cie\b|twoj|twoją|twój|twoje)|daj\s+znać)", re.I)
YOU = re.compile(r"\b(ty|ciebie|cię|tobie|ci|twoj\w*|twój|wolisz|chcesz|możesz|zrobisz|sprawdzisz|dasz|grasz|"
                 r"masz|wybierasz|wolałbyś|wolałabyś)\b", re.I)
NOT_FOR_YOU = re.compile(r"(nie\s+musisz|nic\s+nie\s+musisz|nic\s+do\s+zgody|nie\s+potrzebuję|niczego\s+od\s+ciebie|"
                         r"bez\s+twojej|lista\s+do\s+zgody|listy\s+do\s+zgody|liście\s+do\s+zgody)", re.I)
VOCATIVE = re.compile(r"^[A-ZĄĆĘŁŃÓŚŹŻ0-9][A-ZĄĆĘŁŃÓŚŹŻ0-9.\s]{2,},\s")   # "STRAŻNIK, daj znać…" = to another thread
CHATTER = re.compile(
    r"^(ok\b|okej\b|czekam|dalej\s+czekam|nadal\s+czekam|wciąż\s+czekam|testy\s+lecą|zaczynam|lecę|robię|pracuję|słucham|"
    r"przekazałem|przekazałam|przekazane|przekazuję|potwierdzenie\s+poszło|ruszył|ruszyła|ruszyło|ruszone|"
    r"stan\s+\S+\s+wczytany|nic\s+nowego|bez\s+zmian)",
    re.I)
DONE = re.compile(
    r"^(gotowe|zrobione|skończone|skończyłem|skończyłam|naprawione|naprawiłem|poprawione|poprawiłem|opublikowane|wrzucone|"
    r"wgrane|działa|kontrola\s+zrobiona|znalazłem|znalazłam|dodane|dodałem|dodałam|zapisane|jest\s+na\s+(github|test|teście)|"
    r"wszystko\s+(zrobione|gotowe))",
    re.I)


def clean(text):
    """Markdown -> plain words."""
    t = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", text if isinstance(text, str) else "")
    t = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", t)
    t = re.sub(r"```.*?```", " ", t, flags=re.S)
    t = re.sub(r"[`*_#>]+", "", t)
    t = re.sub(r"^\s*[-•]\s+", "", t, flags=re.M)
    return t


def sentences(text):
    out = []
    for para in clean(text).splitlines():
        for s in re.split(r"(?<=[.!?…])(?<!\b\d\.)\s+", para.strip()):
            s = " ".join(s.split())
            if s:
                out.append(s)
    return out


def short(s, n=90):
    s = re.sub(r"^(gotowe|zrobione)\s*[:,.–-]?\s*", "", s, flags=re.I).strip()
    s = s[:1].upper() + s[1:]
    if len(s) <= n:
        return s
    cut = s[:n].rsplit(" ", 1)[0].rstrip(",;:–-")
    return cut + "…"


def first(ss):
    """The opening sentence; a too-short one ("Dobra.") takes the next one along; nothing left = "Skończone."."""
    out = short(ss[0])
    i = 1
    while len(out) < 25 and i < len(ss):
        out = short((out + " " + ss[i]).strip())
        i += 1
    return out or "Skończone."


def for_you(s):
    return not NOT_FOR_YOU.search(s) and not VOCATIVE.match(s)


def classify(text, by_user):
    """-> ("done"|"move", what) or None. by_user = you started this turn (not another thread)."""
    ss = sentences(text)
    if not ss:
        return None
    tail = ss[-3:]                                  # a request for you sits at the end, usually
    for s in reversed(tail):
        if STRONG.search(s) and for_you(s):
            return "move", short(s)
    for s in reversed(tail):                        # a question: from a turn you started, or one that clearly asks you
        if s.endswith("?") and for_you(s) and (by_user or YOU.search(s)):
            return "move", short(s)
    idle = bool(CHATTER.search(ss[0]))
    if not idle:
        for s in reversed(tail):
            if WEAK.search(s) and for_you(s):
                return "move", short(s)
    if idle:
        return None
    if by_user:
        return "done", first(ss)
    if DONE.search(ss[0]) or any(re.match(r"^gotowe\b", s, re.I) for s in ss[:2]):
        return "done", first(ss)
    return None


def thread_name(title, project):
    """'1. LIS ZGŁOSZENIA: tu pisz bugi' in project 'Lis' -> 'Zgłoszenia'; '5. GL: nasze 11' in 'Gra Lis' -> 'nasze 11'."""
    t = re.sub(r"^\s*\d+\.\s*", "", title or "")
    t = re.sub(r"\s*\([^)]*\)", "", t)
    words = [w for w in re.split(r"\s+", project) if w]
    strip = [project] + sorted(set(words + ["".join(x[0] for x in words)]), key=len, reverse=True)
    changed = True
    while changed:                                  # the project's name or initials in front of the real name
        changed = False
        for w in strip:
            if len(w) > 1:
                t2 = re.sub(r"^" + re.escape(w) + r"\b[!:]?\s*", "", t, flags=re.I)
                changed, t = changed or t2 != t, t2
    head, _, tail = t.partition(":")
    name = (head.strip() or tail.strip() or title or "wątek")[:28].strip()
    return name[:1].upper() + name[1:].lower() if name.isupper() else name


def project_name(title):
    t = re.sub(r"\s*\(.*\)\s*$", "", title or "").strip().rstrip("!")
    return t[:20] or "T3"


def load(pj):
    """payload_json -> dict ({} for anything else: null, a list, broken JSON)."""
    try:
        d = json.loads(pj) if isinstance(pj, (str, bytes)) else None
    except ValueError:
        return {}
    return d if isinstance(d, dict) else {}


def question_of(p):
    """The first question text inside a payload, if any."""
    stack = [p]
    while stack:
        x = stack.pop()
        if isinstance(x, dict):
            for k in ("question", "title", "prompt", "message", "header"):
                v = x.get(k)
                if isinstance(v, str) and len(v.strip()) > 3:
                    return v
            stack.extend(reversed(list(x.values())))
        elif isinstance(x, list):
            stack.extend(reversed(x))
    return ""


def stamp(iso):
    try:
        return datetime.fromisoformat(str(iso).replace("Z", "+00:00")).timestamp()
    except (TypeError, ValueError):
        return 0.0


# ---------------------------------------------------------------- reading T3
class Watch:
    def __init__(self, db, prefixes):
        self.db, self.prefixes = db, [p.strip().lower() for p in prefixes if p.strip()]
        self.threads = {}          # tid -> (project, name)
        self.cursor = {}           # tid -> ordinal up to which every run is finished and handled
        self.seen = set()          # run ids already handled above the cursor
        self.asked = set()         # request ids already announced
        self.moves = {}            # tid -> {"reply": time the asking reply was made or None, "req": a question card is up}
        self.listed = 0.0
        self.born = {}             # tid -> when the thread was created (unix)
        self.t0 = time.time()
        self.polled = False
        self.env = ""
        try:
            self.env = (USERDATA / "environment-id").read_text(encoding="utf-8").strip()
        except OSError:
            pass

    def list_threads(self):
        projects = {}
        for pid, title in self.db.execute(
                "SELECT project_id, title FROM projection_projects WHERE deleted_at IS NULL AND archived_at IS NULL"):
            if not self.prefixes or any((title or "").lower().startswith(p) for p in self.prefixes):
                projects[pid] = project_name(title)
        threads = {}
        for pid, proj in projects.items():
            for tid, title, created in self.db.execute(
                    "SELECT thread_id, title, created_at FROM orchestration_v2_projection_threads WHERE project_id=? "
                    "AND deleted_at IS NULL AND archived_at IS NULL", (pid,)):
                if not isinstance(tid, str) or tid.startswith("thread:"):   # thread:subagent:*, thread:delegated-task:*
                    continue
                threads[tid] = (proj, thread_name(title, proj))
                self.born[tid] = stamp(created)
        self.threads = threads
        self.listed = time.time()

    def run_text(self, run):
        """(started by you?, last reply text) of one run."""
        by_user, last = False, ""
        for role, pj in self.db.execute(
                "SELECT role, payload_json FROM orchestration_v2_projection_messages WHERE run_id=? ORDER BY created_at",
                (run,)):
            d = load(pj)
            if role == "user" and d.get("createdBy") == "user":
                by_user = True
            elif role == "assistant" and isinstance(d.get("text"), str) and d["text"].strip():
                last = d["text"]
        return by_user, last

    def card_question(self, kind, payload):
        p = load(payload)
        q = ""
        node = p.get("nodeId")
        if isinstance(node, str):
            for (pj,) in self.db.execute(
                    "SELECT payload_json FROM orchestration_v2_projection_turn_items WHERE node_id=? "
                    "AND type='user_input_request' LIMIT 1", (node,)):
                q = question_of(load(pj))
        q = q or question_of(p)
        if q:
            return short(" ".join(clean(q).split()))
        return "Czeka na twoją zgodę." if "approv" in str(kind) else "Czeka na twoją odpowiedź."

    def poll(self):
        """-> list of packets to send. Nothing is marked as handled unless the whole poll went through."""
        if time.time() - self.listed > 30.0 or not self.threads:
            self.list_threads()
        out, seen, asked, cursor, moves = [], set(), set(), {}, {}
        for tid, (proj, name) in self.threads.items():
            base = dict(proj=proj, th=name, tid=tid, env=self.env)
            if tid not in self.cursor and self.polled and self.born.get(tid, 0) > self.t0 - 60:
                self.cursor[tid] = -1                       # a thread made while we watch: everything in it is news
            if tid not in self.cursor:                      # first look at this thread: its history is not news...
                rows = list(self.db.execute(
                    "SELECT run_id, ordinal, status, completed_at FROM orchestration_v2_projection_runs WHERE thread_id=? "
                    "ORDER BY ordinal DESC LIMIT 50", (tid,)))
                active = [o for _, o, st, _ in rows if st in ACTIVE]
                cursor[tid] = min(active) - 1 if active else (rows[0][1] if rows else -1)
                seen.update(r for r, _, st, _ in rows if st not in ACTIVE)
                # ...except what still waits for you (Miu restarted, PC just booted)
                if rows and not active and rows[0][2] == "completed" and time.time() - stamp(rows[0][3]) < STILL_OPEN:
                    by_user, text = self.run_text(rows[0][0])
                    verdict = classify(text, by_user)
                    if verdict and verdict[0] == "move" and not self.wrote_after(tid, stamp(rows[0][3])):
                        out.append(dict(base, e="_t3n", k="move", txt=verdict[1]))
                        moves[tid] = dict(moves.get(tid, {}), reply=stamp(rows[0][3]))
                for rid, kind, payload in self.db.execute(
                        "SELECT runtime_request_id, kind, payload_json FROM orchestration_v2_projection_runtime_requests "
                        "WHERE thread_id=? AND status='pending'", (tid,)):
                    asked.add(rid)
                    out.append(dict(base, e="_t3n", k="move", txt=self.card_question(kind, payload)))
                    moves[tid] = dict(moves.get(tid, {}), req=True)
                continue
            runs = list(self.db.execute(
                "SELECT run_id, ordinal, status, completed_at FROM orchestration_v2_projection_runs WHERE thread_id=? "
                "AND ordinal>? ORDER BY ordinal LIMIT 200", (tid, self.cursor.get(tid, -1))))
            cur, open_before = self.cursor.get(tid, -1), False
            for run, ordinal, status, done_at in runs:
                if status in ACTIVE:
                    open_before = True
                    continue
                if not open_before:
                    cur = ordinal                           # everything up to here is finished
                if run in self.seen:
                    continue
                seen.add(run)
                if status not in SAY:
                    continue
                by_user, text = self.run_text(run)
                if status == "failed":
                    if by_user:
                        out.append(dict(base, e="_t3n", k="move", txt="Coś padło po drodze, zerknij."))
                        moves[tid] = dict(moves.get(tid, {}), reply=stamp(done_at) or time.time())
                    continue
                verdict = classify(text, by_user)
                if verdict:
                    out.append(dict(base, e="_t3n", k=verdict[0], txt=verdict[1]))
                    if verdict[0] == "move":
                        moves[tid] = dict(moves.get(tid, {}), reply=stamp(done_at) or time.time())
            cursor[tid] = cur
            for rid, kind, payload in self.db.execute(
                    "SELECT runtime_request_id, kind, payload_json FROM orchestration_v2_projection_runtime_requests "
                    "WHERE thread_id=? AND status='pending'", (tid,)):
                if rid in self.asked:
                    continue
                asked.add(rid)
                out.append(dict(base, e="_t3n", k="move", txt=self.card_question(kind, payload)))
                moves[tid] = dict(moves.get(tid, {}), req=True)
        # all read fine: remember it
        self.seen |= seen
        self.asked |= asked
        for tid, c in cursor.items():
            self.cursor[tid] = c
        for tid, m in moves.items():
            old = self.moves.get(tid, {"reply": None, "req": False})
            self.moves[tid] = {"reply": m.get("reply", old["reply"]), "req": m.get("req", old["req"])}
        out += self.answered()
        self.polled = True
        return out

    def wrote_after(self, tid, since):
        for (pj,) in self.db.execute(
                "SELECT payload_json FROM orchestration_v2_projection_messages WHERE thread_id=? AND role='user' "
                "ORDER BY updated_at DESC LIMIT 5", (tid,)):
            d = load(pj)
            if d.get("createdBy") == "user" and stamp(d.get("createdAt")) > since:
                return True
        return False

    def answered(self):
        """Threads where you have answered since the last 'your move': drop it on Miu's side."""
        out = []
        for tid, m in list(self.moves.items()):
            if tid not in self.threads:                         # archived / deleted / moved away: nothing to answer any more
                del self.moves[tid]
                out.append(dict(e="_t3c", tid=tid))
                continue
            if m["reply"] is not None and self.wrote_after(tid, m["reply"]):
                m["reply"] = None                              # you wrote after it asked
            if m["req"]:
                m["req"] = self.db.execute(
                    "SELECT COUNT(*) FROM orchestration_v2_projection_runtime_requests WHERE thread_id=? AND status='pending'",
                    (tid,)).fetchone()[0] > 0
            if m["reply"] is None and not m["req"]:
                del self.moves[tid]
                out.append(dict(e="_t3c", tid=tid))
        return out


def connect():
    db = sqlite3.connect(DB.as_uri() + "?mode=ro", uri=True, timeout=0.3)
    db.execute("PRAGMA query_only=ON")
    db.execute("PRAGMA cache_size=-1024")
    return db


def alive_fn(pid):
    """Stops when Miu (or the WindowsApps launcher in between) exits."""
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.restype = ctypes.c_void_p
    handles = []
    for owner in {pid, os.getppid()}:
        h = kernel.OpenProcess(0x100000, False, owner)             # SYNCHRONIZE only
        if h:
            handles.append(ctypes.c_void_p(h))
    if not handles:
        return lambda ms: False
    arr = (ctypes.c_void_p * len(handles))(*handles)
    return lambda ms: kernel.WaitForMultipleObjects(len(handles), arr, False, ms) == 258   # WAIT_TIMEOUT


def main(pid, prefixes):
    alive = alive_fn(pid)
    db, watch = None, None
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as udp:
        while alive(0):
            try:
                if db is None:
                    db = connect()
                    if watch is None:
                        watch = Watch(db, prefixes)
                    watch.db = db
                for p in watch.poll():
                    udp.sendto(json.dumps(p, ensure_ascii=False).encode(), ("127.0.0.1", 47391))
            except Exception:                                  # T3 busy, schema changed, odd data: reconnect, try again
                if db is not None:
                    try:
                        db.close()
                    except Exception:
                        pass
                db = None
            if not alive(2000 if db else 15000):
                break
    if db is not None:
        db.close()


if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--check":               # dry run on real data: what the last replies would show
        w = Watch(connect(), (args[1] if len(args) > 1 else "").split(","))
        w.list_threads()
        for tid, (proj, name) in w.threads.items():
            for run, status in w.db.execute("SELECT run_id, status FROM orchestration_v2_projection_runs WHERE thread_id=? "
                                            "ORDER BY ordinal DESC LIMIT %d" % (int(args[2]) if len(args) > 2 else 3), (tid,)):
                if status in SAY:
                    by_user, text = w.run_text(run)
                    v = classify(text, by_user)
                    print(f"{proj} · {name} [{'ty' if by_user else 'wątek'}] -> {v[0].upper() + ': ' + v[1] if v else 'pomija'}")
            for rid, kind, payload in w.db.execute("SELECT runtime_request_id, kind, payload_json FROM "
                                                   "orchestration_v2_projection_runtime_requests WHERE thread_id=? "
                                                   "AND status='pending'", (tid,)):
                print(f"{proj} · {name} [pytanie] -> MOVE: {w.card_question(kind, payload)}")
    elif len(args) >= 1:
        main(int(args[0]), (args[1] if len(args) > 1 else "").split(","))
