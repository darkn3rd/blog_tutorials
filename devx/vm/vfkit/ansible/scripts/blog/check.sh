# Fetch versions
printf "%-14s %s\n" \
  "macOS:" "$(sw_vers -productVersion)" \
  "vfkit:" "$("$VFKIT" --version | awk '{print $NF}')" \
  "gvproxy:" "$("$GVPROXY" -version | awk '{print $NF}')" \
  "qemu-img:" "$(qemu-img --version | awk 'NR==1{print $3}')" \
  "Ansible:" "$(ansible --version | awk 'NR==1{print $NF}' | tr -d ']')"

# Test that this Mac can run VMs
printf "\nhypervisor: %s\n" \
  "$([ "$(sysctl -n kern.hv_support)" = 1 ] && echo true || echo false)"

# Test that vfkit is signed with Apple's virtualization entitlement
printf "entitlement: %s\n" "$(
  codesign -d --entitlements - "$VFKIT" 2>/dev/null \
    | grep -q com.apple.security.virtualization \
    && echo true || echo false
)"
