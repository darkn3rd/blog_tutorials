# nginx, serving one web page. The parameters' defaults are the module's data: data/common.yaml,
# changed for a family of Linux distributions by data/os/<family>.yaml (see hiera.yaml).
class hello_web (
  # where the web page goes; also nginx's root
  String[1] $docroot,
  # what the web page says it runs on, in its title and heading
  String[1] $page_title,
  # the rest of the page's paragraph, after the web server and Ubuntu
  String[1] $page_note,
  String[1] $package,
  # passed to the package manager when it installs the package
  Array[String[1]] $package_options,
  String[1] $service,
  # the server block, in a folder that nginx's main config includes
  String[1] $config,
  # a link that turns the config on, where the layout has one; '' for none
  String $config_link,
  # stock configs whose server would answer instead of this one
  Array[String[1]] $remove,
) {
  package { $package:
    ensure          => installed,
    install_options => $package_options,
  }

  file { $docroot:
    ensure  => directory,
    mode    => '0755',
    require => Package[$package],
  }

  file { "${docroot}/index.html":
    ensure  => file,
    content => epp('hello_web/index.html.epp', { 'page_title' => $page_title, 'page_note' => $page_note }),
    mode    => '0644',
    notify  => Service[$service],
  }

  file { $config:
    ensure  => file,
    content => epp('hello_web/nginx.conf.epp', { 'docroot' => $docroot }),
    mode    => '0644',
    require => Package[$package],
    notify  => Service[$service],
    before  => Exec['nginx -t'],
  }

  if $config_link != '' {
    file { $config_link:
      ensure  => link,
      target  => $config,
      require => Package[$package],
      notify  => Service[$service],
      before  => Exec['nginx -t'],
    }
  }

  # one resource per path
  unless $remove.empty {
    file { $remove:
      ensure  => absent,
      require => Package[$package],
      notify  => Service[$service],
      before  => Exec['nginx -t'],
    }
  }

  # A rejected config fails the reload only once: on the next run the files already match, so
  # nothing notifies the service. Check it on every apply. The command runs only when the same
  # check in unless fails, so a good config reports no change. The config files above run first.
  exec { 'nginx -t':
    command => '/usr/sbin/nginx -t',
    unless  => '/usr/sbin/nginx -t',
    before  => Service[$service],
  }

  # a change reloads nginx rather than restarting it
  service { $service:
    ensure  => running,
    enable  => true,
    restart => "/usr/bin/systemctl reload ${service}",
    require => Package[$package],
  }
}
