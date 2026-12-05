# Every node, which is this VM, gets the database mount and the web server.
node default {
  include apt_update
  include datakit_mount
  include hello_web
}
