# A VirtualBox VM on macOS, with OpenGL but no Vulkan

This project runs a Fedora 45 virtual machine with
[VirtualBox](https://www.virtualbox.org/) on a Mac with Apple silicon and benchmarks
what the guest can do with its graphics. A Makefile drives every step with `VBoxManage`:
converting the image, creating the VM, booting with cloud-init, and benchmarking.

VirtualBox gives the guest a VMware SVGA II adapter (VMSVGA). With 3D acceleration on,
the guest's Mesa `svga` driver forwards OpenGL to the Mac's GPU: the guest's OpenGL
renderer is `SVGA3D`, not llvmpipe. But there is no Vulkan driver for that adapter, so
Vulkan, and with it the llama.cpp benchmark, runs on the CPU with llvmpipe. This project
gets only the CPU-only benchmark, next to [`krunkit`](../krunkit), whose guest has
Vulkan on the Mac's GPU.

## Requirements

- A Mac with Apple silicon
- VirtualBox 7.1 or later, which runs Arm guests on Apple silicon
- `qemu-img`, from Homebrew's `qemu`, to convert the image to VDI

```bash
brew install --cask virtualbox
brew install qemu
```

Or, with [mise](https://mise.jdx.dev/): `mise run deps`.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Converts the image, creates the VM and its seed disk, starts and stops it, and runs the benchmark |
| `cloud-init/` | The guest's first-boot settings: user, SSH key, hostname, `/workspace`, and the packages to install |
| `gpu-bench.sh` | Builds llama.cpp's `llama-bench` with Vulkan and runs it on the GPU, if there is one, and on the CPU |
| `gpu-check.sh` | Checks what a GPU needs in the guest, from the kernel to Mesa |
| `hwinfo.sh` | Reports the virtual hardware the guest sees, GPU included |
| `mise.toml` | `deps` and `versions`, plus mise tasks that run the Makefile |

The VM, named `vm-gpu-virtualbox`, has 2 CPUs, 4 GiB of memory, a 20 GiB disk, and
VMSVGA with 3D on and 128 MB of video memory. SSH is forwarded from
`127.0.0.1:2222`.

## Usage

| make | What it does |
| --- | --- |
| `make up` | Download the image, create the VM, boot it, wait for cloud-init, and copy the project to `/workspace` |
| `make gpu` | Show the display adapter, its driver, and the Vulkan and OpenGL devices the guest sees |
| `make hwinfo` | Print a full report of the guest's virtual hardware |
| `make gpu-check` | Check what a GPU needs in the guest, and flag what's missing |
| `make bench` | Build `llama-bench` in the guest, run it, and copy the results back to `results/` |
| `make sync` | Copy the project to `/workspace` in the guest |
| `make ssh` | SSH in, starting in `/workspace` |
| `make status` | Report the VM's state |
| `make halt` | Press the ACPI power button, then power off if the guest doesn't stop |
| `make reload` | `make halt`, then `make up` |
| `make destroy` | Power off, unregister and delete the VM and `.vm/`, keeping the downloaded image |
| `make purge` | Delete the downloaded image |

Each target is also a mise task, such as `mise run bench`.

```bash
make up
make gpu
make bench
```

`make gpu` shows the adapter, the `vmwgfx` driver, llvmpipe for Vulkan and SVGA3D for
OpenGL:

```
00:00.0 VGA compatible controller [0300]: VMware SVGA II Adapter (Fusion) [15ad:0406]
	Kernel driver in use: vmwgfx
	deviceName         = llvmpipe (LLVM 23.1.5, 128 bits)
OpenGL core profile renderer: SVGA3D; build: RELEASE;  LLVM;
```

`GRAPHICS` and `ACCEL3D` pick the adapter and 3D, for example
`make up ACCEL3D=off` for a guest that renders OpenGL on its CPU too. `SSH_PORT`,
`CPUS`, `MEMORY_MB` and `DISK_SIZE_MB` can be overridden as well; they apply when the VM
is created.

## Things to know

- **No shared folder.** The Fedora cloud image has no VirtualBox Guest Additions, so
  there is no `vboxsf`. `make sync` copies the project into the guest with rsync, and
  `make bench` copies the results back.
- **Fedora lets only root read cloud-init's state,** so the Makefile runs
  `sudo cloud-init status --wait`.
- **Port 2222 must be free.**
- **`.vm/` holds the VM's files and its private SSH key.** The key only opens this VM,
  which listens on `127.0.0.1` only.

## Cleaning up

```bash
make destroy
make purge
```
