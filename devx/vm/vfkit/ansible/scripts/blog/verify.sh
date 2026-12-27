# Fetch the page served by nginx on the guest, through gvproxy
curl -sS --include --fail "http://localhost:$HTTP_PORT/"
