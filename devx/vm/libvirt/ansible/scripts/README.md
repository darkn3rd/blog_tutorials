# scripts

> [!WARNING]
> **Experimental, and not fully tested.** These scripts are a work in
> progress. Their syntax has been checked and the read-only commands
> have been run against a live VM, but the full create → boot →
> provision → destroy cycle has not been tested end to end. Read them
> before you run them, and expect rough edges.

This directory holds two kinds of scripts, each with a different goal:

| Directory | Goal | Audience |
| --- | --- | --- |
| [`blog/`](blog/) | Teaching: one tutorial step per file, copied and pasted into your shell | Anyone following the blog post |
| `vm`, [`lib/`](lib/), `defaults.sh` | Reuse: a command you can run, script, or call from a Makefile | People who want a tool, or want to see idiomatic bash |

```
scripts/
├── README.md
├── blog/            # standalone copy/paste snippets (no dependencies)
│   ├── env.sh       # paste first: settings and the virsh alias
│   ├── 01.download_image.sh … 07.provision.sh
│   └── check.sh halt.sh destroy.sh purge.sh status.sh ssh.sh verify.sh
├── defaults.sh      # settings for vm and doctor (names as blog/env.sh)
├── doctor           # executable: checks this machine, prints fixes
├── lib/
│   ├── doctor.sh    # checks used by doctor
│   └── libvirt.sh   # functions used by vm
└── vm               # executable: vm up | halt | destroy | ssh | …
```

## `blog/`: copy/paste snippets

These follow the tutorial step by step. They are written to be
**pasted into an interactive bash or zsh shell**, not executed, so:

- Each one is **standalone**. Only `env.sh` has to be pasted first;
  nothing is sourced from `lib/`.
- There is no `set -e` and no `exit`, because those would apply to
  (or close) your own shell.
- Every branch says what happened: `ok:`, `skip:`, `warn:` or
  `error:`. Running a step again is safe; finished work is skipped.
- Lines are at most 75 columns, so they fit a blog code block.

Run them from the project root (the directory with `domain.xml`):

```bash
source scripts/blog/env.sh   # or paste it
# then paste 01 … 07 in order
```

## `vm`: the reusable command

The same workflow as one executable with subcommands:

```bash
scripts/vm check      # tools and libvirt access
scripts/vm up         # download → upload → define → boot → sync
scripts/vm status
scripts/vm ssh        # shell in /workspace; or: scripts/vm ssh uptime
scripts/vm provision  # or: PROVISION=true scripts/vm up
scripts/vm verify
scripts/vm halt
scripts/vm destroy    # VM, its volumes, .vm/ (base image stays)
scripts/vm purge      # base image volume and downloaded image
scripts/vm -h         # all commands
```

It can be run from any directory. Settings come from `defaults.sh`,
and each one can be overridden from the environment using the same
names as `blog/env.sh`:

```bash
NAME=test MEMORY=2048 scripts/vm up
```

How it differs from the blog snippets:

- `set -euo pipefail`, with a cleanup `trap` on exit
- `LIBVIRT_DEFAULT_URI` instead of the blog's `virsh` alias (aliases
  do not work in scripts)
- progress goes to stderr, data (like `vm ip`) to stdout; `-q` keeps
  only warnings and errors
- polling with a deadline (`wait_until`) instead of fixed loops
- `vm destroy` also removes UEFI vars (`--nvram`); `vm up` replaces
  an orphaned disk volume so a new seed and SSH key take effect

## Style

Both sides follow the
[Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html),
with one exception: local variables and variables in `main` are
ALL_CAPS too. A single `a &&` / `  b` continuation may keep the
operator at the end of the line; longer chains and pipelines break
before the operator:

```bash
command \
  && command \
  && command

virsh domifaddr "$NAME" \
  | awk '...'
```

## `doctor`: is this machine ready?

```bash
scripts/doctor        # or: scripts/vm doctor
```

A read-only check of everything the tutorial needs. It prints ✓, ⚠
or ✗ for each item, then a de-duplicated **To fix** list with the
commands for your distribution (Debian/Ubuntu, Arch, Fedora,
openSUSE). It exits 1 if anything failed; warnings do not fail it.

| Section | Checks |
| --- | --- |
| Platform | Linux, x86_64, known package manager, WSL2 |
| Hardware virtualization | `/dev/kvm` (and access to it for `qemu:///session`) |
| Tools | `qemu-system-x86_64`, `qemu-img`, `virsh`, `mformat`, `mcopy`, `curl`, `sha256sum`, `ssh-keygen`, `ssh`, `rsync`, `ansible-playbook` |
| libvirt | daemon running; libvirt group in **this** login session (and whether you were added but need to log in again); connection; storage pool running, autostart, free space; network active and autostart; existing base image volume or VM |
| Project | `domain.xml`, `cloud-init/`, playbook, inventory; space for the image |

`NO_COLOR=1` turns off colour. `DOCTOR_OS_RELEASE=/path/to/os-release`
previews the install hints for another distribution. The design is
adapted from the doctor in
[darkn3rd/hako](https://github.com/darkn3rd/hako).

## Blog step ↔ function

| Blog snippet | `lib/libvirt.sh` | `vm` command |
| --- | --- | --- |
| `01.download_image.sh` | `download_image` | `fetch` |
| `02.upload_image.sh` | `upload_file`, `upload_base` | `up` |
| `03.seed_image.sh` | `build_seed` | `up` |
| `04.define_machine.sh` | `define_vm` | `up` |
| `05.boot_machine.sh` | `start_vm`, `wait_for_ip`, `write_ssh_config`, `wait_for_ssh`, `wait_for_cloud_init` | `up` |
| `06.sync.sh` | `sync_vm` | `sync` |
| `07.provision.sh` | `provision_vm` | `provision` |
| `halt.sh` | `halt_vm` | `halt` |
| `destroy.sh` | `destroy_vm` | `destroy` |
| `purge.sh` | `purge_vm` | `purge` |
| `status.sh` | `vm_state`, `vm_ip` | `status` |
| `ssh.sh` | `ssh_vm` | `ssh` |
| `verify.sh` | — | `verify` |
| `check.sh` | `lib/doctor.sh` (more thorough) | `doctor` |

When fixing a bug, fix it in `lib/libvirt.sh` first, then carry the
fix back to the matching blog snippet.

## Checks done so far

- `bash -n` on every file; `zsh -n` on `blog/`
- `shellcheck` clean on every file (`blog/` checked as bash)
- `shfmt -i 2 -ci -bn` clean on `vm`, `doctor`, `defaults.sh` and
  `lib/`. `blog/` is formatted by hand on purpose: aligned
  continuation lines read better in a blog code block, so shfmt is
  not applied there
- `blog/` lines at most 75 columns, no tabs
- read-only commands (`vm check`, `vm status`, `vm ip`, `doctor`, and
  the "skip" paths of the blog steps) against a running VM
- a full `vm` cycle on a separate VM (`NAME=vmtest`, `VM_DIR` outside
  the project): `up` → `ssh` → `provision` → `verify` → `halt` →
  `reload` (nginx still serves after the reboot) → `destroy`; `up`,
  `halt` and `destroy` run twice to confirm they are idempotent, and
  nothing is left behind
- `purge` refuses while any volume (from any VM) is backed by the
  base image, tested with `vol-delete` stubbed out

Not yet done: the blog snippets end to end in a fresh clone, and
`vm fetch` / `vm purge` actually deleting and downloading the image.

To run the linters (mise installs them without root):

```bash
cd scripts
mise exec shellcheck@latest shfmt@latest -- sh -c '
  shellcheck -x vm doctor defaults.sh lib/*.sh
  shellcheck -s bash blog/*.sh
  shfmt -d -i 2 -ci -bn vm doctor defaults.sh lib/*.sh'
```
