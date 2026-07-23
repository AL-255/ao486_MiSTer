# Verilator Quake and Windows 95 Fixes

## Milestone

The final Verilator system can cold boot the supplied DOS/Quake image, complete
`timedemo demo1`, cold boot Windows 95 to its normal 640x480 desktop, render VGA
through SDL2, accept keyboard and mouse input, and save or restore a complete
system checkpoint. SDL audio is intentionally disabled.

Final acceptance results:

- Quake checkpoint continuation: `144 frames`, `2.0 seconds`, `71.5 fps` at
  cycle `1,002,004,977`. Ten timedemo frames had elapsed before the checkpoint.
- Independent Quake cold run: `134 frames`, `1.9 seconds`, `71.5 fps` at cycle
  `985,801,620`.
- Windows 95 cold run: normal desktop accepted at cycle `992,278,460`.
- Win95 framebuffer statistics: dominant teal color 6 at 284,260 pixels,
  22,940 other pixels, 17,920 non-teal pixels in the bottom 32 rows, 15 colors.
- Win95 proof image:
  `docs/results/win95-final-desktop.png`, SHA-256
  `3c63efd72140818893e70d7e848a25a87f3e0fe228080317c501c4329467bd79`.
- The final Win95 log contained no fatal exception, display-adapter warning,
  disk error, or Quake LDT diagnostic.

## Reproduction

Dependencies are Verilator, a C++17 compiler, SDL2 development files, `mtools`,
`qemu-img`, GNU Make, and the user-supplied `ventium-refs` media checkout.

```sh
git clone https://github.com/AL-255/ao486_MiSTer.git
cd ao486_MiSTer
AO486_REFS=/path/to/ventium-refs \
  make -C sim/verilator/reference_ps prepare-media
make -C sim/verilator/reference_ps SDL=1 FAST=1 all
make -C sim/verilator/reference_ps quake-sdl
make -C sim/verilator/reference_ps win95-sdl
```

`prepare-media` verifies the source qcow2/FAT image hashes, creates deterministic
local base disks, selects `vga.drv` in Win95, installs the Quake timedemo startup
configuration, makes the bases read-only, and writes `runtime/MANIFEST.sha256`.
Run targets validate that manifest and boot writable reflink or sparse copies.
No guest media, generated model, checkpoint, or run log is stored in Git.

## Verilator RTL Port

- Replaced the simulation's Altera RAM dependencies with SystemVerilog models
  for `altsyncram`, `altdpram`, `dpram`, and dual-clock RAM behavior.
- Replaced VHDL-only UART/MPU integration with Verilog simulation modules.
- Added explicit simulator probe modules and a DPI bridge for x87 execution.
- Added the missing FPU package sources and made the complete source order
  explicit in `rtl.f`.
- Preserved an independently divided VGA clock and separated the compressed
  RTC time base from PIT timing.
- Converted RTC clock-enable generation to registered nonblocking assignments.
  This removes a Verilator scheduling race that could suppress periodic IRQ8
  and stall Win95.
- Added a sticky VGA vertical-retrace status for CPU reads of port `0x3DA`.
  This prevents fixed clock-domain phase alignment from making BIOS retrace
  polling miss every pulse.
- Corrected VGA text-memory addressing and exposed framebuffer memory to the
  frontend without changing guest-visible video writes.
- Added L2 set invalidation for stores performed by the host x87 model.

## PS Scheduler and IDE

- Used the real MiSTer PS initialization and IDE scheduling flow instead of a
  partial ad hoc disk service.
- Added sampled-low management-bus gaps and prevented reentrant PS polling while
  a CPU I/O transaction is active.
- Debounced IDE reset handling so one asserted reset request is serviced once
  and rearmed only after deassertion.
- Restored the selected drive and all ATA completion words after reset and
  command service.
- Made an absent primary slave return the correct failure instead of stale
  primary-master IDENTIFY data.
- Derived raw-image geometry from image size using 16 heads and 63 sectors per
  track. The verified Quake and Win95 geometries are respectively 130/16/63 and
  4161/16/63.
- Made raw PC image geometry reachable in the standalone PS shim by returning
  true from `is_pcxt()`.
- Captured pending DDR read data when responses are issued and drained those
  responses before subsequent PS polling.
- Cleared phantom floppy CMOS entries created when no floppy image is mounted.
  This avoids Win95 waiting for nonexistent drives during VMM initialization.

## x87 and Quake

- Preserved the architectural `#NM` behavior while `CR0.EM` or `CR0.TS` is set.
  Host x87 execution runs only when the guest has enabled the FPU.
- Held x87 memory ESC instructions in the read stage until their registered
  effective address is valid. The host model uses `exe_linear`, avoiding stale
  addresses from the preceding instruction.
- Routed `FNSTSW AX` through decode, read, execute, and writeback instead of
  repeatedly mutating integer state from the harness.
- Ported the bit-exact floatx80 DPI path, including conversions, arithmetic,
  comparisons, precision control, status/control words, stack tags, and the
  transcendental operations reached by Quake.
- Added retire-edge probing so each x87 operation is assisted exactly once.
- Added coherent multiword x87 loads and stores and invalidated affected L2
  lines after host writes. This fixed Quake rereading stale FPU status/control
  values from cache.
- Matched Quake's required 12 MiB memory configuration and the proven
  200,000,000 clock-rate input with one-cycle DDR latency.
- Kept the disk's `.vhd` suffix so the MiSTer PS code selects raw-PC VHD
  geometry and service behavior.
- Started Quake normally with `-nosound -nocdaudio -condebug`, then invoked
  `timedemo demo1` from `ID1/AUTOEXEC.CFG`. Passing `+timedemo` through the
  DOS/DPMI launch path could enter CWSDPMI's divide-error handler.
- Added the command-gated `--quake-fast-return` path for the expensive startup
  console glyph loop and bounded timedemo progression.
- Added `--require-timedemo`; a run that exhausts its cycle budget without a
  result exits with failure instead of producing a false pass.
- Restricted every Quake-specific fault, selector, LDT, and fast-return
  diagnostic to `--quake-fast-return`. Win95 also legitimately uses selector
  `0x00a7`; treating it as Quake caused tens of thousands of failed scans and
  severe slowdown.

## Windows 95

- Converted the reference qcow2 to a sparse raw image and changed the first
  `[boot] display.drv` entry in `SYSTEM.INI` to `vga.drv`, matching the emulated
  adapter.
- Removed `C:\WINDOWS\WNBOOTNG.STS` only from each writable run disk. Win95
  leaves this marker after an incomplete startup and otherwise enters its
  recovery/Safe Mode path. The immutable base is never modified by a run.
- Used 32 MiB RAM, a 4,000,000 clock-rate input, one-cycle DDR latency, and a
  four-billion-cycle cold-boot budget.
- Added deterministic delayed Enter-key events to dismiss one-time setup
  dialogs without racing early boot.
- Added `--require-win95-desktop`. Acceptance requires mode 12h, a dominant teal
  desktop, at least 20,000 non-dominant pixels, at least 10,000 non-dominant
  pixels in the taskbar region, and at least eight colors. It rejects a blank
  teal shell, Safe Mode, setup dialogs, and the startup hourglass screen.

## SDL Frontend

- Added indexed VGA framebuffer rendering with palette conversion and
  resolution-aware SDL texture updates.
- Added Set-2 keyboard scan-code generation, including make/break sequences and
  scripted input for deterministic runs.
- Added relative PS/2 mouse packets, button state, capture on click, and
  Ctrl+Alt release.
- Kept frame capture independent of the visible SDL window for headless proof
  runs.
- Disabled sound at both ends: SDL initializes only video/events and simulated
  sound-enable inputs remain low. This removes the constant buzzing while
  retaining deterministic CPU, VGA, and input behavior.

## Full-System Checkpoints

- Paired each Verilator model state with a versioned `.state.ps` sidecar and a
  `.state.disk.vhd` snapshot.
- Saved RTL state, DDR, pending DDR response data, x87 state, main loop cycle,
  scheduler position, reset debounce, keyboard and mouse protocol queues, IDE
  registers, transfer buffer, mounted-file position, and writable disk state.
- Mounted the checkpoint disk and reconstructed process-local drive state before
  restoring RTL.
- Stored and validated a common cycle/generation stamp. The main model file is
  published last, so an interrupted periodic save cannot combine mismatched
  components.
- Rebased periodic-save timing after restore so loading a checkpoint does not
  immediately overwrite it.
- Used reflink cloning when available and sparse copying otherwise.
- Verified a self-contained restore after deleting the original working disk.
  The resumed instruction count and EIP matched uninterrupted execution.

## Repository Hygiene

The committed tree contains only source, build definitions, media preparation,
documentation, and the small desktop proof image. Verilator object directories,
guest disks, writable clones, checkpoints, frame sequences, logs, QEMU overlays,
Vivado output, FPGA experiments, and sweep data are ignored and reproducible
from the documented commands.
