# Every node, which is this VM, gets the web server.
node default {
  include apt_update
  include hello_web
}
