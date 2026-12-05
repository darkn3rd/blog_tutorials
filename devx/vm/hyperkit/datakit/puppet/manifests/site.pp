# Every node, which is this VM, gets the database mount and the web server.
node default {
  include common_base
  include datakit_mount
  class { 'hello_web':
    page_title => 'HyperKit, VPNKit, DataKit and Puppet',
    page_note  => "installed by Puppet from DataKit's code share",
  }
}
