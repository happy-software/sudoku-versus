# Sidekiq keeps its queues, retries and cron schedule (config/schedule.yml) in
# Redis. Two apps whose Sidekiqs share one Redis database run each other's
# jobs, and sidekiq-cron deletes the other app's schedule. So this app's
# Sidekiq gets its own database: SIDEKIQ_REDIS_URL when set, otherwise
# REDIS_URL in production and database 2 of the local Redis in development.
sidekiq_redis_url = ENV.fetch("SIDEKIQ_REDIS_URL") do
  Rails.env.production? ? ENV["REDIS_URL"] : "redis://localhost:6379/2"
end

Sidekiq.configure_server { |config| config.redis = { url: sidekiq_redis_url } }
Sidekiq.configure_client { |config| config.redis = { url: sidekiq_redis_url } }
