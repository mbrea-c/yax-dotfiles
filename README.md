# Yax dotfiles

The native package starts at `package.yax`. Edit the `.yax` sources and keep `yax.lock` in this checkout. Prepare a
reference when you want to evaluate or build the configuration:

```sh
ref=$(./yax flake-ref)
nix eval "$ref#nixosConfigurations.nixframe.config.networking.hostName"
nix build "$ref#nixvim"
```

The reference points to an immutable Nix store snapshot. It contains the
compiled Yax modules, the hand-written Nix helpers, and the
assets they use. Run `./yax flake-ref` again after an edit. Yax includes
tracked files and non-ignored new files, and places the prepared flake in the Nix store.

Use `./yax update nixpkgs` to update one input in this checkout’s lockfile,
or `./yax update` to update all inputs. Plain Nix commands take the prepared
reference as their flake argument. The `nixupd` script does this automatically.

`./yax` bootstraps the compiler revision in `yax.lock` using Nix. To try
a development binary, run `YAX=/path/to/target/debug/yax ./yax flake-ref`.

### Hosts, users, and features

`fleet.yax` declares one host row per inventory entry and one user row per login on that host. Each user selects a module that contributes their NixOS account. The two personal machines also enable the Homes family for Manuel. The servers create the login with Home Manager disabled for that row.

`pub recursive namespace modules;` gives each public declaration a namespace based on its file. For example, `modules/misc/rtl-sdr.yax` declares `RtlSdr`. A user entrypoint can import `pkg::modules::misc::rtl-sdr::RtlSdr` to install SDR++ for that user and enable RTL-SDR hardware on the host.

Nixvim imports the public configuration modules under `modules/nixvim/config/` with `include from`. Each Yax module reads its package dependencies by name. NixOS and Home Manager supply the destination’s `config` and `pkgs`. A leading underscore excludes a file from discovery, as in `_codecompanion.yax`.

The standalone Nixvim package and the home module use the same editor configuration. The three Nix files serve specific interfaces. `lib/option-types.nix` describes foreign option types, `lib/nixvim.nix` adapts the upstream package constructor, and `modules/utils/_nix-utils-native.nix` imports factories discovered at runtime. Run `./yax check` to check the composed package.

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
