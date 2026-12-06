# nginx, serving one web page. The names and paths come from attributes/default.rb.

hello_web = node['hello_web']
docroot = hello_web['docroot']
reload_nginx = "service[#{hello_web['service']}]"

package hello_web['package'] do
  # wait for another apt run to finish, instead of failing
  options '-o DPkg::Lock::Timeout=120' if platform_family?('debian')
end

directory docroot do
  mode '0755'
  recursive true
end

template "#{docroot}/index.html" do
  source 'index.html.erb'
  mode '0644'
  variables title: hello_web['title'], note: hello_web['note']
  notifies :reload, reload_nginx
end

template hello_web['config'] do
  source 'nginx.conf.erb'
  mode '0644'
  variables docroot: docroot
  notifies :reload, reload_nginx
end

if hello_web['config_link']
  link hello_web['config_link'] do
    to hello_web['config']
    notifies :reload, reload_nginx
  end
end

# file, not link: it removes a stock config whether it's a link or a regular file
hello_web['remove'].each do |path|
  file path do
    action :delete
    notifies :reload, reload_nginx
  end
end

# A rejected config fails the reload only once: on the next run the files already match, so
# nothing notifies the service. Check it on every run. The command runs only when the same
# check in not_if fails, so a good config reports no update.
execute 'nginx -t' do
  command 'nginx -t'
  not_if 'nginx -t'
end

service hello_web['service'] do
  supports status: true, restart: true, reload: true
  action %i(enable start)
end
