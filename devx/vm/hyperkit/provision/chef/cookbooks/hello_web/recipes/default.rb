# nginx, serving one web page.

docroot = node['hello_web']['docroot']

package 'nginx' do
  options '-o DPkg::Lock::Timeout=120'
end

directory docroot do
  mode '0755'
  recursive true
end

template "#{docroot}/index.html" do
  source 'index.html.erb'
  mode '0644'
  variables title: node['hello_web']['title'], note: node['hello_web']['note']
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

# A rejected config fails the reload only once: on the next run the files already match, so
# nothing notifies the service. Check it on every run. The command runs only when the same
# check in not_if fails, so a good config reports no update.
execute 'nginx -t' do
  command 'nginx -t'
  not_if 'nginx -t'
end

service 'nginx' do
  supports status: true, restart: true, reload: true
  action %i(enable start)
end
