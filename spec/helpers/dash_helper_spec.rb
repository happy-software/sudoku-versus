require "rails_helper"

RSpec.describe DashHelper, type: :helper do
  describe "#humanize_duration" do
    it "names each non-zero unit, largest first" do
      expect(helper.humanize_duration(59)).to eq("59 seconds")
      expect(helper.humanize_duration(192)).to eq("3 minutes 12 seconds")
      expect(helper.humanize_duration(3600)).to eq("1 hours")
      expect(helper.humanize_duration(90_061)).to eq("1 days 1 hours 1 minutes 1 seconds")
    end

    it "handles zero, fractions and no value" do
      expect(helper.humanize_duration(0)).to eq("0 seconds")
      expect(helper.humanize_duration(61.9)).to eq("1 minutes 1 seconds")
      expect(helper.humanize_duration(nil)).to eq("—")
    end
  end

  describe "#dash_time and #event_time" do
    let(:time) { Time.utc(2026, 3, 7, 15, 4, 9) }

    it "formats a time, with seconds for events" do
      expect(helper.dash_time(time)).to eq("Mar 7, 2026 3:04 PM")
      expect(helper.event_time(time)).to eq("Mar 7, 2026 3:04:09 PM")
    end

    it "shows a dash when there is no time" do
      expect(helper.dash_time(nil)).to eq("—")
      expect(helper.event_time(nil)).to eq("—")
    end
  end

  describe "#event_label and #event_badge_class" do
    it "labels events and badges only the abandonment signals" do
      expect(helper.event_label("create_challenge")).to eq("Create Challenge")
      expect(helper.event_badge_class("waiting_abandoned")).to eq("bg-danger")
      expect(helper.event_badge_class(:copy_button_clicked)).to eq("bg-success")
      expect(helper.event_badge_class("show")).to be_nil
    end
  end

  describe "#event_for_match?" do
    let(:match) { Match.new(match_key: SecureRandom.uuid) }
    let(:game)  { Game.new(uuid: SecureRandom.uuid) }

    it "links an event by the match key, the game page id or the game_id param" do
      expect(helper.event_for_match?(Ahoy::Event.new(properties: { "match_key" => match.match_key }), match, game)).to be(true)
      expect(helper.event_for_match?(Ahoy::Event.new(properties: { "id" => game.uuid }), match, game)).to be(true)
      expect(helper.event_for_match?(Ahoy::Event.new(properties: { "game_id" => game.uuid }), match, game)).to be(true)
    end

    it "does not link events from other matches or with no properties" do
      expect(helper.event_for_match?(Ahoy::Event.new(properties: { "match_key" => SecureRandom.uuid }), match, game)).to be(false)
      expect(helper.event_for_match?(Ahoy::Event.new(properties: nil), match, game)).to be(false)
    end
  end

  describe "#match_status_badge" do
    it "shows where the match is in its life" do
      expect(helper.match_status_badge(Match.new)).to include("Not started", "bg-secondary")
      expect(helper.match_status_badge(Match.new(started_at: Time.current))).to include("In progress")
      expect(helper.match_status_badge(Match.new(started_at: 1.minute.ago, ended_at: Time.current))).to include("Completed", "bg-success")
    end
  end
end
