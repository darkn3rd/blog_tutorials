# HyperKit, VPNKit and Ansible on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with Ansible. Nothing runs as root. HyperKit's usual network card uses macOS's
vmnet framework, which needs `sudo`. This project uses two other pieces instead:

- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages. It runs as you, and translates the guest's traffic into
  ordinary socket calls.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so Ansible and `ssh` can get in.

A Makefile drives every step: building HyperKit and VPNKit, downloading the image, creating the
disk, building the cloud-init seed, starting and stopping everything. The playbook applies two
roles, which set up a small web server so there is something to see once the VM is configured.

HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before you
rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon. It was tested on macOS 26.6.2 with an Intel Core i5-1038NG7.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
  Full Xcode isn't needed.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [Ansible](https://docs.ansible.com/)
- [opam](https://opam.ocaml.org/) and `pkg-config`, to build VPNKit, which is written in OCaml.
  VPNKit's README also lists `wget` and `dylibbundler`. All four were installed when it was
  built here, so it's unknown whether it needs the last two.

- [mise](https://mise.jdx.dev/), which the Makefiles use to download and set things up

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
builds them into `build/`. Setting up VPNKit installs an OCaml compiler and libraries there, not into
your home folder.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds HyperKit and VPNKit, creates the disk and seed, starts and stops everything |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `playbook.yaml` | The Ansible playbook: which roles the VM gets, `common_base` then `hello_web`, and the web page's title |
| `molecule/default/molecule.yml` | The optional Molecule scenario that `make test-vm` runs on the VM |
| `../../provision/ansible/roles/common_base/` | What every host gets first: apt's package lists, refreshed before any package is installed |
| `../../provision/ansible/roles/hello_web/` | nginx: its tasks, handler and default variables, what differs between Linux distributions in `vars/`, templates for the web page and web server config, and its Molecule test in `molecule/` |
| `inventory.yaml` | Tells Ansible how to reach the VM, through the vsock socket, in the `web` group |
| `ansible.cfg` | Ansible settings, including where the shared roles are |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds HyperKit and VPNKit and its `mise.toml` fetches and sets up; shared by the HyperKit tutorials |

`compile/` and `provision/` are outside this folder, so keep them with it if you copy it
elsewhere.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` | The guest's network card connects to VPNKit through `.vm/ethernet.sock`. VPNKit gives the guest `192.168.65.3` and makes its connections for it. |
| SSH from your Mac | HyperKit's `virtio-sock` device creates `.vm/vsock/guest.00000016`, a socket that connects to port 22 on the guest's vsock. Ubuntu's systemd listens there on its own, and `nc -U` is the SSH proxy. |
| The web page on `localhost` | `ssh -L` forwards `localhost:8080` to port 80 in the guest, through the same socket. |

The guest has no address on your network, so nothing else on your network can reach it.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make test` | `mise run test` | Optional: run the Molecule test of `hello_web` on your Mac, without the VM. See [Testing the role](#testing-the-role) |
| `make test-vm` | `mise run test-vm` | Optional: run the playbook on the running VM twice with Molecule, and check the result. See [Testing on the VM](#testing-on-the-vm) |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit and VPNKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build HyperKit and VPNKit, create or start the VM and wait for it, without the playbook |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then run the playbook |
| `make provision` | `mise run provision` | `ansible-playbook playbook.yaml` |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether VPNKit and the port forward are running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s, then stop VPNKit and the port forward |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop everything and delete `.vm/`, keeping the downloaded files and the builds |
| `make purge` | `mise run purge` | Delete the downloaded files and the builds |

The first `make up` builds HyperKit, which takes about a minute, and VPNKit, which took
about 9 minutes on the test Mac and leaves about 1.2 GB in `build/`. It also downloads the
Ubuntu cloud image, about 820 MB, plus its kernel and initrd, about 90 MB, into `images/`. It
never asks for a password.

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

## What the Makefile does

| Job | How |
| --- | --- |
| Get HyperKit | `compile/mise.toml` clones it at a pinned commit, and `compile/Makefile` builds it with `make`, which also signs it |
| Get VPNKit | `compile/mise.toml` clones it and sets up `opam` in `build/`, and `compile/Makefile` builds it with `dune` |
| Get the image | `mise run download`: `curl`, then check it against Ubuntu's `SHA256SUMS` |
| Get the kernel and initrd | The same, from the image's `unpacked/` folder, because HyperKit boots a kernel directly |
| Create the disk | `qemu-img` converts the image to raw and grows it to 20 GiB |
| Set up the guest user | A generated SSH key and a cloud-init seed ISO made with `hdiutil` |
| Start the network | `vpnkit --ethernet .vm/ethernet.sock`, in the background |
| Boot | `hyperkit`, with the kernel and initrd, a virtio disk, the VPNKit network card, the vsock device and the seed ISO |
| Know when it's ready | Poll SSH through the vsock socket, then `cloud-init status --wait` |
| Reach the web page | An `ssh -L` tunnel from `localhost:8080` to the guest's port 80 |
| Track the VM state | PID files for HyperKit, VPNKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running |

## Changing the configuration

The roles are in `../../provision/ansible/roles/`, which the HyperKit tutorials share, so a
change there applies to all of them. What is particular to this tutorial is in
`playbook.yaml`.

Edit the web page, in `../../provision/ansible/roles/hello_web/templates/index.html.j2`, or
anything else in the roles. On a VM that has been provisioned, you can first see what would
change, without changing it:

```bash
ansible-playbook playbook.yaml --check --diff
```

Then apply it:

```bash
make provision
```

Ansible writes the new page into the VM. Because the file changed, the task notifies the
`Reload nginx` handler, which reloads the web server. Run `make provision` again without
changes and Ansible reports `changed=0`, and the handler doesn't run. When apt's package lists
are over a day old, refreshing them counts as one change.

Ansible also corrects drift: if a file it manages is edited in the guest, the next
`make provision` puts it back. To roll back, restore the old version of the file and run
`make provision` again.

`hello_web` runs `nginx -t` on every `make provision`. If nginx rejects its config, the run
fails, and keeps failing until the config is fixed. Meanwhile nginx keeps running with the old
config, but it can't restart while the bad file is on disk. `--check` skips this test.

Two variables set what the page says and where it goes:

| Variable | Default | Sets |
| --- | --- | --- |
| `hello_web_title` | `HyperKit`, which `playbook.yaml` sets to `HyperKit and VPNKit` | The page's title and heading |
| `hello_web_docroot` | `/var/www/example` | The folder the page is served from, and nginx's `root` |

More variables name what differs between Linux distributions: `hello_web_package`,
`hello_web_service`, `hello_web_config` (where the server block goes), `hello_web_config_link`
(the link that turns it on, `''` for none) and `hello_web_remove` (the stock sites to remove).
The role's `vars/default.yaml` gives the last three their values, and `vars/Debian.yaml`, which
the `os_family` fact picks for Ubuntu, changes them. A value set in `playbook.yaml`, the
inventory or with `-e` overrides both, a list included. Only Ubuntu has been run, and
`common_base` uses apt.

Override the folder in `playbook.yaml`, the inventory or on the command line:

```bash
ansible-playbook playbook.yaml -e hello_web_docroot=/var/www/other
```

The old folder stays in place.

## Testing the role

[Molecule](https://docs.ansible.com/projects/molecule/) tests `hello_web` on your Mac, without
the VM and without changing anything. The test is optional: the tutorial runs without it, and
without Molecule on your Mac.

Install Molecule, which Homebrew packages with the `ansible` formula this tutorial already
uses:

```bash
mise run test-deps
```

Then run the test:

```bash
make test
```

The test, in `../../provision/ansible/roles/hello_web/molecule/default/`, checks what the
role's variables resolve to. Its inventory has three made-up hosts, all on your Mac: Ubuntu;
Rocky Linux, which has no file in `vars/` and keeps the values in `vars/default.yaml`; and
Ubuntu with every variable set in the inventory, an empty list and `''` included. For each,
`verify.yml` sets the `os_family` fact, runs the role's `tasks/vars.yaml` and compares each
variable with the host's `expected` values. Molecule runs only its verify step, since there is
nothing to create, converge or destroy.

`make test` runs `molecule test` in the role's folder. To use another command, run `make test
MOLECULE='...'`. Molecule's own docs install it with pip, along with `ansible-core`. The test
has been run with Molecule 26.12.0 installed that way; Homebrew's hasn't been tried.

What the test doesn't cover:

- **The rest of the role.** It runs only `tasks/vars.yaml`: nothing is installed, written or
  started, and the `nginx -t` check doesn't run. `make provision` and `make verify` show that
  they work.
- **The guest's facts.** The test sets only `os_family`, `Debian` for Ubuntu, which is what
  `tasks/vars.yaml` reads. The install task's choice between apt and another package manager,
  by the `pkg_mgr` fact, isn't tested.
- **Other distributions.** Rocky Linux shows the values a family without its own file in
  `vars/` gets, not that nginx installs or runs there.

## Testing on the VM

`make test-vm` runs this tutorial's Molecule scenario, in `molecule/default/`, on the running
VM. Like the test above, it's optional and needs Molecule (`mise run test-deps`). Start the VM,
then run it:

```bash
make up
```

```bash
make test-vm
```

It has three steps:

- **converge** runs `playbook.yaml`, as `make provision` does.
- **idempotence** runs it again, and fails if any task reports a change: a second run should
  find nothing to do.
- **verify** runs `../../provision/ansible/roles/hello_web/molecule/vm/verify.yml` in the guest.
  It checks that nginx accepts its config, is running and starts on boot, that the site's link
  points to its config, that the stock site is gone, and that nginx serves the page
  `hello_web` wrote.

The scenario uses this folder's `inventory.yaml` and `ansible.cfg`. It changes the VM as `make
provision` does, and doesn't create or destroy it. It hasn't been run on a VM yet: `molecule
syntax` passes, and the rest is untested.

What it doesn't cover:

- **Values set in `playbook.yaml`.** The verify step loads `hello_web`'s own values, as the
  role does, and doesn't see the playbook's. It compares the page nginx serves with the file
  the role wrote, so it doesn't check the title itself.
- **Reaching the page from your Mac.** The verify step fetches the page inside the guest. `make
  verify` fetches it from your Mac.

## Things to know

- **Nothing runs as root.** HyperKit needs the `com.apple.security.hypervisor` entitlement
  to use the Hypervisor framework, and its own build signs it with that. It doesn't need
  root for that. Only the vmnet network card did, and this project doesn't use it.
- **VPNKit can't forward a host port to the guest by itself.** Its port forwarding is driven
  by programs running inside the guest, as it is in Docker Desktop. So the web page reaches
  your Mac through an `ssh -L` tunnel instead.
- **SSH over vsock relies on Ubuntu's systemd.** The guest's `systemd-ssh-generator` creates
  `sshd-vsock.socket` when it sees a vsock device, which is why nothing in `cloud-init/` sets
  it up. The console log shows it: `Listening on sshd-vsock.socket`. Another distribution may
  not do this.
- **VPNKit's build is the slow part,** and it is pinned to a commit with `VPNKIT_REF`. The
  Makefile turns off opam's build sandbox with `--disable-sandboxing`, because that is how
  the build was tested. Remove it with `make OPAM_INIT_FLAGS= build/vpnkit` if you want
  opam's sandbox, but that wasn't tested.
- **The build uses `CFLAGS_WARN=-w` for HyperKit.** Its own build treats warnings as errors,
  and today's compiler produces some from its older code.
- **There's no shared folder.** HyperKit's `virtio-9p` device only connects to a separate 9P
  server that you'd have to run, so the project folder isn't mounted in the VM.
- **The guest's address was `192.168.65.3` in every test.** VPNKit hands out addresses
  starting there, so there's no lease file to read. Nothing in this project needs the address,
  because SSH uses the socket and the web page uses the tunnel.
- **The sockets use relative paths** because a Unix socket path can't be much longer than
  100 characters. Run `make` from this folder, and keep the folder's path short if you use
  absolute paths of your own.
- **HyperKit refuses an existing PID file,** and removes its own when it exits. The Makefile
  deletes a stale one before starting.
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key.** It only opens this VM, which only your Mac can
  reach.

## Cleaning up

```bash
make destroy
make purge
```

`make destroy` deletes the VM. `make purge` also deletes the downloaded files and both builds,
so the next `make up` fetches and builds them again, including the long VPNKit build.

## Troubleshooting

### SSH doesn't come up

Look at the guest's console:

```bash
tail -50 .vm/console.log
```

If it stops partway through the boot and `make status` still says `running`, the guest has
frozen. Run `make destroy up`.

If the log is nearly empty, HyperKit probably didn't start, and its own error is in that log.

### The guest has no internet access

Check that VPNKit is running with `make status`, and read its log:

```bash
tail -50 .vm/vpnkit.log
```

### `Could not forward port 8080`

Something else is using the port. Check which process:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN
```

Stop it, or use another port: `make up HTTP_PORT=8081`.

### The VPNKit build fails

Run `make doctor`, then `make build/vpnkit` again to see opam's output. A failed build leaves `build/vpnkit-src` and `build/opam` behind, and the Makefile
skips the steps that already finished, so the next try should continue from there, but that
wasn't tested. `make purge` starts over.

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit and VPNKit at the pinned
commits, Ansible core 2.21, `qemu-img` 11.0.1, as a normal user. The two programs and the
Ubuntu files were copied from an earlier build on the same Mac:

- `make doctor` and `make up` on a new VM
- `make provision` (34 seconds), `make verify` returning `200 OK`, and a second
  `make provision`, which reported `changed=0`
- `make provision` with apt's last update made to look two days old, which reported
  `changed=1`, and once more, which reported `changed=0`
- An edit to the web page template, which stayed off the web server until `make provision`;
  `ansible-playbook --check --diff`, which showed the change and applied nothing; then
  restoring the file
- A line added to the page by hand in the guest, which `make provision` removed
- A change to the web server config template, which `make provision` applied and reloaded
  nginx for
- Another `hello_web_docroot` on the command line, which nginx's `root` and the page followed,
  and another `hello_web_title`
- A config that nginx rejects, which made `make provision` fail while the page stayed served,
  then succeed once fixed
- `make halt`, `make up` from a stopped VM and `make reload`, with the page served
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make doctor` with the VM running, and `make destroy`

Then, on another new VM, with the `nginx -t` check added:

- A first `make provision`, a second reporting `changed=0`, and `--check --diff`
- A config that nginx rejects, which failed at "Check the nginx config" and failed again on
  each of two more runs, with the page still served
- Restarting nginx in the guest with the bad file on disk, which failed
- Fixing the config and adding a header, which `make provision` applied, with nginx running
  again and sending the header

Earlier versions of this project, with the same Makefile, were also tested:

- `mise run doctor`
- Building HyperKit and VPNKit with `../../compile` from nothing, in 9 minutes
- Starting with no `images/` or `build/`: `make up` downloaded the Ubuntu files and compiled
  both programs in 10 and a half minutes, and `make purge` removed `images/` and `build/`
- A newer image no longer overwriting an existing disk, with a small stand-in image only
- On macOS 26.6.2: the guest staying up through 3 minutes idle, and `mise run deps`

Not tested: booting an existing disk with a newer kernel than it was made with; the `halt`
fallback that kills HyperKit; opam with its build sandbox turned on; `HTTP_PORT`, `CPUS`,
`MEMORY` or `DISK_SIZE` overrides; resuming a failed VPNKit build; a longer run than a few
minutes; any VPN software on the Mac; and any Mac other than the one above. The timings are
from single runs.
