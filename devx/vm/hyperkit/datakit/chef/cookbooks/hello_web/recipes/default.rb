# nginx, serving the web page from DataKit's database.

apt_update 'Update the apt cache hourly' do
  frequency 3_600
  action :periodic
end

package 'nginx' do
  options '-o DPkg::Lock::Timeout=120'
end

# make bootstrap installs this unit too, because the cookbooks arrive through the mount
cookbook_file '/etc/systemd/system/mnt-db.mount' do
  source 'mnt-db.mount'
  mode '0644'
  notifies :run, 'execute[systemctl daemon-reload]', :immediately
end

execute 'systemctl daemon-reload' do
  action :nothing
end

# the database, now and on every boot
service 'mnt-db.mount' do
  action %i(enable start)
end

cookbook_file '/etc/nginx/sites-available/example' do
  source 'nginx.conf'
  mode '0644'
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
