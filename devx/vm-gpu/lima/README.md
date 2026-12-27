# Lima VMs on macOS

[Lima](https://lima-vm.io/) runs Linux VMs on a Mac with one of several drivers, chosen
with `vmType`. The two projects here run the same Fedora 45 guest with the same
settings and differ only in that line, so they show what the driver alone changes:

| Folder | `vmType` | Runs the VM with | Guest GPU |
| --- | --- | --- | --- |
| [`vz`](vz) | `vz` | Apple's Virtualization framework | None: Vulkan and OpenGL run on the CPU, with llvmpipe |
| [`krunkit`](krunkit) | `krunkit` | krunkit (libkrun) on Apple's Hypervisor framework | virtio-gpu with Venus: Vulkan on the Mac's GPU |

Each folder stands on its own, with its own README.
