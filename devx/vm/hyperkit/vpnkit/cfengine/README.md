# HyperKit, VPNKit and CFEngine on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with [CFEngine](https://cfengine.com/) Community. Nothing on your Mac runs as root.
HyperKit's usual network card uses macOS's vmnet
framework, which needs `sudo`. This project uses two other pieces instead:

- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages. It runs as you, and translates the guest's traffic into
  ordinary socket calls.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so `ssh` and `rsync` can get in.

CFEngine's agent, `cf-agent`, runs inside the guest, without a policy server, and your Mac needs
no CFEngine. `make bootstrap` installs CFEngine in the guest, `rsync` copies the policy there,
and `cf-agent` applies it.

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
| `Makefile` | Builds HyperKit and VPNKit, creates the disk and seed, starts and stops everything, installs CFEngine and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `cfengine/promises.cf` | What the VM gets: the `common_base` and `hello_web` bundles, in that order, and the page's title |
| `../../provision/cfengine/bundles/common_base/` | Refreshes apt's package lists, before any package is installed |
| `../../provision/cfengine/bundles/hello_web/` | nginx: its bundle, and templates for the web page and the web server config |
| `scripts/install-cfengine.sh` | Installs CFEngine in the guest; `make bootstrap` runs it there |
| `scripts/apply.sh` | Checks the policy, copies it into place and runs `cf-agent`; `make provision` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds HyperKit and VPNKit and its `mise.toml` fetches and sets up |

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` and CFEngine | The guest's network card connects to VPNKit through `.vm/ethernet.sock`. |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The policy | `rsync`, over that SSH connection, into `/home/ubuntu/cfengine` |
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
| `make up` | `mise run up` | Build HyperKit and VPNKit, create or start the VM and wait for it, without CFEngine |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make bootstrap` | `mise run bootstrap` | Install CFEngine in the guest, if it isn't there |
| `make sync` | `mise run sync` | `rsync` `cfengine/` into the guest |
| `make provision` | `mise run provision` | `make bootstrap sync`, then copy the policy into place and run `cf-agent` in the guest |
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
| Install CFEngine | In the guest: `curl` the pinned `cfengine-community` package, check its SHA-256, `apt-get install` it, set up the apt package module and disable the `cfengine3` service |
| Configure | `rsync` to the guest; there, check the policy with `cf-promises`, copy it to `/var/cfengine/inputs`, then `cf-agent` |
| Track the VM state | PID files for HyperKit, VPNKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running |

## Changing the configuration

Change the page's title in `cfengine/promises.cf`, the second argument to `hello_web`, or the
page itself in `../../provision/cfengine/bundles/hello_web/templates/index.html.mustache`, then run:

```bash
make provision
```

`rsync` copies the change into the guest, and CFEngine writes the new page. A change to the web
server config also reloads nginx, once `nginx -t` accepts it.
`cf-agent` lists only what it changes, as `info:` lines, and what went wrong, as `error:`
lines. Run it again without changes and it lists nothing. When apt's package lists are over a day
old, it lists refreshing them.

To see what CFEngine would change before it does, copy the policy, then log in:

```bash
make sync
```

```bash
make ssh
```

and in the guest:

```bash
sudo rsync -r --checksum --delete --chmod=go-w cfengine/ /var/cfengine/inputs/
```

```bash
sudo /var/cfengine/bin/cf-agent -K --dry-run -f /var/cfengine/inputs/promises.cf
```

It lists what it would change, as `warning:` lines, and changes nothing but the copy of the
policy.

CFEngine also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back. To roll back, restore the old version of the file and run
`make provision` again.

The page is served from the folder given to `hello_web` in `cfengine/promises.cf`,
`/var/www/example`, which also sets nginx's `root`. To use another, change it there. The old
folder stays in place.

The version of CFEngine is set by `CFENGINE_VERSION`, `CFENGINE_URL` and `CFENGINE_SHA256` in the
Makefile. Change them together; the URL also names the Ubuntu release. 3.27.3 is on CFEngine's
3.27 long-term support line; see [supported versions](https://cfengine.com/supported-versions/).

## Things to know

- **The policy runs from `/var/cfengine/inputs`,** CFEngine's usual place for it.
  `scripts/apply.sh` copies it there before each run. `cf-agent` refuses policy files that their
  group can write to.
- **`cf-agent` exits 0 when a promise fails.** `scripts/apply.sh` fails `make provision` if the
  run prints an `error:` line. It also checks the policy with `cf-promises` first: given a
  broken policy, `cf-agent` runs its built-in failsafe policy, which looks for a policy server.
  The check runs on a copy, so a broken policy never replaces the last good one in
  `/var/cfengine/inputs`.
- **nginx's config is checked on every run.** `hello_web` runs `nginx -t` after writing the
  config, and reloads nginx only when it passes. When it doesn't, it runs it again as a command,
  which fails the run with nginx's reason. nginx keeps serving with its old config, and a
  broken config fails every `make provision` until it's fixed, not only the first one.
- **Nothing runs on a schedule.** There's no policy server, and `make bootstrap` disables the
  `cfengine3` service, which the package enables. `cf-agent` runs when `make provision` does.
- **`make bootstrap` also sets up what `packages:` promises need,** the apt package module and
  the Python that runs it. CFEngine's own update policy would do that on a managed host.
- **Promises run in the order written,** because `promises.cf` sets
  `evaluation_order => "top_down"`. CFEngine's usual order groups them by type.
- **apt's package lists are refreshed at most once a day.** `common_base`, first in the
  `bundlesequence`, runs `apt-get update` when apt's last successful update is over a day old. A
  package source you add yourself isn't fetched until then. If the repositories can't be
  reached, `apt-get update` still succeeds, and the next run tries again.
- **Nothing on your Mac runs as root.** HyperKit needs the `com.apple.security.hypervisor`
  entitlement to use the Hypervisor framework, and its own build signs it with that. Inside the
  guest, CFEngine does run as root, with `sudo`.
- **`make sync` removes files in the guest's `cfengine/` that you've removed here.** Don't keep
  your own files there, or in `/var/cfengine/inputs`.
- **VPNKit can't forward a host port to the guest by itself,** so the web page reaches your Mac
  through an `ssh -L` tunnel.
- **SSH over vsock relies on Ubuntu's systemd,** which listens on a vsock port on its own.
  Another distribution may not.
- **`CFENGINE_URL` is a package for Ubuntu 26.04 on x86-64.**
- **`hello_web` keeps what differs between Linux distributions in its `vars`.** The defaults
  come first, and a `debian` block, which CFEngine defines on Ubuntu too, changes them:
  where the nginx config goes, its link in `sites-enabled`, and the stock site to remove.
  `promises.cf` makes the standard library's package module for the platform the default, so
  `hello_web` names none. Only Ubuntu has been run: `common_base` uses `apt-get`, and
  `scripts/install-cfengine.sh` sets up only the `apt_get` package module.
- **The page's title and note can hold quotes or a backslash.** `hello_web` hands them, and
  the docroot, to its templates with `mergedata()`, which takes each value as a string rather
  than pasting it into JSON text, so no value can break the data the templates get.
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

### `make provision` fails

The `error:` lines in its output name the file, line or promise that went wrong.

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit and VPNKit at the pinned
commits, CFEngine Community 3.27.3, `qemu-img` 11.0.1, as a normal user. The two programs and the
Ubuntu files were copied from an earlier build on the same Mac, so this project's own compile
and download weren't run:

- `make doctor`, `mise run doctor` and `make up` on a new VM
- `make bootstrap` (7 seconds), and a second time, which found CFEngine installed
- `make provision` (27 seconds), which installed nginx and the page, `make verify` returning
  `200 OK`, and a second `make provision`, which changed nothing
- The `cfengine3` service disabled and no CFEngine daemon running, also after a reboot
- `make provision` with apt's last update made to look two days old, which refreshed the
  lists, and once more, which didn't
- `make sync` of an edited page, which left the web page alone until `make provision`; then
  restoring the file, which `make provision` applied
- A change that kept the page's size, which `make provision` applied
- The `--dry-run` preview, which listed the change and applied nothing
- A line added to the page by hand in the guest, which `make provision` removed
- Changing the config template, which `make provision` applied and reloaded nginx for
- Adding a file and then removing it, which `make provision` also removed from the guest
- A failing command, a syntax error, a missing source file and a config that nginx rejects,
  each of which made `make provision` fail. The syntax error didn't start the failsafe policy,
  nginx went on serving through the rejected config, and a rerun without a fix succeeded
- Another folder for `hello_web`, which nginx's `root` and the page followed, and back
- Policy files that were group writable on the Mac, copied with macOS's `rsync`
  (`/usr/bin/rsync`), which `make provision` still ran; the other runs used `rsync` 3.5.2
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make halt`, `make up` from a stopped VM, `make reload` and `make destroy`
- `make doctor` with the VM running, and `mise run versions`

Not tested: compiling and downloading from this folder; `make purge`; `mise run deps` and
`mise run setup`; the `halt` fallback that kills HyperKit; upgrading nginx or CFEngine;
`HTTP_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE` overrides; another `CFENGINE_VERSION`; a run longer
than a few minutes; any VPN software on the Mac; and any Mac other than the one above. The
timings are from single runs.
