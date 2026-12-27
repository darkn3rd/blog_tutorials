# where the web page goes; also nginx's root
default['hello_web']['docroot'] = '/var/www/example'
# what the web page says it runs on, in its title and heading
default['hello_web']['title'] = 'HyperKit'
# the rest of the page's paragraph, after the web server and Ubuntu
default['hello_web']['note'] = 'provisioned by Chef'
default['hello_web']['package'] = 'nginx'
default['hello_web']['service'] = 'nginx'
# the server block, in a folder that nginx's main config includes
default['hello_web']['config'] = '/etc/nginx/conf.d/hello_web.conf'
# a link that turns the config on, where the layout has one
default['hello_web']['config_link'] = nil
# stock configs whose server would answer instead of this one
default['hello_web']['remove'] = []

# What differs for a family of Linux distributions; a family not listed keeps the values above.
# Ohai puts Ubuntu, the only one the tutorials run, in the debian family. A role's attributes
# override all of these.
case node['platform_family']
when 'debian'
  default['hello_web']['config'] = '/etc/nginx/sites-available/example'
  default['hello_web']['config_link'] = '/etc/nginx/sites-enabled/example'
  default['hello_web']['remove'] = ['/etc/nginx/sites-enabled/default']
end
