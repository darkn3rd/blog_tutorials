# HyperKit, vpnkit, DataKit and CFEngine on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with [CFEngine](https://cfengine.com/) Community. Nothing on your Mac runs as
root. Three programs work together:

- [vpnkit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages.
- [DataKit](https://github.com/moby/datakit) serves a Git repository on your Mac as a
  filesystem, using the 9P protocol. HyperKit's `virtio-9p` device connects the guest to it.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so `ssh` can get in.

CFEngine's agent, `cf-agent`, runs inside the guest, without a policy server, and your Mac needs
no CFEngine. `make bootstrap` installs CFEngine in the guest and mounts DataKit, which is the
**code share**. It carries the policy, and CFEngine installs everything from it, the web page
included. nginx serves `/var/www/example` on the guest's own disk, never the share.

This is a small version of running CFEngine without a policy server, with the policy on a file
share:

| In a data center | Here |
| --- | --- |
| A file server, such as NFS, holding the code | DataKit |
| `git pull` on the file server | `make publish` |
| A node mounting the share | `/mnt/db` in the VM |
| The node copying the policy into place, then applying it | `cf-agent`, run by `make provision` |

**DataKit is not a shared folder.** The guest doesn't see a folder from your Mac. It sees the
commits on a Git repository's `master` branch, so a change reaches the guest only once
`make publish` or `make provision` has committed it. It takes effect when CFEngine applies it.

All three projects are old: DataKit's upstream is archived, with its last commit in July 2019,
and HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before
you rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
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
| `Makefile` | Builds the programs, creates the disk, seed and database, publishes, starts and stops everything, installs CFEngine and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `cfengine/promises.cf` | What the VM gets: the `common_base`, `datakit_mount` and `hello_web` bundles, in that order, and the page's title |
| `../../provision/cfengine/bundles/common_base/` | Refreshes apt's package lists, before any package is installed |
| `../../provision/cfengine/bundles/datakit_mount/` | The systemd unit that mounts DataKit, and the bundle that manages it |
| `../../provision/cfengine/bundles/hello_web/` | nginx: its bundle, and templates for the web page and the web server config |
| `scripts/install-cfengine.sh` | Installs CFEngine in the guest; `make bootstrap` runs it there |
| `scripts/apply.sh` | Checks the policy, copies it into place and runs `cf-agent`; `make provision` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the builds and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds the programs and its `mise.toml` fetches and sets up |

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` and CFEngine | The guest's network card connects to vpnkit through `.vm/ethernet.sock`. |
| The database | HyperKit's `virtio-9p` device, tagged `db`, connects to DataKit through `.vm/db.sock`. The guest mounts the tag at `/mnt/db`. |
| The policy, with the bundles | The `master` branch, at `/mnt/db/branch/master/ro/cfengine` |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

DataKit listens only on its socket in `.vm/`, not on a network port, and the guest has no
address on your network.

nginx doesn't read the share. CFEngine writes the page from the `hello_web` bundle's template into
`/var/www/example`, which is also nginx's `root`.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit, vpnkit and DataKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build what's missing, create or start the VM and wait for it, without CFEngine |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make publish` | `mise run publish` | Commit `cfengine/` to DataKit's database |
| `make bootstrap` | `mise run bootstrap` | Install CFEngine in the guest, if it isn't there, and mount the database |
| `make provision` | `mise run provision` | `make publish bootstrap`, then copy the policy into place and run `cf-agent` in the guest |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether vpnkit, DataKit and the port forward are running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s, then stop the port forward, vpnkit and DataKit |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop everything and delete `.vm/`, **including the database**, keeping the downloaded files and the builds |
| `make purge` | `mise run purge` | Delete the downloaded files and the builds |

The first `make up` compiles all three programs, which takes about 25 minutes, and leaves about
2.3 GB in `build/`. It also downloads the Ubuntu cloud image, about 820 MB, plus its kernel and
initrd, about 90 MB, into `images/`. It never asks for a password.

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
| Publish | `git` commits `cfengine/` and `../../provision/cfengine/` to `master`, as one `cfengine/` folder |
| Install CFEngine | In the guest: `curl` the pinned `cfengine-community` package, check its SHA-256, `apt-get install` it, set up the apt package module and disable the `cfengine3` service |
| Mount the database | Over SSH: install the systemd mount unit from `../../provision/cfengine/bundles/datakit_mount/files/` and start it |
| Configure | In the guest: copy the policy from the mount, check it with `cf-promises`, `rsync` it to `/var/cfengine/inputs`, then `cf-agent` |
| Track the VM state | PID files for HyperKit, vpnkit, DataKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running, DataKit last |

## Changing the configuration

Change the page's title in `cfengine/promises.cf`, the second argument to `hello_web`, or the
page itself in `../../provision/cfengine/bundles/hello_web/templates/index.html.mustache`,
or anything else in either folder, then run:

```bash
make provision
```

It publishes the change to the share, and the guest copies it into place and applies it.
`cf-agent` lists only what it changes, as `info:` lines, and what went wrong, as `error:`
lines. Run it again without changes and it lists nothing. When apt's package lists are over a day
old, it lists refreshing them.

The two steps are separate, so you can watch a change being managed:

1. `make publish` puts the change on the share. The web page stays as it was, and this works
   while the VM is off too.
2. `make provision` has CFEngine apply it, and the web page changes.

To see what CFEngine would change before it does, publish, then log in:

```bash
make publish
```

```bash
make ssh
```

and in the guest:

```bash
sudo rsync -r --checksum --delete --chmod=go-w /mnt/db/branch/master/ro/cfengine/ /var/cfengine/inputs/
```

```bash
sudo /var/cfengine/bin/cf-agent -K --dry-run -f /var/cfengine/inputs/promises.cf
```

It lists what it would change, as `warning:` lines, and changes nothing but the copy of the
policy.

CFEngine also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back.

To roll back, restore the old version of the file and run `make provision` again. The history
of what was published is in the share:

```bash
git -C .vm/db log --oneline master
```

The page is served from the folder given to `hello_web` in `cfengine/promises.cf`,
`/var/www/example`, which also sets nginx's `root`. To use another, change it there. The old
folder stays in place.

The version of CFEngine is set by `CFENGINE_VERSION`, `CFENGINE_URL` and `CFENGINE_SHA256` in the
Makefile. Change them together; the URL also names the Ubuntu release. 3.27.3 is on CFEngine's
3.27 long-term support line; see [supported versions](https://cfengine.com/supported-versions/).

## Things to know

- **`cf-agent` can't run the policy from the share.** DataKit shows every file as writable by its
  group, which `cf-agent` refuses. The guest copies the policy to its own disk first.
- **Every file on the share is dated 1970,** so dates can't show what changed.
  `scripts/apply.sh` copies the whole policy off the share each run, and compares contents
  (`rsync --checksum`) when it updates `/var/cfengine/inputs`.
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
- **Root in the guest can rewrite the share,** and CFEngine applies what it finds there as root.
  DataKit asks for no password. Don't put secrets in the code.
- **`make publish` replaces the `master` branch's contents** with your `cfengine/`, whether or
  not you've committed it to your own repository. Commits made to that branch elsewhere stay in
  its history, not in its files.
- **A changed mount unit takes effect at `make reload`.** Restarting the mount unmounts
  DataKit, and mounting it again fails with `mount() failed: Function not implemented` until
  then. This is why nothing in `datakit_mount` restarts it.
- **The policy mounts itself.** `datakit_mount` manages the unit that mounts DataKit, so
  `make bootstrap` installs the same unit first, or the guest couldn't read the policy.
- **If DataKit stops, the VM stops with it.** HyperKit exits as soon as it loses the 9P
  connection, without shutting the guest down. This is why the Makefile starts DataKit before
  HyperKit and stops it after.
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
- **DataKit's build is fragile.** It needs OCaml 4.07.1, from opam's archive of old packages.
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

If it did, DataKit stopped first; its log is `.vm/datakit.log`. Run `make up`. The log is
overwritten on each start, so copy it first.

### The guest can't find the policy

If `make provision` fails while copying it, the guest can't see the published code. Publish and
mount it again, then look from the guest:

```bash
make publish bootstrap
```

```bash
make ssh
```

and in the guest:

```bash
ls /mnt/db/branch/master/ro/cfengine
```

If mounting fails with `Function not implemented`, the database was unmounted while the VM
was running. Run `make reload`.

### `make provision` fails

The `error:` lines in its output name the file, line or promise that went wrong.

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit, vpnkit and DataKit at the
pinned commits, CFEngine Community 3.27.3, `qemu-img` 11.0.1, as a normal user. The three
programs and the Ubuntu files were copied from an earlier build on the same Mac, so this
project's own compile and download weren't run:

- `make doctor`, `mise run doctor` and `make up` on a new VM
- `make bootstrap` (8 seconds), and a second time, which found CFEngine installed
- `make provision` (29 seconds), which published the code and installed nginx and the page,
  `make verify` returning `200 OK`, and a second `make provision`, which changed nothing
- `/var/www/example` being an ordinary folder on the guest's disk, nginx's `root` pointing at
  it, and the page having a current `Last-Modified` date
- The `cfengine3` service disabled and no CFEngine daemon running, also after a reboot
- `make provision` with apt's last update made to look two days old, which refreshed the
  lists, and once more, which didn't
- `make publish` of an edited page, which reached the share and left the web page alone until
  `make provision`; then restoring the file, which `make provision` applied
- A change that kept the page's size, which `make provision` applied
- The `--dry-run` preview, which listed the change and applied nothing
- A line added to the page by hand in the guest, which `make provision` removed
- Changing the config template and adding a file, which `make provision` published and
  applied, then undoing both, which also removed the added file from the guest's copy
- A failing command, a syntax error, a missing source file and a config that nginx rejects,
  each of which made `make provision` fail. The syntax error didn't start the failsafe policy,
  nginx went on serving through the rejected config, and a rerun without a fix succeeded
- Another folder for `hello_web`, which nginx's `root` and the page followed, and back
- A changed mount unit applied by `scripts/apply.sh` alone, after which systemd had reloaded
  and the share was still mounted `rw`; after `make reload` it was `ro`
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make halt`, publishing a change while the VM was off, `make up`, where the web page didn't
  have it yet, then `make provision`, which applied it
- `make reload`, `make doctor` with the VM running, `mise run versions`, `git fsck` on the
  database, which reported nothing, and `make destroy`

Not tested: compiling and downloading from this folder; `make purge`; `mise run deps` and
`mise run setup`; the `halt` fallback that kills HyperKit; killing DataKit; pushing to the
`master` branch from a clone; large policy sets; upgrading nginx or CFEngine; `HTTP_PORT`,
`CPUS`, `MEMORY` or `DISK_SIZE` overrides; another `CFENGINE_VERSION`; a run longer than a few
minutes; any VPN software on the Mac; and any Mac other than the one above. The timings are
from single runs.
