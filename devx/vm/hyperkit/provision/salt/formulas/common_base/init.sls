# apt's package lists, refreshed when they're over a day old.
# apt touches the stamp file after an update, but not when it can't reach the repositories.
common_base-apt-update:
  cmd.run:
    - name: apt-get -o DPkg::Lock::Timeout=120 update
    - unless: find /var/lib/apt/periodic/update-success-stamp -mmin -1440 | grep -q .
    # ahead of every state in every file, so no package needs to ask for it
    - order: first
