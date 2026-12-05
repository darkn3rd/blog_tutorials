# apt's package lists, refreshed when they're over a day old, before any package is installed.
class common_base {
  # apt touches this file after an update, but not when it can't reach the repositories
  $stamp = '/var/lib/apt/periodic/update-success-stamp'

  exec { 'apt-get update':
    command  => '/usr/bin/apt-get -o DPkg::Lock::Timeout=120 update',
    unless   => "/usr/bin/find ${stamp} -mmin -1440 | /usr/bin/grep -q .",
    provider => shell,
  }

  # every package, in whichever class declares it. A filter such as provider == 'apt' would
  # skip the packages that don't name a provider.
  Exec['apt-get update'] -> Package <| |>
}
