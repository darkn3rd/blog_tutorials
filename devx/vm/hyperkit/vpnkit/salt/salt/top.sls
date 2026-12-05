# Every minion, which is this VM, gets the web server.
base:
  '*':
    - apt_update
    - hello_web
