# HyperKit with vpnkit

These tutorials run [HyperKit](https://github.com/moby/hyperkit) on an Intel Mac without
`sudo`. HyperKit's usual network card uses macOS's vmnet framework, which needs root, so they
use two other pieces instead:

- [vpnkit](https://github.com/moby/vpnkit) gives the guest its network. It runs as you, and
  makes the guest's connections for it.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server. An `ssh -L` tunnel through it brings the web page to <http://localhost:8080>,
  because vpnkit can't forward a port into the guest by itself.

| Folder | Configured with |
| --- | --- |
| [`ansible`](ansible) | Ansible, run from your Mac over SSH |

vpnkit is built from source, by [`../compile`](../compile), which is the slowest part of the
first run. Each folder's README has the steps.
