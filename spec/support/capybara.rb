require "capybara/cuprite"

# Headless Chrome via Cuprite. Set BROWSER_PATH to use another Chromium-based
# browser locally (e.g. BROWSER_PATH=/opt/brave.com/brave/brave).
Capybara.register_driver(:cuprite_headless) do |app|
  Capybara::Cuprite::Driver.new(app,
                                window_size:     [1200, 1600],
                                browser_options: ENV["CI"] ? { "no-sandbox" => nil } : {},
                                headless:        ENV["HEADLESS"] != "false",
                                process_timeout: 20,
                                timeout:         10)
end

Capybara.default_max_wait_time = 5

RSpec.configure do |config|
  config.before(:each, type: :system) do
    driven_by :rack_test
  end

  config.before(:each, type: :system, js: true) do
    driven_by :cuprite_headless
  end
end
