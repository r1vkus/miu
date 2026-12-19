"""Offline T3 snapshot contract tests. SQLite fixture deliberately has no payload columns."""
import sqlite3
import unittest

from t3_activity import character, snapshot


class ActivityTest(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.executescript("""
            CREATE TABLE projection_projects(project_id, workspace_root);
            CREATE TABLE orchestration_v2_projection_threads(thread_id, project_id, deleted_at, archived_at, default_provider);
            CREATE TABLE orchestration_v2_projection_runs(run_id, thread_id, provider, requested_at, status, completed_at, ordinal);
            CREATE TABLE orchestration_v2_projection_runtime_requests(thread_id, status);
            CREATE TABLE orchestration_v2_projection_turn_items(run_id, ordinal, type, status);
            INSERT INTO projection_projects VALUES (1,'C:\\projects\\fox');
            INSERT INTO orchestration_v2_projection_threads VALUES
                ('a',1,null,null,'codex'),('b',1,null,null,'claudeAgent'),('c',1,null,null,'codex'),
                ('mcp:child',1,null,null,'claudeAgent'),('idle',1,null,null,'codex');
            INSERT INTO orchestration_v2_projection_runs VALUES
                ('r1','a','codex','2026-01-01T10:00:00Z','running',null,1),
                ('r2','b','claudeAgent_2','2026-01-01T10:00:01Z','running',null,1),
                ('r3','c','codex','2026-01-01T10:00:02Z','running',null,1),
                ('r4','mcp:child','claudeAgent','2026-01-01T10:00:03Z','running',null,1);
            INSERT INTO orchestration_v2_projection_turn_items VALUES
                ('r1',1,'reasoning','completed'),('r1',2,'file_change','running'),('r2',1,'file_search','running');
        """)

    def test_independent_states(self):
        packet, _ = snapshot(self.db, {})
        groups = packet["groups"]
        self.assertEqual(groups["codex"], {"mode": "code", "project": "fox", "count": 2, "seconds": groups["codex"]["seconds"]})
        self.assertEqual((groups["claude"]["count"], groups["claude"]["mode"]), (1, "read"))
        self.assertEqual((packet["open"], packet["events"], packet["projects"]), (None, [], ["fox"]))

    def test_open_chat_is_its_own(self):
        _, old = snapshot(self.db, {})
        self.db.execute("INSERT INTO orchestration_v2_projection_runtime_requests VALUES ('c','pending')")
        packet, _ = snapshot(self.db, old, "b")
        self.assertEqual((packet["open"]["provider"], packet["open"]["mode"]), ("claude", "read"))
        self.assertEqual(packet["groups"]["codex"]["mode"], "waiting")
        self.assertEqual([(e["mode"], e["provider"], e["open"]) for e in packet["events"]], [("waiting", "codex", False)])
        self.assertEqual(snapshot(self.db, old, "c")[0]["open"]["mode"], "waiting")

    def test_idle_chat_keeps_its_character(self):
        packet, _ = snapshot(self.db, {}, "idle")
        self.assertEqual((packet["open"]["provider"], packet["open"]["mode"]), ("codex", ""))
        self.assertIsNone(snapshot(self.db, {}, "missing")[0]["open"])

    def test_completion_and_cancel(self):
        _, old = snapshot(self.db, {}, "b")
        self.db.execute("UPDATE orchestration_v2_projection_runs SET status='completed', completed_at='2026-01-01T10:01:31Z' WHERE thread_id='b'")
        self.db.execute("UPDATE orchestration_v2_projection_runs SET status='cancelled' WHERE provider='codex'")
        packet, old = snapshot(self.db, old, "b")
        self.assertEqual(packet["events"], [{"mode": "done", "provider": "claude", "project": "fox", "seconds": 90, "open": True}])
        self.assertEqual(packet["groups"], {"claude": {"mode": "done", "count": 0}})
        self.assertEqual(snapshot(self.db, old, "b")[0]["events"], [])

    def test_characters(self):
        self.assertEqual([character(x) for x in ("claudeAgent_6", "codex", "gemini", "cursor", None)],
                         ["claude", "codex", "gemini", "inny", "inny"])


if __name__ == "__main__":
    unittest.main()
