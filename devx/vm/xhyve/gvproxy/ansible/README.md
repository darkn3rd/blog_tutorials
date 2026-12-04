# xhyve, gvproxy and Ansible on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[xhyve](https://github.com/machyve/xhyve), a small hypervisor for Intel Macs, and configures it
with Ansible. Nothing runs as root.

xhyve's own network cards need root (macOS's vmnet framework) or a kernel extension (tap). So
this project builds xhyve with one more card, and uses
[gvproxy](https://github.com/containers/gvisor-tap-vsock) for the network:

- The card is `virtio-vpnkit` from [HyperKit](https://github.com/moby/hyperkit), which started
  as a fork of xhyve. It sends the guest's Ethernet frames over a Unix socket.
- gvproxy listens on that socket and runs as you. It gives the guest DHCP, DNS and internet
  access, and forwards ports on `localhost` to the guest.

A Makefile drives every step: building xhyve, downloading gvproxy and the image, creating the
disk, building the cloud-init seed, starting and stopping both. The playbook sets up a small
web server so there is something to see once the VM is configured.

This is a patched xhyve, and xhyve's last commit was in October 2021. Read
[Things to know](#things-to-know) before you rely on it.

## Requirements

- **An Intel Mac.** xhyve runs x86-64 guests on the Hypervisor framework, so it doesn't run on
  Apple Silicon. It was tested on macOS 26.7.3 with an Intel Core i5-1038NG7.
- **The Command Line Tools**, for `git`, `make`, the compiler and `codesign`:
  `xcode-select --install`. Full Xcode isn't needed.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format xhyve reads
- [Ansible](https://docs.ansible.com/)
- [mise](https://mise.jdx.dev/), which the Makefiles use to download things

Install mise with Homebrew, then let it install whichever of the others are missing:

```bash
brew install mise
mise run deps
```

Then check the Mac. The doctor changes nothing, and prints the commands that fix what's wrong:

```bash
make doctor
```

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds, creates the disk and seed, starts and stops xhyve and gvproxy |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `playbook.yaml` | The Ansible playbook that configures the VM |
| `inventory.yaml` | Tells Ansible how to reach the VM, on a `localhost` port, in the `web` group |
| `ansible.cfg` | Ansible settings |
| `site/` | The web page and web server config that the playbook copies into the VM |
| `mise.toml` | `deps`, `versions` and the Ubuntu downloads, plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Builds xhyve, with `vpnkit.patch` adding the network card, and downloads gvproxy. Keep it with this folder if you copy it elsewhere |

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| A network card | xhyve's `virtio-vpnkit` card connects to gvproxy through `.vm/net.sock` |
| An address | gvproxy's DHCP server gives it `192.168.127.2` |
| Internet access, for `apt` | gvproxy makes the guest's connections for it, as your user |
| SSH from your Mac | gvproxy forwards `localhost:2222` to port 22 in the guest |
| The web page on `localhost` | The Makefile asks gvproxy, through `.vm/api.sock`, to forward `localhost:8080` to port 80 |

The guest has no address on your network, so nothing else on your network can reach it.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile xhyve and download gvproxy |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed |
| `make up` | `mise run up` | Create or start the VM and wait for it, without the playbook |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then run the playbook |
| `make provision` | `mise run provision` | `ansible-playbook playbook.yaml` |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether gvproxy is running |
| `make halt` | `mise run halt` | Shut the guest down, stopping xhyve if it is still running after 60s, then stop gvproxy |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop both and delete `.vm/`, keeping the downloads and the build |
| `make purge` | `mise run purge` | Delete the downloads and the build |

The first `make up` builds xhyve, which takes under a minute, downloads gvproxy, about 27 MB,
and the Ubuntu cloud image, about 820 MB, plus its kernel and initrd, about 90 MB. It never
asks for a password.

Create the VM and configure it:

```bash
make up PROVISION=true
```

Then open <http://localhost:8080>, or check it from the terminal:

```bash
make verify
```

`HTTP_PORT` (default 8080), `SSH_PORT` (default 2222), `CPUS`, `MEMORY` and `DISK_SIZE` can be
overridden, for example `make up HTTP_PORT=8081`. If you change a port, pass the same value to
every later `make` command. Only the defaults were tested.

## Changing the configuration

Edit `site/index.html`, then run:

```bash
make provision
```

Ansible copies the new page into the VM and reloads the web server. Run `make provision` again
without changes and Ansible reports `changed=0`.

## Things to know

- **Nothing runs as root.** xhyve needs the `com.apple.security.hypervisor` entitlement to use
  the Hypervisor framework, and the build signs it with that, ad hoc. Only the vmnet network
  card needed root, and this project doesn't use it.
- **The patch is small.** [`../../compile/vpnkit.patch`](../../compile/vpnkit.patch) adds the
  card's source file to xhyve's build. The file itself is downloaded from a pinned HyperKit
  commit, checked, and changed in three places: two unused includes are dropped, the power
  button is pressed with `SIGTERM` (xhyve has no function for it), and `SIGPIPE` is ignored.
  Neither project supports this combination.
- **The guest can reach services on your Mac's `localhost`.** gvproxy maps `192.168.127.254`
  in the guest to `127.0.0.1` on your Mac. Don't run a guest you don't trust beside services
  that only rely on being on `localhost`.
- **If gvproxy stops while the VM runs, the VM is lost until you restart it.** The card presses
  the guest's power button and the guest shuts down, but xhyve stays running. Run
  `make reload`.
- **A reboot inside the guest stops xhyve.** Run `make up` again.
- **xhyve is pinned to an older commit on purpose.** Its newest commit, from October 2021,
  froze the guest in testing. The commit before it didn't.
- **The card's UUID is not arbitrary.** gvproxy maps the UUID in `NIC_UUID` to the MAC address
  that has the DHCP lease for `192.168.127.2`, where it forwards SSH. With another UUID,
  gvproxy's source shows the guest would get a random MAC address, so SSH wouldn't reach it.
  That wasn't tried.
- **gvproxy is stopped with `SIGKILL`.** In testing it didn't exit on `SIGTERM` while listening
  for this kind of card. It keeps no state.
- **Socket paths are limited to 103 characters** by macOS, and gvproxy needs absolute ones. If
  this folder's path is too long, `make up` says so.
- **There's no shared folder.** xhyve has no 9p or virtio-fs device.
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key.** It only opens this VM.

## Cleaning up

```bash
make destroy
make purge
```

## Troubleshooting

### SSH doesn't come up

Look at the guest's console and gvproxy's log:

```bash
tail -50 .vm/console.log
```

```bash
tail -50 .vm/gvproxy.log
```

If the console stops partway through the boot and `make status` still says `running`, the guest
has frozen. Run `make destroy up`.

### `Could not forward port 8080`, or `gvproxy did not start`

Something else is using the web or SSH port. Check which process, then stop it or choose
another port:

```bash
lsof -nP -iTCP:8080 -iTCP:2222 -sTCP:LISTEN
```

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04, xhyve and HyperKit at the pinned
commits, gvproxy v0.9.1, Ansible core 2.21, `qemu-img` 11.0.1, as a normal user:

- Cloning, patching, building and signing xhyve, and downloading and checking gvproxy
- `make up PROVISION=true` on a new VM, 64 seconds with everything built and downloaded, then
  `make verify` returning `200 OK`, the disk grown to 19 GB, and a second `make provision`
  reporting `changed=0`
- The page still served after 3 minutes idle
- 1 GiB copied into the guest and back over SSH, with matching checksums, in 15 and 17 seconds,
  on an earlier build of the patch without the `SIGPIPE` line
- `make halt` (3 seconds), `make up` from stopped (15 seconds), `make reload` (18 seconds) and
  `make destroy`, which left no process behind
- A busy web port, which stops `make up` with a message
- Killing gvproxy under a running VM: the guest shut down, xhyve stayed, and `make reload`
  recovered it in 87 seconds, using the fallback that kills xhyve
- `make doctor` and `mise run versions`
- Starting with no `images/` or `build/`, on Ubuntu 26.04.1: `mise run doctor`; `make up`,
  which downloaded everything and compiled xhyve in 2 and a half minutes; `make status`,
  `make provision` and `make verify`, which returned `200 OK`; an interactive `make ssh`, typed
  by a script, where `systemctl status nginx.service` showed it active; `make halt` (3
  seconds), which left no process and freed port 8080; `make destroy`; and `make purge`, which
  removed `images/` and `build/`
- A newer image no longer overwriting an existing disk, with a small stand-in image only

Not tested: booting an existing disk with a newer kernel than it was made with;
`mise run deps`; changing `HTTP_PORT`, `SSH_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE`; a run
longer than a few minutes; any VPN software on the Mac; and any Mac other than the one above.
