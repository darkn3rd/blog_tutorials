# Power off and remove the VM along with the disk and seed volumes
# it references (and UEFI vars, if any); the base image stays
if virsh dominfo "$NAME" >/dev/null 2>&1; then
  if [ "$(LC_ALL=C virsh domstate "$NAME")" = running ]; then
    virsh destroy "$NAME" >/dev/null && echo "ok: powered off $NAME"
  fi
  virsh undefine "$NAME" --remove-all-storage --nvram
else
  echo "skip: VM $NAME is not defined"
fi

# Clean up volumes left behind if the VM was never defined
for VOL in "$DISK_VOL" "$SEED_VOL"; do
  if virsh vol-info --pool "$POOL" "$VOL" >/dev/null 2>&1; then
    virsh vol-delete --pool "$POOL" "$VOL"
  fi
done

# Remove local state: SSH key, seed files, ssh_config, known_hosts
rm -rf "$VM_DIR" && echo "ok: removed $VM_DIR"
unset VM_IP
