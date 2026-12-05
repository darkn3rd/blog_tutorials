# nginx, serving one web page.
class hello_web (
  String[1] $docroot = '/var/www/example',
  # what the web page says it runs on, in its title and heading
  String[1] $page_title = 'HyperKit',
  # the rest of the page's paragraph, after the web server and Ubuntu
  String[1] $page_note = 'provisioned by Puppet',
) {
  package { 'nginx':
    ensure          => installed,
    install_options => ['-o', 'DPkg::Lock::Timeout=120'],
  }

  file { $docroot:
    ensure  => directory,
    mode    => '0755',
    require => Package['nginx'],
  }

  file { "${docroot}/index.html":
    ensure  => file,
    content => epp('hello_web/index.html.epp', { 'page_title' => $page_title, 'page_note' => $page_note }),
    mode    => '0644',
    notify  => Service['nginx'],
  }

  file { '/etc/nginx/sites-available/example':
    ensure  => file,
    content => epp('hello_web/nginx.conf.epp', { 'docroot' => $docroot }),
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

  # A rejected config fails the reload only once: on the next run the files already match, so
  # nothing notifies the service. Check it on every apply. The command runs only when the same
  # check in unless fails, so a good config reports no change.
  exec { 'nginx -t':
    command => '/usr/sbin/nginx -t',
    unless  => '/usr/sbin/nginx -t',
    require => [
      File['/etc/nginx/sites-available/example'],
      File['/etc/nginx/sites-enabled/example'],
      File['/etc/nginx/sites-enabled/default'],
    ],
    before  => Service['nginx'],
  }

  # a change reloads nginx rather than restarting it
  service { 'nginx':
    ensure  => running,
    enable  => true,
    restart => '/usr/bin/systemctl reload nginx',
    require => Package['nginx'],
  }
}
