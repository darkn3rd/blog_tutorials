# Delete the VM: its disk, EFI vars, SSH key, cloud-init files and
# logs all live in .vm; the downloaded images stay. ${VM_DIR:?}
# refuses to run rm if env.sh was not sourced
if running vfkit || running gvproxy; then
  echo "error: halt the VM before deleting $VM_DIR" >&2
else
  rm -rf "${VM_DIR:?}" && echo "ok: removed $VM_DIR"
fi
