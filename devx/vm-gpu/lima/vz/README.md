# A Lima VM with Apple's Virtualization framework, as a baseline without a GPU

This project runs a Fedora 45 virtual machine with [Lima](https://lima-vm.io/), using
its default driver on macOS, Apple's Virtualization framework (`vmType: vz`), and
benchmarks what the guest can do with its graphics.

That framework's only GPU for a Linux guest is a 2D virtio-gpu, which forwards nothing
to the Mac's GPU, and with `video.display: none` Lima leaves even that out. The guest has
no `/dev/dri`, and its Vulkan and OpenGL run on the CPU with Mesa's llvmpipe. So this
project gets only the CPU-only benchmark, the baseline for
[`../krunkit`](../krunkit), which is the same Lima setup with the krunkit driver and a
GPU that reaches the Mac's.

## Requirements

- A Mac with Apple silicon
- Lima 2.0 or later, from Homebrew

```bash
brew install lima
```

Or, with [mise](https://mise.jdx.dev/): `mise run deps`.

## Files

| File | Purpose |
| --- | --- |
| `lima.yaml` | The VM: `vmType: vz`, 2 CPUs, 4 GiB of memory, a 20 GiB disk, and a provisioning script that installs the Vulkan drivers and build tools |
| `Makefile` | Downloads the image, runs `limactl`, and runs the benchmark |
| `gpu-bench.sh` | Builds llama.cpp's `llama-bench` with Vulkan and runs it on the GPU, if there is one, and on the CPU |
| `gpu-check.sh` | Checks what a GPU needs in the guest, from the kernel to Mesa |
| `hwinfo.sh` | Reports the virtual hardware the guest sees |
| `mise.toml` | `deps` and `versions`, plus mise tasks that run the Makefile |

The Makefile adds the two settings that depend on the checkout: the Fedora image in
`images/`, and the project folder, mounted writable at `/workspace`.

## Usage

| make | What it does |
| --- | --- |
| `make up` | Download the image, then create or start the VM; returns once provisioning has installed the packages |
| `make gpu` | Show the GPU devices and the Vulkan and OpenGL devices the guest sees |
| `make hwinfo` | Print a full report of the guest's virtual hardware |
| `make gpu-check` | Check what a GPU needs in the guest, and flag what's missing |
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

`make bench` takes several minutes the first time, mostly building llama.cpp on 2 vCPUs.
Pin the llama.cpp release with `make bench LLAMA_REF=b6000`, and name the run with
`LABEL`.

## Things to know

- **The instance is named `vm-gpu-lima-vz`,** so it doesn't clash with other Lima VMs.
  Set `VM=...` to pick another name.
- **`video.display: vz` would add the 2D virtio-gpu,** with a window on the Mac. It
  doesn't change the benchmark: Vulkan would still find only llvmpipe.
- **Changes to `lima.yaml` apply when the VM is recreated:** `make destroy up`.

## Cleaning up

```bash
make destroy
make purge
```
