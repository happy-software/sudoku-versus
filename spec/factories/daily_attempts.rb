FactoryBot.define do
  factory :daily_attempt do
    daily_puzzle
    uuid         { SecureRandom.uuid }
    session_uuid { SecureRandom.uuid }
    started_at   { 5.minutes.ago }
    submissions  { [] }

    trait :finished do
      transient do
        seconds { 300 }
      end

      started_at      { Time.current - seconds }
      finished_at     { Time.current }
      elapsed_seconds { seconds }
    end
  end
end
