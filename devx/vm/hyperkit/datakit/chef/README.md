# HyperKit, VPNKit, DataKit and Chef on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with Chef, using [Cinc](https://cinc.sh/), the free build of Chef Infra Client.
Nothing on your Mac runs as root. Three programs work together:

- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages.
- [DataKit](https://github.com/moby/datakit) serves a Git repository on your Mac as a
  filesystem, using the 9P protocol. HyperKit's `virtio-9p` device connects the guest to it.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so `ssh` can get in.

Chef runs inside the guest, in **chef zero** (local) mode: there is no Chef server, and your
Mac needs no Chef. `make bootstrap` installs Cinc in the guest and mounts DataKit, which is the
**code share**. It carries `client.rb`, the cookbooks and the roles, and Chef installs
everything from them, the web page included. nginx serves `/var/www/example` on the guest's own
disk, never the share.

This is a small version of running Chef without a server, with the code on a file share:

| In a data center | Here |
| --- | --- |
| A file server, such as NFS, holding the code | DataKit |
| `git pull` on the file server | `make publish` |
| A node mounting the share | `/mnt/db` in the VM |
| The node applying the code | `cinc-client`, run by `make provision` |

**DataKit is not a shared folder.** The guest doesn't see a folder from your Mac. It sees the
commits on a Git repository's `master` branch, so a change reaches the guest only once
`make publish` or `make provision` has committed it. It takes effect when Chef applies it.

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
| `Makefile` | Builds the programs, creates the disk, seed and database, publishes, starts and stops everything, installs Cinc and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `roles/web.json` | What the VM gets: the run list, `common_base`, `datakit_mount`, then `hello_web`, and the web page's title and note |
| `client.rb` | Cinc's settings for chef zero |
| `scripts/install-cinc.sh` | Installs Cinc in the guest; `make bootstrap` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the builds and the VM, and prints fixes |
| `spec/web_role_spec.rb` | A ChefSpec test of `roles/web.json` with the shared cookbooks; `make test` runs it |
| `../../compile/` | Its `Makefile` builds the programs and its `mise.toml` fetches and sets up |
| `../../provision/chef/Gemfile` | The gems the optional `make test` needs, for `bundle install` |
| `../../provision/chef/cookbooks/common_base/` | Refreshes apt's package lists, before any package is installed |
| `../../provision/chef/cookbooks/datakit_mount/` | The systemd unit that mounts DataKit, and the recipe that manages it |
| `../../provision/chef/cookbooks/hello_web/` | nginx: its recipe, default attributes, templates for the web page and the web server config, and its ChefSpec tests in `spec/` |

The last rows are outside this folder: `make publish` and `make bootstrap` need the cookbooks,
and the builds need `compile/`. If you copy this tutorial elsewhere, keep `compile/` and
`provision/` with it, two folders up, as they are here.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` and Cinc | The guest's network card connects to VPNKit through `.vm/ethernet.sock`. |
| The database | HyperKit's `virtio-9p` device, tagged `db`, connects to DataKit through `.vm/db.sock`. The guest mounts the tag at `/mnt/db`. |
| The Chef code, web page included | The `master` branch, at `/mnt/db/branch/master/ro` |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

DataKit listens only on its socket in `.vm/`, not on a network port, and the guest has no
address on your network.

nginx doesn't read the share. Chef writes the page from the cookbook's template into
`/var/www/example`, the `docroot` attribute of `hello_web`, which also sets nginx's `root`.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make test` | `mise run test` | Optional: run the ChefSpec tests on your Mac, without the VM. See [Testing the cookbooks](#testing-the-cookbooks) |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit, VPNKit and DataKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build what's missing, create or start the VM and wait for it, without Chef |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make publish` | `mise run publish` | Commit `client.rb`, `roles/` and the shared cookbooks to DataKit's database |
| `make bootstrap` | `mise run bootstrap` | Install Cinc in the guest, if it isn't there, and mount the database |
| `make provision` | `mise run provision` | `make publish bootstrap`, then `cinc-client` in the guest |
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
| Publish | `git` commits `client.rb`, `roles/` and the shared cookbooks to `master` |
| Install Cinc | In the guest: `curl` the pinned package, check its SHA-256, then `apt-get install` it |
| Mount the database | Over SSH: install the systemd mount unit from `datakit_mount` and start it |
| Configure | `sudo cinc-client --local-mode` in the guest, with the `web` role, its settings and cookbooks on the mount |
| Track the VM state | PID files for HyperKit, VPNKit, DataKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running, DataKit last |

## Changing the configuration

Edit the web page's template,
`../../provision/chef/cookbooks/hello_web/templates/default/index.html.erb`, which both
Chef tutorials use, its title and note in `roles/web.json`, or anything else in `roles/` or
`../../provision/chef/cookbooks/`, then run:

```bash
make provision
```

It publishes the change to the share, and Chef applies it. Run it again without changes and
nothing is published, Chef updates no resources, and nginx isn't reloaded. When
apt's package lists are over a day old, it also refreshes them.

The two steps are separate, so you can watch a change being managed:

1. `make publish` puts the change on the share. The web page stays as it was, and this works
   while the VM is off too.
2. `make provision` has Chef apply it, and the web page changes.

Chef also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back.

To roll back, restore the old version of the file and run `make provision` again. The history
of what was published is in the share:

```bash
git -C .vm/db log --oneline master
```

The page is served from the `docroot` attribute of `hello_web`, `/var/www/example` by
default, which also sets nginx's `root`. To use another folder in this tutorial, add this line
to the `hello_web` block under `default_attributes` in `roles/web.json`, with a comma after the
line before it:

```json
"docroot": "/var/www/other"
```

Chef leaves the old folder in place.

The version of Cinc is set by `CINC_VERSION`, `CINC_URL` and `CINC_SHA256` in the Makefile.
Change all three together.

## Testing the cookbooks

[ChefSpec](https://github.com/chefspec/chefspec) runs the cookbooks on your Mac, in memory,
without the VM and without changing anything. It doesn't run Ohai, which tells Chef what
platform it's on: [Fauxhai](https://github.com/chefspec/fauxhai) supplies Ohai data recorded
on real hosts instead. The tests are optional: the tutorial runs without them, and without
ChefSpec on your Mac.

Install ChefSpec, which brings Chef, Fauxhai and RSpec, with Bundler and the shared Gemfile:

```bash
BUNDLE_GEMFILE=../../provision/chef/Gemfile bundle install
```

`bundle install` writes `Gemfile.lock` beside the Gemfile. Chef's gems may not support the
newest Ruby; with Homebrew's Ruby 4.0 this hasn't been tried. [Cinc
Workstation](https://cinc.sh/docs/workstation/) and Chef Workstation include ChefSpec too, with
a Ruby of their own. Then run:

```bash
make test
```

It runs two sets of tests:

- `spec/web_role_spec.rb` converges this tutorial's `roles/web.json` with the shared cookbooks.
  It checks that apt's lists are refreshed and DataKit is mounted before nginx is installed,
  that systemd is reloaded only when the mount unit changes, and that the page gets the role's
  title and note.
- `../../provision/chef/cookbooks/hello_web/spec/` tests `hello_web` on its own: on Ubuntu, with
  a role that replaces its settings, with one that adds to `remove`, and on Rocky Linux 9,
  which keeps the defaults. Its roles are in `spec/fixtures/roles/`.

`make test` uses the first of these that it finds: the Gemfile's gems, once `bundle install`
has run (`bundle exec rspec`); Cinc Workstation (`cinc exec rspec`); Chef Workstation (`chef
exec rspec`). To use another command, run `make test RSPEC='...'`.

Cinc Workstation installs with the script from its docs:

```bash
curl -L https://omnitruck.cinc.sh/install.sh | sudo bash -s -- -P cinc-workstation -v 26
```

Chef Workstation is the Homebrew cask `chef-workstation`, and asks you to accept Chef's license
the first time you use it.

What the tests don't cover:

- **Ubuntu 26.04.** Fauxhai's newest Ubuntu is 24.04, so the tests use that. The cookbooks only
  read the platform family, `debian` for both. To test against the VM's own data, save Ohai's
  JSON output in the guest, where Cinc installed it, and give the file to ChefSpec with `path:`
  in place of `platform:` and `version:`. Ohai's output describes the machine, its addresses
  and users included, so keep it out of the repository.
- **Commands.** ChefSpec doesn't run them. The tests say that `nginx -t` passes, or fails, and
  check what `hello_web` does then. Whether nginx accepts the config shows at `make provision`.
- **The guest.** Packages, services and files are only checked as Chef resources. `make
  provision` and `make verify` show that they work.

## Things to know

- **Root in the guest can rewrite the share,** and Chef runs what it finds there as root.
  DataKit asks for no password. Don't put secrets in the code.
- **`make publish` replaces the `master` branch's contents** with your `client.rb`, `roles/`
  and `../../provision/chef/cookbooks/`, whether or not you've committed them to your own
  repository.
  Commits made to that branch elsewhere stay in its history, not in its files.
- **A changed mount unit takes effect at `make reload`.** Restarting the mount unmounts
  DataKit, and mounting it again fails with `mount() failed: Function not implemented` until
  then. This is why nothing in `datakit_mount` restarts it.
- **The cookbooks mount themselves.** `datakit_mount` manages the unit that mounts DataKit, so
  `make bootstrap` installs the same unit first, or Chef couldn't read the cookbooks.
- **If DataKit stops, the VM stops with it.** HyperKit exits as soon as it loses the 9P
  connection, without shutting the guest down. This is why the Makefile starts DataKit before
  HyperKit and stops it after.
- **DataKit's repository is the `.git` folder inside the path you give it.**
- **DataKit has no file times.** Every file on the share is dated 1970. The files Chef installs
  get real dates.
- **apt's package lists are refreshed at most once a day,** by the `common_base` cookbook, when
  apt's last successful update is over a day old. A package source you add yourself isn't
  fetched until then.
- **Cinc can't write to the mount,** so `client.rb` sends its cache, ID file and node files to
  `/var/cache/cinc` and `/var/lib/cinc` in the guest. Without `chef_guid_path`, Cinc tries to
  create its ID file beside `client.rb` and fails with `Errno::E526`, which is how DataKit's
  refusal looks to Linux. Another setting that writes beside `client.rb` would fail the same way.
- **Cinc's package is for Ubuntu 26.04 on x86-64.** Another release or distribution needs
  another `CINC_URL`.
- **`hello_web` keeps what differs between Linux distributions in its attributes.**
  `attributes/default.rb` sets the package, the service, where the nginx config goes, its
  link and the stock sites to remove, then changes them for the `debian` platform family,
  which Ohai uses for Ubuntu. A role's `default_attributes` override any of them, but a list
  there is merged with the cookbook's: to replace `remove`, set it under
  `override_attributes`. Only Ubuntu has been run, and `common_base` uses apt.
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

### Chef can't find `client.rb` or a cookbook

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

### Chef fails

The error is at the end of the output of `make provision`. The full report is
`/var/cache/cinc/cinc-stacktrace.out` in the guest.

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

## Tested

These runs were made before the cookbooks moved to `../../provision/chef/`, `apt_update` became
`common_base` and the web page became a template. The code as it is now hasn't been run on a
VM.

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit, VPNKit and DataKit at the
pinned commits, Cinc Client 19.4.46, `qemu-img` 11.0.1, as a normal user:

- `make doctor`, `mise run doctor` and `make up` on a new VM
- `make bootstrap` (24 seconds), and a second time, which found Cinc installed
- `make provision` (24 seconds), which published the code and installed nginx and the page,
  `make verify` returning `200 OK`, and a second `make provision`, which published nothing and
  reported `0/13 resources updated`
- `/var/www/example` being an ordinary folder on the guest's disk, nginx's `root` pointing at
  it, and the page having a current `Last-Modified` date
- `make provision` with apt's last update made to look two days old, which refreshed the
  lists, and once more, which didn't
- `make publish` of an edited page, which reached the share and left the web page alone until
  `make provision`; then restoring the file, which `make provision` applied
- A line added to the page by hand in the guest, which `make provision` removed
- Changing the config template and adding a file, which `make provision` published and
  applied, then undoing both, which also removed the added file from the share
- A failing resource, which made `make provision` fail, then succeed once fixed
- Adding `ro` to the mount unit's options: after `make provision` the share was still mounted
  `rw`, and after `make reload` it was `ro`
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make halt`, publishing a change while the VM was off, `make up`, where the web page was
  unchanged, then `make provision`, which applied it, and `make reload`
- `make doctor` with the VM running, `git fsck` on the database, which reported nothing, and
  `make destroy`

An earlier version of this project also compiled all three programs from nothing with
`make compile`, which took 27 minutes while another OCaml build was running on the same Mac.

Not tested: `make purge`; `mise run deps` and `mise run setup`; the `halt` fallback that kills
HyperKit; killing DataKit; pushing to the `master` branch from a clone; another `docroot` in
this folder; large cookbooks, or ones with many files; `HTTP_PORT`, `CPUS`, `MEMORY` or
`DISK_SIZE` overrides; another `CINC_VERSION`; a run longer than a few minutes; any VPN
software on the Mac; and any Mac other than the one above. The timings are from single runs.
