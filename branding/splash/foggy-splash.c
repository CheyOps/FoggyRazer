/*
 * Foggy Cliff's startup picture: the cliff comes out of the dark, the moon lights
 * up, the name appears, and the moon breathes until something else takes over.
 *
 *   foggy-splash                 on the panel, from early boot until the session starts
 *   foggy-splash --window        in Game Mode, until Steam puts up its own window
 *   foggy-splash --movie W H     raw rgb24 frames for Steam's startup movie, to stdout
 *
 * The panel part (everything about DRM) is from Zaviya's zaviya-splash.c, GPL-2.0;
 * the picture, the window and the movie are new. GPL-2.0 like the original.
 * It never decides whether the boot worked: any failure just exits.
 */
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>
#include <drm/drm.h>
#include <drm/drm_mode.h>

#ifndef SCENE
#define SCENE "/usr/share/foggy-cliff/scene.bin"
#endif
#define INTRO_S 1.5f
#define BREATH_S 3.2f
#define FPS_WAITING 15

enum { UPRIGHT, BOTTOM_UP, LEFT_UP, RIGHT_UP };

/* The scene in the order the target wants its pixels. */
struct picture {
	int w, h;
	uint8_t *bg, *full;	/* without and with the words, 4 bytes a pixel */
	uint8_t *moon;		/* how much of a pixel is moonlight */
	int x0, x1, y0, y1;	/* where moon isn't 0: all that moves after the intro */
};

/* Levels, 256 = as in the picture. */
struct look { int scene, moon, words; };

static float ramp(float t, float a, float b)
{
	t = (t - a) / (b - a);
	t = t < 0 ? 0 : t > 1 ? 1 : t;
	return t * t * (3 - 2 * t);
}

static struct look look_at(float t)
{
	float breath = t > INTRO_S ? 0.5f - 0.5f * cosf(2 * (float)M_PI * (t - INTRO_S) / BREATH_S) : 0;

	return (struct look){
		.scene = 256 * ramp(t, 0, 0.9f),
		.moon = 256 * ramp(t, 0.4f, 1.2f) + 110 * breath,
		.words = 256 * ramp(t, 0.8f, INTRO_S),
	};
}

/* Fill w x h (as seen by the user, before turning) and crop what sticks out. */
static int load_picture(struct picture *p, int w, int h, int turn)
{
	int fd = open(SCENE, O_RDONLY | O_CLOEXEC), side = turn >= LEFT_UP, vw = side ? h : w, vh = side ? w : h;
	uint32_t hd[3];
	const uint8_t *m, *src[3];
	float s, ox, oy;
	size_t n;

	if (fd < 0 || read(fd, hd, 12) != 12 || memcmp(hd, "FCS1", 4) || hd[1] < 2 || hd[1] > 8192 || hd[2] < 2 || hd[2] > 8192)
		return -1;
	n = (size_t)hd[1] * hd[2];
	if (lseek(fd, 0, SEEK_END) < (off_t)(12 + n * 7))
		return -1;
	m = mmap(NULL, 12 + n * 7, PROT_READ, MAP_PRIVATE | MAP_POPULATE, fd, 0);
	close(fd);
	if (m == MAP_FAILED)
		return -1;
	src[0] = m + 12; src[1] = src[0] + n * 3; src[2] = src[1] + n * 3;
	p->w = w; p->h = h; p->x0 = w; p->y0 = h; p->x1 = p->y1 = 0;
	p->bg = malloc((size_t)w * h * 4); p->full = malloc((size_t)w * h * 4); p->moon = malloc((size_t)w * h);
	if (!p->bg || !p->full || !p->moon)
		return -1;
	s = fminf((float)hd[1] / vw, (float)hd[2] / vh);
	ox = (hd[1] - vw * s) / 2; oy = (hd[2] - vh * s) / 2;
	for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
		int u = x, v = y, i = y * w + x, xi, yi, ax, ay, k[4];
		float fx, fy;
		size_t a;

		if (turn == BOTTOM_UP) { u = w - 1 - x; v = h - 1 - y; }
		else if (turn == LEFT_UP) { u = h - 1 - y; v = x; }
		else if (turn == RIGHT_UP) { u = y; v = w - 1 - x; }
		fx = fmaxf(0, fminf(ox + (u + .5f) * s - .5f, hd[1] - 1.01f)); fy = fmaxf(0, fminf(oy + (v + .5f) * s - .5f, hd[2] - 1.01f));
		xi = (int)fx; yi = (int)fy; ax = (fx - xi) * 128; ay = (fy - yi) * 128; a = (size_t)yi * hd[1] + xi;
		k[0] = (128 - ax) * (128 - ay); k[1] = ax * (128 - ay); k[2] = (128 - ax) * ay; k[3] = ax * ay;
#define MIX(b, st, c) ((k[0] * (b)[a * st + c] + k[1] * (b)[(a + 1) * st + c] + k[2] * (b)[(a + hd[1]) * st + c] + k[3] * (b)[(a + hd[1] + 1) * st + c] + 8192) >> 14)
		for (int c = 0; c < 3; c++) {
			p->bg[i * 4 + 2 - c] = MIX(src[0], 3, c);
			p->full[i * 4 + 2 - c] = MIX(src[1], 3, c);
		}
		p->bg[i * 4 + 3] = p->full[i * 4 + 3] = 0;
		p->moon[i] = MIX(src[2], 1, 0);
		if (p->moon[i] > 2) {
			if (x < p->x0) p->x0 = x;
			if (x >= p->x1) p->x1 = x + 1;
			if (y < p->y0) p->y0 = y;
			if (y >= p->y1) p->y1 = y + 1;
		}
	}
	munmap((void *)m, 12 + n * 7);
	return p->x1 > p->x0 ? 0 : -1;
}

/* Pixels x0..x1 of row y as B G R 0. */
static void compose(const struct picture *p, struct look l, int y, int x0, int x1, uint8_t *restrict out)
{
	const uint8_t *restrict bg = p->bg + (size_t)y * p->w * 4, *restrict full = p->full + (size_t)y * p->w * 4;
	const uint8_t *restrict moon = p->moon + (size_t)y * p->w;

	for (int x = x0; x < x1; x++) {
		int level = (l.scene * (255 - moon[x]) + l.moon * moon[x]) / 255;

		for (int c = 0; c < 4; c++) {
			int v = ((bg[x * 4 + c] * (256 - l.words) + full[x * 4 + c] * l.words) >> 8) * level >> 8;

			out[(x - x0) * 4 + c] = v > 255 ? 255 : v;
		}
	}
}

static int write_movie(int w, int h)
{
	struct picture p;
	uint8_t *row = malloc(w * 4);

	if (!row || load_picture(&p, w, h, UPRIGHT))
		return 1;
	for (int i = 0; i < 96; i++) {	/* starts as the window looks, one breath, and fades into Steam */
		float t = i / 30.0f, out = 1 - ramp(t, 2.3f, 3.15f);
		struct look l = look_at(INTRO_S + t);

		l.scene *= out; l.moon *= out;
		for (int y = 0; y < h; y++) {
			compose(&p, l, y, 0, w, row);
			for (int x = 0; x < w; x++) {
				putchar(row[x * 4 + 2]); putchar(row[x * 4 + 1]); putchar(row[x * 4]);
			}
		}
	}
	return 0;
}


#define CARD_WAIT_S 20
#define NO_SESSION_S 120
#define HOLD_S 30

struct panel {
	int fd;
	uint32_t connector, crtc, fb;
	struct drm_mode_modeinfo mode;
	int orientation;
	uint8_t *map;
	uint32_t pitch;
};

static volatile sig_atomic_t session_starting, stopping;

static void on_signal(int sig)
{
	if (sig == SIGUSR1)
		session_starting = 1;
	else
		stopping = 1;
}

static double now(void)
{
	struct timespec ts;

	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec + ts.tv_nsec / 1e9;
}

static void nap(double s)
{
	struct timespec ts = { (time_t)s, (long)((s - (time_t)s) * 1e9) };

	nanosleep(&ts, NULL);	/* the signals end it early, which is what we want */
}

static int panel_orientation(int fd, uint32_t connector, int w, int h)
{
	struct drm_mode_obj_get_properties get = {
		.obj_id = connector, .obj_type = DRM_MODE_OBJECT_CONNECTOR,
	};
	uint32_t ids[64];
	uint64_t values[64];

	get.props_ptr = (uintptr_t)ids;
	get.prop_values_ptr = (uintptr_t)values;
	get.count_props = 64;
	if (ioctl(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &get) == 0) {
		for (uint32_t i = 0; i < get.count_props && i < 64; i++) {
			struct drm_mode_get_property prop = { .prop_id = ids[i] };

			if (ioctl(fd, DRM_IOCTL_MODE_GETPROPERTY, &prop) == 0 &&
			    !strcmp(prop.name, "panel orientation") && values[i] <= RIGHT_UP)
				return (int)values[i];
		}
	}
	/* No property on a portrait panel: every handheld we know holds it sideways. */
	return w < h ? RIGHT_UP : UPRIGHT;
}

/* Same override the session uses, for panels whose device tree has no rotation. */
static int env_orientation(int fallback)
{
	static const char *const files[] = {
		"/usr/lib/environment.d/60-redmagic6-gamescope.conf",
		"/usr/lib/environment.d/60-odin3-gamescope.conf",
	};
	char line[128];

	for (size_t i = 0; i < sizeof(files) / sizeof(files[0]); i++) {
		FILE *f = fopen(files[i], "r");

		if (!f)
			continue;
		while (fgets(line, sizeof(line), f)) {
			if (strncmp(line, "GAMESCOPE_ORIENTATION=", 22))
				continue;
			fclose(f);
			if (!strncmp(line + 22, "right", 5))
				return RIGHT_UP;
			if (!strncmp(line + 22, "left", 4))
				return LEFT_UP;
			return fallback;
		}
		fclose(f);
	}
	return fallback;
}

static int flipped(int orientation)
{
	static const int opposite[] = { BOTTOM_UP, UPRIGHT, RIGHT_UP, LEFT_UP };

	return access("/etc/steamos-arm/flip-screen", F_OK) ? orientation : opposite[orientation];
}

/* The firmware's screen, handed over by the kernel until the real driver loads: what we draw there is lost. */
static int temporary(int fd)
{
	char name[16] = "";
	struct drm_version v = { .name = name, .name_len = sizeof(name) - 1 };

	return ioctl(fd, DRM_IOCTL_VERSION, &v) == 0 && !strcmp(name, "simpledrm");
}

/*
 * The kernel sets up its text console on a new display while holding locks that all of
 * userspace needs; changing the picture at that moment froze a boot. So wait for it to finish.
 */
static int console_ready(void)
{
	static double since;
	char name[32] = "";
	int fd = open("/sys/class/graphics/fb0/name", O_RDONLY | O_CLOEXEC), n = fd < 0 ? 0 : read(fd, name, sizeof(name) - 1);

	if (fd >= 0)
		close(fd);
	if (n <= 0 || !strncmp(name, "simpledrm", 9))
		since = 0;
	else if (!since)
		since = now();
	return since && now() - since > 0.4;
}

/* First connected panel on this card, the built-in one before anything else. */
static int find_panel(int fd, struct panel *p)
{
	struct drm_mode_card_res res = { 0 };
	uint32_t conns[16], crtcs[8], encs[16];
	int best = -1;

	if (ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res))
		return -1;
	if (res.count_connectors > 16 || res.count_crtcs > 8 || !res.count_crtcs)
		return -1;
	res.connector_id_ptr = (uintptr_t)conns;
	res.crtc_id_ptr = (uintptr_t)crtcs;
	res.count_fbs = res.count_encoders = 0;
	if (ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res))
		return -1;

	for (uint32_t i = 0; i < res.count_connectors; i++) {
		struct drm_mode_modeinfo modes[64];
		struct drm_mode_get_connector c = { .connector_id = conns[i] };
		int rank;

		if (ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &c))
			continue;
		if (c.connection != 1 || !c.count_modes || c.count_encoders > 16)
			continue;
		if (c.count_modes > 64)
			c.count_modes = 64;
		c.modes_ptr = (uintptr_t)modes;
		c.encoders_ptr = (uintptr_t)encs;
		c.count_props = 0;
		if (ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &c) || !c.count_modes)
			continue;
		rank = c.connector_type == DRM_MODE_CONNECTOR_DSI ? 2 :
		       c.connector_type == DRM_MODE_CONNECTOR_eDP ? 1 : 0;
		if (rank <= best)
			continue;
		best = rank;
		p->connector = conns[i];
		p->mode = modes[0];
		for (uint32_t m = 0; m < c.count_modes; m++) {
			if (modes[m].type & DRM_MODE_TYPE_PREFERRED) {
				p->mode = modes[m];
				break;
			}
		}
		p->crtc = 0;
		for (uint32_t e = 0; e < c.count_encoders && !p->crtc; e++) {
			struct drm_mode_get_encoder enc = { .encoder_id = encs[e] };

			if (ioctl(fd, DRM_IOCTL_MODE_GETENCODER, &enc))
				continue;
			if (enc.crtc_id) {
				p->crtc = enc.crtc_id;
				break;
			}
			for (uint32_t k = 0; k < res.count_crtcs; k++) {
				if (enc.possible_crtcs & 1u << k) {
					p->crtc = crtcs[k];
					break;
				}
			}
		}
	}
	return best >= 0 && p->crtc ? 0 : -1;
}

static int open_panel(struct panel *p)
{
	double give_up = now() + CARD_WAIT_S;

	while (!stopping && !session_starting && now() < give_up) {
		for (int i = 0; i < 4; i++) {
			char path[32];
			int fd;

			snprintf(path, sizeof(path), "/dev/dri/card%d", i);
			fd = open(path, O_RDWR | O_CLOEXEC);
			if (fd < 0)
				continue;
			if (!temporary(fd) && console_ready() && find_panel(fd, p) == 0) {
				p->fd = fd;
				return 0;
			}
			close(fd);
		}
		nap(0.1);
	}
	return -1;
}

static int show_buffer(struct panel *p)
{
	struct drm_mode_create_dumb dumb = {
		.width = p->mode.hdisplay, .height = p->mode.vdisplay, .bpp = 32,
	};
	struct drm_mode_map_dumb map = { 0 };
	struct drm_mode_fb_cmd fb = { 0 };
	struct drm_mode_crtc crtc = { 0 };

	if (ioctl(p->fd, DRM_IOCTL_MODE_CREATE_DUMB, &dumb))
		return -1;
	fb.width = dumb.width;
	fb.height = dumb.height;
	fb.pitch = dumb.pitch;
	fb.bpp = 32;
	fb.depth = 24;
	fb.handle = dumb.handle;
	if (ioctl(p->fd, DRM_IOCTL_MODE_ADDFB, &fb))
		return -1;
	p->fb = fb.fb_id;
	p->pitch = dumb.pitch;
	map.handle = dumb.handle;
	if (ioctl(p->fd, DRM_IOCTL_MODE_MAP_DUMB, &map))
		return -1;
	p->map = mmap(NULL, dumb.size, PROT_READ | PROT_WRITE, MAP_SHARED, p->fd, map.offset);
	if (p->map == MAP_FAILED)
		return -1;
	memset(p->map, 0, dumb.size);
	crtc.crtc_id = p->crtc;
	crtc.fb_id = p->fb;
	crtc.set_connectors_ptr = (uintptr_t)&p->connector;
	crtc.count_connectors = 1;
	crtc.mode = p->mode;
	crtc.mode_valid = 1;
	return ioctl(p->fd, DRM_IOCTL_MODE_SETCRTC, &crtc);
}

static void flush_panel(struct panel *p)
{
	struct drm_mode_fb_dirty_cmd dirty = { .fb_id = p->fb };

	/* Command mode panels need it, the others say no. */
	ioctl(p->fd, DRM_IOCTL_MODE_DIRTYFB, &dirty);
}

/* False once another program's buffer is on the panel. */
static int panel_is_ours(const struct panel *p)
{
	struct drm_mode_crtc crtc = { .crtc_id = p->crtc };

	if (ioctl(p->fd, DRM_IOCTL_MODE_GETCRTC, &crtc))
		return 0;
	return crtc.fb_id == p->fb;
}

static void draw(struct panel *p, const struct picture *pic, struct look l, int all)
{
	int x0 = all ? 0 : pic->x0, x1 = all ? pic->w : pic->x1;

	for (int y = all ? 0 : pic->y0; y < (all ? pic->h : pic->y1); y++)
		compose(pic, l, y, x0, x1, p->map + (size_t)y * p->pitch + x0 * 4);
	flush_panel(p);
}

static int run_on_panel(void)
{
	struct panel p = { .fd = -1 };
	struct picture pic;
	double start, held = 0;
	int settled = 0;

	if (open_panel(&p))
		return 0;
	p.orientation = flipped(env_orientation(panel_orientation(p.fd, p.connector, p.mode.hdisplay, p.mode.vdisplay)));
	if (load_picture(&pic, p.mode.hdisplay, p.mode.vdisplay, p.orientation) || show_buffer(&p))
		return 0;
	start = now();
	fprintf(stderr, "on the panel, %dx%d\n", pic.w, pic.h);
	while (!stopping && now() - start < NO_SESSION_S) {
		float t = now() - start;

		/*
		 * The session needs to be master, but closing would clear the panel. Stay
		 * open and keep going until the session has put up its own picture.
		 */
		if (session_starting && !held) {
			ioctl(p.fd, DRM_IOCTL_DROP_MASTER, 0);
			held = now();
		}
		if (held && (now() - held > HOLD_S || !panel_is_ours(&p)))
			break;
		draw(&p, &pic, look_at(t), !settled);
		settled = t > INTRO_S;
		nap(settled ? 1.0 / FPS_WAITING : 1.0 / 60);
	}
	return 0;
}

/* ---- the window: just enough X11 to put a picture up in gamescope ---- */

#define LINGER_S 1.0	/* Steam's window is black at first */

static int xfd;
static uint32_t xseq;

static int xread(void *b, size_t n)
{
	for (size_t got = 0; got < n;) {
		ssize_t r = read(xfd, (char *)b + got, n - got);

		if (r <= 0 && errno != EINTR)
			return -1;
		if (r > 0)
			got += r;
	}
	return 0;
}

static int xsend(const void *b, size_t n)
{
	for (size_t put = 0; put < n;) {
		ssize_t r = write(xfd, (const char *)b + put, n - put);

		if (r <= 0 && errno != EINTR)
			return -1;
		if (r > 0)
			put += r;
	}
	return 0;
}

static int xreq(const void *b, size_t n) { xseq++; return xsend(b, n); }

/* The reply to the last request, with whatever follows it. NULL: an error came back, or the server left. */
static uint32_t *xreply(void)
{
	for (;;) {
		uint32_t h[8], *r;

		if (xread(h, 32))
			return NULL;
		if ((h[0] & 0xff) > 1)
			continue;	/* an event */
		if ((h[0] >> 16) != (xseq & 0xffff))
			continue;	/* an error about an earlier request */
		if ((h[0] & 0xff) == 0)
			return NULL;
		if (h[1] > 1 << 20 || !(r = malloc(32 + h[1] * 4)))
			return NULL;
		memcpy(r, h, 32);
		if (xread(r + 8, h[1] * 4)) {
			free(r);
			return NULL;
		}
		return r;
	}
}

static uint32_t xatom(const char *name)
{
	uint32_t b[16] = { 0 }, n = strlen(name), *r, a;

	b[0] = 16 | (2 + (n + 3) / 4) << 16; b[1] = n;
	memcpy(b + 2, name, n);
	if (xreq(b, 8 + (n + 3) / 4 * 4) || !(r = xreply()))
		return 0;
	a = r[2];
	free(r);
	return a;
}

/* Is another program showing a window that covers most of the screen? */
static int covered(uint32_t root, uint32_t own, int w, int h)
{
	uint32_t q[2] = { 15 | 2 << 16, root }, *tree, found = 0;
	int kids;

	if (xreq(q, 8) || !(tree = xreply()))
		return -1;
	kids = tree[4] & 0xffff;
	for (int i = 0; i < kids && !found; i++) {
		uint32_t a[2] = { 3 | 2 << 16, tree[8 + i] }, g[2] = { 14 | 2 << 16, tree[8 + i] }, *r;
		int seen;

		if (tree[8 + i] == own || xreq(a, 8) || !(r = xreply()))
			continue;
		seen = (r[6] >> 16 & 0xff) == 2 && (r[3] & 0xffff) == 1;	/* viewable, can show something */
		free(r);
		if (!seen || xreq(g, 8) || !(r = xreply()))
			continue;
		if ((int)(r[4] & 0xffff) >= w / 2 && (int)(r[4] >> 16) >= h / 2)
			found = tree[8 + i];
		free(r);
	}
	free(tree);
	return found;
}

static int put_rows(const struct picture *pic, struct look l, uint32_t win, uint32_t gc, int x0, int x1, int y0, int y1)
{
	int w = x1 - x0, most = 65000 / w < 1 ? 1 : 65000 / w;
	static uint32_t *buf;

	if (!buf && !(buf = malloc(24 + 4 * 65535)))
		return -1;
	for (int y = y0; y < y1; y += most) {
		int n = y1 - y < most ? y1 - y : most;

		buf[0] = 72 | 2 << 8 | (uint32_t)(6 + w * n) << 16;
		buf[1] = win; buf[2] = gc; buf[3] = w | (uint32_t)n << 16; buf[4] = x0 | (uint32_t)y << 16; buf[5] = 24 << 8;
		for (int i = 0; i < n; i++)
			compose(pic, l, y + i, x0, x1, (uint8_t *)(buf + 6 + i * w));
		if (xreq(buf, 24 + 4 * w * n))
			return -1;
	}
	return 0;
}

static int run_in_window(void)
{
	const char *d = getenv("DISPLAY");
	struct sockaddr_un sa = { .sun_family = AF_UNIX };
	uint32_t hello[3] = { 'l' | 11 << 16, 0, 0 }, h[2], *s, root, win, gc, *scr;
	double start = now(), other = 0;
	struct picture pic;
	int w, sh, frame = 0;

	snprintf(sa.sun_path, sizeof(sa.sun_path), "/tmp/.X11-unix/X%d", d && *d == ':' ? atoi(d + 1) : 0);
	while ((xfd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0)) >= 0 && connect(xfd, (void *)&sa, sizeof(sa))) {
		close(xfd);
		if (stopping || now() - start > 10)
			return 0;
		nap(0.1);
	}
	if (xsend(hello, 12) || xread(h, 8) || (h[0] & 0xff) != 1 || !(s = malloc((h[1] >> 16) * 4)) || xread(s, (h[1] >> 16) * 4))
		return 0;
	/* s: release, id base, id mask, motion, vendor length | max request, screens and formats, ... */
	scr = s + 8 + ((s[4] & 0xffff) + 3) / 4 + ((s[5] >> 8 & 0xff) * 2);
	root = scr[0]; w = scr[5] & 0xffff; sh = scr[5] >> 16;
	win = s[1] | 1; gc = s[1] | 2;
	if (load_picture(&pic, w, sh, UPRIGHT))
		return 0;
	{
		uint32_t mk[9] = { 1 | 9 << 16, win, root, 0, w | (uint32_t)sh << 16, 1 << 16, 0, 1 << 1, 0 };
		uint32_t g[4] = { 55 | 4 << 16, gc, win, 0 }, map[2] = { 8 | 2 << 16, win };
		uint32_t game = xatom("STEAM_GAME"), type = 6 /* CARDINAL */;
		uint32_t pr[7] = { 18 | 7 << 16, win, game, type, 32, 1, 769 };	/* what Steam's own menu says it is */
		uint32_t nm[9] = { 18 | 9 << 16, win, 39 /* WM_NAME */, 31 /* STRING */, 8, 11 };

		memcpy(nm + 6, "Foggy Cliff", 11);
		if (xreq(mk, 36) || xreq(g, 16) || xreq(pr, 28) || xreq(nm, 36) || xreq(map, 8))
			return 0;
	}
	/* gamescope shows nothing until Steam names the app to show, so do that for it. Steam sets its own list later. */
	if (covered(root, win, w, sh) == 0) {
		uint32_t show[7] = { 18 | 7 << 16, root, xatom("GAMESCOPECTRL_BASELAYER_APPID"), 6, 32, 1, 769 };

		if (xreq(show, 28))
			return 0;
	}
	fprintf(stderr, "window up, %dx%d\n", w, sh);
	start = now();
	while (!stopping && now() - start < 90) {
		struct look l = look_at(INTRO_S + (float)(now() - start));
		int c;

		/* All of it a few times at first: the server drops what is drawn before the window shows. */
		if (frame++ < 3 ? put_rows(&pic, l, win, gc, 0, w, 0, sh) : put_rows(&pic, l, win, gc, pic.x0, pic.x1, pic.y0, pic.y1))
			return 0;
		if ((c = covered(root, win, w, sh)) < 0)
			return 0;
		if (c && !other) {
			other = now();
			fprintf(stderr, "Steam's window is there after %.1f s\n", other - start);
		}
		if (other && now() - other > LINGER_S)
			break;
		nap(1.0 / FPS_WAITING);
	}
	return 0;
}

int main(int argc, char **argv)
{
	signal(SIGUSR1, on_signal);
	signal(SIGTERM, on_signal);
	if (argc == 4 && !strcmp(argv[1], "--movie"))
		return write_movie(atoi(argv[2]), atoi(argv[3]));
	if (argc == 2 && !strcmp(argv[1], "--window"))
		return run_in_window();
	return run_on_panel();
}
