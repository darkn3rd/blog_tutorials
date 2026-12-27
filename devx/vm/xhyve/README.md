# xhyve on Intel Macs

These tutorials run an Ubuntu virtual machine with [xhyve](https://github.com/machyve/xhyve)
and configure it with Ansible. They differ in how the VM gets its network.

| Folder | xhyve | Network | Needs `sudo` | Web page |
| --- | --- | --- | --- | --- |
| [`base/ansible`](base/ansible) | As published | macOS's vmnet framework | Yes | The VM's own address, from `make url` |
| [`gvproxy/ansible`](gvproxy/ansible) | Patched with HyperKit's `virtio-vpnkit` card | gvproxy, which forwards `localhost` ports | No | <http://localhost:8080> |

Each folder has its own Makefile and README. Run `make` from inside it.

## Why `sudo`, and how to avoid it

Running the virtual CPUs doesn't need root: macOS lets a program use the Hypervisor framework
when it's signed with the `com.apple.security.hypervisor` entitlement, which an ad-hoc
signature can carry. The network does. vmnet needs root or an entitlement that Apple has to
grant, and xhyve's only other card, tap, needs a kernel extension. Avoiding `sudo` therefore
means a network card that talks to an ordinary program, and xhyve as published has none.

## Who does what

| Part | Job |
| --- | --- |
| `Makefile` | Compiles, and in the tutorials also builds and runs the VM |
| `mise.toml` | Installs tools and downloads (`git clone`, `curl`) |
| `doctor` | Checks the setup and prints the commands that fix it; changes nothing |

The Makefiles run the mise tasks themselves when something is missing, so mise is required.

## Compiling

xhyve isn't in Homebrew, so [`compile/`](compile) builds it from a pinned commit and signs it.
The tutorials run it for you, so keep `compile/` with them if you copy one elsewhere.

| Target | Result | Used by |
| --- | --- | --- |
| `xhyve` | xhyve as published | `base` |
| `xhyve-vpnkit` | xhyve with [`compile/vpnkit.patch`](compile/vpnkit.patch) | `gvproxy` |
| `gvproxy` | gvproxy, downloaded and checked | `gvproxy` |

`make` puts all three in `compile/build/`, and `OUT_DIR` picks another folder:

```bash
make -C compile xhyve-vpnkit OUT_DIR="$HOME/xhyve-build"
```

The tutorials compile into their own `build/` folder, so `make purge` in one doesn't affect
the other.
