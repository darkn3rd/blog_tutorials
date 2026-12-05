# HyperKit on Intel Macs

These tutorials run an Ubuntu virtual machine with
[HyperKit](https://github.com/moby/hyperkit) and configure it with Ansible, with
[CFEngine](https://cfengine.com/), with Chef using [Cinc](https://cinc.sh/), with Puppet using
[OpenVox](https://voxpupuli.org/openvox/), or with [Salt](https://saltproject.io/). They differ
in how the VM gets its network, and `datakit` also
gives it a [DataKit](https://github.com/moby/datakit) database.

| Folder | Network | Needs `sudo` | Web page |
| --- | --- | --- | --- |
| [`base/ansible`](base/ansible) | macOS's vmnet framework | Yes | The VM's own address, from `make url` |
| [`base/salt`](base/salt) | macOS's vmnet framework; states copied by `rsync` | Yes | The VM's own address, from `make url` |
| [`vpnkit/ansible`](vpnkit/ansible) | VPNKit, with SSH through a Unix socket | No | <http://localhost:8080>, through an SSH tunnel |
| [`vpnkit/cfengine`](vpnkit/cfengine) | VPNKit, with SSH through a Unix socket; policy copied by `rsync` | No | <http://localhost:8080>, through an SSH tunnel |
| [`vpnkit/chef`](vpnkit/chef) | VPNKit, with SSH through a Unix socket; cookbooks copied by `rsync` | No | <http://localhost:8080>, through an SSH tunnel |
| [`vpnkit/puppet`](vpnkit/puppet) | VPNKit, with SSH through a Unix socket; manifests copied by `rsync` | No | <http://localhost:8080>, through an SSH tunnel |
| [`vpnkit/salt`](vpnkit/salt) | VPNKit, with SSH through a Unix socket; states copied by `rsync` | No | <http://localhost:8080>, through an SSH tunnel |
| [`gvproxy/ansible`](gvproxy/ansible) | gvproxy, which forwards `localhost` ports for SSH and the web | No | <http://localhost:8080> |
| [`gvproxy/salt`](gvproxy/salt) | gvproxy, which forwards `localhost` ports for SSH and the web; states copied by `rsync` | No | <http://localhost:8080> |
| [`datakit/ansible`](datakit/ansible) | VPNKit, with SSH through a Unix socket; DataKit mounted over 9P | No | <http://localhost:8080>, through an SSH tunnel |
| [`datakit/cfengine`](datakit/cfengine) | VPNKit, with SSH through a Unix socket; DataKit mounted over 9P as the share for the policy | No | <http://localhost:8080>, through an SSH tunnel |
| [`datakit/chef`](datakit/chef) | VPNKit, with SSH through a Unix socket; DataKit mounted over 9P as the share for the cookbooks and roles | No | <http://localhost:8080>, through an SSH tunnel |
| [`datakit/puppet`](datakit/puppet) | VPNKit, with SSH through a Unix socket; DataKit mounted over 9P as the share for the manifests and modules | No | <http://localhost:8080>, through an SSH tunnel |
| [`datakit/salt`](datakit/salt) | VPNKit, with SSH through a Unix socket; DataKit mounted over 9P as the share for the states | No | <http://localhost:8080>, through an SSH tunnel |

Each folder has its own Makefile and README. Run `make` from inside it. [`vpnkit/`](vpnkit) and
[`datakit/`](datakit) have a short README of their own about those pieces.

## Who does what

| Part | Job |
| --- | --- |
| `Makefile` | Compiles, and in the tutorials also builds and runs the VM |
| `mise.toml` | Installs tools, downloads (`git clone`, `curl`) and sets up opam |
| `doctor` | Checks the setup and prints the commands that fix it; changes nothing |

The Makefiles run the mise tasks themselves when something is missing, so mise is required.
`compile/` and each tutorial have all three.

## Configuring

The Ansible tutorials share one set of roles, in
[`provision/ansible/roles`](provision/ansible/roles). Each tutorial's `playbook.yaml` says which
roles its VM gets, and its `ansible.cfg` where to find them.

| Role | Does | Used by |
| --- | --- | --- |
| `common_base` | Refreshes apt's package lists when they're over a day old | All four |
| `datakit_mount` | Mounts DataKit's database at `/mnt/db` | `datakit` |
| `hello_web` | Installs nginx and the web page, and checks the nginx config on every run | All four |

The Salt tutorials share three formulas, in
[`provision/salt/formulas`](provision/salt/formulas), which follow Salt 3006's
[conventions for formulas](https://docs.saltproject.io/en/3006/topics/development/conventions/formulas.html).
Each tutorial's `salt/top.sls` says which formulas its VM gets, and its
`salt/pillar/hello_web.sls` sets the web page's title and note under `hello_web:lookup`.
`make sync`, or `make publish` in `datakit`, puts the tutorial's `salt/` and the formulas side
by side for the guest.

| Formula | Does | Used by |
| --- | --- | --- |
| `common_base` | Refreshes apt's package lists when they're over a day old | All four |
| `datakit_mount` | Mounts DataKit's database at `/mnt/db` | `datakit` |
| `hello_web` | Installs nginx and the web page, and checks the nginx config on every run. Its defaults are in `defaults.yaml` and `osfamilymap.yaml`, which `map.jinja` merges with the pillar | All four |

## Compiling

HyperKit, VPNKit and DataKit aren't in Homebrew, so [`compile/`](compile) builds them from a
pinned commit. It also downloads gvproxy, which is published as a binary. The tutorials run it for
you, so keep `compile/` and `provision/` with them if you copy one elsewhere.

| Target | Compiles | Used by |
| --- | --- | --- |
| `hyperkit` | HyperKit | `base`, `vpnkit`, `gvproxy`, `datakit` |
| `vpnkit` | VPNKit, with `opam` | `vpnkit`, `datakit` |
| `datakit` | DataKit, with `opam` and an older OCaml compiler | `datakit` |
| `gvproxy` | Nothing: downloads the release and checks it | `gvproxy` |

You can also run it on its own. `make` puts all four in `compile/build/`, and `OUT_DIR`
picks another folder:

```bash
make -C compile hyperkit OUT_DIR="$HOME/hyperkit-build"
```

The tutorials compile into their own `build/` folder, so `make purge` in one doesn't affect
the others. Shared doctor checks are in [`compile/lib/doctor.sh`](compile/lib/doctor.sh).

In each tutorial, `make compile` builds the programs it needs, and `make image` downloads Ubuntu
and prepares the VM's disk. Neither starts the VM, and `make up` does both for you.
