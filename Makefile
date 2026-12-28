# ============================================================================
# Punta Operating System — Top-Level Build Makefile
# Targets: all, wm, auth, theme, apps, panes, install, clean, iso, help
# ============================================================================

GNUSTEP_SH := /usr/share/GNUstep/Makefiles/GNUstep.sh
RUN_GS = bash -c 'set -e; [ -f $(GNUSTEP_SH) ] && . $(GNUSTEP_SH); $(1)'

APPS := PuntaMenuServer PuntaDock PuntaFinder PuntaWeb PuntaGreeter PuntaActivity \
        PuntaNotes PuntaTerminal PuntaSettings PuntaPreview PuntaScreenshot \
        PuntaArchive PuntaPlayer PuntaSoftware PuntaCalendar PuntaInstaller PuntaDiskUtility

.PHONY: all wm auth theme apps panes install clean iso test help

CHECK_HDR_STALE = OLD_OBJ=$$(find "$(1)/obj" -name '*.o' 2>/dev/null | head -n1); [ -n "$$OLD_OBJ" ] && [ -n "$$(find PuntaKit PuntaIcons -name '*.h' -newer "$$OLD_OBJ" 2>/dev/null)" ]

all: wm auth theme apps panes

wm:
	$(MAKE) -C puntawm

auth:
	@if $(call CHECK_HDR_STALE,PuntaAuth); then $(call RUN_GS,$(MAKE) -C PuntaAuth clean); fi
	$(call RUN_GS,$(MAKE) -C PuntaAuth)

theme:
	@if $(call CHECK_HDR_STALE,PuntaTheme); then $(call RUN_GS,$(MAKE) -C PuntaTheme clean); fi
	$(call RUN_GS,$(MAKE) -C PuntaTheme)

apps:
	@for app in $(APPS); do \
		echo ">>> Building $$app"; \
		OLD_OBJ=$$(find "$$app/obj" -name '*.o' 2>/dev/null | head -n1); \
		if [ -n "$$OLD_OBJ" ] && [ -n "$$(find PuntaKit PuntaIcons -name '*.h' -newer "$$OLD_OBJ" 2>/dev/null)" ]; then \
			bash -ec '[ -f "$(GNUSTEP_SH)" ] && . "$(GNUSTEP_SH)"; "$(MAKE)" -C "$$1" clean' _ "$$app" || true; \
		fi; \
		bash -ec '[ -f "$(GNUSTEP_SH)" ] && . "$(GNUSTEP_SH)"; "$(MAKE)" -C "$$1"' _ "$$app" || exit 1; \
	done

panes:
	@for p in PuntaPrefPanes/Punta*; do \
		[ -d "$$p/obj" ] || continue; \
		OLD_OBJ=$$(find "$$p/obj" -name '*.o' 2>/dev/null | head -n1); \
		if [ -n "$$OLD_OBJ" ] && [ -n "$$(find PuntaKit PuntaIcons -name '*.h' -newer "$$OLD_OBJ" 2>/dev/null)" ]; then \
			bash -ec '[ -f "$(GNUSTEP_SH)" ] && . "$(GNUSTEP_SH)"; "$(MAKE)" -C "$$1" clean' _ "$$p" || true; \
		fi; \
	done
	$(call RUN_GS,$(MAKE) -C PuntaPrefPanes)

install:
	sudo bash vm/install_punta.sh

iso:
	sudo bash iso/build_punta_iso.sh

clean:
	$(MAKE) -C puntawm clean || true
	$(call RUN_GS,$(MAKE) -C PuntaAuth clean || true)
	$(call RUN_GS,$(MAKE) -C PuntaTheme clean || true)
	@for app in $(APPS); do \
		bash -ec '[ -f "$(GNUSTEP_SH)" ] && . "$(GNUSTEP_SH)"; "$(MAKE)" -C "$$1" clean' _ "$$app" || true; \
	done
	$(call RUN_GS,$(MAKE) -C PuntaPrefPanes clean || true)

test:
	python3 tests/run_tests.py

help:
	@echo "Punta OS Build Targets:"
	@echo "  make all      - Build puntawm, PuntaAuth, PuntaTheme, all 17 apps, and 14 prefPanes"
	@echo "  make wm       - Build puntawm only"
	@echo "  make test     - Run automated verification and hygiene test suite"
	@echo "  make install  - Run vm/install_punta.sh (root)"
	@echo "  make iso      - Build bootable Live ISO (root)"
	@echo "  make clean    - Clean all build artifacts"
