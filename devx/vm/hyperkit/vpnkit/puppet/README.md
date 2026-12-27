# HyperKit, VPNKit and Puppet on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with Puppet, using [OpenVox](https://voxpupuli.org/openvox/), the community
build of Puppet. Nothing on your Mac runs as root. HyperKit's usual network card uses macOS's
vmnet framework, which needs `sudo`. This project uses two other pieces instead:

- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages. It runs as you, and translates the guest's traffic into
  ordinary socket calls.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so `ssh` and `rsync` can get in.

Puppet runs inside the guest with `puppet apply`: there is no Puppet server, and your Mac
needs no Puppet. `make bootstrap` installs the OpenVox agent in the guest, `rsync` copies the
manifests and modules there, and `puppet apply` applies them.

HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before you
rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [opam](https://opam.ocaml.org/) and `pkg-config`, to build VPNKit, which is written in OCaml
- [mise](https://mise.jdx.dev/), which the Makefiles use to download and set things up

`ssh` and `rsync` come with macOS.

Install mise with Homebrew, then let it install whichever of the others are missing:

```bash
brew install mise
mise run deps
```

Then check the Mac. The doctor changes nothing, and prints the commands that fix what's wrong:

```bash
make doctor
```

Neither HyperKit nor VPNKit is in Homebrew, and VPNKit doesn't publish binaries. The first
time you run `make up`, the Makefile runs
[`../../compile/Makefile`](../../compile/Makefile), which fetches both sources with mise and
builds them into `build/`. Setting up VPNKit installs an OCaml compiler and libraries there, not
into your home folder.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds HyperKit and VPNKit, creates the disk and seed, starts and stops everything, installs OpenVox and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `manifests/site.pp` | What the VM gets: the `common_base` and `hello_web` classes, and the web page's title and note |
| `scripts/install-openvox.sh` | Installs the OpenVox agent in the guest; `make bootstrap` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds HyperKit and VPNKit and its `mise.toml` fetches and sets up |
| `../../provision/puppet/modules/common_base/` | Refreshes apt's package lists, before any package is installed |
| `../../provision/puppet/modules/hello_web/` | nginx: its class, its parameters' defaults in `data/`, and templates for the web page and the web server config |

The last rows are outside this folder: `make sync` needs the modules, and the builds need
`compile/`. If you copy this tutorial elsewhere, keep `compile/` and `provision/` with it, two
folders up, as they are here.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` and OpenVox | The guest's network card connects to VPNKit through `.vm/ethernet.sock`. |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The manifests and modules | `rsync`, over that SSH connection, into `/home/ubuntu/puppet` |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

The guest has no address on your network, so nothing else on your network can reach it.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit and VPNKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build HyperKit and VPNKit, create or start the VM and wait for it, without Puppet |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make bootstrap` | `mise run bootstrap` | Install the OpenVox agent in the guest, if it isn't there |
| `make sync` | `mise run sync` | `rsync` `manifests/` and `modules/` into the guest |
| `make provision` | `mise run provision` | `make bootstrap sync`, then `puppet apply` in the guest |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether VPNKit and the port forward are running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s, then stop VPNKit and the port forward |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop everything and delete `.vm/`, keeping the downloaded files and the builds |
| `make purge` | `mise run purge` | Delete the downloaded files and the builds |

The first `make up` builds HyperKit, which takes about a minute, and VPNKit, which takes about
9 minutes and leaves about 1.2 GB in `build/`. It also downloads the Ubuntu cloud image, about
820 MB, plus its kernel and initrd, about 90 MB, into `images/`. It never asks for a password.

Create the VM and configure it:

```bash
make up PROVISION=true
```

Then open <http://localhost:8080>, or check it from the terminal:

```bash
make verify
```

`HTTP_PORT` (default 8080), `CPUS`, `MEMORY` and `DISK_SIZE` can be overridden, for example
`make up HTTP_PORT=8081`. They apply when the VM is created or started, so run `make destroy`
first to change the CPUs, memory or disk of an existing VM. If you change the port, pass the
same value to every later `make` command.

## What the Makefile does

| Job | How |
| --- | --- |
| Get HyperKit | `compile/mise.toml` clones it at a pinned commit, and `compile/Makefile` builds it with `make`, which also signs it |
| Get VPNKit | `compile/mise.toml` clones it and sets up `opam` in `build/`, and `compile/Makefile` builds it with `dune` |
| Get the image, kernel and initrd | `mise run download`: `curl`, then check them against Ubuntu's `SHA256SUMS` |
| Create the disk | `qemu-img` converts the image to raw and grows it to 20 GiB |
| Set up the guest user | A generated SSH key and a cloud-init seed ISO made with `hdiutil` |
| Start the network | `vpnkit --ethernet .vm/ethernet.sock`, in the background |
| Boot | `hyperkit`, with the kernel and initrd, a virtio disk, the VPNKit network card, the vsock device and the seed ISO |
| Know when it's ready | Poll SSH through the vsock socket, then `cloud-init status --wait` |
| Reach the web page | An `ssh -L` tunnel from `localhost:8080` to the guest's port 80 |
| Install OpenVox | In the guest: `curl` the pinned package, check its SHA-256, `apt-get install` it, then disable its agent service |
| Configure | `rsync`, then `sudo puppet apply` in the guest |
| Track the VM state | PID files for HyperKit, VPNKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running |

## Changing the configuration

Edit the web page's template,
`../../provision/puppet/modules/hello_web/templates/index.html.epp`, or its title and note in
`manifests/site.pp`, then run:

```bash
make provision
```

`rsync` copies the change into the guest, and Puppet writes the new page and lists what it
changed. Because the file changed, it notifies `Service['nginx']`, which reloads the web
server. Run `make provision` again without changes and Puppet lists no changes, only that it
applied the catalog. When apt's package lists are over a day old, it also lists refreshing
them.

The page is served from the class's `docroot` parameter, `/var/www/example` by default, which
also sets nginx's `root`. To use another folder, add this line inside the
`class { 'hello_web': ... }` block that is already in `manifests/site.pp`:

```puppet
docroot => '/var/www/other',
```

Puppet doesn't create the parent folders, and leaves the old folder in place.

The version of OpenVox is set by `OPENVOX_VERSION`, `OPENVOX_URL` and `OPENVOX_SHA256` in the
Makefile. Change all three together; the URL also names the major version, as `openvox9`.

## Things to know

- **`puppet apply` succeeds even when a resource fails,** unless you pass
  `--detailed-exitcodes`. The Makefile passes it, and treats 0 (no change) and 2 (changed) as
  success, so a failed resource fails `make provision`.
- **The agent daemon is disabled.** The package enables `puppet.service` to start on boot,
  where it looks for a Puppet server. `make bootstrap` turns it off.
- **The commands are `puppet`,** installed in `/opt/puppetlabs/bin`, which isn't on `sudo`'s
  path.
- **Nothing on your Mac runs as root.** HyperKit needs the `com.apple.security.hypervisor`
  entitlement to use the Hypervisor framework, and its own build signs it with that. Inside the
  guest, Puppet does run as root, with `sudo`.
- **`make sync` removes files in the guest's `manifests/` and `modules/` that you've removed
  from `manifests/` or `../../provision/puppet/modules/`.** Don't keep your own files there.
- **apt's package lists are refreshed at most once a day.** No Forge modules are used:
  `common_base` runs `apt-get update` with an `exec` when apt's last successful update is over a
  day old, before any package. A package source you add yourself isn't fetched until then. If
  the repositories can't be reached, `apt-get update` still succeeds, and the next run tries
  again.
- **VPNKit can't forward a host port to the guest by itself,** so the web page reaches your Mac
  through an `ssh -L` tunnel.
- **SSH over vsock relies on Ubuntu's systemd,** which listens on a vsock port on its own.
  Another distribution may not.
- **OpenVox's package is for Ubuntu 26.04 on x86-64.** Another release or distribution needs
  another `OPENVOX_URL`.
- **`hello_web` keeps what differs between Linux distributions in its module data.**
  `data/common.yaml` holds its parameters' defaults: the package, the service, where the nginx
  config goes, its link (`''` for none) and the stock sites to remove. `data/os/Debian.yaml`,
  which Facter's `os.family` picks for Ubuntu, changes them, as the module's `hiera.yaml`
  says. A parameter given in the `class { 'hello_web': ... }` block in `manifests/site.pp`
  overrides both, a list included. Only Ubuntu has been run, and `common_base` uses apt.
- **The build turns off opam's sandbox** with `--disable-sandboxing`, and HyperKit's warnings
  with `CFLAGS_WARN=-w`.
- **The sockets use relative paths** because a Unix socket path can't be much longer than
  100 characters. Run `make` from this folder.
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key.**

## Cleaning up

```bash
make destroy
```

```bash
make purge
```

`make destroy` deletes the VM. `make purge` also deletes the downloaded files and both builds,
so the next `make up` fetches and builds them again.

## Troubleshooting

### SSH doesn't come up

Look at the guest's console:

```bash
tail -50 .vm/console.log
```

If it stops partway through the boot and `make status` still says `running`, the guest has
frozen. Run `make destroy up`.

### The guest has no internet access

Check that VPNKit is running with `make status`, and read its log:

```bash
tail -50 .vm/vpnkit.log
```

### `puppet apply` fails

The lines starting with `Error:` in the output of `make provision` name the resource or the
file and line. To see more, run it in the guest:

```bash
make ssh
```

and in the guest:

```bash
sudo /opt/puppetlabs/bin/puppet apply --modulepath=puppet/modules --debug puppet/manifests/site.pp
```

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit and VPNKit at the pinned
commits, OpenVox agent 9.5.0, `qemu-img` 11.0.1, as a normal user. The two programs and the
Ubuntu files were copied from an earlier build on the same Mac, so this project's own compile
and download weren't run:

- `make doctor`, `mise run doctor` and `make up` on a new VM
- `make bootstrap` (11 seconds), and a second time, which found OpenVox installed
- `make provision` (25 seconds), which refreshed apt's lists and installed nginx,
  `make verify` returning `200 OK`, and a second `make provision`, which changed nothing
- Puppet's relationship graph showing `apt-get update` ordered before the nginx package
- `make provision` with apt's last update made to look two days old, which refreshed the
  lists, and once more, which didn't
- Editing the page and the config template, which `make provision` applied and reloaded nginx
  for
- Another `docroot`, applied from a copy of the manifests in the guest: nginx's `root` and the
  page followed it
- Removing a file from the module, which `make sync` also removed from the guest, with `rsync`
  3.5.2
- A failing resource and a manifest that didn't compile, each of which made `make provision`
  fail
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make halt`, `make up` from a stopped VM, `make reload`, which left the agent service
  disabled, and `make destroy`
- `make doctor` with the VM running

Not tested: the `nginx -t` check in `hello_web`, added after these runs; compiling and
downloading from this folder; `make purge`; `mise run deps` and `mise run setup`; the `halt`
fallback that kills HyperKit; `HTTP_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE` overrides; another
`OPENVOX_VERSION`; a run longer than a few minutes; any VPN software on the Mac; and any Mac
other than the one above. The timings are from single runs.
