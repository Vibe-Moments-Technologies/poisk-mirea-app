"""SQLite regression checks for the PocketBase anonymous metrics schema."""

import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class MetricsDatabaseTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.db.executescript("""
            CREATE TABLE posts (id TEXT PRIMARY KEY, views_count INTEGER NOT NULL DEFAULT 0,
                                favorites_count INTEGER NOT NULL DEFAULT 0);
            INSERT INTO posts(id) VALUES ('post-a');
            CREATE TABLE metric_events (id INTEGER PRIMARY KEY AUTOINCREMENT, post_id TEXT NOT NULL,
                visitor TEXT NOT NULL, kind TEXT NOT NULL, created_at DATETIME DEFAULT CURRENT_TIMESTAMP);
            CREATE UNIQUE INDEX metric_events_uniq ON metric_events(post_id, visitor, kind);
            CREATE TRIGGER metric_view_added AFTER INSERT ON metric_events WHEN NEW.kind = 'view'
                BEGIN UPDATE posts SET views_count = views_count + 1 WHERE id = NEW.post_id; END;
            CREATE TRIGGER metric_favorite_added AFTER INSERT ON metric_events WHEN NEW.kind = 'favorite'
                BEGIN UPDATE posts SET favorites_count = favorites_count + 1 WHERE id = NEW.post_id; END;
            CREATE TRIGGER metric_favorite_removed AFTER DELETE ON metric_events WHEN OLD.kind = 'favorite'
                BEGIN UPDATE posts SET favorites_count = max(0, favorites_count - 1) WHERE id = OLD.post_id; END;
        """)

    def tearDown(self):
        self.db.close()

    def count(self, field):
        return self.db.execute(f"SELECT {field} FROM posts WHERE id='post-a'").fetchone()[0]

    def test_view_retry_is_counted_once(self):
        insert = "INSERT OR IGNORE INTO metric_events(post_id, visitor, kind) VALUES (?, ?, 'view')"
        self.db.execute(insert, ('post-a', 'device_123'))
        self.db.execute(insert, ('post-a', 'device_123'))
        self.assertEqual(self.count('views_count'), 1)

    def test_favorite_and_retry_are_idempotent(self):
        insert = "INSERT OR IGNORE INTO metric_events(post_id, visitor, kind) VALUES (?, ?, 'favorite')"
        self.db.execute(insert, ('post-a', 'device_123'))
        self.db.execute(insert, ('post-a', 'device_123'))
        self.assertEqual(self.count('favorites_count'), 1)

    def test_unfavorite_only_decrements_an_active_device_once(self):
        insert = "INSERT OR IGNORE INTO metric_events(post_id, visitor, kind) VALUES (?, ?, 'favorite')"
        delete = "DELETE FROM metric_events WHERE post_id=? AND visitor=? AND kind='favorite'"
        self.db.execute(insert, ('post-a', 'device_123'))
        self.db.execute(delete, ('post-a', 'device_123'))
        self.db.execute(delete, ('post-a', 'device_123'))
        self.assertEqual(self.count('favorites_count'), 0)

    def test_cleanup_keeps_favorite_state(self):
        self.db.execute("INSERT INTO metric_events(post_id, visitor, kind, created_at) VALUES ('post-a','v','view','2000-01-01')")
        self.db.execute("INSERT INTO metric_events(post_id, visitor, kind, created_at) VALUES ('post-a','f','favorite','2000-01-01')")
        self.db.execute("DELETE FROM metric_events WHERE kind='view' AND created_at < datetime('now','-90 days')")
        self.assertEqual(self.db.execute("SELECT count(*) FROM metric_events WHERE kind='favorite'").fetchone()[0], 1)
        self.assertEqual(self.count('favorites_count'), 1)

    def test_migration_and_hook_keep_cleanup_and_trigger_contract(self):
        hook = (ROOT / 'pb_hooks' / 'metrics.pb.js').read_text(encoding='utf-8')
        migration = (ROOT / 'pocketbase' / 'pb_migrations' / '1796600500_security_hardening.js').read_text(encoding='utf-8')
        self.assertIn("kind = 'view' AND created_at", hook)
        for trigger in ('metric_view_added', 'metric_favorite_added', 'metric_favorite_removed'):
            self.assertIn(trigger, hook)
            self.assertIn(trigger, migration)


if __name__ == '__main__':
    unittest.main(verbosity=2)
