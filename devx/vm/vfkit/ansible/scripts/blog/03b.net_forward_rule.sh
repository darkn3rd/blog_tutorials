# Forward 127.0.0.1:$HTTP_PORT on the Mac to port 80 on the guest
HTTP_FORWARD="{\"local\":\"127.0.0.1:$HTTP_PORT\","
HTTP_FORWARD+="\"remote\":\"$GUEST_IP:80\"}"

# Add the rule through gvproxy's API unless it is already there
if ! running gvproxy; then
  echo "error: gvproxy is not running; start it first" >&2
elif curl -fsS --unix-socket "$PROXY_SOCK" \
    http://gvproxy/services/forwarder/all \
    | grep -q "127.0.0.1:$HTTP_PORT"; then
  echo "skip: 127.0.0.1:$HTTP_PORT is already forwarded"
else
  curl -fsS --unix-socket "$PROXY_SOCK" \
    -H 'Content-Type: application/json' \
    -d "$HTTP_FORWARD" \
    http://gvproxy/services/forwarder/expose \
    && echo "ok: forwarding 127.0.0.1:$HTTP_PORT to $GUEST_IP:80"
fi
