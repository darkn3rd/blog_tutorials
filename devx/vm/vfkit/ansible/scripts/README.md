# scripts

> [!WARNING]
> **Experimental, and tested on an Intel Mac only.** The `vm` command
> and its library were run end to end on an Intel Mac (see
> [Checks done so far](#checks-done-so-far)). The Apple Silicon paths
> follow the same code, but nothing here has been run on an Apple
> Silicon Mac. Read the scripts before you run them.

This directory holds two kinds of scripts, each with a different goal:

| Directory | Goal | Audience |
| --- | --- | --- |
| [`blog/`](blog/) | Teaching: one tutorial step per file, copied and pasted into your shell | Anyone following the blog post |
| `vm`, [`lib/`](lib/), `defaults.sh` | Reuse: a command you can run, script, or call from a Makefile, on **Apple Silicon and Intel** | People who want a tool, or want to see idiomatic bash |

```
scripts/
├── README.md
├── blog/            # copy/paste snippets for the blog (Apple Silicon)
│   ├── env.sh       # paste first: settings and helper functions
│   ├── 01.download.sh … 05.provision.sh
│   └── check.sh halt.sh destroy.sh purge.sh status.sh ssh.sh verify.sh
├── defaults.sh      # settings for vm (names as blog/env.sh)
├── doctor           # executable: checks this Mac, prints fixes
├── lib/
│   └── vfkit.sh     # functions used by vm
└── vm               # executable: vm up | halt | destroy | ssh | …
```

## `blog/`: copy/paste snippets

These follow the tutorial step by step. They are written to be pasted
into an interactive bash or zsh shell, not executed. Run them from the
project root:

```bash
source scripts/blog/env.sh   # or paste it
# then paste 01 … 05 in order
```

`env.sh` takes `vfkit` and `gvproxy` from Podman's install. To use
other copies, for example on an Intel Mac, export `VFKIT` and
`GVPROXY` before sourcing it:

```bash
export VFKIT=/usr/local/bin/vfkit GVPROXY=/usr/local/bin/gvproxy
source scripts/blog/env.sh
```

## `vm`: the reusable command

The same workflow as one executable with subcommands:

```bash
scripts/vm check      # architecture and tool versions
scripts/vm fetch      # download vfkit and gvproxy if needed, and the image
scripts/vm up         # fetch, create the disk, boot, wait for SSH
scripts/vm status
scripts/vm ssh        # shell in /workspace; or: scripts/vm ssh uptime
scripts/vm provision  # or: PROVISION=true scripts/vm up
scripts/vm verify
scripts/vm url
scripts/vm halt       # clean shutdown, then stops gvproxy
scripts/vm reload     # halt, then up
scripts/vm destroy    # stops everything, deletes .vm/ (image stays)
scripts/vm purge      # deletes the image and any downloaded tools
scripts/vm -h         # all commands
```

It can be run from any directory, and it needs no `sudo`. Settings
come from `defaults.sh`, and each one can be overridden from the
environment using the same names as `blog/env.sh`:

```bash
CPUS=4 HTTP_PORT=8081 scripts/vm up
```

### Apple Silicon and Intel

`defaults.sh` reads `uname -m` once: `arm64` selects Ubuntu's arm64
image, and `x86_64` selects the amd64 image, because the guest has to
match the Mac. Any other architecture stops with a message when an
image is needed. A terminal running under Rosetta on an Apple Silicon
Mac reports `x86_64`; run `vm` from a native terminal.

`vfkit` and `gvproxy` are looked up in this order, for each one:

1. the copy named by `VFKIT` or `GVPROXY`, if you set it
2. the `PATH`
3. Podman's install (`$(brew --prefix)/opt/podman/libexec/podman`)
4. `bin/` in the project, where `vm fetch` (and so `vm up`) downloads
   them

Podman's Homebrew formula is Apple Silicon only, so on an Intel Mac the
download is the usual way to get both. The releases are universal
binaries: vfkit v0.6.4 and gvproxy v0.9.1. `vm` checks gvproxy against
the `sha256sums` file published with its release, and vfkit against the
SHA-256 in `defaults.sh`, because vfkit publishes no checksums. Each
file lands as `.part` first and moves into place only once its checksum
matches. The unsigned gvproxy is signed ad hoc, because Apple Silicon
refuses unsigned code. That step has not been run on Apple Silicon.

### How it differs from the blog snippets

- `set -euo pipefail`, with a cleanup `trap` on exit
- progress goes to stderr, data (like `vm url`) to stdout; `-q` keeps
  only warnings and errors
- polling with a deadline (`wait_until`) instead of fixed loops
- written for bash 3.2, the bash macOS ships, so it runs as
  `/bin/bash` too
- `vm destroy` stops vfkit and gvproxy itself (SIGTERM, then SIGKILL
  after 10 seconds); the blog's `destroy.sh` refuses to run while they
  are up

## Style

Both sides follow the
[Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html),
with one exception: local variables are ALL_CAPS too. A single `a &&`
continuation may keep the operator at the end of the line; longer
chains and pipelines break before the operator.

## Blog step ↔ function

| Blog snippet | `lib/vfkit.sh` | `vm` command |
| --- | --- | --- |
| `env.sh` (tool lookup) | `locate_tool`, `resolve_tools` | all |
| `01.download.sh` | `download_image` | `fetch` |
| `02.seed.sh` | `create_disk`, `create_key`, `build_seed`, `write_ssh_config` | `up` |
| `03a.net_start_gvproxy.sh` | `start_network` | `up` |
| `03b.net_forward_rule.sh` | `add_forward` | `up` |
| `04a.boot_vm.sh` | `start_vm` | `up` |
| `04b.boot_ssh.sh` | `wait_for_ssh`, `wait_for_cloud_init` | `up` |
| `05.provision.sh` | `provision_vm` | `provision` |
| `halt.sh` | `halt_vm` | `halt` |
| `destroy.sh` | `destroy_vm` | `destroy` |
| `purge.sh` | `purge_vm` | `purge` |
| `status.sh` | — | `status` |
| `ssh.sh` | `ssh_vm` | `ssh` |
| `verify.sh` | — | `verify` |
| `check.sh` | `scripts/doctor` (more thorough) | `check`, `doctor` |
| none: the blog assumes the tools | `fetch_tools` | `fetch` |

When fixing a bug, fix it in `lib/vfkit.sh` first, then carry the fix
back to the matching blog snippet.

## Checks done so far

On an Intel Mac (macOS 26.6.2, an Intel Core i5-1038NG7, Ubuntu 26.04.1
amd64, vfkit 0.6.4, gvproxy 0.9.1, Ansible core 2.21):

- `bash -n` on every file, with both macOS's `/bin/bash` 3.2 and
  bash 5.3
- `shellcheck` and `shfmt -i 2 -ci -bn` clean on `vm`, `defaults.sh`
  and `lib/vfkit.sh`
- a full `vm` cycle under `/bin/bash` 3.2 on a fresh `.vm`:
  `up PROVISION=true` (57 seconds with the image already downloaded),
  `status`, `url`, `verify`, `ssh CMD`, a second `up` (every finished
  step skipped) and a second `provision` (`changed=0`), `halt`,
  `up` from stopped, `reload`, `halt` twice, and `destroy`, which
  left no vfkit or gvproxy process behind
- `fetch` with an empty `PATH`, which downloaded both tools into a
  separate `BIN_DIR` and checked their checksums
- `purge` against throwaway folders, `-q`, `doctor`, `check`, `-h`,
  an unknown command (exit 2), and `GVPROXY` naming a missing file

Not yet done:

- anything on Apple Silicon, including the arm64 image name in a real
  run, Podman's copies of the tools, and the ad-hoc signing
- `vm fetch` downloading the Ubuntu image, because the image was
  already there, and `vm purge` deleting a real image
- an interactive `vm ssh` shell (a command was run through it)
- the blog snippets in a fresh clone

To run the linters (mise installs them without root):

```bash
cd scripts
mise exec shellcheck@latest shfmt@latest -- sh -c '
  shellcheck -x vm defaults.sh lib/*.sh
  shfmt -d -i 2 -ci -bn vm defaults.sh lib/*.sh'
```
