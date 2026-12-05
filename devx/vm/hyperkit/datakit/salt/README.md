# HyperKit, VPNKit, DataKit and Salt on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with [Salt](https://saltproject.io/). Nothing on your Mac runs as root. Three
programs work together:

- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages.
- [DataKit](https://github.com/moby/datakit) serves a Git repository on your Mac as a
  filesystem, using the 9P protocol. HyperKit's `virtio-9p` device connects the guest to it.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so `ssh` can get in.

Salt runs inside the guest, without a master, as `salt-call --local`: there is no Salt server,
and your Mac needs no Salt. `make bootstrap` installs Salt in the guest and mounts DataKit,
which is the **code share**. It carries the states and the formulas they use, and Salt installs
everything from them, the web page included. nginx serves `/var/www/example` on the guest's own disk, never the share.

This is a small version of running Salt without a master, with the code on a file share:

| In a data center | Here |
| --- | --- |
| A file server, such as NFS, holding the code | DataKit |
| `git pull` on the file server | `make publish` |
| A node mounting the share | `/mnt/db` in the VM |
| The node applying the code | `salt-call --local state.apply`, run by `make provision` |

**DataKit is not a shared folder.** The guest doesn't see a folder from your Mac. It sees the
commits on a Git repository's `master` branch, so a change reaches the guest only once
`make publish` or `make provision` has committed it. It takes effect when Salt applies it.

All three projects are old: DataKit's upstream is archived, with its last commit in July 2019,
and HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before
you rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [opam](https://opam.ocaml.org/) and `pkg-config`, to build VPNKit and DataKit, which are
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
| `Makefile` | Builds the programs, creates the disk, seed and database, publishes, starts and stops everything, installs Salt and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `salt/top.sls` | What the VM gets: the `common_base`, `datakit_mount` and `hello_web` formulas |
| `salt/pillar/` | This tutorial's settings for the formulas: the web page's title and note |
| `scripts/install-salt.sh` | Installs Salt in the guest; `make bootstrap` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the builds and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds the programs and its `mise.toml` fetches and sets up |
| `../../provision/salt/formulas/common_base/` | Refreshes apt's package lists, before every other state |
| `../../provision/salt/formulas/datakit_mount/` | The systemd unit that mounts DataKit, and the states that manage it |
| `../../provision/salt/formulas/hello_web/` | nginx: its states, settings, and templates for the web page and the web server config |

The last rows are outside this folder: `make publish` and `make bootstrap` need the formulas,
and the builds need `compile/`. If you copy this tutorial elsewhere, keep `compile/` and
`provision/` with it, two folders up, as they are here.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` and Salt | The guest's network card connects to VPNKit through `.vm/ethernet.sock`. |
| The database | HyperKit's `virtio-9p` device, tagged `db`, connects to DataKit through `.vm/db.sock`. The guest mounts the tag at `/mnt/db`. |
| The states and formulas, web page included | The `master` branch, at `/mnt/db/branch/master/ro`, side by side |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

DataKit listens only on its socket in `.vm/`, not on a network port, and the guest has no
address on your network.

nginx doesn't read the share. Salt writes the page from the `hello_web` formula's template
into `/var/www/example`, which is also nginx's `root`.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit, VPNKit and DataKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build what's missing, create or start the VM and wait for it, without Salt |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make publish` | `mise run publish` | Commit `salt/` and the formulas to DataKit's database |
| `make bootstrap` | `mise run bootstrap` | Install Salt in the guest, if it isn't there, and mount the database |
| `make provision` | `mise run provision` | `make publish bootstrap`, then apply the states in the guest |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether VPNKit, DataKit and the port forward are running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s, then stop the port forward, VPNKit and DataKit |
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
| Get HyperKit and VPNKit | `compile/mise.toml` clones each at a pinned commit, and `compile/Makefile` builds it |
| Get DataKit | The same, after `compile/mise.toml` sets up an OCaml 4.07.1 compiler and DataKit's libraries with `opam` |
| Get the image, kernel and initrd | `mise run download`: `curl`, then check them against Ubuntu's `SHA256SUMS` |
| Create the disk | `qemu-img` converts the image to raw and grows it to 20 GiB |
| Set up the guest user | A generated SSH key and a cloud-init seed ISO made with `hdiutil` |
| Create the database | `git init` in `.vm/db`, with automatic repacking off |
| Start the services | `vpnkit`, then `datakit --listen-9p=file://.vm/db.sock --git=.vm/db`, both in the background |
| Boot | `hyperkit`, with the kernel and initrd, a virtio disk, the network card, the vsock and 9P devices and the seed ISO |
| Know when it's ready | Poll SSH through the vsock socket, then `cloud-init status --wait` |
| Reach the web page | An `ssh -L` tunnel from `localhost:8080` to the guest's port 80 |
| Publish | `git` commits `salt/` and the formulas, side by side, to `master` |
| Install Salt | In the guest: `curl` the pinned `salt-common` package, check its SHA-256 and `apt-get install` it |
| Mount the database | Over SSH: install the systemd mount unit from the `datakit_mount` formula and start it |
| Configure | In the guest: `sudo salt-call --local saltutil.clear_cache`, then `sudo salt-call --local --file-root=/mnt/db/branch/master/ro --pillar-root=/mnt/db/branch/master/ro/pillar state.apply` |
| Track the VM state | PID files for HyperKit, VPNKit, DataKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running, DataKit last |

## The formulas

The states are three formulas, shared with the other HyperKit tutorials in
[`../../provision/salt/formulas/`](../../provision/salt/formulas). They follow Salt 3006's
[conventions for formulas](https://docs.saltproject.io/en/3006/topics/development/conventions/formulas.html):

- **One folder per formula,** named after it, with `init.sls` as its main state.
- **Settings in a lookup table.** `hello_web` keeps its defaults in `defaults.yaml`, and what
  differs for a family of Linux distributions in `osfamilymap.yaml`. Its `map.jinja` merges
  them with the pillar's values under `hello_web:lookup`, and `init.sls` imports the result.
  This tutorial sets the page's title and note in `salt/pillar/hello_web.sls`; any setting it
  leaves out keeps its default.
- **Permanent state IDs,** each starting with the formula's name, such as `hello_web-config`,
  with the path or package in `name`.
- **Pillar values quoted** with Salt's `yaml_dquote` filter, so a title with
  quotes or a colon can't break the YAML.

Only Ubuntu has been run. `osfamilymap.yaml` has an entry only for Debian, which covers Ubuntu,
and `common_base` uses `apt`.

## Changing the configuration

Edit the web page's title or note in `salt/pillar/hello_web.sls`, or anything else in `salt/`,
then run:

```bash
make provision
```

It publishes the change to the share, and Salt applies it. Salt lists every state, shows what
each one changed under `Changes:`, and counts them at the end, as in
`Succeeded: 11 (changed=1)`. Run it again without changes and nothing is published, and nothing
is counted as changed. When apt's package lists are over a day old, refreshing them counts as
one change.

The two steps are separate, so you can watch a change being managed:

1. `make publish` puts the change on the share. The web page stays as it was, and this works
   while the VM is off too.
2. `make provision` has Salt apply it, and the web page changes.

To see what Salt would change before it does, publish, then log in:

```bash
make publish
```

```bash
make ssh
```

and in the guest:

```bash
sudo salt-call --local saltutil.clear_cache
```

```bash
sudo salt-call --local --file-root=/mnt/db/branch/master/ro --pillar-root=/mnt/db/branch/master/ro/pillar state.apply test=True
```

Salt shows the differences and applies nothing.

Salt also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back.

To roll back, restore the old version of the file and run `make provision` again. The history
of what was published is in the share:

```bash
git -C .vm/db log --oneline master
```

To serve the page from another folder, add `docroot: /var/www/other` under `lookup` in
`salt/pillar/hello_web.sls`. It also sets nginx's `root`. The old folder stays in place.

The version of Salt is set by `SALT_VERSION`, `SALT_URL` and `SALT_SHA256` in the Makefile. Change
all three together. 3008.6 is on Salt's 3008 long-term support line; see
[Salt version support](https://docs.saltproject.io/salt/install-guide/en/latest/topics/salt-version-support-lifecycle.html).

## Things to know

- **On DataKit, Salt has to be told to forget what it read.** Salt's file server keeps each
  file's hash, and reuses it while the file's modification time is the same. Every file on the
  share is dated 1970, so without clearing the cache a published change is **silently
  ignored**: the run reports success and applies the old files. `make provision` runs
  `salt-call --local saltutil.clear_cache` first. Do the same before running `salt-call` by
  hand.
- **No Salt service runs.** `make bootstrap` installs only the `salt-common` package, which has
  `salt-call`. There's no master, and no minion service. The package carries its own Python,
  in `/opt/saltstack`.
- **Root in the guest can rewrite the share,** and Salt applies what it finds there as root.
  DataKit asks for no password. Don't put secrets in the code.
- **`make publish` replaces the `master` branch's contents** with your `salt/` and the
  formulas, whether or not you've committed them to your own repository. Commits made to that branch elsewhere stay in its
  history, not in its files.
- **A changed mount unit takes effect at `make reload`.** Restarting the mount unmounts
  DataKit, and mounting it again fails with `mount() failed: Function not implemented` until
  then. This is why no state in `datakit_mount` watches the unit file. Salt reloads systemd by
  itself when the file changes.
- **The states mount themselves.** `datakit_mount` manages the unit that mounts DataKit, so
  `make bootstrap` installs the same unit first, or Salt couldn't read the states.
- **Salt writes nothing to the mount.** Its cache is in `/var/cache/salt` on the guest's disk.
- **If DataKit stops, the VM stops with it.** HyperKit exits as soon as it loses the 9P
  connection, without shutting the guest down. This is why the Makefile starts DataKit before
  HyperKit and stops it after.
- **apt's package lists are refreshed at most once a day.** `common_base` runs `apt-get update`
  when apt's last successful update is over a day old, and `order: first` puts it ahead of every
  other state. `hello_web` sets `refresh: false` on its package, leaving the refresh to
  `common_base`. A package source you add yourself isn't fetched until then. If the repositories
  can't be reached, `apt-get update` still succeeds, and the next run tries again.
- **nginx's config is checked on every run.** `nginx -t` runs as a state only when nginx
  rejects the config, and fails the run without reloading nginx. A broken config fails every
  `make provision` until it's fixed, not only the first one.
- **`SALT_URL` is a package for x86-64.**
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

### Salt finds no states

The guest can't see the published code. Publish and mount it again, then look from the guest:

```bash
make publish bootstrap
```

```bash
make ssh
```

and in the guest:

```bash
ls /mnt/db/branch/master/ro
```

If mounting fails with `Function not implemented`, the database was unmounted while the VM
was running. Run `make reload`.

### A published change isn't applied

If you ran `salt-call` by hand, clear its cache first, with
`sudo salt-call --local saltutil.clear_cache`. `make provision` does this.

### `make provision` fails

Look for `Result: False` in the output: the state's `ID` and `Comment` say what went wrong.
If the `ID` is `hello_web-config-check`, nginx rejected its config, and the output has its
message. A
mistake in a template or in YAML stops the run with an `[ERROR]` message instead.

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

## Tested

These runs were made before the states moved to `../../provision/salt/formulas/`,
`apt_update` became `common_base`, the web page became a template, and `hello_web` got its
lookup table and nginx check. The code as it is now hasn't been run on a VM.

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit, VPNKit and DataKit at the
pinned commits, Salt 3008.6, `qemu-img` 11.0.1, as a normal user. The three programs and the
Ubuntu files were copied from an earlier build on the same Mac, so this project's own compile
and download weren't run:

- `make doctor`, `mise run doctor` and `make up` on a new VM
- `make bootstrap` (21 seconds), and a second time, which found Salt installed, with no Salt
  service on the system
- `make provision` (25 seconds), which published the code and installed nginx and the page,
  `make verify` returning `200 OK`, and a second `make provision`, which changed nothing
- `/var/www/example` being an ordinary folder on the guest's disk, nginx's `root` pointing at
  it, and the page having a current `Last-Modified` date
- `state.show_lowstate` listing `apt-get update` first
- `make provision` with apt's last update made to look two days old, which refreshed the
  lists, and once more, which didn't
- Without clearing the cache, a published page and a new state were both ignored, with the run
  reporting success; with it, both were applied
- `make publish` of an edited page, which reached the share and left the web page alone until
  `make provision`; then restoring the file, which `make provision` applied
- The `test=True` preview, which showed the difference and applied nothing
- A line added to the page by hand in the guest, which `make provision` removed
- Changing the config template and adding a file, which `make provision` published and
  applied, then undoing both, which also removed the added file from the share
- A failing state and a template that didn't render, each of which made `make provision` fail,
  then succeed once fixed
- A changed mount unit applied by `salt-call` alone, after which systemd had already reloaded
- Adding `ro` to the mount unit's options: after `make provision` the share was still mounted
  `rw`, and after `make reload` it was `ro`
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make halt`, publishing a change while the VM was off, `make up`, where the web page didn't
  have it yet, then `make provision`, which applied it
- `make reload`, `make doctor` with the VM running, `git fsck` on the database, which reported
  nothing, and `make destroy`

Not tested: compiling and downloading from this folder; `make purge`; `mise run deps` and
`mise run setup`; the `halt` fallback that kills HyperKit; killing DataKit; pushing to the
`master` branch from a clone; another `docroot` in this folder; large state trees;
`HTTP_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE` overrides; another `SALT_VERSION`; a run longer
than a few minutes; any VPN software on the Mac; and any Mac other than the one above. The
timings are from single runs.
