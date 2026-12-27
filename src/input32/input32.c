/* Controllers in 32-bit Linux games on the Razer Edge.
 * The x86 translator (FEX) is a 64-bit program, so the kernel hands out 24-byte input events, while
 * 32-bit games expect 16-byte ones and see garbage. This wraps read() on /dev/input/event* and converts.
 * If a later FEX does it itself, the data already is 16-byte and is passed on unchanged.
 * Build: gcc -m32 -O2 -shared -fPIC -nostdlib -fno-stack-protector -o libedge-input32.so input32.c */
typedef unsigned int u32;
extern int *__errno_location(void);
static inline int sys3(int n, int a, void *b, u32 c)
{ int r; __asm__ volatile("int $0x80" : "=a"(r) : "a"(n), "b"(a), "c"(b), "d"(c) : "memory"); return r; }
static int ret(int r) { if (r < 0 && r > -4096) { *__errno_location() = -r; return -1; } return r; }

/* struct stat64 (i386): st_rdev is 8 bytes at offset 32; input event nodes are char 13:64-95 and 13:256+ */
static int is_event(int fd)
{
    u32 st[32];
    if (sys3(197, fd, st, 0) < 0 || (st[4] & 0170000) != 0020000) return 0;
    u32 major = (st[8] >> 8) & 0xfff, minor = (st[8] & 0xff) | ((st[8] >> 12) & 0xfff00);
    return major == 13 && ((minor >= 64 && minor < 96) || minor >= 256);
}

__attribute__((visibility("default"))) int read(int fd, void *buf, u32 n)
{
    u32 tmp[6 * 64], *out = buf;
    if (n < 16 || n % 16 || n > 4096 || !is_event(fd)) return ret(sys3(3, fd, buf, n));
    u32 want = n / 16 > 64 ? 64 : n / 16;
    int r = sys3(3, fd, tmp, want * 24);
    if (r <= 0) return ret(r);
    if (r % 24 || tmp[1] || tmp[3]) {                       /* already 16-byte events */
        u32 k = (u32)r > n ? n : (u32)r;
        for (u32 i = 0; i < k / 4; i++) out[i] = tmp[i];
        return k;
    }
    for (int i = 0; i < r / 24; i++) {
        u32 *e = tmp + i * 6, *o = out + i * 4;
        o[0] = e[0]; o[1] = e[2]; o[2] = e[4]; o[3] = e[5];
    }
    return r / 24 * 16;
}
