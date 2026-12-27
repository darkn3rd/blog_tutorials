# HyperKit and Ansible on Intel Macs

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with Ansible. A Makefile drives every step: building HyperKit, downloading the
image, creating the disk, building the cloud-init seed, booting the VM and shutting it down.
The playbook applies two roles, which set up a small web server so there is something to see
once the VM is configured.

HyperKit is built on Apple's Hypervisor framework and is based on xhyve and bhyve. Its last
commit was in February 2022. Read [Things to know](#things-to-know) before you rely on it.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run
  on Apple Silicon. It was tested on macOS 26.6.2 with an Intel Core i5-1038NG7.
- **The Command Line Tools**, for `git`, `make` and the compiler: `xcode-select --install`.
  Full Xcode isn't needed.
- **`sudo`.** The Makefile runs HyperKit as root (see below).
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [Ansible](https://docs.ansible.com/)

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

HyperKit itself isn't in Homebrew. The first time you run `make up`, the Makefile runs
[`../../compile/Makefile`](../../compile/Makefile), which fetches the source with mise and builds it into `build/`. HyperKit's own build can also use
OCaml to read qcow2 disks, but the plain build used here doesn't need it.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Builds HyperKit, creates the disk and seed, starts and stops the VM |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `playbook.yaml` | The Ansible playbook: which roles the VM gets, `common_base` then `hello_web`, and the web page's title |
| `molecule/default/molecule.yml` | The optional Molecule scenario that `make test-vm` runs on the VM |
| `../../provision/ansible/roles/common_base/` | What every host gets first: apt's package lists, refreshed before any package is installed |
| `../../provision/ansible/roles/hello_web/` | nginx: its tasks, handler and default variables, what differs between Linux distributions in `vars/`, templates for the web page and web server config, and its Molecule test in `molecule/` |
| `inventory.yaml` | Tells Ansible how to reach the VM, in the `web` group |
| `ansible.cfg` | Ansible settings, including where the shared roles are |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds HyperKit and its `mise.toml` fetches the source; shared by the HyperKit tutorials |

`compile/` and `provision/` are outside this folder, so keep them with it if you copy it
elsewhere.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## Usage

| Make | mise | What it does |
| --- | --- | --- |
| | `mise run deps` | Install whichever tools are missing, with Homebrew |
| | `mise run setup` | `deps`, then `make compile image`: everything short of starting the VM |
| `make doctor` | `mise run doctor` | Check the setup and print fixes; changes nothing |
| `make test` | `mise run test` | Optional: run the Molecule test of `hello_web` on your Mac, without the VM. See [Testing the role](#testing-the-role) |
| `make test-vm` | `mise run test-vm` | Optional: run the playbook on the running VM twice with Molecule, and check the result. See [Testing on the VM](#testing-on-the-vm) |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build HyperKit, create or start the VM and wait for it, without the playbook |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then run the playbook |
| `make provision` | `mise run provision` | `ansible-playbook playbook.yaml` |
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
no `localhost` port to use. The address was `192.168.2.x` on the test Mac and can differ on
yours.

`CPUS`, `MEMORY` and `DISK_SIZE` can be overridden, for example `make up CPUS=4`. They apply
when the VM is created, so run `make destroy` first to change an existing VM. Only the
defaults were tested.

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
| Track the VM state | HyperKit's PID file |
| Shut down | `poweroff` over SSH, then `kill` if HyperKit is still running |

## Changing the configuration

The roles are in `../../provision/ansible/roles/`, which the HyperKit tutorials share, so a
change there applies to all of them. What is particular to this tutorial is in
`playbook.yaml`.

Edit the web page, in `../../provision/ansible/roles/hello_web/templates/index.html.j2`, or
anything else in the roles. On a VM that has been provisioned, you can first see what would
change, without changing it:

```bash
ansible-playbook playbook.yaml -e ansible_host="$(make -s url | sed 's|http://||')" --check --diff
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
| `hello_web_title` | `HyperKit` | The page's title and heading |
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
ansible-playbook playbook.yaml -e ansible_host="$(make -s url | sed 's|http://||')" -e hello_web_docroot=/var/www/other
```

The VM's address changes, so a command run without `make` has to pass it, as above. The old
folder stays in place.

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

The scenario uses this folder's `inventory.yaml` and `ansible.cfg`. `make test-vm` passes it
the VM's address, as `make provision` does. It changes the VM as `make provision` does, and
doesn't create or destroy it. It hasn't been run on a VM yet: `molecule syntax` passes, and the
rest is untested.

What it doesn't cover:

- **Values set in `playbook.yaml`.** The verify step loads `hello_web`'s own values, as the
  role does, and doesn't see the playbook's. It compares the page nginx serves with the file
  the role wrote, so it doesn't check the title itself.
- **Reaching the page from your Mac.** The verify step fetches the page inside the guest. `make
  verify` fetches it from your Mac.

## Things to know

- **HyperKit has to run as root.** The Makefile runs it, and the `kill` that stops it, with
  `sudo`, and nothing else, so your files stay yours. It was only tested as root. HyperKit's
  network card uses macOS's vmnet framework, and its README doesn't say whether that works
  without root.
- **HyperKit signs itself.** Its build applies an ad-hoc signature with the
  `com.apple.security.hypervisor` entitlement, which macOS needs before it lets a program use
  the Hypervisor framework. Nothing is uploaded or notarized.
- **The build uses `CFLAGS_WARN=-w`.** HyperKit's own build treats warnings as errors, and
  today's compiler produces some from its older code.
- **There's no shared folder.** HyperKit's `virtio-9p` device only connects to a separate 9P
  server that you'd have to run, so the project folder isn't mounted in the VM.
- **The VM boots a kernel directly.** HyperKit's kexec loader takes a kernel and initrd, so
  the Makefile downloads Ubuntu's separate copies of both rather than booting the disk's own
  boot loader.
- **The VM's address changes between boots and old leases pile up.** The guest asks for an
  address twice, once in the initrd and once after boot, and macOS keeps old leases in
  `/var/db/dhcpd_leases`. The Makefile picks the newest lease for the hostname `dev`, and
  looks it up when each command runs, because `make` expands a whole recipe before running
  any of it.
- **HyperKit refuses an existing PID file,** and removes its own when it exits. The Makefile
  deletes a stale one before starting.
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key.** It only opens this VM, which is reachable only
  from your Mac.

## Cleaning up

```bash
make destroy
make purge
```

`make destroy` deletes the VM. `make purge` also deletes the downloaded files and the
HyperKit build, so the next `make up` fetches and builds them again.

## Troubleshooting

### `No route to host` when connecting to the VM

If `ping` or `ssh` to the VM's address fails with `No route to host` while the guest is
running, check whether it works as root:

```bash
sudo ping -c 3 "$(make -s url | sed 's|http://||')"
```

On the test Mac, a program that wasn't running as root couldn't reach a VM on the vmnet
network until **Local Network** access was turned on for the terminal app in System
Settings, Privacy & Security, Local Network, and the app was restarted. That setting is the
likely cause, but it wasn't isolated from the restart.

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

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit at the pinned commit,
Ansible core 2.21, `qemu-img` 11.0.1, from a terminal that could reach the VM (see
[Troubleshooting](#troubleshooting)). HyperKit and the Ubuntu files were copied from an
earlier build on the same Mac:

- `make doctor` and `make up` on a new VM
- `make provision` (34 seconds), after which the guest had received 36 MB since it booted,
  `make verify` returning `200 OK`, and a second `make provision`, which reported `changed=0`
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
- `make doctor` with the VM running, and `make destroy` after `make halt`

The `nginx -t` check was added to `hello_web` after these runs, and has not been run in this
tutorial.

An earlier version of this project, without roles, was also tested:

- Building HyperKit with `../../compile`, which signs it
- A fresh `make up PROVISION=true`, which took 71 seconds with the build and downloads done,
  and the guest disk grown to 19 GB
- `make destroy` on a running VM, which killed HyperKit with `sudo` and left no process behind
- On macOS 26.6.2: the guest staying up through 3 minutes idle, `mise run deps` and
  `mise run versions`

Not tested: the downloads, because the image, kernel and initrd were copied into `images/`
instead; `make purge`; the `halt` fallback that kills HyperKit; running without root; changing
`CPUS`, `MEMORY` or `DISK_SIZE`; a longer run than a few minutes; and any Mac other than the
one above. The timings are from single runs.
