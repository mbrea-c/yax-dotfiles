# Yax dotfiles

The native package starts at `package.yax`. Edit the `.yax` sources and keep `yax.lock` in this checkout. Prepare a
reference when you want to evaluate or build the configuration:

```sh
ref=$(./yax flake-ref)
nix eval "$ref#nixosConfigurations.nixframe.config.networking.hostName"
nix build "$ref#nixvim"
nix run "$ref#inkgrain" -- input.pdf -o printed.pdf
```

The `inkgrain` output shares the renderer pin used by the Docshow and Weave previews.

The reference points to an immutable Nix store snapshot. It contains the
compiled Yax modules, the hand-written Nix helpers, and the
assets they use. Run `./yax flake-ref` again after an edit. Yax includes
tracked files and non-ignored new files, and places the prepared flake in the Nix store.

Use `./yax update nixpkgs` to update one input in this checkout’s lockfile,
or `./yax update` to update all inputs. Plain Nix commands take the prepared
reference as their flake argument. Run `yaxupd` to rebuild from `$NIX_CONFIG_PATH`
(default `~/src/system/yax-dotfiles`). Pass a checkout path to override it, e.g.
`yaxupd .` from the repository root. It prepares the reference, builds your host,
shows the closure diff and optionally activates the new generation.

`./yax` uses Nix to provide the compiler pinned in `yax.lock`. To try a
development binary, run `YAX=/path/to/target/debug/yax ./yax flake-ref`.

### Tyrian inputs

`tyrianCli` and `tyrianUi` select the `tyrian` and `tyrian-ui` members of
[one Cargo workspace](packages/tyrian/Cargo.toml). The [package helper](packages/tyrian/default.yax)
uses `withOverrides` to set the ImageMagick path and run each member's
full test suite. Both packages follow `inputs.rust` for metadata and builds.
Home Manager and the flake outputs use the same binaries under `bySystem`.

Cargo owns [Cargo.lock](packages/tyrian/Cargo.lock). After changing the workspace
manifest, binary targets or Cargo lockfile, run `./yax lock` to refresh `yax.lock`.
Use `./yax update yax cargo` to update the compiler and Cargo provider together.

```sh
./yax info inputs tyrianCli
./yax info inputs tyrianUi
ref=$(./yax flake-ref)
nix build --no-link "$ref#tyrian" "$ref#tyrian-ui"
```

### Hosts, users, and features

`fleet.yax` declares one host row per inventory entry and one user row per login on that host. Each user selects a module that contributes their NixOS account. The two personal machines also enable the Homes family for Manuel. The servers create the login with Home Manager disabled for that row.

Host and user entrypoints select features with `include`. The feature declares where its settings go. For example, `Desktop` includes `RtlSdr` once. Its `to Systems` block enables the radio hardware, and its `to Homes` block installs SDR++ for that user. A single-destination feature can use the shorthand `pub module Direnv to Homes { … }`. Bind `config`, `pkgs`, and other destination arguments on the `to` clause.

Nixvim features use `to Editor`. `NixvimConfig` includes the public modules under `modules/nixvim/config/` and declares the Linux and Darwin package sets. Yax checks the editor options in each platform’s context. Flake-parts publishes the resulting `packages.<system>.nixvim`, which is also the package installed in the home. A leading underscore excludes a file from discovery, as in `_codecompanion.yax`.

`homeManagerModules.tyrian` exposes an ordinary Home Manager module to other flakes. `lib/option-types.nix` describes foreign option types, and `modules/utils/_nix-utils-native.nix` imports factories discovered at runtime. Run `./yax check` to check the composed package.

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
