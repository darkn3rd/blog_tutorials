# Every minion, which is this VM, gets the web server.
base:
  '*':
    - common_base
    - hello_web
