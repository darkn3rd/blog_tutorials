# DataKit's database, the share that holds the Salt states, mounted at /mnt/db now and on every
# boot.

# make bootstrap installs this unit too, because the states arrive through the mount.
# Salt reloads systemd by itself when a unit file has changed.
datakit_mount-unit:
  file.managed:
    - name: /etc/systemd/system/mnt-db.mount
    - source: salt://datakit_mount/files/mnt-db.mount
    - mode: "0644"

# Don't make this service watch the file: a restart unmounts the database, and mounting it again
# fails until make reload. A changed unit takes effect then too.
datakit_mount-service:
  service.running:
    - name: mnt-db.mount
    - enable: true
    - require:
      - file: datakit_mount-unit
