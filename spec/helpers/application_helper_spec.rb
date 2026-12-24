require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  describe "#clock_time" do
    it "shows minutes and seconds under an hour" do
      expect(helper.clock_time(0)).to eq("0:00")
      expect(helper.clock_time(75)).to eq("1:15")
      expect(helper.clock_time(3599)).to eq("59:59")
    end

    it "adds hours from one hour up" do
      expect(helper.clock_time(3600)).to eq("1:00:00")
      expect(helper.clock_time(3725)).to eq("1:02:05")
    end

    it "shows a dash when there is no time" do
      expect(helper.clock_time(nil)).to eq("–")
    end
  end
end
