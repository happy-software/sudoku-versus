# Never call the real IP lookup service from tests. Specs that need a location
# add a stub for a specific IP with Geocoder::Lookup::Test.add_stub; any other
# lookup finds nothing.
Geocoder.configure(lookup: :test, ip_lookup: :test)

RSpec.configure do |config|
  config.before do
    Geocoder::Lookup::Test.reset
    Geocoder::Lookup::Test.set_default_stub([])
  end
end
