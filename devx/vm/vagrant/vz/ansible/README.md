# Vagrant, vfkit and Ansible on macOS

This project uses Vagrant to create an Ubuntu virtual machine and Ansible to configure it.
Vagrant runs the VM with Apple's Virtualization framework through the
[vagrant-vz](https://github.com/darkn3rd/vagrant-vz) provider plugin, which drives
[vfkit](https://github.com/crc-org/vfkit). The playbook sets up a small web server so
there is something to see once the VM is configured.

## Requirements

- macOS 13 or later
- [Vagrant](https://developer.hashicorp.com/vagrant)
- [vfkit](https://github.com/crc-org/vfkit)
- `qemu-img`, from QEMU, which the plugin uses once to convert the box's disk
- The `vagrant-vz` plugin
- [Ansible](https://docs.ansible.com/)

Both Apple Silicon and Intel Macs are supported. The box is published for arm64 and amd64,
and Vagrant picks the one that matches your Mac. The steps below were last run end to end
on an Intel Mac with macOS 26.6.2, vfkit 0.6.4, Vagrant 2.4.9 and vagrant-vz 0.1.0.

Install them with Homebrew and Vagrant:

```bash
brew install --cask vagrant
brew install vfkit qemu ansible
vagrant plugin install vagrant-vz
```

Or, if you use [mise](https://mise.jdx.dev/), let it install whichever are missing:

```bash
mise run deps
```

Then check that everything is in place:

```bash
make doctor
```

## Files

| File | Purpose |
| --- | --- |
| `Vagrantfile` | Defines the VM: the box, CPUs, memory, synced folder and provisioner |
| `playbook.yaml` | The Ansible playbook that configures the VM |
| `inventory.yaml` | The inventory for running `ansible-playbook` directly |
| `ansible.cfg` | Ansible settings |
| `site/` | The web page and web server config that the playbook copies into the VM |
| `Makefile` | Short commands for the steps below |
| `mise.toml` | The same commands as mise tasks, plus `deps` and `versions` |
| `scripts/doctor` | Checks that this Mac can run the tutorial and prints fixes |

The VM runs the [`hako/ubuntu-26.04`](https://github.com/darkn3rd/hako) box, built from
Ubuntu's official 26.04 cloud image, with 2 CPUs and 4 GiB of memory. The box isn't on
HashiCorp's registry, so the `Vagrantfile` sets `box_url` to its catalog. The project
folder is shared into the VM at `/workspace`.

## Usage

| Make | mise | Runs |
| --- | --- | --- |
| `make up` | `mise run up` | `vagrant up --provider=vz --no-provision` |
| `make up PROVISION=true` | `PROVISION=true mise run up` | `vagrant up --provider=vz --provision` |
| `make provision` | `mise run provision` | `vagrant provision` |
| `make playbook` | `mise run playbook` | `ansible-playbook playbook.yaml`, without Vagrant |
| `make verify` | `mise run verify` | `curl --include --fail` on the web page at the VM's address |
| `make url` | `mise run url` | Print the web page's address |
| `make ssh` | `mise run ssh` | `vagrant ssh`, starting in `/workspace` |
| `make status` | `mise run status` | `vagrant status` |
| `make halt` | `mise run halt` | `vagrant halt` |
| `make reload` | `mise run reload` | `vagrant reload --no-provision` |
| `make destroy` | `mise run destroy` | `vagrant destroy --force` |
| `make purge` | `mise run purge` | `vagrant box remove`, deleting the downloaded box |
| `make doctor` | `mise run doctor` | `scripts/doctor`, checking this Mac and the VM |

The first `make up` downloads the box, which takes a while. Later machines start from the
cached box; creating and provisioning a VM then takes well under a minute.

Create the VM and configure it:

```bash
make up PROVISION=true
```

Then check the page from the terminal:

```bash
make verify
```

Or print its address and open it in a browser:

```bash
make url
```

## How the VM runs

Each VM is a `vfkit` process that the plugin starts in the background. Its files live in
`.vagrant/machines/dev/vz/`:

| File | Contents |
| --- | --- |
| `disk0.img` | The VM's disk, a raw image |
| `efi-variable-store` | The VM's EFI settings |
| `vfkit.log` | vfkit's output; look here if the VM fails to start |
| `console.log` | The guest's serial console |

The box is in libvirt format, with a qcow2 disk. On the first `vagrant up` the plugin
converts that disk to a raw image, which is what the Virtualization framework boots. The
image is sparse: it reports the box's full disk size but only takes up the space the guest
has written.

The VM is on the NAT network that macOS manages for virtual machines, `192.168.64.0/24`.
It gets its address from the DHCP server built into macOS, and Vagrant connects to it
over SSH at that address.

## How provisioning works

There are two ways to run the playbook, and both put the VM in a `web` group, which is
the group the playbook targets.

### Through Vagrant

`make provision` runs `vagrant provision`. Vagrant's built-in Ansible provisioner writes
its own inventory, with the `web` group set by `ansible.groups` in the `Vagrantfile`, and
runs `ansible-playbook` from your Mac.

Plain `vagrant up` provisions a new VM on its first boot only. Here `make up` doesn't
provision unless `PROVISION=true` is set, so creating the VM and configuring it are
separate steps.

### Directly with Ansible

`make playbook` runs Ansible without Vagrant's provisioner. It does two things:

```bash
vagrant ssh-config > .vagrant/ssh.config
ansible-playbook playbook.yaml
```

`vagrant ssh-config` prints the SSH settings for the VM. `inventory.yaml` passes that file
to SSH, and `ansible.cfg` makes `inventory.yaml` the default inventory.

## Changing the configuration

Edit `site/index.html`, then run either of these:

```bash
make provision
make playbook
```

Ansible copies the new page into the VM. Because the file changed, the task notifies the
`Reload nginx` handler, which reloads the web server. Run either again without changes
and Ansible reports `changed=0`, and the handler doesn't run.

## Things to know

- **The page isn't on `localhost`.** The plugin has no `forwarded_port` support, so the
  page is served from the VM's own address. `make url` prints it. For a localhost
  address, keep this tunnel running in another terminal:

  ```bash
  vagrant ssh -- -N -L 8080:127.0.0.1:80
  ```

- **`/workspace` is shared both ways.** It uses virtiofs, so files written in the guest
  show up on the Mac right away, and the reverse. In the guest they show up as owned by
  the `vagrant` user.
- **SSH goes through `/usr/bin/nc`.** macOS Local Network privacy blocks programs that
  aren't signed by Apple, including Vagrant's own Ruby, from connecting to the VM's
  network. The plugin sets `nc` as the SSH proxy command so connections still work.
  `vagrant ssh-config` shows it as `ProxyCommand`.
- **The VM's address can change** when it's recreated. Run `make url` again after
  `make destroy` and `make up`.
- **The disk size isn't set.** It's whatever the box ships with.
- **Vagrant prints a deprecation warning** about `--inventory-file` when it runs the
  playbook. It comes from Vagrant's Ansible provisioner and doesn't affect the run.

## Cleaning up

```bash
make destroy
```

This deletes the VM. The downloaded box stays cached; to remove it as well:

```bash
make purge
```

## Troubleshooting

### Start with the doctor

```bash
make doctor
```

`scripts/doctor` checks everything the tutorial needs and changes nothing. It prints ✓,
⚠ or ✗ for each item, then a **To fix** list with the commands to run. It exits 1 if
anything failed; warnings don't fail it. `NO_COLOR=1` turns off colour. To install a
missing tool, it suggests Homebrew if you have it, else MacPorts, else the tool's install
page. It offers `mise run deps` only with Homebrew, which that task uses.

| Section | Checks |
| --- | --- |
| Platform | macOS 13 or later, hardware virtualization |
| Tools | `vagrant`, `vfkit` and its virtualization entitlement, `qemu-img`, `ansible-playbook`, and the macOS copies of `nc`, `ssh` and `curl` |
| Vagrant plugin | `vagrant-vz` is installed |
| Box | `hako/ubuntu-26.04` is downloaded; free disk space |
| Project | `Vagrantfile`, playbook, inventory and `site/` |
| VM | Its state; if it's running, its address, and whether SSH and the web page answer |

### `vfkit was not found`

The plugin looks for `vfkit` on your `PATH`. Install it with `brew install vfkit`, or set
`vz.vfkit_path` in the `Vagrantfile` to where it is.

### The VM doesn't get an address

`vagrant up` waits up to three minutes for the VM to get an address and accept SSH. If it
times out, check the guest's boot messages in `.vagrant/machines/dev/vz/console.log`,
and vfkit's output in `.vagrant/machines/dev/vz/vfkit.log`.

If the console shows a login prompt, macOS Local Network privacy may be blocking your
terminal app from reaching the VM. Allow it in System Settings under Privacy & Security,
then Local Network, quit and reopen it, and try again.

### A browser can't open the page

`make verify` uses `curl`, which macOS lets reach the VM's network. Other apps may need
permission first. If a browser can't load the page, allow it in System Settings under
Privacy & Security, then Local Network, or use the SSH tunnel above.
