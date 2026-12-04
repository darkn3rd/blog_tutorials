# nginx, serving one web page.
class hello_web (
  String[1] $docroot = '/var/www/example',
) {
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

  file { $docroot:
    ensure  => directory,
    mode    => '0755',
    require => Package['nginx'],
  }

  file { "${docroot}/index.html":
    ensure => file,
    source => 'puppet:///modules/hello_web/index.html',
    mode   => '0644',
    notify => Service['nginx'],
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
