# Ask the guest for a clean shutdown; force it off after ~60 seconds
if [ "$(LC_ALL=C virsh domstate "$NAME" 2>/dev/null)" != running ]; then
  echo "skip: VM $NAME is not running"
else
  virsh shutdown "$NAME" >/dev/null
  echo "Waiting for $NAME to shut down..."
  for _ in {1..60}; do
    sleep 1
    [ "$(LC_ALL=C virsh domstate "$NAME")" = "shut off" ] && break
  done

  if [ "$(LC_ALL=C virsh domstate "$NAME")" = "shut off" ]; then
    echo "ok: $NAME shut down"
  else
    echo "warn: no clean shutdown; forcing $NAME off" >&2
    virsh destroy "$NAME" >/dev/null && echo "ok: $NAME forced off"
  fi
fi
