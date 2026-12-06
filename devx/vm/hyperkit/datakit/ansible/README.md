# HyperKit, VPNKit, DataKit and Ansible on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and
configures it with Ansible. Nothing on your Mac runs as root. Three programs work together,
the same three that Docker for Mac started out with:

- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, so it can reach the
  internet to install packages.
- [DataKit](https://github.com/moby/datakit) serves a Git repository on your Mac as a
  filesystem, using the 9P protocol. HyperKit's `virtio-9p` device connects the guest to it.
- HyperKit's `virtio-sock` device gives your Mac a Unix socket that reaches the guest's SSH
  server, so Ansible and `ssh` can get in.

Ansible runs on your Mac and configures the VM over SSH, as usual. It doesn't depend on
DataKit: the playbook applies three roles, one of which mounts the database in the guest, and
another of which installs nginx and the web page into `/var/www/example`. DataKit is there to
try out, with a file you commit from your Mac and read in the guest, or the other way round.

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
| `Makefile` | Builds the programs, creates the disk, seed and database, starts and stops everything, runs the playbook |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `playbook.yaml` | The Ansible playbook: which roles the VM gets, `common_base`, `datakit_mount`, then `hello_web`, and the web page's title |
| `molecule/default/molecule.yml` | The optional Molecule scenario that `make test-vm` runs on the VM |
| `../../provision/ansible/roles/common_base/` | What every host gets first: apt's package lists, refreshed before any package is installed |
| `../../provision/ansible/roles/datakit_mount/` | The systemd unit that mounts DataKit at `/mnt/db`, and the tasks that manage it |
| `../../provision/ansible/roles/hello_web/` | nginx: its tasks, handler and default variables, what differs between Linux distributions in `vars/`, templates for the web page and web server config, and its Molecule test in `molecule/` |
| `inventory.yaml` | Tells Ansible how to reach the VM, through the vsock socket, in the `web` group |
| `ansible.cfg` | Ansible settings, including where the shared roles are |
| `share/hello.txt` | A sample file, which `make publish` commits to DataKit |
| `mise.toml` | Installs tools, downloads Ubuntu and sets up (`deps`, `fetch`, `setup`), plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the builds and the VM, and prints fixes |
| `../../compile/` | Its `Makefile` builds the programs and its `mise.toml` fetches and sets up |

`compile/` and `provision/` are outside this folder, so keep them with it if you copy it
elsewhere.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| Internet access, for `apt` | The guest's network card connects to VPNKit through `.vm/ethernet.sock`. |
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
| `make test` | `mise run test` | Optional: run the Molecule test of `hello_web` on your Mac, without the VM. See [Testing the role](#testing-the-role) |
| `make test-vm` | `mise run test-vm` | Optional: run the playbook on the running VM twice with Molecule, and check the result. See [Testing on the VM](#testing-on-the-vm) |
| `make fetch` | `mise run fetch` | Download Ubuntu's image, kernel and initrd |
| `make compile` | `mise run compile` | Compile HyperKit, VPNKit and DataKit, without starting anything |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed, without starting anything |
| `make up` | `mise run up` | Build what's missing, create or start the VM and wait for it, without the playbook |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then `make provision` |
| `make publish` | `mise run publish` | Commit `share/hello.txt` to DataKit's database |
| `make provision` | `mise run provision` | `ansible-playbook playbook.yaml` |
| `make verify` | `mise run verify` | `curl` the web page |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | SSH into the VM |
| `make status` | `mise run status` | Report running, stopped or not created, and whether VPNKit, DataKit and the port forward are running |
| `make halt` | `mise run halt` | Shut the guest down, stopping HyperKit if it ignores the request for 60s, then stop the port forward, VPNKit and DataKit |
| `make reload` | `mise run reload` | `make halt`, then `make up` |
| `make destroy` | `mise run destroy` | Stop everything and delete `.vm/`, **including the database**, keeping the downloaded files and the builds |
| `make purge` | `mise run purge` | Delete the downloaded files and the builds |

The first `make up` compiles all three programs, which took about 22 minutes on the test Mac:
under a minute for HyperKit, 8 minutes for VPNKit and 14 for DataKit. `build/` ends up at about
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
| `hello_web_title` | `HyperKit`, which `playbook.yaml` sets to `HyperKit, VPNKit and DataKit` | The page's title and heading |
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

## Using the database

The web server doesn't use the database. These steps show what the mount does.

### Publish from the Mac

Edit `share/hello.txt`, then run:

```bash
make publish
```

It commits the file to the `master` branch of `.vm/db`, which works while the VM is off too.

The database is an ordinary Git repository, so you can read its history:

```bash
git -C .vm/db log --oneline
```

You can also clone it, commit and push to `master`, and the guest sees the result. A later
`make publish` keeps the other files, but replaces `hello.txt` with the one in `share/`.

### Look at it from the guest

In `make ssh`:

```bash
cat /mnt/db/branch/master/ro/hello.txt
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
| Publish | `git` commits `share/hello.txt` directly into the database |
| Configure | `ansible-playbook` on your Mac, over SSH through the vsock socket |
| Track the VM state | PID files for HyperKit, VPNKit, DataKit and the tunnel |
| Shut down | `poweroff` over SSH, then `kill` anything still running, DataKit last |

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
- **The DataKit mount.** `datakit_mount` runs in both playbook runs, so the idempotence step
  covers it, but the verify step checks only `hello_web`.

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
- **DataKit has no file times.** Every file in the mount is dated 1970. A program that decides
  by date whether a file changed, as nginx does for browser caching, can be fooled.
- **A changed mount unit takes effect at `make reload`.** Restarting the mount unmounts
  DataKit, and mounting it again fails with `mount() failed: Function not implemented` until
  then. This is why nothing in `datakit_mount` restarts it.
- **apt's package lists are refreshed at most once a day,** by the `common_base` role, when
  apt's last successful update is over a day old. A package source you add yourself isn't
  fetched until then.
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
- **VPNKit can't forward a host port to the guest by itself,** so the web page reaches your Mac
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

### The database is empty or missing in the guest

Nothing is in it until you publish. Publish, then look from the guest:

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
[Things to know](#things-to-know). If mounting fails with `Function not implemented`, the
database was unmounted while the VM was running. Run `make reload`.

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

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit, VPNKit and DataKit at the
pinned commits, Ansible core 2.21, `qemu-img` 11.0.1, as a normal user. The three programs and
the Ubuntu files were copied from an earlier build on the same Mac:

- `make doctor` and `make up` on a new VM
- `make provision` (40 seconds, which also mounted the database), `make verify` returning
  `200 OK`, and a second `make provision`, which reported `changed=0`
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
- The database mount, active and enabled; `make publish`, reading the file in the guest,
  publishing an edit and reading it again; and the mount back after `make reload`
- An interactive `make ssh`, typed by a script, where `systemctl status nginx.service` showed
  it active
- `make doctor` with the VM running, and `make destroy`

The `nginx -t` check was added to `hello_web` after these runs, and has not been run in this
tutorial.

Earlier versions of this project were also tested:

- `mise run doctor`
- The database walkthrough: the commit-from-the-guest commands and a push from a clone;
  `make publish` kept the other files, `git fsck` reported nothing, and the web server didn't
  serve the files
- Adding `ro` to the mount unit's options: after `make provision` the database was still
  mounted `rw`, and after `make reload` it was `ro`
- Publishing while the VM was off, then `make up`, with the database mounted before any
  `make provision`
- Compiling all three from nothing into `build/`: HyperKit in 20 seconds, VPNKit in 8 minutes
  and DataKit in 14 minutes; and DataKit alone with `make -C ../../compile datakit`
- Starting with no `images/` or `build/`, through to `make purge`
- Powering off from inside the guest, then `make up` and `make halt`
- Killing DataKit, which stopped the VM, then `make up`
- `mise run deps` (nothing was missing), `mise run versions`, and a command piped to
  `make ssh`
- DataKit holding no network socket, and the VM staying up for 13 minutes while the Mac was
  busy compiling
- A newer image no longer overwriting an existing disk, with a small stand-in image only

Not tested: booting an existing disk with a newer kernel than it was made with;
`mise run deps` installing anything; `mise run setup`; the `halt` fallback that kills
HyperKit; resuming a failed build; opam with its build sandbox on; `HTTP_PORT`, `CPUS`,
`MEMORY` or `DISK_SIZE` overrides; two writers committing at the same moment, or merges; large
files or many files through the mount; a run longer than about a quarter of an hour; any VPN
software on the Mac; and any Mac other than the one above. The timings are from single runs.
