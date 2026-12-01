# check for socket file (5 seconds)
for I in {1..50}; do
  [ -S "$NET_SOCK" ] && [ -S "$PROXY_SOCK" ] && break
  sleep 0.1
done

# Forward Rule
HTTP_FORWARD='{"local":"127.0.0.1:8080","remote":"192.168.127.2:80"}'

# Send Forward Rule to gvproxy
curl -fsS --unix-socket "$PROXY_SOCK" \
  -H 'Content-Type: application/json' \
  -d "$HTTP_FORWARD" \
  http://gvproxy/services/forwarder/expose
