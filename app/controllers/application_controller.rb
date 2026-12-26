class ApplicationController < ActionController::Base
  before_action :set_session_uuid
  before_action :track_event

  def set_session_uuid
    session[:session_uuid] ||= SecureRandom.uuid
  end

  def track_event
    headers = request.headers.to_h.reject { |k,v| ['puma', 'action_dispatch', 'honeybadger', 'rack', 'action_controller'].any? { |word| k.to_s.downcase.include?(word) } }
    ahoy.track action_name, session_uuid: session[:session_uuid], **entry_source, **request.path_parameters, **headers
  end

  private

  # Links into the daily puzzles carry ?from=<button> so the admin funnel can
  # tell which button a player used. Only short slug-like values are kept, so
  # the param can't be used to stuff arbitrary text into analytics.
  def entry_source
    from = params[:from].to_s
    from.match?(/\A[a-z_]{1,30}\z/) ? { from: from } : {}
  end
end
