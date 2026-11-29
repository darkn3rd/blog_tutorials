# A vfkit VM on macOS, as a baseline without a GPU

This project runs a Fedora 45 virtual machine with
[vfkit](https://github.com/crc-org/vfkit) and benchmarks what the guest can do with its
graphics. A Makefile drives every step: downloading the image, creating the disk, booting
with cloud-init, and benchmarking.

vfkit runs the VM with Apple's Virtualization framework. For a Linux guest, that
framework's only GPU is a 2D virtio-gpu: a display adapter that draws a screen but
forwards nothing to the Mac's GPU. The guest's Vulkan and OpenGL run on its CPU, with
Mesa's llvmpipe. So this project gets only the CPU-only benchmark, which is the baseline
that the projects with a real GPU path, such as [`krunkit`](../krunkit), are measured
against. The guest is the same Fedora image as theirs, so the results differ only in
the VM tool.

## Requirements

- A Mac with Apple silicon
- vfkit and gvproxy; Homebrew's Podman includes both
- `qemu-img`, from Homebrew's `qemu`, to convert the image to raw once

```bash
brew install podman qemu
```

Or, with [mise](https://mise.jdx.dev/): `mise run deps`.

## Files

| File | Purpose |
| --- | --- |
| `Makefile` | Downloads the image, creates the disk, starts and stops vfkit and gvproxy, and runs the benchmark |
| `cloud-init/` | The guest's first-boot settings: user, SSH key, hostname, `/workspace`, and the packages to install |
| `gpu-bench.sh` | Builds llama.cpp's `llama-bench` with Vulkan and runs it on the GPU, if there is one, and on the CPU |
| `gpu-check.sh` | Checks what a GPU needs in the guest, from the kernel to Mesa |
| `hwinfo.sh` | Reports the virtual hardware the guest sees, GPU included |
| `mise.toml` | `deps` and `versions`, plus mise tasks that run the Makefile |

The VM has 2 CPUs, 4 GiB of memory and a 20 GiB disk. The project folder is shared with
the guest at `/workspace` over virtio-fs.

## Usage

| make | What it does |
| --- | --- |
| `make up` | Download the image, create the VM, boot it and wait for cloud-init to install the packages |
| `make gpu` | Show the virtio-gpu features and the Vulkan and OpenGL devices the guest sees |
| `make hwinfo` | Print a full report of the guest's virtual hardware |
| `make gpu-check` | Check what a GPU needs in the guest, and flag what's missing |
| `make bench` | Build `llama-bench` in the guest and run it, saving the results to `results/` |
| `make ssh` | SSH in, starting in `/workspace` |
| `make status` | Report running, stopped or not created |
| `make halt` | Shut the guest down, then stop gvproxy |
| `make reload` | `make halt`, then `make up` |
| `make destroy` | Stop vfkit and gvproxy and delete `.vm/`, keeping the downloaded image |
| `make purge` | Delete the downloaded image and its raw copy |

Each target is also a mise task, such as `mise run bench`.

```bash
make up
make gpu
make bench
```

`make gpu` shows a virtio-gpu with every 3D feature off, and llvmpipe as the only Vulkan
device:

```
[drm] features: -virgl -edid -resource_blob -host_visible
[drm] features: -context_init -blob_alignment
	deviceName         = llvmpipe (LLVM 23.1.5, 128 bits)
```

`make bench` takes several minutes the first time, mostly building llama.cpp on 2 vCPUs.
Pin the llama.cpp release with `make bench LLAMA_REF=b6000`, and name the run with
`LABEL`. `SSH_PORT` (default 2222), `CPUS`, `MEMORY` and `DISK_SIZE` can be overridden,
for example `make up CPUS=4`.

## Things to know

- **The guest user, `fedora`, has your Mac's UID,** so that it can write `results/`
  through virtio-fs.
- **Fedora lets only root read cloud-init's state,** so the Makefile runs
  `sudo cloud-init status --wait`.
- **vfkit builds the cloud-init seed itself** from `--cloud-init`, each time it starts.
- **Port 2222 must be free.** Pick another with `SSH_PORT=...` and pass it to every
  later command.
- **`.vm/` holds the VM's private SSH key,** inside the folder shared with the guest. It
  only opens this VM, which listens on `127.0.0.1` only.

## Cleaning up

```bash
make destroy
make purge
```
