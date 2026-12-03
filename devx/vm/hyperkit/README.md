# HyperKit on Intel Macs

These tutorials run an Ubuntu virtual machine with
[HyperKit](https://github.com/moby/hyperkit) and configure it with Ansible. They differ in
how the VM gets its network.

| Folder | Network | Needs `sudo` | Web page |
| --- | --- | --- | --- |
| [`base/ansible`](base/ansible) | macOS's vmnet framework | Yes | The VM's own address, from `make url` |
| [`vpnkit/ansible`](vpnkit/ansible) | vpnkit, with SSH through a Unix socket | No | <http://localhost:8080>, through an SSH tunnel |

Each folder has its own Makefile and README. Run `make` from inside it.

## Compile scripts

HyperKit and vpnkit aren't in Homebrew, so [`compile/`](compile) has scripts that compile them
from a pinned commit. The Makefiles run them for you, so keep `compile/` with the tutorials if
you copy one elsewhere.

| Script | Compiles | Used by |
| --- | --- | --- |
| [`compile/hyperkit.sh`](compile/hyperkit.sh) | HyperKit | `base`, `vpnkit` |
| [`compile/vpnkit.sh`](compile/vpnkit.sh) | vpnkit, with `opam` | `vpnkit` |

Each script takes the folder to compile into, and can be run on its own:

```bash
compile/hyperkit.sh ~/hyperkit-build
```

The program lands in that folder, next to its source. The tutorials compile into their own
`build/` folder, so `make purge` in one doesn't affect the other.

In each tutorial, `make compile` runs the scripts it needs, and `make image` downloads Ubuntu
and prepares the VM's disk. Neither starts the VM, and `make up` does both for you.
