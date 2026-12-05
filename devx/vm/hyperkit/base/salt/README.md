# HyperKit and Salt on Intel Macs

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with [Salt](https://saltproject.io/). A Makefile drives every step: building
HyperKit, downloading the image, creating the disk, building the cloud-init seed, booting the
VM and shutting it down. The states set up a small web server so there is something to see
once the VM is configured.

Salt runs inside the guest, without a master, as `salt-call --local`: there is no Salt server,
and your Mac needs no Salt. `make bootstrap` installs Salt in the guest, `rsync` copies the
states and the formulas they use there, and `salt-call` applies them.

HyperKit is built on Apple's Hypervisor framework and is based on xhyve and bhyve. Its last
commit was in February 2022. Read [Things to know](#things-to-know) before you rely on it.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
  Full Xcode isn't needed.
- **`sudo`.** The Makefile runs HyperKit as root (see below).
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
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

HyperKit itself isn't in Homebrew. The first time you run `make up`, the Makefile runs
[`../../compile/Makefile`](../../compile/Makefile), which fetches the source with mise and
builds it into `build/`.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds HyperKit, creates the disk and seed, starts and stops the VM, installs Salt and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `salt/top.sls` | What the VM gets: the `common_base` and `hello_web` formulas |
| `salt/pillar/` | This tutorial's settings for the formulas: the web page's title and note |
| `scripts/install-salt.sh` | Installs Salt in the guest; `make bootstrap` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds HyperKit and its `mise.toml` fetches the source |
| `../../provision/salt/formulas/common_base/` | Refreshes apt's package lists, before every other state |
| `../../provision/salt/formulas/hello_web/` | nginx: its states, settings, and templates for the web page and the web server config |

The last rows are outside this folder: `make sync` needs the formulas, and the build needs
`compile/`. If you copy this tutorial elsewhere, keep `compile/` and `provision/` with it, two
folders up, as they are here.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build HyperKit, create or start the VM and wait for it, without Salt |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make bootstrap` | `mise run bootstrap` | Install Salt in the guest, if it isn't there |
| `make sync` | `mise run sync` | `rsync` `salt/` and the formulas into the guest |
| `make provision` | `mise run provision` | `make bootstrap sync`, then apply the states in the guest |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and the VM's address |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop HyperKit and delete `.vm/`, keeping the downloaded files and the HyperKit build |
| `make purge` | `mise run purge` | Delete the downloaded files and the HyperKit build |

The first `make up` builds HyperKit, which takes about a minute, and downloads the Ubuntu
cloud image, about 820 MB, plus its kernel and initrd, about 90 MB, into `images/`. It asks
for your password once, when it starts the VM.

Create the VM and configure it:

```bash
make up PROVISION=true
```

Then open the address that `make url` prints, or check it from the terminal:

```bash
make verify
```

The VM gets its own address from macOS, on a network that only your Mac can reach, so there's
no `localhost` port to use.

`CPUS`, `MEMORY` and `DISK_SIZE` can be overridden, for example `make up CPUS=4`. They apply
when the VM is created, so run `make destroy` first to change an existing VM.

## What the Makefile does

| Job | How |
| --- | --- |
| Get HyperKit | `compile/mise.toml` clones it at a pinned commit, and `compile/Makefile` builds it with `make`, which also signs it |
| Get the image | `mise run download`: `curl`, then check it against Ubuntu's `SHA256SUMS` |
| Get the kernel and initrd | The same, from the image's `unpacked/` folder, because HyperKit boots a kernel directly |
| Create the disk | `qemu-img` converts the image to raw and grows it to 20 GiB |
| Set up the guest user | A generated SSH key and a cloud-init seed ISO made with `hdiutil` |
| Boot | `sudo hyperkit`, with the kernel and initrd, a virtio disk and network card, and the seed ISO |
| Find the VM | Read its address from macOS's DHCP lease file, by the hostname `dev` |
| Know when it's ready | Poll SSH, then `cloud-init status --wait` |
| Install Salt | In the guest: `curl` the pinned `salt-common` package, check its SHA-256 and `apt-get install` it |
| Configure | `rsync` to the VM's address, then `sudo salt-call --local --file-root=/home/ubuntu/salt --pillar-root=/home/ubuntu/salt/pillar state.apply` in the guest |
| Track the VM state | HyperKit's PID file |
| Shut down | `poweroff` over SSH, then `kill` if HyperKit is still running |

## The formulas

The states are two formulas, shared with the other HyperKit tutorials in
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
- **Pillar values quoted** with Salt's `yaml_dquote` filter, so a title with quotes or a colon
  can't break the YAML.

Only Ubuntu has been run. `osfamilymap.yaml` has an entry only for Debian, which covers Ubuntu,
and `common_base` uses `apt`.

## Changing the configuration

Edit the web page's title or note in `salt/pillar/hello_web.sls`, then run:

```bash
make provision
```

`rsync` copies the change into the guest, and Salt writes the new page. Salt lists every state,
shows what each one changed under `Changes:`, and counts them at the end, as in
`Succeeded: 9 (changed=1)`. Run it again without changes and nothing is counted as changed. When
apt's package lists are over a day old, refreshing them counts as one change. A change to the
web server config also reloads nginx, once `nginx -t` accepts it.

To see what Salt would change before it does, copy the states, then log in:

```bash
make sync
```

```bash
make ssh
```

and in the guest:

```bash
sudo salt-call --local --file-root=/home/ubuntu/salt --pillar-root=/home/ubuntu/salt/pillar state.apply test=True
```

Salt shows the differences and applies nothing.

Salt also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back. To roll back, restore the old version of the file and run
`make provision` again.

The page is served from `/var/www/example`, which is also nginx's `root`. The pillar value
`hello_web:lookup:docroot` overrides it. To try another folder once, in the guest:

```bash
sudo salt-call --local --file-root=/home/ubuntu/salt --pillar-root=/home/ubuntu/salt/pillar state.apply pillar='{"hello_web": {"lookup": {"docroot": "/var/www/other"}}}'
```

The next `make provision` goes back to the default. To keep another folder, add
`docroot: /var/www/other` under `lookup` in `salt/pillar/hello_web.sls`. The old folder stays
in place.

The version of Salt is set by `SALT_VERSION`, `SALT_URL` and `SALT_SHA256` in the Makefile. Change
all three together. 3008.6 is on Salt's 3008 long-term support line; see
[Salt version support](https://docs.saltproject.io/salt/install-guide/en/latest/topics/salt-version-support-lifecycle.html).

## Things to know

- **HyperKit has to run as root.** The Makefile runs it, and the `kill` that stops it, with
  `sudo`, and nothing else, so your files stay yours. HyperKit's network card uses macOS's vmnet
  framework, and its README doesn't say whether that works without root. Inside the guest,
  Salt also runs as root, with `sudo`.
- **No Salt service runs.** `make bootstrap` installs only the `salt-common` package, which has
  `salt-call`. There's no master, and no minion service. The package carries its own Python,
  in `/opt/saltstack`.
- **HyperKit signs itself.** Its build applies an ad-hoc signature with the
  `com.apple.security.hypervisor` entitlement, which macOS needs before it lets a program use
  the Hypervisor framework. Nothing is uploaded or notarized.
- **The build uses `CFLAGS_WARN=-w`.** HyperKit's own build treats warnings as errors, and
  today's compiler produces some from its older code.
- **There's no shared folder.** HyperKit's `virtio-9p` device only connects to a separate 9P
  server that you'd have to run, so the states reach the guest by `rsync`.
- **`make sync` removes files in the guest's `/home/ubuntu/salt` that are in neither `salt/` nor
  the formulas.** Don't keep your own files there.
- **Salt notices a changed file by its modification time.** `rsync -t` carries your files' times
  into the guest, so this works.
- **apt's package lists are refreshed at most once a day.** `common_base` runs `apt-get update`
  when apt's last successful update is over a day old, and `order: first` puts it ahead of every
  other state. `hello_web` sets `refresh: false` on its package, leaving the refresh to
  `common_base`. If the repositories can't be reached, `apt-get update` still succeeds, and the
  next run tries again.
- **nginx's config is checked on every run.** `nginx -t` runs as a state only when nginx
  rejects the config, and fails the run without reloading nginx. A broken config fails every
  `make provision` until it's fixed, not only the first one.
- **The VM boots a kernel directly.** HyperKit's kexec loader takes a kernel and initrd, so
  the Makefile downloads Ubuntu's separate copies of both rather than booting the disk's own
  boot loader.
- **The VM's address changes between boots and old leases pile up.** The guest asks for an
  address twice, once in the initrd and once after boot, and macOS keeps old leases in
  `/var/db/dhcpd_leases`. The Makefile picks the newest lease for the hostname `dev`, and
  looks it up when each command runs, because `make` expands a whole recipe before running
  any of it. Other tutorials that name their VM `dev` share those leases, so run one at a time.
- **`SALT_URL` is a package for x86-64.**
- **HyperKit refuses an existing PID file,** and removes its own when it exits. The Makefile
  deletes a stale one before starting.
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key.** It only opens this VM, which is reachable only
  from your Mac.

## Cleaning up

```bash
make destroy
```

```bash
make purge
```

`make destroy` deletes the VM. `make purge` also deletes the downloaded files and the
HyperKit build, so the next `make up` fetches and builds them again.

## Troubleshooting

### `No route to host` when connecting to the VM

If `ping`, `ssh` or `rsync` to the VM's address fails with `No route to host` while the guest
is running, check whether it works as root:

```bash
sudo ping -c 3 "$(make -s url | sed 's|http://||')"
```

A program that isn't running as root may not reach a VM on the vmnet network until
**Local Network** access is turned on for the terminal app in System Settings, Privacy &
Security, Local Network, and the app is restarted.

### SSH doesn't come up

Look at the guest's console:

```bash
tail -50 .vm/console.log
```

If it stops partway through the boot and `make status` still says `running`, the guest has
frozen. Run `make destroy up`.

If the log is nearly empty, HyperKit probably didn't start, and its own error is in that log.

### Waiting for SSH takes minutes, or `make up` picks the wrong address

macOS keeps old leases for the hostname `dev`. The Makefile takes the newest, so a stale one
only wastes a few attempts. If you still hit it, check the leases:

```bash
grep -B1 -A4 'name=dev' /var/db/dhcpd_leases
```

### `make provision` fails

Look for `Result: False` in the output: the state's `ID` and `Comment` say what went wrong.
If the `ID` is `hello_web-config-check`, nginx rejected its config, and the output has its
message. A mistake in a template or in YAML stops the run with an `[ERROR]` message instead.
To see more, run it in the guest:

```bash
make ssh
```

and in the guest:

```bash
sudo salt-call --local --file-root=/home/ubuntu/salt --pillar-root=/home/ubuntu/salt/pillar state.apply -l debug
```

## Tested

Not yet run on a VM. Locally, without a VM: the doctor, `make -n` for the targets, and Salt
rendering the states as a Debian guest would.
