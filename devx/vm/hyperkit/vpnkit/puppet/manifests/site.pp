# Every node, which is this VM, gets the web server.
node default {
  include common_base
  class { 'hello_web':
    page_title => 'HyperKit, VPNKit and Puppet',
    page_note  => "provisioned by Puppet",
  }
}
