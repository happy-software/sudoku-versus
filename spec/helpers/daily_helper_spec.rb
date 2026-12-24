require "rails_helper"

RSpec.describe DailyHelper, type: :helper do
  describe "#daily_level_name" do
    it "turns a level key into a title" do
      expect(helper.daily_level_name(:very_hard)).to eq("Very Hard")
      expect(helper.daily_level_name("easy")).to eq("Easy")
    end
  end
end
