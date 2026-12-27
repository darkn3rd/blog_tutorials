# Paste these three blocks one at a time; each reports what it did

# 1. Create a thin qcow2 disk backed by the uploaded base image
if virsh vol-info --pool "$POOL" "$DISK_VOL" >/dev/null 2>&1; then
  echo "skip: disk volume $DISK_VOL exists"
else
  virsh vol-create-as "$POOL" "$DISK_VOL" "$DISK_SIZE" \
    --format qcow2 \
    --backing-vol "$IMAGE" --backing-vol-format qcow2
fi

# 2. Upload the cloud-init seed; the VM only reads it on first boot
if virsh dominfo "$NAME" >/dev/null 2>&1; then
  echo "skip: VM $NAME exists, so a new seed would be ignored"
elif virsh vol-info --pool "$POOL" "$SEED_VOL" >/dev/null 2>&1; then
  virsh vol-upload --pool "$POOL" "$SEED_VOL" "$VM_DIR/seed.img" &&
    echo "ok: refreshed seed volume $SEED_VOL"
else
  upload_file "$SEED_VOL" "$VM_DIR/seed.img" &&
    echo "ok: uploaded seed volume $SEED_VOL"
fi

# 3. Render domain.xml with env values and the volumes' file paths,
#    then register the VM with libvirt (this does not boot it)
if virsh dominfo "$NAME" >/dev/null 2>&1; then
  echo "skip: VM $NAME already defined (destroy it to rebuild)"
else
  DISK_PATH=$(virsh vol-path --pool "$POOL" "$DISK_VOL") \
    && SEED_PATH=$(virsh vol-path --pool "$POOL" "$SEED_VOL") \
    && sed -e "s|@NAME@|$NAME|" \
           -e "s|@MEMORY@|$MEMORY|" \
           -e "s|@CPUS@|$CPUS|" \
           -e "s|@NETWORK@|$NETWORK|" \
           -e "s|@DISK@|$DISK_PATH|" \
           -e "s|@SEED@|$SEED_PATH|" \
           domain.xml > "$VM_DIR/domain.xml" \
    && echo "ok: rendered $VM_DIR/domain.xml" \
    && virsh define "$VM_DIR/domain.xml"
fi
