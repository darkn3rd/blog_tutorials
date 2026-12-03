# HyperKit on Intel Macs

These tutorials run an Ubuntu virtual machine with
[HyperKit](https://github.com/moby/hyperkit) and configure it with Ansible. They differ in
how the VM gets its network.

| Folder | Network | Needs `sudo` | Web page |
| --- | --- | --- | --- |
| [`base/ansible`](base/ansible) | macOS's vmnet framework | Yes | The VM's own address, from `make url` |
| [`vpnkit/ansible`](vpnkit/ansible) | vpnkit, with SSH through a Unix socket | No | <http://localhost:8080>, through an SSH tunnel |

Each folder has its own Makefile and README. Run `make` from inside it.

## Who does what

| Part | Job |
| --- | --- |
| `Makefile` | Compiles, and in the tutorials also builds and runs the VM |
| `mise.toml` | Installs tools, downloads (`git clone`, `curl`) and sets up opam |
| `doctor` | Checks the setup and prints the commands that fix it; changes nothing |

The Makefiles run the mise tasks themselves when something is missing, so mise is required.
Each of `compile/`, `base/ansible` and `vpnkit/ansible` has all three.

## Compiling

HyperKit and vpnkit aren't in Homebrew, so [`compile/`](compile) builds them from a pinned
commit. The tutorials run it for you, so keep `compile/` with them if you copy one elsewhere.

| Target | Compiles | Used by |
| --- | --- | --- |
| `hyperkit` | HyperKit | `base`, `vpnkit` |
| `vpnkit` | vpnkit, with `opam` | `vpnkit` |

You can also run it on its own. `make` compiles both into `compile/build/`, and `OUT_DIR`
picks another folder:

```bash
make -C compile hyperkit OUT_DIR="$HOME/hyperkit-build"
```

The tutorials compile into their own `build/` folder, so `make purge` in one doesn't affect
the other. Shared doctor checks are in [`compile/lib/doctor.sh`](compile/lib/doctor.sh).

In each tutorial, `make compile` builds the programs it needs, and `make image` downloads Ubuntu
and prepares the VM's disk. Neither starts the VM, and `make up` does both for you.
