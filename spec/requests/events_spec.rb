require "rails_helper"

RSpec.describe "Event tracking", type: :request do
  # Ahoy skips requests that look like bots, which includes a blank user agent.
  BROWSER_UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36".freeze

  it "accepts the daily share event" do
    expect { post "/et", params: { name: "daily_share_copied" }, headers: { "User-Agent" => BROWSER_UA } }.to change(Ahoy::Event, :count).by(1)
    expect(response).to have_http_status(:no_content)
    expect(Ahoy::Event.last.name).to eq("daily_share_copied")
  end
end
