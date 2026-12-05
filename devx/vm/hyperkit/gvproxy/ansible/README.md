# HyperKit, gvproxy and Ansible on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and configures
it with Ansible. Nothing runs as root.

HyperKit's usual network card uses macOS's vmnet framework, which needs `sudo`. HyperKit also
has a `virtio-vpnkit` card, which sends the guest's Ethernet frames over a Unix socket.
[gvproxy](https://github.com/containers/gvisor-tap-vsock) listens on that socket and runs as
you. It gives the guest DHCP, DNS and internet access, and forwards ports on `localhost` to
the guest.

A Makefile drives every step: building HyperKit, downloading gvproxy and the image, creating
the disk, building the cloud-init seed, starting and stopping both. The playbook applies two
roles, which set up a small web server so there is something to see once the VM is configured.

HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before you
rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run on
  Apple Silicon. It was tested on macOS 26.7.3 with an Intel Core i5-1038NG7.
- **The Command Line Tools**, for `git`, `make` and the compiler:
  `xcode-select --install`. Full Xcode isn't needed.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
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
| `Makefile` | Builds, creates the disk and seed, starts and stops HyperKit and gvproxy |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `playbook.yaml` | The Ansible playbook: which roles the VM gets, `common` then `hello_web` |
| `roles/common/` | What every host gets first: apt's package lists, refreshed before any package is installed |
| `roles/hello_web/` | nginx: its tasks, handler, default `docroot`, the web page and a template for the web server config |
| `inventory.yaml` | Tells Ansible how to reach the VM, on a `localhost` port, in the `web` group |
| `ansible.cfg` | Ansible settings |
| `mise.toml` | `deps`, `versions` and the Ubuntu downloads, plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Builds HyperKit and downloads gvproxy. Keep it with this folder if you copy it elsewhere |

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| A network card | HyperKit's `virtio-vpnkit` card connects to gvproxy through `.vm/net.sock` |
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
| `make compile` | `mise run compile` | Compile HyperKit and download gvproxy |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed |
| `make up` | `mise run up` | Create or start the VM and wait for it, without the playbook |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then run the playbook |
| `make provision` | `mise run provision` | `ansible-playbook playbook.yaml` |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether gvproxy is running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it is still running after 60s, then stop gvproxy |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop both and delete `.vm/`, keeping the downloads and the build |
| `make purge` | `mise run purge` | Delete the downloads and the build |

The first `make up` builds HyperKit, which takes under a minute, downloads gvproxy, about 27 MB,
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

Edit the web page, in `roles/hello_web/files/index.html`, or anything else in `roles/`. On a VM
that has been provisioned, you can first see what would change, without changing it:

```bash
ansible-playbook playbook.yaml --check --diff
```

Then apply it:

```bash
make provision
```

Ansible copies the new page into the VM. Because the file changed, the task notifies the
`Reload nginx` handler, which reloads the web server. Run `make provision` again without
changes and Ansible reports `changed=0`, and the handler doesn't run. When apt's package lists
are over a day old, refreshing them counts as one change.

Ansible also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back. To roll back, restore the old version of the file and run
`make provision` again.

The page is served from `hello_web_docroot`, `/var/www/example` by default, which also sets
nginx's `root`. Override it in the playbook, the inventory or on the command line:

```bash
ansible-playbook playbook.yaml -e hello_web_docroot=/var/www/other
```

The old folder stays in place.

## Things to know

- **Nothing runs as root.** HyperKit needs the `com.apple.security.hypervisor` entitlement to use
  the Hypervisor framework, and its own build signs it with that. Only the vmnet network
  card needed root, and this project doesn't use it.
- **The guest can reach services on your Mac's `localhost`.** gvproxy maps `192.168.127.254`
  in the guest to `127.0.0.1` on your Mac. Don't run a guest you don't trust beside services
  that only rely on being on `localhost`.
- **If gvproxy stops while the VM runs, the VM is lost until you restart it.** The card presses
  the guest's power button and the guest shuts down, but HyperKit stays running. Run
  `make reload`.
- **A reboot inside the guest stops HyperKit.** Run `make up` again.
- **The card's UUID is not arbitrary.** gvproxy maps the UUID in `NIC_UUID` to the MAC address
  that has the DHCP lease for `192.168.127.2`, where it forwards SSH. With another UUID,
  gvproxy's source shows the guest would get a random MAC address, so SSH wouldn't reach it.
  That wasn't tried.
- **gvproxy is stopped with `SIGKILL`.** In testing it didn't exit on `SIGTERM` while listening
  for this kind of card. It keeps no state.
- **Socket paths are limited to 103 characters** by macOS, and gvproxy needs absolute ones. If
  this folder's path is too long, `make up` says so.
- **There's no shared folder.** HyperKit's `virtio-9p` device needs a separate 9P server.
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

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04, HyperKit at the pinned commit,
gvproxy v0.9.1, Ansible core 2.21, `qemu-img` 11.0.1, as a normal user:

- Building HyperKit and downloading and checking gvproxy
- `make up PROVISION=true` on a new VM, 60 seconds with everything built and downloaded, then
  `make verify` returning `200 OK`, and a second `make provision` reporting `changed=0`
- `make halt` (3 seconds), `make up` from stopped (15 seconds), `make reload` (19 seconds) and
  `make destroy`, which left no process behind
- A busy web port, which stops `make up` with a message
- Killing gvproxy under a running VM: the guest shut down and HyperKit stayed until
  `make destroy` killed it
- A reboot inside the guest, which stopped HyperKit, and `make up` afterwards
- `make doctor` and `mise run versions`
- Starting with no `images/` or `build/`, on Ubuntu 26.04.1: `mise run doctor`; `make up`,
  which downloaded everything and compiled HyperKit in 2 and a half minutes; `make status`,
  `make provision` and `make verify`, which returned `200 OK`; an interactive `make ssh`, typed
  by a script, where `systemctl status nginx.service` showed it active; `make halt` (3
  seconds), which left no process and freed port 8080; `make destroy`; and `make purge`, which
  removed `images/` and `build/`
- A file written in the guest surviving `make halt`, `make purge` and `make up`, which
  downloaded the image again

Not tested: booting an existing disk with a newer kernel than it was made with;
`mise run deps`; changing `HTTP_PORT`, `SSH_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE`; a run
longer than a few minutes; any VPN software on the Mac; and any Mac other than the one above.
