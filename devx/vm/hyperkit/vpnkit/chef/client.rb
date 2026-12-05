# Settings for Cinc Client in chef zero mode: it runs a Chef server in memory, from the
# cookbooks and roles beside this file in the guest. In the repository, the cookbooks are in
# ../../provision/chef/, shared with the other tutorial.
cookbook_path File.expand_path('cookbooks', File.dirname(__FILE__))
role_path File.expand_path('roles', File.dirname(__FILE__))
# the cookbooks may be read only, so everything Cinc writes goes elsewhere
node_path '/var/lib/cinc/nodes'
cache_path '/var/cache/cinc'
file_cache_path '/var/cache/cinc'
file_backup_path '/var/cache/cinc/backup'
# by default this goes beside this file, where Cinc can't create it on a read-only mount
chef_guid_path '/var/cache/cinc/cinc_guid'
