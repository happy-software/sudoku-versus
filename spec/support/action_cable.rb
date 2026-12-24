# The test cable adapter records broadcasts but never delivers them, which is
# what request specs want (see have_broadcasted_to). Browser specs need the
# real thing, so Turbo Stream broadcasts reach every open page.
RSpec.configure do |config|
  config.around(:each, type: :system, js: true) do |example|
    original = ActionCable.server.config.cable
    ActionCable.server.config.cable = { "adapter" => "async" }
    ActionCable.server.restart
    example.run
  ensure
    ActionCable.server.config.cable = original
    ActionCable.server.restart
  end
end
