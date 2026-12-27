require_relative 'spec_helper'

describe 'hello_web::default' do
  context 'on Ubuntu' do
    let(:chef_run) { ChefSpec::SoloRunner.new(UBUNTU).converge(described_recipe) }

    it 'installs nginx, waiting for apt' do
      expect(chef_run).to install_package('nginx').with(options: ['-o', 'DPkg::Lock::Timeout=120'])
    end

    it 'writes the page and the site config' do
      expect(chef_run).to create_template('/var/www/example/index.html')
        .with(variables: { title: 'HyperKit', note: 'provisioned by Chef' })
      expect(chef_run).to create_template('/etc/nginx/sites-available/example')
        .with(variables: { docroot: '/var/www/example' })
    end

    it 'turns the site on and the default site off' do
      expect(chef_run).to create_link('/etc/nginx/sites-enabled/example')
        .with(to: '/etc/nginx/sites-available/example')
      expect(chef_run).to delete_file('/etc/nginx/sites-enabled/default')
    end

    it 'reloads nginx when the page or the config changes' do
      [[:template, '/var/www/example/index.html'],
       [:template, '/etc/nginx/sites-available/example'],
       [:link, '/etc/nginx/sites-enabled/example'],
       [:file, '/etc/nginx/sites-enabled/default']].each do |type, name|
        expect(chef_run.find_resource(type, name)).to notify('service[nginx]').to(:reload).delayed
      end
    end

    it 'starts nginx, and runs nginx -t only when the check fails' do
      expect(chef_run).to enable_service('nginx')
      expect(chef_run).to start_service('nginx')
      expect(chef_run).to_not run_execute('nginx -t')
    end
  end

  context 'on Ubuntu, when nginx rejects the config' do
    before { stub_command('nginx -t').and_return(false) }
    let(:chef_run) { ChefSpec::SoloRunner.new(UBUNTU).converge(described_recipe) }

    it 'runs nginx -t, which fails a real run' do
      expect(chef_run).to run_execute('nginx -t')
    end
  end

  context 'on Ubuntu, with a role that replaces the settings' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(**UBUNTU, role_path: ROLES).converge('role[override]')
    end

    it 'uses the role values' do
      expect(chef_run).to install_package('nginx-light')
      expect(chef_run).to create_template('/etc/nginx/conf.d/site.conf')
      expect(chef_run).to create_template('/var/www/example/index.html')
        .with(variables: { title: %q(Say "hi" & <b>), note: 'provisioned by Chef' })
      expect(chef_run).to start_service('web')
      expect(chef_run.find_resource(:template, '/etc/nginx/conf.d/site.conf'))
        .to notify('service[web]').to(:reload).delayed
    end

    it 'has no link, and override_attributes emptied the remove list' do
      expect(chef_run.find_resources(:link)).to be_empty
      expect(chef_run.find_resources(:file)).to be_empty
    end
  end

  context 'on Ubuntu, with a role that adds to remove in default_attributes' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(**UBUNTU, role_path: ROLES).converge('role[add]')
    end

    it 'removes both, because Chef merges lists at the same level' do
      expect(chef_run).to delete_file('/etc/nginx/sites-enabled/default')
      expect(chef_run).to delete_file('/etc/nginx/sites-enabled/other')
    end
  end

  context 'on Rocky Linux 9, a family with no entry of its own' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: 'rocky', version: '9').converge(described_recipe)
    end

    it 'keeps the defaults: conf.d, no link, nothing removed, no apt option' do
      expect(chef_run).to install_package('nginx').with(options: nil)
      expect(chef_run).to create_template('/etc/nginx/conf.d/hello_web.conf')
      expect(chef_run.find_resources(:link)).to be_empty
      expect(chef_run.find_resources(:file)).to be_empty
      expect(chef_run).to start_service('nginx')
    end
  end
end
