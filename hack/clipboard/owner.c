/* A clipboard owner that misbehaves, for hack/clipboard-e2e.sh:
 *   owner endless   offers text and streams it without end to each reader
 *   owner stall     offers text, sends a few bytes and never closes
 * It holds the clipboard until another program takes it.
 * wl-copy cannot be either: it reads all of its input before it offers. */
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-client.h>
#include "ext-data-control-v1-client-protocol.h"

static struct wl_seat *seat;
static struct ext_data_control_manager_v1 *mgr;
static int endless;

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t ver)
{
	(void)d; (void)ver;
	if (!strcmp(iface, ext_data_control_manager_v1_interface.name))
		mgr = wl_registry_bind(r, name, &ext_data_control_manager_v1_interface, 1);
	else if (!strcmp(iface, wl_seat_interface.name) && !seat)
		seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
}
static void global_remove(void *d, struct wl_registry *r, uint32_t name) { (void)d; (void)r; (void)name; }
static const struct wl_registry_listener registry_listener = { global, global_remove };

static void send(void *d, struct ext_data_control_source_v1 *s, const char *type, int fd)
{
	static char buf[64 * 1024];
	(void)d; (void)s; (void)type;
	memset(buf, 'x', sizeof buf);
	if (!endless) {
		/* The descriptor stays open: the reader waits for an end that never comes. */
		if (write(fd, buf, 16) < 0)
			perror("write");
		return;
	}
	while (write(fd, buf, sizeof buf) > 0)
		;
	close(fd);
}
static void cancelled(void *d, struct ext_data_control_source_v1 *s) { (void)d; (void)s; exit(0); }
static const struct ext_data_control_source_v1_listener source_listener = { send, cancelled };

int main(int argc, char **argv)
{
	if (argc != 2 || (strcmp(argv[1], "endless") && strcmp(argv[1], "stall"))) {
		fprintf(stderr, "usage: %s endless|stall\n", argv[0]);
		return 2;
	}
	endless = !strcmp(argv[1], "endless");
	signal(SIGPIPE, SIG_IGN);
	struct wl_display *dpy = wl_display_connect(NULL);
	if (!dpy) {
		perror("wl_display_connect");
		return 1;
	}
	struct wl_registry *reg = wl_display_get_registry(dpy);
	wl_registry_add_listener(reg, &registry_listener, NULL);
	wl_display_roundtrip(dpy);
	if (!mgr || !seat) {
		fprintf(stderr, "the compositor offers no seat or no ext-data-control-v1\n");
		return 1;
	}
	struct ext_data_control_device_v1 *dev = ext_data_control_manager_v1_get_data_device(mgr, seat);
	struct ext_data_control_source_v1 *src = ext_data_control_manager_v1_create_data_source(mgr);
	ext_data_control_source_v1_add_listener(src, &source_listener, NULL);
	ext_data_control_source_v1_offer(src, "text/plain;charset=utf-8");
	ext_data_control_source_v1_offer(src, "text/plain");
	ext_data_control_device_v1_set_selection(dev, src);
	while (wl_display_dispatch(dpy) >= 0)
		;
	return 1;
}
