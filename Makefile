# ============================================================================
# Punta Operating System — Top-Level Build Makefile
# Targets: all, wm, auth, theme, apps, panes, install, clean, iso, help
# ============================================================================

GNUSTEP_SH := /usr/share/GNUstep/Makefiles/GNUstep.sh
RUN_GS = bash -c 'set -e; [ -f $(GNUSTEP_SH) ] && . $(GNUSTEP_SH); $(1)'

APPS := OS7MenuServer OS7Dock OS7Finder OS7Web OS7Greeter OS7Activity \
        OS7Notes OS7Terminal OS7Settings OS7Preview OS7Screenshot \
        OS7Archive OS7Player OS7Software OS7Calendar OS7Installer OS7DiskUtility

.PHONY: all wm auth theme apps panes install clean iso test help

all: wm auth theme apps panes

wm:
	$(MAKE) -C os7wm

auth:
	$(call RUN_GS,$(MAKE) -C OS7Auth)

theme:
	$(call RUN_GS,$(MAKE) -C OS7Theme)

apps:
	@for app in $(APPS); do \
		echo ">>> Building $$app"; \
		$(call RUN_GS,$(MAKE) -C $$app); \
	done

panes:
	$(call RUN_GS,$(MAKE) -C OS7PrefPanes)

install:
	sudo bash vm/install_os7.sh

iso:
	sudo bash iso/build_os7_iso.sh

clean:
	$(MAKE) -C os7wm clean || true
	$(call RUN_GS,$(MAKE) -C OS7Auth clean || true)
	$(call RUN_GS,$(MAKE) -C OS7Theme clean || true)
	@for app in $(APPS); do \
		$(call RUN_GS,$(MAKE) -C $$app clean || true); \
	done
	$(call RUN_GS,$(MAKE) -C OS7PrefPanes clean || true)

test:
	python3 tests/run_tests.py

help:
	@echo "Punta OS Build Targets:"
	@echo "  make all      - Build os7wm, OS7Auth, OS7Theme, all 17 apps, and 14 prefPanes"
	@echo "  make wm       - Build os7wm only"
	@echo "  make test     - Run automated verification and hygiene test suite"
	@echo "  make install  - Run vm/install_os7.sh (root)"
	@echo "  make iso      - Build bootable Live ISO (root)"
	@echo "  make clean    - Clean all build artifacts"
