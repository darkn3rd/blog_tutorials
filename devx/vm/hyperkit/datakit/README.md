# HyperKit with VPNKit and DataKit

These tutorials run [HyperKit](https://github.com/moby/hyperkit) on an Intel Mac without
`sudo`, and give the VM a database:

- [DataKit](https://github.com/moby/datakit) serves a Git repository on your Mac as a
  filesystem, using the 9P protocol. HyperKit's `virtio-9p` device connects the guest to it,
  and the guest mounts it at `/mnt/db`.
- [VPNKit](https://github.com/moby/vpnkit) gives the guest its network, and HyperKit's
  `virtio-sock` device gives your Mac a way in over SSH.

**DataKit is not a shared folder.** The guest sees the commits on the repository's branches,
not a folder on your Mac, and writes by making commits.

| Folder | Configured with |
| --- | --- |
| [`ansible`](ansible) | Ansible, run from your Mac over SSH. It doesn't depend on DataKit. |
| [`cfengine`](cfengine) | CFEngine, run in the VM with `cf-agent`, with the policy read from the DataKit mount |
| [`salt`](salt) | Salt, run in the VM with `salt-call --local`, with the states read from the DataKit mount |

Before relying on it:

- DataKit's upstream is archived, with its last commit in July 2019.
- If DataKit stops, the VM stops with it.
- Every file in the mount is dated 1970, which can fool a program that compares dates.
- DataKit and VPNKit are built from source, by [`../compile`](../compile), with an old OCaml
  compiler for DataKit.

Each folder's README has the steps.
