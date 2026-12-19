"""Read local T3 activity metadata only. No chat text, tool arguments or titles.

Sends to Miu (UDP 127.0.0.1:47391) about once a second, at once when you open another chat:
  groups  - what is running, per provider (used by the "everywhere" mode / duet)
  open    - the chat you are looking at: whose it is and what its agent is doing (null = no chat in front)
  events  - runs that just finished, failed or started waiting for you
  projects- projects with a Claude run inside T3 (their hook events are duplicates of this data)
"""
import ctypes
import json
import os
import socket
import sqlite3
import subprocess
import sys
import threading
import time
import zlib
from datetime import datetime
from pathlib import Path, PureWindowsPath

HERE = Path(__file__).resolve().parent
DB = Path.home() / ".t3" / "userdata" / "statev2.sqlite"
ITEM = "(SELECT i.{0} FROM orchestration_v2_projection_turn_items i WHERE i.run_id=r.run_id ORDER BY i.ordinal DESC LIMIT 1)"
PENDING = ("r.status='waiting' OR EXISTS (SELECT 1 FROM orchestration_v2_projection_runtime_requests q "
           "WHERE q.thread_id=r.thread_id AND q.status='pending')")
# T3 has a partial index for unfinished runs; the latest item lookup is indexed by run_id.
ACTIVE = f"""
SELECT r.run_id, r.thread_id, r.provider, r.requested_at, p.workspace_root, {PENDING},
       {ITEM.format('type')}, {ITEM.format('status')}
FROM orchestration_v2_projection_runs r
JOIN orchestration_v2_projection_threads t ON t.thread_id=r.thread_id
LEFT JOIN projection_projects p ON p.project_id=t.project_id
WHERE r.status IN ('preparing','starting','running','waiting')
AND t.deleted_at IS NULL AND t.archived_at IS NULL AND r.thread_id NOT LIKE 'mcp:%'
ORDER BY r.requested_at LIMIT 64
"""
THREAD = """
SELECT t.default_provider, p.workspace_root FROM orchestration_v2_projection_threads t
LEFT JOIN projection_projects p ON p.project_id=t.project_id WHERE t.thread_id=?
"""
LATEST = """
SELECT provider FROM orchestration_v2_projection_runs WHERE thread_id=? ORDER BY ordinal DESC LIMIT 1
"""


def character(provider):
    """T3 provider id -> which character stands for it."""
    p = (provider or "").lower()
    for prefix, name in (("claude", "claude"), ("codex", "codex"), ("gemini", "gemini"), ("grok", "grok"),
                         ("qwen", "qwen"), ("deepseek", "deepseek")):
        if p.startswith(prefix):
            return name
    return "inny"


def age(start, end=None):
    def stamp(x):
        return datetime.fromisoformat(x.replace("Z", "+00:00")).timestamp()
    return max(0, int((stamp(end) if end else time.time()) - stamp(start)))


def mode_of(wait, kind, status):
    if wait:
        return "waiting"
    if status == "failed":
        return "error"
    if kind in ("file_search", "web_search"):
        return "read"
    if kind in ("command_execution", "file_change", "dynamic_tool", "assistant_message"):
        return "code"
    return "think"


def snapshot(db, previous, thread=None):
    """previous = {run_id: row} from the last call. Returns (packet, new previous)."""
    groups, runs, events, opened = {}, {}, [], None
    for run, tid, provider, start, root, wait, kind, status in db.execute(ACTIVE):
        who, mode = character(provider), mode_of(wait, kind, status)
        row = dict(provider=who, project=PureWindowsPath(root or "").name[:40], start=start, thread=tid,
                   mode=mode, seconds=age(start))
        runs[run] = row
        if mode == "waiting" and run in previous and previous[run]["mode"] != "waiting":
            events.append(dict(mode="waiting", provider=who, project=row["project"], seconds=row["seconds"], open=tid == thread))
        old = groups.get(who)
        count = (old["count"] if old else 0) + 1
        if not old or (mode == "waiting" and old["mode"] != "waiting"):
            groups[who] = dict(mode=mode, project=row["project"], seconds=row["seconds"], count=count)
        else:
            old["count"] = count
        if tid == thread:
            opened = dict(provider=who, mode=mode, project=row["project"], seconds=row["seconds"])
    for run, row in previous.items():
        if run in runs:
            continue
        end = db.execute("SELECT status, completed_at FROM orchestration_v2_projection_runs WHERE run_id=?", (run,)).fetchone()
        if not end or end[0] not in ("completed", "failed"):      # cancelled / interrupted by you: nothing to announce
            continue
        mode = "done" if end[0] == "completed" else "error"
        events.append(dict(mode=mode, provider=row["provider"], project=row["project"],
                           seconds=age(row["start"], end[1]), open=row["thread"] == thread))
        groups.setdefault(row["provider"], dict(mode=mode, count=0))
    if thread and opened is None:
        row = db.execute(THREAD, (thread,)).fetchone()
        if row:
            last = db.execute(LATEST, (thread,)).fetchone()
            opened = dict(provider=character(last[0] if last else row[0]), mode="",
                          project=PureWindowsPath(row[1] or "").name[:40], seconds=0)
    if opened:
        opened["id"] = zlib.crc32(thread.encode())
        opened["agents"] = sum(r["provider"] == opened["provider"] for r in runs.values())
    projects = sorted({r["project"] for r in list(runs.values()) + list(previous.values()) if r["provider"] == "claude"})
    return dict(groups=groups, open=opened, events=events, projects=projects), runs


def connect():
    db = sqlite3.connect(DB.as_uri() + "?mode=ro", uri=True, timeout=0.15)
    db.execute("PRAGMA query_only=ON")
    db.execute("PRAGMA cache_size=-512")
    return db


class Route:
    """The chat that is open in T3 right now, from tools/bin/t3route.exe. front = T3 is the active window."""

    def __init__(self, pid):
        self.thread, self.front, self.changed, self.proc = None, False, False, None
        exe = HERE / "bin" / "t3route.exe"
        if exe.exists():
            self.proc = subprocess.Popen([str(exe), str(pid)], stdout=subprocess.PIPE, stdin=subprocess.DEVNULL,
                                         stderr=subprocess.DEVNULL, creationflags=0x08000000, encoding="utf-8")
            threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.proc.stdout:
            line = line.rstrip("\r\n")
            front = line.startswith("F\t")
            thread = (line[2:] or None) if front else self.thread      # keep the last chat while T3 is in the background
            if (thread, front) != (self.thread, self.front):
                self.thread, self.front, self.changed = thread, front, True

    def close(self):
        if self.proc and self.proc.poll() is None:
            self.proc.kill()


def watch(pid):
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.restype = ctypes.c_void_p
    # WindowsApps may place a launcher between Godot and pythonw. Stop when
    # either parent exits, including when the user turns off the integration.
    handles = []
    for owner in {pid, os.getppid()}:
        handle = kernel.OpenProcess(0x100000, False, owner)  # SYNCHRONIZE only
        if not handle:
            return
        handles.append(ctypes.c_void_p(handle))
    parents = (ctypes.c_void_p * len(handles))(*handles)

    def alive(ms):
        return kernel.WaitForMultipleObjects(len(handles), parents, False, ms) == 258
    previous, db, route = {}, None, Route(pid)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as udp:
        while alive(0):
            route.changed = False
            try:
                if db is None:
                    db = connect()
                packet, previous = snapshot(db, previous, route.thread)
                packet.update(e="_t3", front=route.front, route=route.proc is not None)
                udp.sendto(json.dumps(packet, ensure_ascii=False).encode(), ("127.0.0.1", 47391))
            except (OSError, sqlite3.Error, TypeError, ValueError):
                if db is not None:
                    db.close()
                    db = None
            for _ in range(8 if db else 64):                # ~1 s, sooner when another chat was opened
                if not alive(125) or route.changed:
                    break
    route.close()
    if db is not None:
        db.close()
    for handle in handles:
        kernel.CloseHandle(handle)


if __name__ == "__main__":
    if sys.argv[1:] == ["--check"]:
        print(json.dumps(snapshot(connect(), {})[0], ensure_ascii=False))
    elif len(sys.argv) == 2:
        watch(int(sys.argv[1]))
