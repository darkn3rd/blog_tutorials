# Fetch Versions
printf "%-14s %s\n" \
  "QEMU:" "$(qemu-system-x86_64 --version | awk 'NR==1{print $4}')" \
  "libvirtd:" "$(libvirtd --version | awk '{print $NF}')" \
  "virsh:" "$(virsh --version)" \
  "MTools:" "$(mformat --version | awk 'NR==1{print $4}')" \
  "Rsync:" "$(rsync --version | awk 'NR==1{print $3}')" \
  "Ansible:" "$(ansible --version | awk 'NR==1{print $NF}' | tr -d ']')" \
  "Git:" "$(git --version | awk '{print $3}')"

# Test libvirt group membership in this login session
printf "\nlibvirt group: %s\n" \
  "$(id -nG | grep -qw libvirt && echo true || echo false)"

# Test that this shell can actually talk to qemu:///system
printf "libvirt access: %s\n" \
  "$(virsh uri >/dev/null 2>&1 && echo true || echo false)"
