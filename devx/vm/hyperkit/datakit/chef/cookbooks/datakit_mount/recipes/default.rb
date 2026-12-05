# DataKit's database, the share that holds the Chef code, mounted at /mnt/db now and on every
# boot.

# make bootstrap installs this unit too, because the cookbooks arrive through the mount
cookbook_file '/etc/systemd/system/mnt-db.mount' do
  source 'mnt-db.mount'
  mode '0644'
  notifies :run, 'execute[systemctl daemon-reload]', :immediately
end

execute 'systemctl daemon-reload' do
  action :nothing
end

# Nothing restarts this service: a restart unmounts the database, and mounting it again fails
# until make reload. A changed unit takes effect then too.
service 'mnt-db.mount' do
  action %i(enable start)
end
