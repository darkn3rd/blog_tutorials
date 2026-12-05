# nginx, serving one web page.

docroot = node['hello_web']['docroot']

package 'nginx' do
  options '-o DPkg::Lock::Timeout=120'
end

directory docroot do
  mode '0755'
  recursive true
end

cookbook_file "#{docroot}/index.html" do
  source 'index.html'
  mode '0644'
  notifies :reload, 'service[nginx]'
end

template '/etc/nginx/sites-available/example' do
  source 'nginx.conf.erb'
  mode '0644'
  variables docroot: docroot
  notifies :reload, 'service[nginx]'
end

link '/etc/nginx/sites-enabled/example' do
  to '/etc/nginx/sites-available/example'
  notifies :reload, 'service[nginx]'
end

link '/etc/nginx/sites-enabled/default' do
  action :delete
  notifies :reload, 'service[nginx]'
end

service 'nginx' do
  supports status: true, restart: true, reload: true
  action %i(enable start)
end
