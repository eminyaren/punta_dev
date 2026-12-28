CC ?= gcc
CFLAGS ?= -Wall -Wextra -O2 -g
PKG_CFLAGS = $(shell pkg-config --cflags x11 cairo 2>/dev/null || echo "-I/usr/include/cairo -I/usr/include/X11")
PKG_LIBS = $(shell pkg-config --libs x11 xrandr cairo 2>/dev/null || echo "-lX11 -lXrandr -lcairo")

TARGET = puntawm
SRCS = main.c client.c render.c events.c
OBJS = $(SRCS:.c=.o)
DEPS = $(OBJS:.o=.d)

all: $(TARGET)

$(TARGET): $(OBJS)
	$(CC) $(OBJS) -o $@ $(PKG_LIBS)

%.o: %.c puntawm.h
	$(CC) $(CFLAGS) $(PKG_CFLAGS) -MMD -MP -c $< -o $@

render.o: ../PuntaKit/PuntaThemeConfig.h

-include $(DEPS)

clean:
	rm -f $(OBJS) $(DEPS) $(TARGET)

install: $(TARGET)
	install -d /usr/local/bin
	install -m 755 $(TARGET) /usr/local/bin/$(TARGET)

.PHONY: all clean install
