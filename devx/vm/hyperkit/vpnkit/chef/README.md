# HyperKit, VPNKit and Chef on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with Chef, using [Cinc](https://cinc.sh/), the free build of Chef Infra Client.
Nothing on your Mac runs as root. HyperKit's usual network card uses macOS's vmnet framework,
which needs `sudo`. This project uses two other pieces instead:

- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages. It runs as you, and translates the guest's traffic into
  ordinary socket calls.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so `ssh` and `rsync` can get in.

Chef runs inside the guest, in **chef zero** (local) mode: there is no Chef server, and your
Mac needs no Chef. `make bootstrap` installs Cinc in the guest, `rsync` copies the cookbooks
and roles there, and `cinc-client` applies them.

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
| `Makefile` | Builds HyperKit and VPNKit, creates the disk and seed, starts and stops everything, installs Cinc and runs it |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `roles/web.json` | What the VM gets: the run list, `common_base` then `hello_web`, and the web page's title and note |
| `client.rb` | Cinc's settings for chef zero |
| `scripts/install-cinc.sh` | Installs Cinc in the guest; `make bootstrap` runs it there |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `spec/web_role_spec.rb` | A ChefSpec test of `roles/web.json` with the shared cookbooks; `make test` runs it |
| `../../compile/` | Its `Makefile` builds HyperKit and VPNKit and its `mise.toml` fetches and sets up |
| `../../provision/chef/Gemfile` | The gems the optional `make test` needs, for `bundle install` |
| `../../provision/chef/cookbooks/common_base/` | Refreshes apt's package lists, before any package is installed |
| `../../provision/chef/cookbooks/hello_web/` | nginx: its recipe, default attributes, templates for the web page and the web server config, and its ChefSpec tests in `spec/` |

The last rows are outside this folder: `make sync` needs the cookbooks, and the builds need
`compile/`. If you copy this tutorial elsewhere, keep `compile/` and `provision/` with it, two
folders up, as they are here.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` and Cinc | The guest's network card connects to VPNKit through `.vm/ethernet.sock`. |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. `nc -U` is the SSH proxy. |
| The cookbooks and roles | `rsync`, over that SSH connection, into `/home/ubuntu/chef` |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

The guest has no address on your network, so nothing else on your network can reach it.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make test` | `mise run test` | Optional: run the ChefSpec tests on your Mac, without the VM. See [Testing the cookbooks](#testing-the-cookbooks) |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit and VPNKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build HyperKit and VPNKit, create or start the VM and wait for it, without Chef |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make bootstrap` | `mise run bootstrap` | Install Cinc in the guest, if it isn't there |
| `make sync` | `mise run sync` | `rsync` `client.rb`, `roles/` and the shared cookbooks into the guest |
| `make provision` | `mise run provision` | `make bootstrap sync`, then `cinc-client` in the guest |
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
| Install Cinc | In the guest: `curl` the pinned package, check its SHA-256, then `apt-get install` it |
| Configure | `rsync`, then `sudo cinc-client --local-mode` in the guest, with the `web` role |
| Track the VM state | PID files for HyperKit, VPNKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running |

## Changing the configuration

Edit the web page's template,
`../../provision/chef/cookbooks/hello_web/templates/default/index.html.erb`, which both
Chef tutorials use, or its title and note in `roles/web.json`, then run:

```bash
make provision
```

`rsync` copies the change into the guest, and Chef writes the new page. Because the file
changed, the resource notifies `service[nginx]`, which reloads the web server. Run
`make provision` again without changes and Chef updates no resources, and nginx isn't
reloaded. When apt's package lists are over a day old, it also refreshes them.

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
  It checks that apt's lists are refreshed before nginx is installed, and that the page gets
  the role's title and note.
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

- **Nothing on your Mac runs as root.** HyperKit needs the `com.apple.security.hypervisor`
  entitlement to use the Hypervisor framework, and its own build signs it with that. Inside the
  guest, Cinc does run as root, with `sudo`.
- **`make sync` removes files in the guest's `cookbooks/` and `roles/` that you've removed
  from `roles/` or `../../provision/chef/cookbooks/`.** Don't keep your own files there.
- **apt's package lists are refreshed at most once a day,** by the `common_base` cookbook, when
  apt's last successful update is over a day old. A package source you add yourself isn't
  fetched until then.
- **VPNKit can't forward a host port to the guest by itself,** so the web page reaches your Mac
  through an `ssh -L` tunnel.
- **SSH over vsock relies on Ubuntu's systemd,** which listens on a vsock port on its own.
  Another distribution may not.
- **Cinc's package is for Ubuntu 26.04 on x86-64.** Another release or distribution needs
  another `CINC_URL`.
- **`hello_web` keeps what differs between Linux distributions in its attributes.**
  `attributes/default.rb` sets the package, the service, where the nginx config goes, its
  link and the stock sites to remove, then changes them for the `debian` platform family,
  which Ohai uses for Ubuntu. A role's `default_attributes` override any of them, but a list
  there is merged with the cookbook's: to replace `remove`, set it under
  `override_attributes`. Only Ubuntu has been run, and `common_base` uses apt.
- **The build turns off opam's sandbox** with `--disable-sandboxing`, and HyperKit's warnings
  with `CFLAGS_WARN=-w`.
- **There's no shared folder,** which is why the cookbooks are copied.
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

### Chef fails

The error is at the end of the output of `make provision`. The full report is
`/var/cache/cinc/cinc-stacktrace.out` in the guest:

```bash
make ssh
```

and in the guest:

```bash
sudo less /var/cache/cinc/cinc-stacktrace.out
```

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

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit and VPNKit at the pinned
commits, Cinc Client 19.4.46, `qemu-img` 11.0.1, as a normal user:

- `make doctor`, `mise run doctor` and `make up` on a new VM
- `make bootstrap` (23 seconds), and a second time, which found Cinc installed
- `make provision` (23 seconds), `make verify` returning `200 OK`, and a second
  `make provision`, which reported `0/9 resources updated`
- `make provision` with apt's last update made to look two days old, which refreshed the
  lists, and once more, which didn't
- `make sync` of an edited page, which left the web page alone until `make provision`; then
  restoring the file, which `make provision` applied
- A line added to the page by hand in the guest, which `make provision` removed
- Changing the config template and adding a file, which `make provision` applied, then undoing
  both, which also removed the added file from the guest, with `rsync` 3.5.2
- Another `docroot`, applied from a copy of the cookbooks in the guest: nginx's `root` and the
  page followed it
- A failing resource, which made `make provision` fail, then succeed once fixed
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make halt`, `make up` from a stopped VM, `make reload` and `make destroy`
- `make doctor` with the VM running

An earlier version of this project also ran `make up` with nothing built or downloaded, which
took 16 minutes while another OCaml build was running on the same Mac.

Not tested: `make purge`; `mise run deps` and `mise run setup`; the `halt` fallback that kills
HyperKit; `HTTP_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE` overrides; another `CINC_VERSION`; a run
longer than a few minutes; any VPN software on the Mac; and any Mac other than the one above.
The timings are from single runs.
