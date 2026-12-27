# Virtual machines on macOS, Linux and Windows

Each tutorial here creates an Ubuntu virtual machine on a Mac or a Linux host,
depending on the tutorial (see [Hosts](#hosts)), with one VM tool, then configures it
with one configuration tool. The `xhyve` and `hyperkit` tutorials are for Intel Macs only.
`wsl2/gentoo/ansible` is for Windows only, and runs Gentoo instead of Ubuntu.
Folders are named by VM tool first, then by configuration tool, such as
`vagrant/virtualbox/ansible`. Every tutorial stands on its own, with its own README.

The configuration installs a small web server and copies in a page, so there is something
to check once the VM is configured. Most tutorials use Ansible. Some also have CFEngine, Chef,
Puppet or Salt versions, with [CFEngine](https://cfengine.com/), [Cinc](https://cinc.sh/),
[OpenVox](https://voxpupuli.org/openvox/) and [Salt](https://saltproject.io/); other
configuration tools go in folders next to `ansible`.

## Folders

| Folder | VM tool | Runs the VM with | Configuration |
| --- | --- | --- | --- |
| [`lima/ansible`](lima/ansible) | Lima | Apple's Virtualization framework on macOS, QEMU with KVM on Linux | Ansible |
| [`qemu/ansible`](qemu/ansible) | QEMU, from a Makefile | Apple's Hypervisor framework on macOS, KVM on Linux | Ansible |
| [`krunkit/ansible`](krunkit/ansible) | krunkit (libkrun), from a Makefile, with gvproxy for the network | Apple's Hypervisor framework | Ansible |
| [`vfkit/ansible`](vfkit/ansible) | vfkit, from a Makefile, with gvproxy for the network | Apple's Virtualization framework | Ansible |
| [`xhyve/base/ansible`](xhyve/base/ansible) | xhyve, from a Makefile, **on Intel Macs** | Apple's Hypervisor framework | Ansible |
| [`xhyve/gvproxy/ansible`](xhyve/gvproxy/ansible) | A patched xhyve with gvproxy for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Ansible |
| [`virtualbox/ansible`](virtualbox/ansible) | VirtualBox, with `VBoxManage` from a Makefile | VirtualBox | Ansible |
| [`hyperkit/base/ansible`](hyperkit/base/ansible) | HyperKit, from a Makefile, **on Intel Macs** | Apple's Hypervisor framework | Ansible |
| [`hyperkit/base/salt`](hyperkit/base/salt) | HyperKit, from a Makefile, **on Intel Macs** | Apple's Hypervisor framework | Salt |
| [`hyperkit/vpnkit/ansible`](hyperkit/vpnkit/ansible) | HyperKit with VPNKit for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Ansible |
| [`hyperkit/vpnkit/cfengine`](hyperkit/vpnkit/cfengine) | HyperKit with VPNKit for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | CFEngine |
| [`hyperkit/vpnkit/chef`](hyperkit/vpnkit/chef) | HyperKit with VPNKit for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Chef (Cinc) |
| [`hyperkit/vpnkit/puppet`](hyperkit/vpnkit/puppet) | HyperKit with VPNKit for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Puppet (OpenVox) |
| [`hyperkit/vpnkit/salt`](hyperkit/vpnkit/salt) | HyperKit with VPNKit for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Salt |
| [`hyperkit/gvproxy/ansible`](hyperkit/gvproxy/ansible) | HyperKit with gvproxy for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Ansible |
| [`hyperkit/gvproxy/salt`](hyperkit/gvproxy/salt) | HyperKit with gvproxy for the network, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Salt |
| [`hyperkit/datakit/ansible`](hyperkit/datakit/ansible) | HyperKit with VPNKit for the network and a DataKit database mounted in the VM, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Ansible |
| [`hyperkit/datakit/cfengine`](hyperkit/datakit/cfengine) | HyperKit with VPNKit for the network and a DataKit database mounted in the VM, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | CFEngine |
| [`hyperkit/datakit/chef`](hyperkit/datakit/chef) | HyperKit with VPNKit for the network and a DataKit database mounted in the VM, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Chef (Cinc) |
| [`hyperkit/datakit/puppet`](hyperkit/datakit/puppet) | HyperKit with VPNKit for the network and a DataKit database mounted in the VM, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Puppet (OpenVox) |
| [`hyperkit/datakit/salt`](hyperkit/datakit/salt) | HyperKit with VPNKit for the network and a DataKit database mounted in the VM, from a Makefile, **on Intel Macs, without root** | Apple's Hypervisor framework | Salt |
| [`libvirt/ansible`](libvirt/ansible) | libvirt, with `virsh` from a Makefile, **on Linux** | QEMU with KVM | Ansible |
| [`vagrant/virtualbox/ansible`](vagrant/virtualbox/ansible) | Vagrant | VirtualBox, Vagrant's default provider | Ansible |
| [`vagrant/qemu/ansible`](vagrant/qemu/ansible) | Vagrant with the vagrant-qemu plugin | QEMU | Ansible |
| [`vagrant/avf/ansible`](vagrant/avf/ansible) | Vagrant with the vagrant-provider-avf plugin | Apple's Virtualization framework | Ansible |
| [`vagrant/vz/ansible`](vagrant/vz/ansible) | Vagrant with the vagrant-vz plugin, which runs vfkit | Apple's Virtualization framework | Ansible |
| [`vagrant/libvirt/ansible`](vagrant/libvirt/ansible) | Vagrant with the vagrant-libvirt plugin, **on Linux** | libvirt, running QEMU with KVM | Ansible |
| [`wsl2/gentoo/ansible`](wsl2/gentoo/ansible) | WSL2, with `wsl.exe` from a Makefile, **on Windows**, running Gentoo | Hyper-V, through WSL2 | Ansible |

Apple provides two frameworks for running VMs:

- **Hypervisor framework** is the low-level one. It gives a program the Mac's CPU
  virtualization: virtual CPUs and guest memory. The program has to provide everything
  else itself, such as the disks, network and display. QEMU emulates those devices and
  uses the Hypervisor framework when it's started with `-accel hvf`. libkrun, which
  krunkit runs, is a smaller monitor on the same framework that provides only virtio
  devices.
- **Virtualization framework** is built on top of the Hypervisor framework and provides
  complete VMs: boot loaders, virtio disks and networking, and shared folders. Programs
  that use it, like Lima and vfkit, configure a VM rather than emulate its hardware.

The `qemu`, `krunkit`, `vfkit`, `xhyve`, `hyperkit` and `virtualbox`
tutorials run the VM without a VM manager, so their Makefiles do the work one would otherwise do: download the image, create
the disk, set up the user with cloud-init, boot and shut down. `vagrant/qemu` and `vagrant/virtualbox` run the
same hypervisors through Vagrant, for comparison.

Two tutorials run only on Linux, where libvirt runs QEMU with KVM.
`libvirt/ansible` has libvirt start QEMU, so its Makefile writes a domain XML file and
runs `virsh` instead of building QEMU flags. `vagrant/libvirt/ansible` uses the same
libvirt build of the box as `vagrant/qemu/ansible`.

## Hosts

| Folder | macOS | Linux | Windows |
| --- | --- | --- | --- |
| `lima/ansible` | Yes | x86_64, tested | No |
| `qemu/ansible` | Apple Silicon | x86_64, tested | No |
| `krunkit/ansible` | Apple Silicon | No | No |
| `vfkit/ansible` | Yes | No | No |
| `xhyve/base/ansible` | Intel only | No | No |
| `xhyve/gvproxy/ansible` | Intel only | No | No |
| `virtualbox/ansible` | Apple Silicon | x86_64; not tested yet | No |
| `hyperkit/base/ansible` | Intel only | No | No |
| `hyperkit/base/salt` | Intel only | No | No |
| `hyperkit/vpnkit/ansible` | Intel only | No | No |
| `hyperkit/vpnkit/cfengine` | Intel only | No | No |
| `hyperkit/vpnkit/chef` | Intel only | No | No |
| `hyperkit/vpnkit/puppet` | Intel only | No | No |
| `hyperkit/vpnkit/salt` | Intel only | No | No |
| `hyperkit/gvproxy/ansible` | Intel only | No | No |
| `hyperkit/gvproxy/salt` | Intel only | No | No |
| `hyperkit/datakit/ansible` | Intel only | No | No |
| `hyperkit/datakit/cfengine` | Intel only | No | No |
| `hyperkit/datakit/chef` | Intel only | No | No |
| `hyperkit/datakit/puppet` | Intel only | No | No |
| `hyperkit/datakit/salt` | Intel only | No | No |
| `libvirt/ansible` | No | Tested | No |
| `vagrant/virtualbox/ansible` | Yes | Should work; not tested yet | Windows 11, tested |
| `vagrant/qemu/ansible` | Yes | Not set up | No |
| `vagrant/avf/ansible` | Yes, partly; see its README | No | No |
| `vagrant/vz/ansible` | Yes | No | No |
| `vagrant/libvirt/ansible` | No | Tested | No |
| `wsl2/gentoo/ansible` | No | No | Windows 11, tested |

`qemu/ansible` and `virtualbox/ansible` keep what differs per host in
`platform/<OS>-<arch>.mk` files, which the Makefile includes. `krunkit`, `vfkit` and
`vagrant/avf` use Apple's frameworks, so they can't run on Linux. On Linux, VirtualBox
and KVM can conflict; the VirtualBox READMEs explain how to tell and what to do.

## How they work

| Folder | How the configuration runs | Web page |
| --- | --- | --- |
| `lima/ansible` | `ansible-playbook` from the host | <http://localhost:8080> |
| `qemu/ansible` | `ansible-playbook` from the host | <http://localhost:8080> |
| `krunkit/ansible` | `ansible-playbook` from the host | <http://localhost:8080> |
| `vfkit/ansible` | `ansible-playbook` from the host | <http://localhost:8080> |
| `xhyve/base/ansible` | `ansible-playbook` from the host | The VM's own address, from `make url` |
| `xhyve/gvproxy/ansible` | `ansible-playbook` from the host | <http://localhost:8080> |
| `virtualbox/ansible` | `ansible-playbook` from the host | <http://localhost:8080> |
| `hyperkit/base/ansible` | `ansible-playbook` from the host | The VM's own address, from `make url` |
| `hyperkit/base/salt` | `salt-call --local` in the guest, with the states copied by `rsync` | The VM's own address, from `make url` |
| `hyperkit/vpnkit/ansible` | `ansible-playbook` from the host, through a Unix socket | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/vpnkit/cfengine` | `cf-agent` in the guest, with the policy copied by `rsync` | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/vpnkit/chef` | Chef zero in the guest, with the cookbooks copied by `rsync` | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/vpnkit/puppet` | `puppet apply` in the guest, with the manifests copied by `rsync` | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/vpnkit/salt` | `salt-call --local` in the guest, with the states copied by `rsync` | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/gvproxy/ansible` | `ansible-playbook` from the host | <http://localhost:8080> |
| `hyperkit/gvproxy/salt` | `salt-call --local` in the guest, with the states copied by `rsync` | <http://localhost:8080> |
| `hyperkit/datakit/ansible` | `ansible-playbook` from the host, through a Unix socket | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/datakit/cfengine` | `cf-agent` in the guest, with the policy read from the DataKit mount | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/datakit/chef` | Chef zero in the guest, with the cookbooks read from the DataKit mount | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/datakit/puppet` | `puppet apply` in the guest, with the manifests read from the DataKit mount | <http://localhost:8080>, through an SSH tunnel |
| `hyperkit/datakit/salt` | `salt-call --local` in the guest, with the states read from the DataKit mount | <http://localhost:8080>, through an SSH tunnel |
| `libvirt/ansible` | `ansible-playbook` from the Linux host | The VM's own address, from `make url` |
| `vagrant/virtualbox/ansible` | Vagrant's Ansible provisioner, or `ansible-playbook` from the host | <http://localhost:8080> |
| `vagrant/qemu/ansible` | Vagrant's Ansible provisioner, or `ansible-playbook` from the host | <http://localhost:8080> |
| `vagrant/avf/ansible` | `ansible-playbook` from the host; the provider can't provision | The VM's own address, from `make url` |
| `vagrant/vz/ansible` | Vagrant's Ansible provisioner, or `ansible-playbook` from the host | The VM's own address, from `make url` |
| `vagrant/libvirt/ansible` | Vagrant's Ansible provisioner, or `ansible-playbook` from the Linux host | <http://localhost:8080> |
| `wsl2/gentoo/ansible` | `ansible-playbook` in the guest, like `ansible_local` in Vagrant | <http://localhost:8080> |

`hyperkit/base/ansible` is for Intel Macs only. It needs `sudo`, and the VM gets its own address
instead of a `localhost` port. Its README has the details. `hyperkit/base/salt` sets up the same
VM with Salt, run inside it.

`hyperkit/vpnkit/ansible` is also for Intel Macs only, and runs everything as your own user.
VPNKit gives the VM its network and a socket reaches its SSH server, so there's no `sudo`. The
cost is a build of VPNKit from source, which takes about 9 minutes. Its README has the details.
`hyperkit/gvproxy/ansible` also avoids `sudo`, with gvproxy, which is downloaded instead of built
and forwards the `localhost` ports itself; `hyperkit/gvproxy/salt` sets up the same VM with Salt.
`hyperkit/datakit/ansible` adds
[DataKit](https://github.com/moby/datakit), a Git repository on the Mac that the VM mounts as a
filesystem; Ansible doesn't depend on it, and installs the web page over SSH.
`hyperkit/vpnkit/cfengine` and `hyperkit/datakit/cfengine` set up the VPNKit and DataKit VMs
with CFEngine, `hyperkit/vpnkit/chef` and `hyperkit/datakit/chef` with Chef,
`hyperkit/vpnkit/puppet` and `hyperkit/datakit/puppet` with Puppet, and `hyperkit/vpnkit/salt`
and `hyperkit/datakit/salt` with Salt. All four run inside the VM, so the Mac needs none of them
nor Ansible. In the DataKit versions the mount carries only the code, and CFEngine, Chef,
Puppet or Salt installs the web page. The Ansible, CFEngine, Chef, Puppet and Salt tutorials
each share their roles, bundles, cookbooks, modules or formulas, in `hyperkit/provision`.
[`hyperkit/README.md`](hyperkit/README.md) compares them all.

`vagrant/avf/ansible` isn't fully tested: SSH to the VM failed in testing. Its README has the
details.

`xhyve/base/ansible` needs `sudo`, boots a pinned older xhyve commit because the newest one
freezes the guest, and has no `localhost` port or shared folder. `xhyve/gvproxy/ansible` adds
HyperKit's socket network card to that commit, so it needs no `sudo` and serves on
`localhost`. [`xhyve/README.md`](xhyve/README.md) compares the two.

## What every tutorial has

- **A VM named `dev`.** The Ansible configuration targets the `web` host group, the CFEngine
  tutorials run the bundles that `promises.cf` lists, the Chef tutorials run the `hello_web`
  cookbook, the Puppet ones apply the `hello_web` class, and the Salt ones apply the states
  that `top.sls` lists.
- **The same make targets:**

  | Target | What it does |
  | --- | --- |
  | `make up` | Create or start the VM, without applying the configuration |
  | `make up PROVISION=true` | The same, then apply the configuration |
  | `make provision` | Apply the configuration |
  | `make verify` | `curl` the web page |
  | `make ssh` | Log into the VM |
  | `make status` | Show whether the VM is running |
  | `make halt` | Shut the VM down |
  | `make reload` | Restart the VM, without provisioning unless `PROVISION=true` |
  | `make destroy` | Delete the VM, keeping the downloaded image or box |
  | `make purge` | Delete the downloaded image or box |

  The CFEngine, Chef, Puppet and Salt tutorials also have `make bootstrap`, which installs
  CFEngine, Cinc, OpenVox or Salt in the VM.

  The Ansible tutorials for Vagrant that can provision through Vagrant also have
  `make playbook`, which runs `ansible-playbook` from the host instead.
- **A `mise.toml`** with `mise run deps` to install whatever is missing, `mise run versions`,
  and a task for each make target.

## Timings

[TIMINGS.md](TIMINGS.md) has the median time of each step in each tutorial, including an
estimate of how long the image or box takes to download.

To time the tutorials yourself, run:

```bash
./bench-all.sh
```

It runs `bench.sh` in each tutorial listed in `bench.yaml`, one after another, so they all
share the same connection. Each tutorial gets one cold run, which deletes the image or box
with `make purge` first so the first `make up` includes the download, and three warm runs.
Creating the VM with `make up` and provisioning it with `make provision` are timed as
separate steps.
The results go to `<name>.timings.csv`, such as `vagrant_vbox_ansible.timings.csv`, and
`bench-all.sh` then rewrites `TIMINGS.md` from them.

- **Choose tutorials** by setting `skip: true` in `bench.yaml`, or by naming them:
  `./bench-all.sh lima_ansible vagrant_vbox_ansible`.
- **Change the number of runs** with `cold_runs` and `warm_runs` in `bench.yaml`.
- **Rewrite `TIMINGS.md`** from the existing results without running anything:
  `./bench-all.sh --report`.
- **Time one tutorial** by running `bench.sh` from its folder, for example
  `cd vagrant/virtualbox/ansible && ../../../bench.sh --cold`.

Port 8080 must be free, because each tutorial serves its page there. `bench-all.sh` needs
`yq` (`brew install yq`).

## Virtual hardware

[HARDWARE.md](HARDWARE.md) lists what the guest sees in each tutorial's VM: the
hypervisor and platform, how it boots (UEFI, legacy BIOS or direct kernel boot), the
firmware, CPU, video and GPU, OS, and the main devices, such as virtio devices and
whether they sit on PCI or MMIO.

To collect it yourself, run:

```bash
./hwinfo-all.sh
```

It goes through the tutorials in `bench.yaml`, like `bench-all.sh`. For each one it
creates the VM with `make up`, runs `hwinfo.sh` in it as root through the tutorial's
Ansible inventory, and deletes the VM with `make destroy`. The values are appended to
`hardware.tsv`, and `HARDWARE.md` is rewritten from the newest run of each tutorial.

- **Choose tutorials** by name: `./hwinfo-all.sh lima_ansible qemu_ansible`.
- **Rewrite `HARDWARE.md`** without running anything: `./hwinfo-all.sh --report`.
- **Inspect any Linux VM** by copying `hwinfo.sh` into it and running
  `sudo ./hwinfo.sh`, which prints a Markdown report.

## GPU

The tutorials here are about creating and configuring a VM, so their VMs have no GPU.
[`../vm-gpu`](../vm-gpu) gives VMs a GPU and benchmarks it.

## Planned

- CFEngine, Chef, Puppet and Salt for more VM tools
- More WSL2 distros next to `wsl2/gentoo`
