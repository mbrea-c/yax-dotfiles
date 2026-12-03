# Yax dotfiles

Edit the `.yax` sources and keep `flake.lock` in this checkout. Prepare a
reference when you want to evaluate or build the configuration:

```sh
ref=$(./yax flake-ref)
nix eval "$ref#nixosConfigurations.nixframe.config.networking.hostName"
nix build "$ref#nixvim"
```

The reference points to an immutable Nix store snapshot. It contains the
compiled modules that `import-tree` discovers, hand-written Nix, and the
assets they use. Run `./yax flake-ref` again after an edit. Yax includes
tracked files and non-ignored new files, and caches the prepared flake under
`${XDG_CACHE_HOME:-~/.cache}/yax/flakes`.

Use `./yax update nixpkgs` to update one input in this checkout’s lockfile,
or `./yax update` to update all inputs. Plain Nix commands take the prepared
reference as their flake argument. The `nixupd` script does this automatically.

`./yax` bootstraps the compiler revision in `flake.lock` using Nix. To try
a development binary, run `YAX=/path/to/target/debug/yax ./yax flake-ref`.

Yax files can import hand-written Nix directly. The `_*-native.nix` files
contain Nix expressions used by the modules, and their leading underscore
excludes them from module discovery.

### Deployment to homelab

Building a proxmox image:

```bash
# Replace "panopticon" with your desired nixos configuration target
nixos-rebuild build-image --flake "$(./yax flake-ref)#panopticon" --image-variant proxmox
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
nixos-rebuild switch --flake "$(./yax flake-ref)#panopticon" --target-host manuel@192.168.1.43 --sudo
```
