# ao486-sim — build the Verilator harness around rtl/system.v.
# Run from this dir; verilator is invoked at the repo root so the repo-root-
# relative paths in rtl.f resolve.

REPO    := $(abspath ../../..)
SIMDIR  := sim/verilator/reference_ps
TOP     := system
OBJDIR  := $(SIMDIR)/obj_dir$(if $(FAST),_fast,$(if $(DBG),_debug,))$(if $(SDL),_sdl,)
EXE     := ao486sim
SDL_EXE := $(SIMDIR)/obj_dir_fast_sdl/$(EXE)
QUAKE_DISK ?= $(SIMDIR)/runtime/quake-td-exact.vhd
QUAKE_WORK ?= $(SIMDIR)/runs/quake-sdl.vhd
WIN95_DISK ?= $(SIMDIR)/runtime/win95-base.vhd
WIN95_WORK ?= $(SIMDIR)/runs/win95-sdl.vhd
MEDIA_MANIFEST := $(SIMDIR)/runtime/MANIFEST.sha256

VERILATOR ?= verilator
DBGFLAGS := $(if $(DBG),--trace +define+AO486_TRACE_EIP,$(if $(FAST),+define+AO486_TRACE_EIP --threads 1,--threads 1))
# Real MiSTer PS software (drives the verilated mgmt bus via ps_shim.cpp).
PS_INC  := -I$(REPO)/$(SIMDIR)/ps
PS_SRCS := $(SIMDIR)/ps/ps_shim.cpp $(SIMDIR)/ps/support/x86/x86.cpp $(SIMDIR)/ps/ide.cpp $(SIMDIR)/ps/x87_cosim.cpp
SDL_CFLAGS  := $(if $(SDL),$(shell pkg-config --cflags sdl2),)
SDL_LDFLAGS := $(if $(SDL),$(shell pkg-config --libs sdl2),)
VFLAGS := -cc --exe --build -j 0 --savable \
          --top-module $(TOP) -o $(EXE) -Mdir $(OBJDIR) \
          -O3 -CFLAGS "-O2 -std=c++17 $(PS_INC) $(SDL_CFLAGS) $(if $(SDL),-DAO486_SDL_UI,)" \
          $(if $(SDL),-LDFLAGS "$(SDL_LDFLAGS)",) \
          -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT -Wno-CASEINCOMPLETE \
          -Wno-WIDTHCONCAT -Wno-UNSIGNED -Wno-CMPCONST -Wno-MULTIDRIVEN \
          -Wno-LATCH -Wno-BLKANDNBLK -Wno-SELRANGE -Wno-IMPLICIT -Wno-PINMISSING $(DBGFLAGS)

all:
	cd $(REPO) && $(VERILATOR) $(VFLAGS) -f $(SIMDIR)/rtl.f $(SIMDIR)/sim_main.cpp $(PS_SRCS)

run: all
	$(REPO)/$(OBJDIR)/$(EXE) --cycles 400000

run-sdl:
	$(MAKE) SDL=1 FAST=1 all
	$(REPO)/$(SDL_EXE) --sdl --mouse --cycles 4000000000

prepare-media:
	$(REPO)/$(SIMDIR)/prepare_media.sh

verify-media:
	@test -s '$(REPO)/$(MEDIA_MANIFEST)' || \
		{ echo 'Media manifest is missing; run make prepare-media first' >&2; exit 1; }
	cd $(REPO)/$(SIMDIR)/runtime && sha256sum --check MANIFEST.sha256

quake-sdl:
	$(MAKE) verify-media
	-chmod u+w $(REPO)/$(QUAKE_WORK)
	mkdir -p $(REPO)/$(SIMDIR)/runs
	cp --reflink=auto --sparse=always $(REPO)/$(QUAKE_DISK) $(REPO)/$(QUAKE_WORK)
	chmod u+w $(REPO)/$(QUAKE_WORK)
	$(MAKE) SDL=1 FAST=1 all
	$(REPO)/$(SDL_EXE) --sdl --mouse --video-fb \
		--ide $(REPO)/$(QUAKE_WORK) --mem 12 --rate 200000000 --ddrlat 1 \
		--quake-fast-return --require-timedemo \
		--fb-out $(REPO)/$(SIMDIR)/runs/quake-sdl --cycles 1200000000

win95-sdl:
	$(MAKE) verify-media
	-chmod u+w $(REPO)/$(WIN95_WORK)
	mkdir -p $(REPO)/$(SIMDIR)/runs
	cp --reflink=auto --sparse=always $(REPO)/$(WIN95_DISK) $(REPO)/$(WIN95_WORK)
	chmod u+w $(REPO)/$(WIN95_WORK)
	@command -v mdel >/dev/null || { echo 'win95-sdl requires mtools (mdel)' >&2; exit 1; }
	@if MTOOLS_SKIP_CHECK=1 mdir -i $(REPO)/$(WIN95_WORK)@@1048576 ::/windows/wnbootng.sts >/dev/null 2>&1; then \
		MTOOLS_SKIP_CHECK=1 mdel -i $(REPO)/$(WIN95_WORK)@@1048576 ::/windows/wnbootng.sts; \
	fi
	$(MAKE) SDL=1 FAST=1 all
	$(REPO)/$(SDL_EXE) --sdl --mouse --video-fb \
		--ide $(REPO)/$(WIN95_WORK) --mem 32 --rate 4000000 --ddrlat 1 \
		--kb 'enter,enter,enter,enter,enter,enter,enter,enter' \
		--kb-start 550000000 --kb-gap 120000000 \
		--require-win95-desktop \
		--save-every 200000000 --state $(REPO)/$(SIMDIR)/runs/win95-sdl.state \
		--fb-out $(REPO)/$(SIMDIR)/runs/win95-sdl --cycles 4000000000

clean:
	rm -rf $(OBJDIR)

.PHONY: all run run-sdl prepare-media verify-media quake-sdl win95-sdl clean
