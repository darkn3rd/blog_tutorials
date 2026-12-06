# HyperKit, gvproxy and Ansible on Intel Macs, without root

This project runs an Ubuntu 26.04 virtual machine with
[HyperKit](https://github.com/moby/hyperkit), a small hypervisor for Intel Macs, and configures
it with Ansible. Nothing runs as root.

HyperKit's usual network card uses macOS's vmnet framework, which needs `sudo`. HyperKit also
has a `virtio-vpnkit` card, which sends the guest's Ethernet frames over a Unix socket.
[gvproxy](https://github.com/containers/gvisor-tap-vsock) listens on that socket and runs as
you. It gives the guest DHCP, DNS and internet access, and forwards ports on `localhost` to
the guest.

A Makefile drives every step: building HyperKit, downloading gvproxy and the image, creating
the disk, building the cloud-init seed, starting and stopping both. The playbook applies two
roles, which set up a small web server so there is something to see once the VM is configured.

HyperKit's last commit was in February 2022. Read [Things to know](#things-to-know) before you
rely on this.

## Requirements

- **An Intel Mac.** HyperKit runs x86-64 guests on the Hypervisor framework, so it doesn't run on
  Apple Silicon. It was tested on macOS 26.7.3 with an Intel Core i5-1038NG7.
- **The Command Line Tools**, for `git`, `make` and the compiler:
  `xcode-select --install`. Full Xcode isn't needed.
- [QEMU](https://www.qemu.org/), only for `qemu-img`, which converts the image to the raw
  format HyperKit reads
- [Ansible](https://docs.ansible.com/)
- [mise](https://mise.jdx.dev/), which the Makefiles use to download things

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
| `Makefile` | Builds, creates the disk and seed, starts and stops HyperKit and gvproxy |
| `cloud-init/` | The guest's first-boot settings: user, SSH key and hostname |
| `playbook.yaml` | The Ansible playbook: which roles the VM gets, `common_base` then `hello_web`, and the web page's title |
| `molecule/default/molecule.yml` | The optional Molecule scenario that `make test-vm` runs on the VM |
| `../../provision/ansible/roles/common_base/` | What every host gets first: apt's package lists, refreshed before any package is installed |
| `../../provision/ansible/roles/hello_web/` | nginx: its tasks, handler and default variables, what differs between Linux distributions in `vars/`, templates for the web page and web server config, and its Molecule test in `molecule/` |
| `inventory.yaml` | Tells Ansible how to reach the VM, on a `localhost` port, in the `web` group |
| `ansible.cfg` | Ansible settings, including where the shared roles are |
| `mise.toml` | `deps`, `versions` and the Ubuntu downloads, plus tasks that run the Makefile |
| `scripts/doctor` | Checks the Mac, the downloads, the build and the VM, and prints fixes |
| `../../compile/` | Builds HyperKit and downloads gvproxy |

`compile/` and `provision/` are outside this folder, so keep them with it if you copy it
elsewhere.

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk.

## How the pieces connect

| What the VM needs | How it gets it |
| --- | --- |
| A network card | HyperKit's `virtio-vpnkit` card connects to gvproxy through `.vm/net.sock` |
| An address | gvproxy's DHCP server gives it `192.168.127.2` |
| Internet access, for `apt` | gvproxy makes the guest's connections for it, as your user |
| SSH from your Mac | gvproxy forwards `localhost:2222` to port 22 in the guest |
| The web page on `localhost` | The Makefile asks gvproxy, through `.vm/api.sock`, to forward `localhost:8080` to port 80 |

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
| `make compile` | `mise run compile` | Compile HyperKit and download gvproxy |
| `make image` | `mise run image` | Download Ubuntu and prepare the VM's disk and seed |
| `make up` | `mise run up` | Create or start the VM and wait for it, without the playbook |
| `make up PROVISION=true` | `PROVISION=true mise run up` | The same, then run the playbook |
| `make provision` | `mise run provision` | `ansible-playbook playbook.yaml` |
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
every later `make` command. Only the defaults were tested.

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
| `hello_web_title` | `HyperKit`, which `playbook.yaml` sets to `HyperKit and gvproxy` | The page's title and heading |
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

The scenario uses this folder's `inventory.yaml` and `ansible.cfg`. `make test-vm` passes it
`SSH_PORT`, as `make provision` does. It changes the VM as `make provision` does, and doesn't
create or destroy it. It hasn't been run on a VM yet: `molecule syntax` passes, and the rest is
untested.

What it doesn't cover:

- **Values set in `playbook.yaml`.** The verify step loads `hello_web`'s own values, as the
  role does, and doesn't see the playbook's. It compares the page nginx serves with the file
  the role wrote, so it doesn't check the title itself.
- **Reaching the page from your Mac.** The verify step fetches the page inside the guest. `make
  verify` fetches it from your Mac.

## Things to know

- **Nothing runs as root.** HyperKit needs the `com.apple.security.hypervisor` entitlement to use
  the Hypervisor framework, and its own build signs it with that. Only the vmnet network
  card needed root, and this project doesn't use it.
- **The guest can reach services on your Mac's `localhost`.** gvproxy maps `192.168.127.254`
  in the guest to `127.0.0.1` on your Mac. Don't run a guest you don't trust beside services
  that only rely on being on `localhost`.
- **If gvproxy stops while the VM runs, the VM is lost until you restart it.** The card presses
  the guest's power button and the guest shuts down, but HyperKit stays running. Run
  `make reload`.
- **A reboot inside the guest stops HyperKit.** Run `make up` again.
- **The card's UUID is not arbitrary.** gvproxy maps the UUID in `NIC_UUID` to the MAC address
  that has the DHCP lease for `192.168.127.2`, where it forwards SSH. With another UUID,
  gvproxy's source shows the guest would get a random MAC address, so SSH wouldn't reach it.
  That wasn't tried.
- **gvproxy is stopped with `SIGKILL`.** In testing it didn't exit on `SIGTERM` while listening
  for this kind of card. It keeps no state.
- **Socket paths are limited to 103 characters** by macOS, and gvproxy needs absolute ones. If
  this folder's path is too long, `make up` says so.
- **There's no shared folder.** HyperKit's `virtio-9p` device needs a separate 9P server.
- **cloud-init runs once per VM.** Changes to `cloud-init/` apply after `make destroy up`.
- **`.vm/` holds the VM's private SSH key.** It only opens this VM.

## Cleaning up

```bash
make destroy
make purge
```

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

## Tested

On macOS 26.7.3, an Intel Core i5-1038NG7, Ubuntu 26.04.1, HyperKit at the pinned commit,
gvproxy v0.9.1, Ansible core 2.21, `qemu-img` 11.0.1, as a normal user. The two programs and
the Ubuntu files were copied from an earlier build on the same Mac:

- `make doctor` and `make up` on a new VM
- `make provision` (37 seconds), after which the guest had received 37 MB since it booted,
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
- `make doctor` with the VM running, and `make destroy`

The `nginx -t` check was added to `hello_web` after these runs, and has not been run in this
tutorial.

An earlier version of this project, without roles, was also tested:

- Building HyperKit and downloading and checking gvproxy
- A busy web port, which stops `make up` with a message
- Killing gvproxy under a running VM: the guest shut down and HyperKit stayed until
  `make destroy` killed it
- A reboot inside the guest, which stopped HyperKit, and `make up` afterwards
- `mise run doctor` and `mise run versions`
- Starting with no `images/` or `build/`: `make up` downloaded everything and compiled
  HyperKit in 2 and a half minutes, and `make purge` removed `images/` and `build/`
- A file written in the guest surviving `make halt`, `make purge` and `make up`, which
  downloaded the image again

Not tested: booting an existing disk with a newer kernel than it was made with;
`mise run deps`; changing `HTTP_PORT`, `SSH_PORT`, `CPUS`, `MEMORY` or `DISK_SIZE`; a run
longer than a few minutes; any VPN software on the Mac; and any Mac other than the one above.
