# Analytics lookups for records that belong to a browser session through a
# session_uuid column (versus games and daily attempts). Used by the admin
# dashboard to show where a player connected from and what they did.
module TrackedSession
  extend ActiveSupport::Concern

  EVENTS_LIMIT = 200

  # The most recent Ahoy visit for this session, or nil if it was never
  # tracked (e.g. very old records).
  def visit
    return nil if session_uuid.blank?

    visit_id = Ahoy::Event.for_session(session_uuid).order(time: :desc).limit(1).pick(:visit_id)
    Ahoy::Visit.find_by(id: visit_id)
  end

  # Chronological event timeline for the session. Sessions persist across
  # games, so this can include unrelated activity; capped so a very active
  # session can't blow up the page.
  def session_events(limit: EVENTS_LIMIT)
    return Ahoy::Event.none if session_uuid.blank?

    Ahoy::Event.for_session(session_uuid).order(time: :asc).limit(limit)
  end
end
