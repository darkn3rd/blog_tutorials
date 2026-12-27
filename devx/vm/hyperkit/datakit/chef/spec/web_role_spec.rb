# This tutorial's roles/web.json, converged by ChefSpec in memory with the shared cookbooks in
# ../../provision/chef/cookbooks, which have their own specs. make test runs both.
require 'chefspec'

RSpec.configure do |c|
  c.cookbook_path = File.expand_path('../../../provision/chef/cookbooks', __dir__)
  c.role_path = File.expand_path('../roles', __dir__)
end

describe 'role[web]' do
  # Fauxhai's newest Ubuntu is 24.04; the cookbooks only read the platform family, debian
  let(:chef_run) { ChefSpec::SoloRunner.new(platform: 'ubuntu', version: '24.04').converge('role[web]') }
  let(:order) { chef_run.resource_collection.all_resources.map(&:to_s) }

  before { stub_command('nginx -t').and_return(true) }

  it 'refreshes apt, then mounts DataKit, before installing nginx' do
    expect(chef_run).to periodic_apt_update('refresh the package lists')
    expect(chef_run).to create_cookbook_file('/etc/systemd/system/mnt-db.mount')
    expect(chef_run).to start_service('mnt-db.mount')
    expect(order.index('apt_update[refresh the package lists]')).to be < order.index('service[mnt-db.mount]')
    expect(order.index('service[mnt-db.mount]')).to be < order.index('apt_package[nginx]')
  end

  it 'reloads systemd only when the mount unit changes' do
    expect(chef_run.cookbook_file('/etc/systemd/system/mnt-db.mount'))
      .to notify('execute[systemctl daemon-reload]').to(:run).immediately
    expect(chef_run).to_not run_execute('systemctl daemon-reload')
  end

  it 'writes the page with the title and note from roles/web.json' do
    expect(chef_run).to create_template('/var/www/example/index.html')
      .with(variables: { title: 'HyperKit, VPNKit, DataKit and Chef',
                         note: "installed by Chef from DataKit's code share" })
  end

  it 'serves the site and starts nginx' do
    expect(chef_run).to create_template('/etc/nginx/sites-available/example')
    expect(chef_run).to create_link('/etc/nginx/sites-enabled/example')
    expect(chef_run).to delete_file('/etc/nginx/sites-enabled/default')
    expect(chef_run).to start_service('nginx')
  end
end
