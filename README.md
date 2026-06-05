### Deployment to homelab

Building a proxmox image:

```bash
# Replace "panopticon" with your desired nixos configuration target
nixos-rebuild build-image --flake '.#panopticon' --image-variant proxmox
```

You can then go ahead and create a machine from the image. TODO DETAILS

You copy the image to the proxmox VM like so:

```bash
scp /nix/store/jpwd4vmss4qjjgfsafjjpv08y7v4706g-proxmox-nixos-26.05.20260203.e6eae2e/vzdump-qemu-nixos-26.05.20260203.e6eae2e.vma.zst root@192.168.1.235:/var/lib/vz/dump/
```

You can deploy an update as follows, as long as the target is running nixos and
is reachable:

```bash
# Replace the nixos configuration target and/or the target host as needed
nixos-rebuild switch --flake '.#panopticon' --target-host manuel@192.168.1.43 --sudo
```
