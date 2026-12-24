require "rails_helper"

RSpec.describe "Blocking vulnerability scanners", type: :request do
  it "blocks common attack paths" do
    %w[/wp-login.php /admin /admin/config /login /users/sign_in /cgi-bin/test /actuator/health /_profiler].each do |path|
      get path
      expect(response.status).to eq(527), "expected #{path} to be blocked"
    end
  end

  it "blocks attempts to read secret files" do
    %w[/.env /.git/config /config/.env.production].each do |path|
      get path
      expect(response.status).to eq(527), "expected #{path} to be blocked"
    end
  end

  it "lets the app's own pages through" do
    [root_path, new_path, "/cable"].each do |path|
      get path
      expect(response.status).not_to eq(527), "expected #{path} not to be blocked"
    end

    get join_match_path(SecureRandom.uuid)
    expect(response).to have_http_status(:not_found) # reaches the app, which finds no match

    get dash_root_path
    expect(response).to have_http_status(:unauthorized) # reaches the dashboard's own password check
  end
end
