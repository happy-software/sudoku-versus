require "rails_helper"

RSpec.describe Dash::DateRange do
  let(:today) { Date.new(2026, 12, 20) }

  def range(params) = described_class.from_params(params, today: today)

  it "defaults to the last 30 days" do
    expect(range({})).to have_attributes(from: Date.new(2026, 11, 21), to: today, preset: "30d", label: "Last 30 days")
  end

  it "reads presets" do
    expect(range(range: "today").dates).to eq(today..today)
    expect(range(range: "7d").dates).to eq(Date.new(2026, 12, 14)..today)
    expect(range(range: "nonsense").preset).to eq("30d")
  end

  it "takes custom dates, swapping them if backwards and stopping at today" do
    expect(range(from: "2026-12-25", to: "2026-12-01")).to have_attributes(from: Date.new(2026, 12, 1), to: today, preset: "custom")
    expect(range(from: "2026-12-01", to: "2026-12-05").to_params).to eq(from: "2026-12-01", to: "2026-12-05")
  end

  it "ignores bad dates and caps very long ranges at a year" do
    expect(range(from: "junk", to: "2026-12-05").preset).to eq("30d")
    expect(range(from: "2020-01-01", to: "2026-12-20").dates.count).to eq(366)
  end

  it "covers whole New York days" do
    times = range(range: "today").times
    expect(times.begin).to eq(Time.find_zone("America/New_York").local(2026, 12, 20))
    expect(times.end).to be > Time.find_zone("America/New_York").local(2026, 12, 20, 23, 59)
  end
end
