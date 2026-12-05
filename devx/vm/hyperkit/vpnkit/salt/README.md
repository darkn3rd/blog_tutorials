# HyperKit, vpnkit and Salt on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with [Salt](https://saltproject.io/). Nothing on your Mac runs as root.
HyperKit's usual network card uses macOS's vmnet
framework, which needs `sudo`. This project uses two other pieces instead:

- [vpnkit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages. It runs as you, and translates the guest's traffic into
  ordinary socket calls.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so `ssh` and `rsync` can get in.

Salt runs inside the guest, without a master, as `salt-call --local`: there is no Salt server,
and your Mac needs no Salt. `make bootstrap` installs Salt in the guest, `rsync` copies the
states there, and `salt-call` applies them.

HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before you
rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [opam](https://opam.ocaml.org/) and `pkg-config`, to build vpnkit, which is written in OCaml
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

Neither HyperKit nor vpnkit is in Homebrew, and vpnkit doesn't publish binaries. The first
time you run `make up`, the Makefile runs
[`../../compile/Makefile`](../../compile/Makefile), which fetches both sources with mise and
builds them into `build/`. Setting up vpnkit installs an OCaml compiler and libraries there, not
into your home folder.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds HyperKit and vpnkit, creates the disk and seed, starts and stops everything, installs Salt and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `salt/top.sls` | What the VM gets: the `apt_update` and `hello_web` states |
| `salt/apt_update/` | Refreshes apt's package lists, before every other state |
| `salt/hello_web/` | nginx: its states, the web page and a template for the web server config |
| `scripts/install-salt.sh` | Installs Salt in the guest; `make bootstrap` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds HyperKit and vpnkit and its `mise.toml` fetches and sets up |

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` and Salt | The guest's network card connects to vpnkit through `.vm/ethernet.sock`. |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The states | `rsync`, over that SSH connection, into `/home/ubuntu/salt` |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

The guest has no address on your network, so nothing else on your network can reach it.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit and vpnkit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build HyperKit and vpnkit, create or start the VM and wait for it, without Salt |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make bootstrap` | `mise run bootstrap` | Install Salt in the guest, if it isn't there |
| `make sync` | `mise run sync` | `rsync` `salt/` into the guest |
| `make provision` | `mise run provision` | `make bootstrap sync`, then apply the states in the guest |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether vpnkit and the port forward are running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s, then stop vpnkit and the port forward |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop everything and delete `.vm/`, keeping the downloaded files and the builds |
| `make purge` | `mise run purge` | Delete the downloaded files and the builds |

The first `make up` builds HyperKit, which takes about a minute, and vpnkit, which takes about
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
| Get vpnkit | `compile/mise.toml` clones it and sets up `opam` in `build/`, and `compile/Makefile` builds it with `dune` |
| Get the image, kernel and initrd | `mise run download`: `curl`, then check them against Ubuntu's `SHA256SUMS` |
| Create the disk | `qemu-img` converts the image to raw and grows it to 20 GiB |
| Set up the guest user | A generated SSH key and a cloud-init seed ISO made with `hdiutil` |
| Start the network | `vpnkit --ethernet .vm/ethernet.sock`, in the background |
| Boot | `hyperkit`, with the kernel and initrd, a virtio disk, the vpnkit network card, the vsock device and the seed ISO |
| Know when it's ready | Poll SSH through the vsock socket, then `cloud-init status --wait` |
| Reach the web page | An `ssh -L` tunnel from `localhost:8080` to the guest's port 80 |
| Install Salt | In the guest: `curl` the pinned `salt-common` package, check its SHA-256 and `apt-get install` it |
| Configure | `rsync`, then `sudo salt-call --local --file-root=/home/ubuntu/salt state.apply` in the guest |
| Track the VM state | PID files for HyperKit, vpnkit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running |

## Changing the configuration

Edit `salt/hello_web/files/index.html`, then run:

```bash
make provision
```

`rsync` copies the change into the guest, and Salt writes the new page. Salt lists every state,
shows what each one changed under `Changes:`, and counts them at the end, as in
`Succeeded: 8 (changed=1)`. Run it again without changes and nothing is counted as changed. When
apt's package lists are over a day old, refreshing them counts as one change. A change to the
web server config also reloads nginx.

To see what Salt would change before it does, copy the states, then log in:

```bash
make sync
```

```bash
make ssh
```

and in the guest:

```bash
sudo salt-call --local --file-root=/home/ubuntu/salt state.apply test=True
```

Salt shows the differences and applies nothing.

Salt also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back. To roll back, restore the old version of the file and run
`make provision` again.

The page is served from `/var/www/example`, which is also nginx's `root`. The pillar value
`hello_web:docroot` overrides it. To try another folder once, in the guest:

```bash
sudo salt-call --local --file-root=/home/ubuntu/salt state.apply pillar='{"hello_web": {"docroot": "/var/www/other"}}'
```

The next `make provision` goes back to the default. To keep another folder, change the default
at the top of `salt/hello_web/init.sls`. The old folder stays in place.

The version of Salt is set by `SALT_VERSION`, `SALT_URL` and `SALT_SHA256` in the Makefile. Change
all three together. 3008.6 is on Salt's 3008 long-term support line; see
[Salt version support](https://docs.saltproject.io/salt/install-guide/en/latest/topics/salt-version-support-lifecycle.html).

## Things to know

- **No Salt service runs.** `make bootstrap` installs only the `salt-common` package, which has
  `salt-call`. There's no master, and no minion service. The package carries its own Python,
  in `/opt/saltstack`.
- **Nothing on your Mac runs as root.** HyperKit needs the `com.apple.security.hypervisor`
  entitlement to use the Hypervisor framework, and its own build signs it with that. Inside the
  guest, Salt does run as root, with `sudo`.
- **`make sync` removes files in the guest's `salt/` that you've removed here.** Don't keep
  your own files there.
- **Salt notices a changed file by its modification time.** `rsync -t` carries your files' times
  into the guest, so this works. A share that doesn't keep them would need Salt's cache cleared
  before each run.
- **apt's package lists are refreshed at most once a day.** `apt_update` runs `apt-get update`
  when apt's last successful update is over a day old, and `order: first` puts it ahead of every
  other state. `hello_web` sets `refresh: false` on its package, leaving the refresh to
  `apt_update`. A package source you add yourself isn't fetched until then. If the repositories
  can't be reached, `apt-get update` still succeeds, and the next run tries again.
- **vpnkit can't forward a host port to the guest by itself,** so the web page reaches your Mac
  through an `ssh -L` tunnel.
- **SSH over vsock relies on Ubuntu's systemd,** which listens on a vsock port on its own.
  Another distribution may not.
- **`SALT_URL` is a package for x86-64.**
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

Check that vpnkit is running with `make status`, and read its log:

```bash
tail -50 .vm/vpnkit.log
```

### `make provision` fails

Look for `Result: False` in the output: the state's `ID` and `Comment` say what went wrong. A
mistake in a template or in YAML stops the run with an `[ERROR]` message instead. To see more,
run it in the guest:

```bash
make ssh
```

and in the guest:

```bash
sudo salt-call --local --file-root=/home/ubuntu/salt state.apply -l debug
```

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit and vpnkit at the pinned
commits, Salt 3008.6, `qemu-img` 11.0.1, as a normal user. The two programs and the Ubuntu
files were copied from an earlier build on the same Mac, so this project's own compile and
download weren't run:

- `make doctor`, `mise run doctor` and `make up` on a new VM
- `make bootstrap` (24 seconds), and a second time, which found Salt installed, with no Salt
  service on the system
- `make provision` (24 seconds), which installed nginx and the page, `make verify` returning
  `200 OK`, and a second `make provision`, which changed nothing
- `state.show_lowstate` listing `apt-get update` first
- `make provision` with apt's last update made to look two days old, which refreshed the
  lists, and once more, which didn't
- `make sync` of an edited page, which left the web page alone until `make provision`; then
  restoring the file, which `make provision` applied
- Putting back an older copy of the page with its older modification time, which
  `make provision` applied
- The `test=True` preview, which showed the difference and applied nothing
- A line added to the page by hand in the guest, which `make provision` removed
- Changing the config template, which `make provision` applied and reloaded nginx for
- Adding a file and then removing it, which `make sync` also removed from the guest, with
  `rsync` 3.5.2
- Another `docroot` from the pillar on the command line: nginx's `root` and the page followed
  it, and the next `make provision` restored the default
- A failing state and a template that didn't render, each of which made `make provision` fail,
  then succeed once fixed
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make halt`, `make up` from a stopped VM, `make reload` and `make destroy`
- `make doctor` with the VM running

Not tested: compiling and downloading from this folder; `make purge`; `mise run deps` and
`mise run setup`; the `halt` fallback that kills HyperKit; `HTTP_PORT`, `CPUS`, `MEMORY` or
`DISK_SIZE` overrides; another `SALT_VERSION`; the `-l debug` command above; a run longer than
a few minutes; any VPN software on the Mac; and any Mac other than the one above. The timings
are from single runs.
