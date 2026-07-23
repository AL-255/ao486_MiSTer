# Verilator ao486 system simulation

This directory contains a buildable snapshot of the MiSTer PS-side scheduler,
the Verilator-compatible ao486 RTL, and the x87 co-simulation. It builds and
runs entirely inside this checkout.

Install Verilator, SDL2 development files, `mtools`, and `qemu-img`. Prepare
local guest media from a `ventium-refs` checkout:

```sh
AO486_REFS=$HOME/github/ventium/ventium-refs \
  make -C sim/verilator/reference_ps prepare-media
```

The source media are hash checked. Generated disk images, writable run copies,
checkpoints, logs, and frame captures stay ignored under `runtime/` and `runs/`.
The script never writes to the reference checkout.

Build the interactive frontend with:

```sh
make -C sim/verilator/reference_ps SDL=1 FAST=1
```

The SDL frontend renders VGA plane memory directly, sends keyboard Set-2 scan
codes, and provides a relative PS/2 mouse. Click the window to capture the
mouse; press Left Ctrl+Left Alt to release it. Audio is intentionally disabled:
the frontend does not initialize SDL audio and the simulated sound enables stay
low.

## Quake

The verified configuration is:

```text
--mem 12 --rate 200000000 --ddrlat 1
--quake-fast-return
```

The IDE image must retain its `.vhd` suffix. The historical disk used for the
final checkpoint proof had SHA-256:

```text
0fcf925a8457e204fd9c8e08ba52207ad0f27cfff41921b9a43a27e4b7259c57
```

The independently generated trace completed `demo1` at cycle 985,801,620:

```text
TIMEDEMO RESULT: 134 frames  1.9 seconds  71.5 fps
```

It continued through more than 1,000 periodic framebuffer captures.

Launch the verified disk and configuration with:

```sh
make -C sim/verilator/reference_ps quake-sdl
```

The target validates `runtime/MANIFEST.sha256`, refreshes
`runs/quake-sdl.vhd`, and boots the writable copy. It also requires a timedemo
result before returning success. The base remains read-only.

## Windows 95

The verified cold-boot configuration is:

```text
--mem 32 --rate 4000000 --ddrlat 1 --mouse --video-fb
```

`C:\WINDOWS\SYSTEM.INI` must select the driver that matches the simulated
adapter:

```ini
[boot]
display.drv=vga.drv
```

The verified 640x480 desktop is preserved as
`docs/results/win95-final-desktop.png`, SHA-256:

```text
3c63efd72140818893e70d7e848a25a87f3e0fe228080317c501c4329467bd79
```

Launch the local sparse Win95 disk with:

```sh
make -C sim/verilator/reference_ps win95-sdl
```

This similarly refreshes `runs/win95-sdl.vhd` from the read-only sparse base,
so guest writes never alter the provenance copy. It removes the stale
`C:\WINDOWS\WNBOOTNG.STS` failed-boot marker from that writable copy so Win95
does not default to Safe Mode. The run follows the verified
4-billion-cycle budget and atomically refreshes `runs/win95-sdl.state` every
200 million cycles. Resume an interrupted run with:

```sh
sim/verilator/reference_ps/obj_dir_fast_sdl/ao486sim --sdl --mouse --video-fb \
  --mem 32 --rate 4000000 --ddrlat 1 \
  --kb 'enter,enter,enter,enter,enter,enter,enter,enter' \
  --kb-start 550000000 --kb-gap 120000000 \
  --require-win95-desktop \
  --save-every 200000000 \
  --state sim/verilator/reference_ps/runs/win95-sdl.state --load \
  --fb-out sim/verilator/reference_ps/runs/win95-sdl --cycles 4000000000
```

## Full-system checkpoints

Historical `.state` files contain RTL, DDR, timing, and x87 state, but not the
process-local MiSTer PS IDE state. A historical desktop checkpoint can therefore
render the teal shell-startup screen and later fail on a disk transaction. The
loader still accepts these states but labels them as a legacy partial restore.

New saves write a versioned `<name>.state.ps` process-state sidecar and a
`<name>.state.disk.vhd` writable disk snapshot alongside the Verilator state.
The process sidecar contains the MiSTer IDE controller registers, transfer
buffer, mounted file position, in-flight DDR read data, scheduler loop position,
reset debounce, and PS/2 keyboard and mouse protocol queues. Disk snapshots use
copy-on-write cloning when the filesystem supports it and otherwise preserve
sparse extents. `--load` automatically mounts the checkpoint disk. Use
`--no-snapshot-disk` only when an externally managed disk image is intentional.

Periodic saves publish the main `.state` last. Its cycle stamp must match the
process sidecar, so an interrupted update is rejected instead of combining two
checkpoint generations.

The round-trip regression was checked at two points. An early save resumes with
the same instruction count and EIP at cycle 524,287. A save during active IDE
boot resumes one million cycles later at instruction 8,133,413 and EIP 0x07dd1,
identical to uninterrupted execution and without a disk error. The disk test
also succeeds after unlinking the original working image, proving that restore
uses the checkpoint disk. Frame-capture counters may restart because they are
observational.
