# nginx, serving the web page from DataKit's database.
class hello_web {
  # refresh the package lists only while nginx still has to be installed
  exec { 'apt-get update':
    command => '/usr/bin/apt-get -o DPkg::Lock::Timeout=120 update',
    creates => '/usr/sbin/nginx',
  }

  package { 'nginx':
    ensure          => installed,
    install_options => ['-o', 'DPkg::Lock::Timeout=120'],
    require         => Exec['apt-get update'],
  }

  # make bootstrap installs this unit too, because the manifests arrive through the mount
  file { '/etc/systemd/system/mnt-db.mount':
    ensure => file,
    source => 'puppet:///modules/hello_web/mnt-db.mount',
    mode   => '0644',
    notify => Exec['systemctl daemon-reload'],
  }

  exec { 'systemctl daemon-reload':
    command     => '/usr/bin/systemctl daemon-reload',
    refreshonly => true,
  }

  # the database, now and on every boot
  service { 'mnt-db.mount':
    ensure  => running,
    enable  => true,
    require => [File['/etc/systemd/system/mnt-db.mount'], Exec['systemctl daemon-reload']],
  }

  file { '/etc/nginx/sites-available/example':
    ensure  => file,
    source  => 'puppet:///modules/hello_web/nginx.conf',
    mode    => '0644',
    require => Package['nginx'],
    notify  => Service['nginx'],
  }

  file { '/etc/nginx/sites-enabled/example':
    ensure  => link,
    target  => '/etc/nginx/sites-available/example',
    require => Package['nginx'],
    notify  => Service['nginx'],
  }

  file { '/etc/nginx/sites-enabled/default':
    ensure  => absent,
    require => Package['nginx'],
    notify  => Service['nginx'],
  }

  # a change reloads nginx rather than restarting it
  service { 'nginx':
    ensure  => running,
    enable  => true,
    restart => '/usr/bin/systemctl reload nginx',
    require => Package['nginx'],
  }
}
