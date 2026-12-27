# DataKit's database, the share that holds the Puppet code, mounted at /mnt/db now and on every
# boot.
class datakit_mount {
  # make bootstrap installs this unit too, because the manifests arrive through the mount
  file { '/etc/systemd/system/mnt-db.mount':
    ensure => file,
    source => 'puppet:///modules/datakit_mount/mnt-db.mount',
    mode   => '0644',
    notify => Exec['systemctl daemon-reload'],
  }

  # Puppet reloads systemd by itself only when it starts or restarts a service, and a running
  # mount gets neither
  exec { 'systemctl daemon-reload':
    command     => '/usr/bin/systemctl daemon-reload',
    refreshonly => true,
  }

  # Don't notify this service: a restart unmounts the database, and mounting it again fails until
  # make reload. A changed unit takes effect then too.
  service { 'mnt-db.mount':
    ensure  => running,
    enable  => true,
    require => [File['/etc/systemd/system/mnt-db.mount'], Exec['systemctl daemon-reload']],
  }
}
