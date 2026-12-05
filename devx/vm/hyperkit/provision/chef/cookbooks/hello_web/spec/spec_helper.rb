# ChefSpec runs a recipe in memory, without changing this computer, and Fauxhai supplies the
# platform data that Ohai would find on a real host. ChefSpec finds the cookbooks from this
# file's place, in spec/ inside a cookbook.
require 'chefspec'

# Fauxhai's newest Ubuntu is 24.04. The tutorials run 26.04, but the cookbook only reads the
# platform family, which is debian for both.
UBUNTU = { platform: 'ubuntu', version: '24.04' }.freeze
# roles that the specs converge, as a tutorial's roles/web.json would be
ROLES = File.join(__dir__, 'fixtures', 'roles')

RSpec.configure do |c|
  # hello_web checks nginx's config with `nginx -t` in a guard; the specs say it passes
  c.before { stub_command('nginx -t').and_return(true) }
end
