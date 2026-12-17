include $(GNUSTEP_MAKEFILES)/common.make

TOOL_NAME = punta-askpass
punta-askpass_OBJC_FILES = main.m
ADDITIONAL_TOOL_LIBS += -lgnustep-gui

include $(GNUSTEP_MAKEFILES)/tool.make

after-all::
	@if pkg-config --exists polkit-agent-1 2>/dev/null; then \
		echo ">>> Building punta-polkit-agent"; \
		gcc -O2 -Wall -Wextra punta-polkit-agent.c -o punta-polkit-agent \
			$$(pkg-config --cflags --libs polkit-agent-1); \
	fi

after-install::
	@if [ -x punta-polkit-agent ]; then \
		install -m 755 punta-polkit-agent /usr/local/bin/punta-polkit-agent; \
	fi

after-clean::
	@rm -f punta-polkit-agent
