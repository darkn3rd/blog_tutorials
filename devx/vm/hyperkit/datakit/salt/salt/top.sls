# Every minion, which is this VM, gets the database mount and the web server.
base:
  '*':
    - common_base
    - datakit_mount
    - hello_web
