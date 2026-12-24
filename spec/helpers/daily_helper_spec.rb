require "rails_helper"

RSpec.describe DailyHelper, type: :helper do
  describe "#daily_time" do
    it "shows minutes and seconds under an hour" do
      expect(helper.daily_time(0)).to eq("0:00")
      expect(helper.daily_time(75)).to eq("1:15")
      expect(helper.daily_time(3599)).to eq("59:59")
    end

    it "adds hours from one hour up" do
      expect(helper.daily_time(3600)).to eq("1:00:00")
      expect(helper.daily_time(3725)).to eq("1:02:05")
    end

    it "shows a dash when there is no time" do
      expect(helper.daily_time(nil)).to eq("–")
    end
  end

  describe "#daily_level_name" do
    it "turns a level key into a title" do
      expect(helper.daily_level_name(:very_hard)).to eq("Very Hard")
      expect(helper.daily_level_name("easy")).to eq("Easy")
    end
  end
end
