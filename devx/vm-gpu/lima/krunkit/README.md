# A GPU in a Lima VM with the krunkit driver on macOS

This project runs a Fedora 45 virtual machine with [Lima](https://lima-vm.io/), using
its krunkit driver (`vmType: krunkit`), and benchmarks what the guest can do with the
Mac's GPU.

krunkit runs the VM with libkrun on Apple's Hypervisor framework, and always gives the
guest a virtio-gpu that forwards Vulkan to the Mac (Venus): the guest's Mesa driver sends
Vulkan commands over virtio-gpu, libkrun replays them with virglrenderer, and MoltenVK
turns them into Metal. In the guest, Vulkan shows a device named after the Mac's GPU,
such as `Virtio-GPU Venus (Apple M1 Max)`.

It's the same VM tool as the [`krunkit`](../../krunkit) project, which runs krunkit from
a Makefile. Here Lima starts krunkit and handles the disk, cloud-init, networking, SSH
and the shared folder. [`../vz`](../vz) is the same Lima setup with Apple's
Virtualization framework instead, which gives the guest no GPU.

## Requirements

- A Mac with Apple silicon
- Lima 2.0 or later, which includes the krunkit driver, and krunkit, from Homebrew

```bash
brew install lima krunkit
```

Or, with [mise](https://mise.jdx.dev/): `mise run deps`.

## Files

| File | Purpose |
| --- | --- |
| `lima.yaml` | The VM: `vmType: krunkit`, 2 CPUs, 4 GiB of memory, a 20 GiB disk, and a provisioning script that installs the Vulkan drivers and build tools |
| `Makefile` | Downloads the image, runs `limactl`, and runs the benchmark |
| `gpu-bench.sh` | Builds llama.cpp's `llama-bench` with Vulkan and runs it on the GPU and on the CPU |
| `gpu-check.sh` | Checks what the GPU needs in the guest, from the kernel to Mesa |
| `hwinfo.sh` | Reports the virtual hardware the guest sees, GPU included |
| `mise.toml` | `deps` and `versions`, plus mise tasks that run the Makefile |

The Makefile adds the two settings that depend on the checkout: the Fedora image in
`images/`, and the project folder, mounted writable at `/workspace`.

## Usage

| make | What it does |
| --- | --- |
| `make up` | Download the image, then create or start the VM; returns once provisioning has installed the packages |
| `make gpu` | Show the virtio-gpu features and the Vulkan and OpenGL devices the guest sees |
| `make hwinfo` | Print a full report of the guest's virtual hardware |
| `make gpu-check` | Check what the GPU needs in the guest, and flag what's missing |
| `make bench` | Build `llama-bench` in the guest and run it, saving the results to `results/` |
| `make ssh` | Open a shell in `/workspace` |
| `make status` | Report the instance's status and driver |
| `make halt` | `limactl stop` |
| `make reload` | `make halt`, then `make up` |
| `make destroy` | `limactl delete`, keeping the downloaded image |
| `make purge` | Delete the downloaded image |

Each target is also a mise task, such as `mise run bench`.

```bash
make up
make gpu
make bench
```

`make gpu` shows the Venus capset and `blob_alignment`, and a Vulkan device on the Mac's
GPU:

```
[drm] features: +virgl +edid +resource_blob +host_visible
[drm] features: +context_init +blob_alignment
	deviceName         = Virtio-GPU Venus (Apple M1 Max)
	driverName         = venus
```

`make bench` takes several minutes the first time, mostly building llama.cpp's Vulkan
shaders on 2 vCPUs. Pin the llama.cpp release with `make bench LLAMA_REF=b6000`, and
name the run with `LABEL`.

## Things to know

- **The instance is named `vm-gpu-lima-krunkit`,** so it doesn't clash with other Lima
  VMs. Set `VM=...` to pick another name.
- **Fedora, not Ubuntu.** Venus under krunkit needs the guest kernel's `blob_alignment`
  virtio-gpu feature, because the Mac maps memory in 16 KiB pages. Fedora 45's kernel has
  it; Ubuntu 26.04's doesn't, and Vulkan fails there with `ERROR_OUT_OF_HOST_MEMORY`.
- **Changes to `lima.yaml` apply when the VM is recreated:** `make destroy up`.

## Cleaning up

```bash
make destroy
make purge
```
