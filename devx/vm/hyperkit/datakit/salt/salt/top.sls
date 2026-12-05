# Every minion, which is this VM, gets the database mount and the web server.
base:
  '*':
    - apt_update
    - datakit_mount
    - hello_web
