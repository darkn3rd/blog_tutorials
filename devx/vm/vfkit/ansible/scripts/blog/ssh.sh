# Open a login shell in /workspace, the project shared into the VM
if running vfkit; then
  ssh -F "$SSH_CONFIG" -t vfkit-dev 'cd /workspace && exec bash -l'
else
  echo "error: VM is not running" >&2
fi
