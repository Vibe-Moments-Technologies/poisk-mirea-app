// Idempotent event storage for anonymous metrics.
// Favorites are stored as active (post, device) pairs, so retried client
// requests cannot increment/decrement a public counter repeatedly.
migrate((app) => {
  app.db().newQuery(
    'CREATE TABLE IF NOT EXISTS metric_events (' +
      'id INTEGER PRIMARY KEY AUTOINCREMENT, post_id TEXT NOT NULL, visitor TEXT NOT NULL, ' +
      'kind TEXT NOT NULL, created_at DATETIME DEFAULT CURRENT_TIMESTAMP)'
  ).execute();
  app.db().newQuery(
    'CREATE UNIQUE INDEX IF NOT EXISTS metric_events_uniq ON metric_events (post_id, visitor, kind)'
  ).execute();
  app.db().newQuery(
    "CREATE TRIGGER IF NOT EXISTS metric_view_added AFTER INSERT ON metric_events " +
      "WHEN NEW.kind = 'view' BEGIN UPDATE posts SET views_count = views_count + 1 WHERE id = NEW.post_id; END"
  ).execute();
  app.db().newQuery(
    "CREATE TRIGGER IF NOT EXISTS metric_favorite_added AFTER INSERT ON metric_events " +
      "WHEN NEW.kind = 'favorite' BEGIN UPDATE posts SET favorites_count = favorites_count + 1 WHERE id = NEW.post_id; END"
  ).execute();
  app.db().newQuery(
    "CREATE TRIGGER IF NOT EXISTS metric_favorite_removed AFTER DELETE ON metric_events " +
      "WHEN OLD.kind = 'favorite' BEGIN UPDATE posts SET favorites_count = max(0, favorites_count - 1) WHERE id = OLD.post_id; END"
  ).execute();
}, () => {
  // Restore a pre-migration backup to keep counters and event state aligned.
  throw new Error('Restore the pre-migration backup to roll back metric hardening.');
});
