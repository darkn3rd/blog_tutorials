# HyperKit, gvproxy and Salt on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and configures
it with [Salt](https://saltproject.io/). Nothing on your Mac runs as root.

HyperKit's usual network card uses macOS's vmnet framework, which needs `sudo`. HyperKit also
has a `virtio-vpnkit` card, which sends the guest's Ethernet frames over a Unix socket.
[gvproxy](https://github.com/containers/gvisor-tap-vsock) listens on that socket and runs as
you. It gives the guest DHCP, DNS and internet access, and forwards ports on `localhost` to
the guest.

Salt runs inside the guest, without a master, as `salt-call --local`: there is no Salt server,
and your Mac needs no Salt. `make bootstrap` installs Salt in the guest, `rsync` copies the
states and the formulas they use there, and `salt-call` applies them.

HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before you
rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run on
  Apple Silicon.
- **The Command Line Tools**, for `git`, `make` and the compiler:
  `xcode-select --install`. Full Xcode isn't needed.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [mise](https://mise.jdx.dev/), which the Makefiles use to download things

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

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds, creates the disk and seed, starts and stops HyperKit and gvproxy, installs Salt and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `salt/top.sls` | What the VM gets: the `common_base` and `hello_web` formulas |
| `salt/pillar/` | This tutorial's settings for the formulas: the web page's title and note |
| `scripts/install-salt.sh` | Installs Salt in the guest; `make bootstrap` runs it there |
| `mise.toml` | `deps`, `versions` and the Ubuntu downloads, plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Builds HyperKit and downloads gvproxy |
| `../../provision/salt/formulas/common_base/` | Refreshes apt's package lists, before every other state |
| `../../provision/salt/formulas/hello_web/` | nginx: its states, settings, and templates for the web page and the web server config |

The last rows are outside this folder: `make sync` needs the formulas, and the builds need
`compile/`. If you copy this tutorial elsewhere, keep `compile/` and `provision/` with it, two
folders up, as they are here.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| A network card | HyperKit's `virtio-vpnkit` card connects to gvproxy through `.vm/net.sock` |
| An address | gvproxy's DHCP server gives it `192.168.127.2` |
| Internet access, for `apt` and Salt | gvproxy makes the guest's connections for it, as your user |
| SSH from your Mac | gvproxy forwards `localhost:2222` to port 22 in the guest |
| The states and formulas | `rsync`, over that SSH connection, into `/home/ubuntu/salt`, side by side |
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
| `make up` | `mise run up` | Create or start the VM and wait for it, without Salt |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make bootstrap` | `mise run bootstrap` | Install Salt in the guest, if it isn't there |
| `make sync` | `mise run sync` | `rsync` `salt/` and the formulas into the guest |
| `make provision` | `mise run provision` | `make bootstrap sync`, then apply the states in the guest |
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
every later `make` command.

## What the Makefile does

| Job | How |
| --- | --- |
| Get HyperKit | `compile/mise.toml` clones it at a pinned commit, and `compile/Makefile` builds it with `make`, which also signs it |
| Get gvproxy | `compile/Makefile` downloads the release and checks it |
| Get the image, kernel and initrd | `mise run download`: `curl`, then check them against Ubuntu's `SHA256SUMS` |
| Create the disk | `qemu-img` converts the image to raw and grows it to 20 GiB |
| Set up the guest user | A generated SSH key and a cloud-init seed ISO made with `hdiutil` |
| Start the network | `gvproxy`, in the background, then a request to its API to forward the web port |
| Boot | `hyperkit`, with the kernel and initrd, a virtio disk, the `virtio-vpnkit` network card and the seed ISO |
| Know when it's ready | Poll SSH on `localhost:2222`, then `cloud-init status --wait` |
| Install Salt | In the guest: `curl` the pinned `salt-common` package, check its SHA-256 and `apt-get install` it |
| Configure | `rsync`, then `sudo salt-call --local --file-root=/home/ubuntu/salt --pillar-root=/home/ubuntu/salt/pillar state.apply` in the guest |
| Track the VM state | PID files for HyperKit and gvproxy |
| Shut down | `poweroff` over SSH, then `kill` anything still running |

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

- **Nothing on your Mac runs as root.** HyperKit needs the `com.apple.security.hypervisor`
  entitlement to use the Hypervisor framework, and its own build signs it with that. Only the
  vmnet network card needed root, and this project doesn't use it. Inside the guest, Salt does
  run as root, with `sudo`.
- **No Salt service runs.** `make bootstrap` installs only the `salt-common` package, which has
  `salt-call`. There's no master, and no minion service. The package carries its own Python,
  in `/opt/saltstack`.
- **The guest can reach services on your Mac's `localhost`.** gvproxy maps `192.168.127.254`
  in the guest to `127.0.0.1` on your Mac. Don't run a guest you don't trust beside services
  that only rely on being on `localhost`.
- **If gvproxy stops while the VM runs, the VM is lost until you restart it.** The card presses
  the guest's power button and the guest shuts down, but HyperKit stays running. Run
  `make reload`.
- **A reboot inside the guest stops HyperKit.** Run `make up` again.
- **The card's UUID is not arbitrary.** gvproxy maps the UUID in `NIC_UUID` to the MAC address
  that has the DHCP lease for `192.168.127.2`, where it forwards SSH.
- **gvproxy is stopped with `SIGKILL`.** It didn't exit on `SIGTERM` while listening for this
  kind of card. It keeps no state.
- **Socket paths are limited to 103 characters** by macOS, and gvproxy needs absolute ones. If
  this folder's path is too long, `make up` says so.
- **There's no shared folder.** HyperKit's `virtio-9p` device needs a separate 9P server, so
  the states reach the guest by `rsync`.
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
- **`SALT_URL` is a package for x86-64.**
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key.** It only opens this VM.

## Cleaning up

```bash
make destroy
```

```bash
make purge
```

`make destroy` deletes the VM. `make purge` also deletes the downloads and the HyperKit build,
so the next `make up` fetches and builds them again.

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
