# HyperKit, vpnkit, DataKit and Ansible on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with Ansible. Nothing on your Mac runs as root. Three programs work together,
the same three that Docker for Mac started out with:

- [vpnkit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages.
- [DataKit](https://github.com/moby/datakit) serves a Git repository on your Mac as a
  filesystem, using the 9P protocol. HyperKit's `virtio-9p` device connects the guest to it.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so Ansible and `ssh` can get in.

The web server in the guest serves its page straight from DataKit. To change the page, you
make a commit on your Mac: no Ansible run, and nothing copied into the VM.

**DataKit is not a shared folder.** The guest doesn't see a folder from your Mac. It sees the
commits on a Git repository's branches, and writes to it by making commits.

All three projects are old: DataKit's upstream is archived, with its last commit in July 2019,
and HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before
you rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon. It was tested on macOS 26.7.3 with an Intel Core i5-1038NG7.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [Ansible](https://docs.ansible.com/)
- [opam](https://opam.ocaml.org/) and `pkg-config`, to build vpnkit and DataKit, which are
  written in OCaml
- [mise](https://mise.jdx.dev/), which the Makefiles use to download and set things up
- About 3.5 GB of free space for the builds and the Ubuntu files, plus the VM's disk as it
  grows

Install mise with Homebrew, then let it install whichever of the others are missing:

```bash
brew install mise
mise run deps
```

Then check the Mac. The doctor changes nothing, and prints the commands that fix what's wrong:

```bash
make doctor
```

None of the three programs is in Homebrew. The first time you run `make up`, the Makefile
runs [`../../compile/Makefile`](../../compile/Makefile), which fetches the sources with mise
and builds them into `build/`. The OCaml compilers and libraries go there too, not into your
home folder.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds the programs, creates the disk, seed and database, publishes the page, starts and stops everything |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `playbook.yaml` | The Ansible playbook that configures the VM |
| `mnt-db.mount` | The systemd unit that mounts DataKit at `/mnt/db` in the guest |
| `inventory.yaml` | Tells Ansible how to reach the VM, through the vsock socket, in the `web` group |
| `ansible.cfg` | Ansible settings |
| `site/index.html` | The web page, which `make publish` commits to DataKit |
| `site/nginx.conf` | The web server config, which the playbook copies into the VM |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the builds and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds the programs and its `mise.toml` fetches and sets up |

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` | The guest's network card connects to vpnkit through `.vm/ethernet.sock`. |
| The database | HyperKit's `virtio-9p` device, tagged `db`, connects to DataKit through `.vm/db.sock`. The guest mounts the tag at `/mnt/db`. |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

DataKit listens only on its socket in `.vm/`, not on a network port, and the guest has no
address on your network.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit, vpnkit and DataKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build what's missing, create or start the VM and wait for it, without the playbook |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make publish` | `mise run publish` | Commit `site/index.html` to DataKit's database |
| `make provision` | `mise run provision` | `make publish`, then `ansible-playbook playbook.yaml` |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether vpnkit, DataKit and the port forward are running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s, then stop the port forward, vpnkit and DataKit |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop everything and delete `.vm/`, **including the database**, keeping the downloaded files and the builds |
| `make purge` | `mise run purge` | Delete the downloaded files and the builds |

The first `make up` compiles all three programs, which took about 22 minutes on the test Mac:
under a minute for HyperKit, 8 minutes for vpnkit and 14 for DataKit. `build/` ends up at about
2.3 GB. It also downloads the Ubuntu cloud image, about 820 MB, plus its kernel and initrd,
about 90 MB, into `images/`. It never asks for a password.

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
same value to every later `make` command. Only the defaults were tested.

## Using the database

### Publish from the Mac

Edit `site/index.html`, then run:

```bash
make publish
```

It commits the file to the `master` branch of `.vm/db`. The page changes in under a second,
without Ansible, and it works while the VM is off too. `make provision` publishes first, so
it also picks up the edit.

The database is an ordinary Git repository, so you can read its history:

```bash
git -C .vm/db log --oneline
```

You can also clone it, commit and push to `master`, and the guest sees the result. A later
`make publish` keeps the other files, but replaces `index.html` with the one in `site/`.

Everything on `master` is on the web server, so don't push anything private to it.

### Look at it from the guest

In `make ssh`:

```bash
ls /mnt/db/branch/master/ro
```

`ro` is a read-only view of the branch's latest commit. `/mnt/db` also has `snapshots/`, for
reading any commit by its ID, and DataKit's
[filesystem API](https://github.com/moby/datakit/blob/master/9p.md) describes the rest.

### Commit from the guest

Writing goes through a transaction: a folder you create, fill in and commit. The mount belongs
to root, so these need `sudo` inside the guest:

```bash
sudo mkdir /mnt/db/branch/master/transactions/t1
```

```bash
echo "written in the guest" | sudo tee /mnt/db/branch/master/transactions/t1/rw/guest.txt
```

```bash
echo "Add guest.txt from the guest" | sudo tee /mnt/db/branch/master/transactions/t1/msg
```

```bash
echo commit | sudo tee /mnt/db/branch/master/transactions/t1/ctl
```

The commit then shows in `git -C .vm/db log` on your Mac, authored by `datakit`.

## What the Makefile does

| Job | How |
| --- | --- |
| Get HyperKit and vpnkit | `compile/mise.toml` clones each at a pinned commit, and `compile/Makefile` builds it |
| Get DataKit | The same, after `compile/mise.toml` sets up an OCaml 4.07.1 compiler and DataKit's libraries with `opam` |
| Get the image, kernel and initrd | `mise run download`: `curl`, then check them against Ubuntu's `SHA256SUMS` |
| Create the disk | `qemu-img` converts the image to raw and grows it to 20 GiB |
| Set up the guest user | A generated SSH key and a cloud-init seed ISO made with `hdiutil` |
| Create the database | `git init` in `.vm/db`, with automatic repacking off |
| Start the services | `vpnkit`, then `datakit --listen-9p=file://.vm/db.sock --git=.vm/db`, both in the background |
| Boot | `hyperkit`, with the kernel and initrd, a virtio disk, the network card, the vsock and 9P devices and the seed ISO |
| Know when it's ready | Poll SSH through the vsock socket, then `cloud-init status --wait` |
| Reach the web page | An `ssh -L` tunnel from `localhost:8080` to the guest's port 80 |
| Publish | `git` commits `site/index.html` directly into the database |
| Track the VM state | PID files for HyperKit, vpnkit, DataKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running, DataKit last |

## Things to know

- **If DataKit stops, the VM stops with it.** HyperKit exits as soon as it loses the 9P
  connection, without shutting the guest down. Killing DataKit did exactly that in testing;
  `make up` started everything again. This is why the Makefile starts DataKit before HyperKit
  and stops it after.
- **DataKit's repository is the `.git` folder inside the path you give it.** It calls the
  repository bare, but `--git=.vm/db` reads and writes `.vm/db/.git`. Give it a repository made
  with `git init --bare` and it shows no branches, even though `git` shows the commits.
- **The mount needs `version=9p2000.u`.** Linux's default is a different 9P dialect that
  DataKit doesn't speak.
- **DataKit has no file times.** Every file in the mount is dated 1970. `site/nginx.conf`
  turns off the headers nginx would otherwise derive from that, so browsers don't keep showing
  an old page.
- **Anything in the guest can read the database, and root in the guest can rewrite it.**
  DataKit asks for no password.
- **DataKit's build is fragile.** It needs OCaml 4.07.1, from opam's archive of old packages,
  with the `base` library held at v0.13.2, and the library version limits that the archive
  records for DataKit's release. Most libraries are only limited, not pinned, so opam could
  one day choose a set that no longer compiles. `compile/mise.toml` gives opam's dependency
  solver 20 minutes, because its default limit was too short.
- **The build turns off opam's sandbox** with `--disable-sandboxing`, and HyperKit's warnings
  with `CFLAGS_WARN=-w`.
- **SSH over vsock relies on Ubuntu's systemd,** which listens on a vsock port on its own.
  Another distribution may not.
- **vpnkit can't forward a host port to the guest by itself,** so the web page reaches your Mac
  through an `ssh -L` tunnel.
- **The sockets use relative paths** because a Unix socket path can't be much longer than
  100 characters. Run `make` from this folder.
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key** and the database.

## Cleaning up

```bash
make destroy
```

```bash
make purge
```

`make destroy` deletes the VM and its database. `make purge` also deletes the downloaded files
and the builds, so the next `make up` fetches and compiles everything again.

## Troubleshooting

### The VM stopped on its own

Check whether HyperKit lost DataKit:

```bash
grep -a 'virtio-9p' .vm/console.log
```

`unexpected EOF reading -- did the 9P server crash?` means DataKit stopped first; its log is
`.vm/datakit.log`. Run `make up`. The log is overwritten on each start, so copy it first.

### The web page says `404 Not Found`

The database has nothing to serve yet, or the guest can't see the branch. Publish, then look
from the guest:

```bash
make publish
```

```bash
make ssh
```

and in the guest:

```bash
ls /mnt/db/branch/master/ro
```

If the folder is missing but `git -C .vm/db log` shows commits, see the `.git` note in
[Things to know](#things-to-know).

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

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

### The DataKit build fails

Run `make doctor`, then `make build/datakit` again to see the output. A failed build leaves
`build/datakit-src` and `build/opam` behind. The next try should continue from there, but that
wasn't tested. `make purge` starts over.

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit, vpnkit and DataKit at the
pinned commits, opam 2.6.1, Ansible core 2.21, `qemu-img` 11.0.1, as a normal user:

- Compiling all three from nothing into `build/`: HyperKit in 20 seconds, vpnkit in 8 minutes
  and DataKit in 14 minutes
- Compiling DataKit alone from nothing with `make -C ../../compile datakit`, into another
  folder, in 13 minutes
- A fresh `make up PROVISION=true`, which took 63 seconds with the builds and downloads done,
  with `failed=0`
- `make verify`, which returned `200 OK` through the `localhost:8080` tunnel
- `make provision` again, which published nothing and reported `changed=0`
- `make publish` after an edit, visible on the page in under a second, and publishing while the
  VM was off
- The commit-from-the-guest commands, and a push from a clone: both sides saw the other's
  commits, `make publish` kept the other files, and `git fsck` reported nothing
- `make halt` (3 seconds), `make up` from a stopped VM (16 seconds), with the page served
  without running Ansible, `make reload` (21 seconds) and `make destroy` (3 seconds), which left
  no process behind
- Powering off from inside the guest, then `make up` and `make halt`
- Killing DataKit, which stopped the VM, then `make up`
- `make doctor`, `mise run deps` (nothing was missing), `mise run versions`, and a command piped
  to `make ssh`
- DataKit holding no network socket
- The VM staying up for 13 minutes, with the page still served, while the Mac was busy
  compiling
- Starting with no `images/` or `build/`: `mise run doctor`; `make up`, which downloaded the
  Ubuntu files and compiled all three programs in 23 minutes; `make status`, `make provision`
  and `make verify`, which returned `200 OK`; an interactive `make ssh`, typed by a script,
  where `systemctl status nginx.service` showed it active; `make halt` (4 seconds), which left
  no process and freed port 8080; `make destroy`; and `make purge`, which removed `images/` and
  `build/`
- A newer image no longer overwriting an existing disk, with a small stand-in image only

Not tested: booting an existing disk with a newer kernel than it was made with; `mise run deps`
installing anything; `mise run setup`; the `halt` fallback that kills HyperKit; resuming a
failed build; opam with its build sandbox on; `HTTP_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE`
overrides; two writers committing at the same moment, or merges; large files or many files
through the mount; a run longer than about a quarter of an hour; any VPN software on the Mac;
and any Mac other than the one above. The timings are from single runs.
