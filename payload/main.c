/* SPDX-License-Identifier: GPL-3.0-or-later
 * Jiggy Menu v1.0 - PS5 Remaster by Airxzia
 * Standalone PS5 background payload for Black Ops 2 Zombies (codzm.elf).
 */
#include <errno.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <stddef.h>
#include <stdarg.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <sys/sysctl.h>
#include <sys/types.h>
#include <sys/user.h>

#include <ps5/kernel.h>
#include <ps5/mdbg.h>

#include "pt.h"

extern const uint8_t jiggy_gsc_start[];
extern const uint8_t jiggy_gsc_end[];

int sceKernelSendNotificationRequest(int device, void *req, size_t size, int blocking);
int _sceApplicationGetAppId(int pid, int *app_id);
int sceApplicationContinue(int app_id);

static const char TARGET_PROC[] = "codzm.elf";
static const char TARGET_GSC_NAME[] = "maps/mp/gametypes_zm/_clientids.gsc";
static const size_t TARGET_GSC_NAME_LEN = 36; /* includes NUL terminator */
static const uint8_t GSC_MAGIC[8] = {0x80, 0x47, 0x53, 0x43, 0x0D, 0x0A, 0x00, 0x06};

#define LOCK_PATH       "/system_tmp/jiggy_menu_v1.lock"
#define SCAN_CHUNK_SIZE (1024U * 1024U)
#define IO_CHUNK_SIZE   (64U * 1024U)
#define MAX_HANDLED_PIDS 32

typedef struct {
    uint64_t start;
    uint64_t end;
    uint16_t prot;
    char name[33];
} vm_region_t;

typedef struct {
    uint64_t entry_addr;
    uint64_t name_ptr;
    uint32_t size;
    uint32_t pad;
    uint64_t buf_ptr;
    uint64_t next_name_ptr;
    uint8_t header12[12];
} gsc_entry_t;

#define LOG_DIR "/data/jiggy-menu"
#define LOG_PATH "/data/jiggy-menu/log.txt"
#define BUILD_NAME "Jiggy Menu v1.0 build 8 GSC v23"

static unsigned long long g_log_seq = 0;

static void logmsg(const char *fmt, ...) {
    int saved_errno = errno;
    char line[1024];
    struct timeval tv = {0};
    gettimeofday(&tv, NULL);
    int n = snprintf(line, sizeof(line), "[%lld.%03d #%llu] ",
                     (long long)tv.tv_sec, (int)(tv.tv_usec / 1000),
                     ++g_log_seq);
    if (n < 0) n = 0;
    va_list ap;
    va_start(ap, fmt);
    int m = vsnprintf(line + n, sizeof(line) - (size_t)n - 1, fmt, ap);
    va_end(ap);
    if (m < 0) m = 0;
    size_t len = (size_t)n + (size_t)m;
    if (len > sizeof(line) - 2) len = sizeof(line) - 2;
    line[len++] = '\n';

    int fd = open(LOG_PATH, O_CREAT | O_WRONLY | O_APPEND, 0666);
    if (fd < 0) {
        mkdir(LOG_DIR, 0777);
        fd = open(LOG_PATH, O_CREAT | O_WRONLY | O_APPEND, 0666);
    }
    if (fd >= 0) {
        size_t off = 0;
        while (off < len) {
            ssize_t w = write(fd, line + off, len - off);
            if (w < 0 && errno == EINTR) continue;
            if (w <= 0) break;
            off += (size_t)w;
        }
        close(fd);
    }
    errno = saved_errno;
}

#define ULL(x) ((unsigned long long)(x))

static pid_t g_handled_pids[MAX_HANDLED_PIDS];
static int g_handled_count = 0;

static void notify(const char *fmt, ...) {
    unsigned char req[0xC30];
    memset(req, 0, sizeof(req));
    va_list ap;
    va_start(ap, fmt);
    vsnprintf((char *)(req + 0x2D), 1024, fmt, ap);
    va_end(ap);
    int rc = sceKernelSendNotificationRequest(0, req, sizeof(req), 0);
    logmsg("notification rc=%d: %s", rc, (char *)(req + 0x2D));
}

static bool is_handled_pid(pid_t pid) {
    for (int i = 0; i < g_handled_count; i++) {
        if (g_handled_pids[i] == pid) return true;
    }
    return false;
}

static void mark_handled_pid(pid_t pid) {
    if (is_handled_pid(pid)) return;
    if (g_handled_count < MAX_HANDLED_PIDS) {
        g_handled_pids[g_handled_count++] = pid;
    } else {
        memmove(&g_handled_pids[0], &g_handled_pids[1],
                sizeof(pid_t) * (MAX_HANDLED_PIDS - 1));
        g_handled_pids[MAX_HANDLED_PIDS - 1] = pid;
    }
}

static void prune_dead_pids(void) {
    int dst = 0;
    for (int i = 0; i < g_handled_count; i++) {
        if (kernel_get_proc(g_handled_pids[i]) != 0) {
            g_handled_pids[dst++] = g_handled_pids[i];
        }
    }
    g_handled_count = dst;
}

static bool is_target_name(const char *name, size_t n) {
    char tmp[32];
    if (n >= sizeof(tmp)) n = sizeof(tmp) - 1;
    memcpy(tmp, name, n);
    tmp[n] = '\0';
    return strcmp(tmp, TARGET_PROC) == 0 || strcmp(tmp, "codzm") == 0;
}

static pid_t find_target_pid(void) {
    static int reported_error = 0;
    static bool first_poll = true;
    int mib[3] = {CTL_KERN, KERN_PROC, KERN_PROC_PROC};
    size_t len = 0;
    pid_t found = -1;
    int count = 0;
    bool ok = false;

    if (sysctl(mib, 3, NULL, &len, NULL, 0) == 0 && len > 0) {
        len += len / 4 + 4096;
        uint8_t *buf = (uint8_t *)malloc(len);
        if (buf) {
            if (sysctl(mib, 3, buf, &len, NULL, 0) == 0) {
                ok = true;
                size_t off = 0;
                size_t need = offsetof(struct kinfo_proc, ki_comm) +
                              sizeof(((struct kinfo_proc *)0)->ki_comm);
                while (off + sizeof(int) <= len) {
                    int rec = 0;
                    memcpy(&rec, buf + off, sizeof(rec));
                    if (rec <= 0 || (size_t)rec > len - off) break;
                    if ((size_t)rec >= need) {
                        const uint8_t *kp = buf + off;
                        pid_t pid = 0;
                        char comm[COMMLEN + 1], tdname[TDNAMLEN + 1];
                        memcpy(&pid, kp + offsetof(struct kinfo_proc, ki_pid), sizeof(pid));
                        memcpy(comm, kp + offsetof(struct kinfo_proc, ki_comm), sizeof(comm));
                        memcpy(tdname, kp + offsetof(struct kinfo_proc, ki_tdname), sizeof(tdname));
                        count++;
                        if (pid > 0 && (is_target_name(comm, sizeof(comm)) ||
                                        is_target_name(tdname, sizeof(tdname)))) {
                            found = pid;
                            break;
                        }
                    }
                    off += (size_t)rec;
                }
            }
            free(buf);
        }
    }
    if (first_poll) {
        logmsg("first process poll: ok=%d processes=%d target=%d", ok, count, found);
        first_poll = false;
    }
    if (!ok && !reported_error) {
        logmsg("process poll failed errno=%d", errno);
        reported_error = 1;
    } else if (ok) {
        reported_error = 0;
    }
    return found;
}

static bool proc_read(pid_t pid, uint64_t addr, void *out, size_t len) {
    uint8_t *dst = (uint8_t *)out;
    size_t off = 0;
    while (off < len) {
        size_t chunk = len - off;
        if (chunk > IO_CHUNK_SIZE) chunk = IO_CHUNK_SIZE;
        if (mdbg_copyout(pid, (intptr_t)(addr + off), dst + off, chunk) != 0 &&
            kernel_proc_copyout(pid, (intptr_t)(addr + off), dst + off, chunk) != 0) {
            return false;
        }
        off += chunk;
    }
    return true;
}

static bool proc_write(pid_t pid, uint64_t addr, const void *src, size_t len) {
    const uint8_t *p = (const uint8_t *)src;
    size_t off = 0;
    while (off < len) {
        size_t chunk = len - off;
        if (chunk > IO_CHUNK_SIZE) chunk = IO_CHUNK_SIZE;
        if (mdbg_copyin(pid, p + off, (intptr_t)(addr + off), chunk) != 0 &&
            kernel_proc_copyin(pid, p + off, (intptr_t)(addr + off), chunk) != 0) {
            return false;
        }
        off += chunk;
    }
    return true;
}

static int enum_vm_maps(pid_t pid, vm_region_t **out_maps, int *out_count) {
    *out_maps = NULL;
    *out_count = 0;

    intptr_t kproc = kernel_get_proc(pid);
    if (!kproc) return -1;

    uint32_t fw = kernel_get_fw_version();
    uintptr_t nentries_adj = ((fw & 0xFFFF0000U) >= 0x06000000U) ? 8U : 0U;
    uintptr_t name_adj = ((fw & 0xFFFF0000U) >= 0x06000000U) ? 0x0EU : 0U;

    intptr_t vmspace_kaddr = 0;
    if (kernel_copyout(kproc + KERNEL_OFFSET_PROC_P_VMSPACE,
                       &vmspace_kaddr, sizeof(vmspace_kaddr)) != 0 ||
        !vmspace_kaddr) {
        return -1;
    }

    uint8_t vmspace_buf[0x350];
    memset(vmspace_buf, 0, sizeof(vmspace_buf));
    if (kernel_copyout(vmspace_kaddr, vmspace_buf, sizeof(vmspace_buf)) != 0) {
        return -1;
    }

    int32_t n_entries = 0;
    memcpy(&n_entries, vmspace_buf + 0x1A8 + nentries_adj, sizeof(n_entries));
    if (n_entries <= 0 || n_entries > 8192) {
        return -1;
    }

    vm_region_t *maps = (vm_region_t *)calloc((size_t)n_entries, sizeof(vm_region_t));
    if (!maps) return -1;

    intptr_t cur_entry = 0;
    memcpy(&cur_entry, vmspace_buf + 8, sizeof(cur_entry));

    int count = 0;
    uint8_t entry_buf[0x1C0];
    while (cur_entry != 0 && count < n_entries) {
        memset(entry_buf, 0, sizeof(entry_buf));
        if (kernel_copyout(cur_entry, entry_buf, sizeof(entry_buf)) != 0) {
            break;
        }
        uint64_t start = 0, end = 0;
        memcpy(&start, entry_buf + 0x20, sizeof(start));
        memcpy(&end, entry_buf + 0x28, sizeof(end));
        uint8_t prot = entry_buf[0x64] & 0x0FU;

        maps[count].start = start;
        maps[count].end = end;
        maps[count].prot = prot;
        memcpy(maps[count].name, entry_buf + 0x142 + name_adj, 32);
        maps[count].name[32] = '\0';
        count++;

        intptr_t next_entry = 0;
        memcpy(&next_entry, entry_buf + 8, sizeof(next_entry));
        if (next_entry == cur_entry) break;
        cur_entry = next_entry;
    }

    if (count == 0) {
        free(maps);
        return -1;
    }
    *out_maps = maps;
    *out_count = count;
    return 0;
}

static bool is_user_ptr(uint64_t p) {
    return p >= 0x10000ULL && p <= 0x7FFFFFFFFFFFULL;
}

static bool is_skip_region(const vm_region_t *r) {
    if ((r->prot & 0x07U) != 3U) return true; /* RW non-exec only */
    if (r->start < 0x4000ULL || r->end <= r->start) return true;
    if (r->end > 0x7FFFFFFFFFFFULL) return true;
    uint64_t sz = r->end - r->start;
    if (sz < 0x4000ULL || sz > 0x20000000ULL) return true;
    if (r->start < 0x800004000ULL && r->end > 0x800000000ULL) return true;
    if (strncmp(r->name, "scegnm", 6) == 0 ||
        strncmp(r->name, "sceagc", 6) == 0 ||
        strncmp(r->name, "tlsblk", 6) == 0 ||
        strncmp(r->name, "libSce", 6) == 0) {
        return true;
    }
    return false;
}

static bool is_priority_region(const vm_region_t *r) {
    return strstr(r->name, "codzm") != NULL ||
           strstr(r->name, "eboot") != NULL ||
           strstr(r->name, "executable") != NULL;
}

static bool verify_entry_candidate(pid_t pid, uint64_t entry_addr,
                                   uint64_t name_ptr, uint32_t sz, uint32_t pad,
                                   uint64_t buf_ptr, uint64_t next_name_ptr,
                                   gsc_entry_t *out) {
    char first = 0;
    if (!proc_read(pid, name_ptr, &first, 1) || first != 'm') return false;
    char nbuf[40];
    if (!proc_read(pid, name_ptr, nbuf, TARGET_GSC_NAME_LEN)) return false;
    if (memcmp(nbuf, TARGET_GSC_NAME, TARGET_GSC_NAME_LEN) != 0) return false;

    uint8_t hbuf[0x68];
    if (!proc_read(pid, buf_ptr, hbuf, sizeof(hbuf))) return false;
    if (memcmp(hbuf, GSC_MAGIC, sizeof(GSC_MAGIC)) != 0) return false;
    if (memcmp(hbuf + 0x40, TARGET_GSC_NAME, TARGET_GSC_NAME_LEN) != 0) return false;

    out->entry_addr = entry_addr;
    out->name_ptr = name_ptr;
    out->size = sz;
    out->pad = pad;
    out->buf_ptr = buf_ptr;
    out->next_name_ptr = next_name_ptr;
    memcpy(out->header12, hbuf, 12);
    return true;
}

static bool mapped_readable(const vm_region_t *maps, int count, uint64_t addr, size_t len) {
    for (int i = 0; i < count; i++) {
        const vm_region_t *r = &maps[i];
        if (addr >= r->start && addr < r->end && len <= r->end - addr) {
            if (!(r->prot & 1)) return false;
            if (strncmp(r->name, "scegnm", 6) == 0 ||
                strncmp(r->name, "sceagc", 6) == 0) return false;
            return true;
        }
    }
    return false;
}

static uint64_t g_bad_names[4096];
static unsigned g_scan_reads;
static unsigned g_scan_failed;

static bool scan_buffer(pid_t pid, uint64_t addr, const uint8_t *buf, size_t len,
                        const vm_region_t *maps, int count, gsc_entry_t *out) {
    /* Each asset entry is 24 bytes: name pointer, size + padding, buffer pointer.
       The following eight bytes are retained only for stability verification. */
    for (size_t off = 0; off + 32 <= len; off += 8) {
        uint64_t q0, q1, q2, q3;
        memcpy(&q1, buf + off + 8, 8);
        uint32_t sz = (uint32_t)(q1 & 0xFFFFFFFFULL);
        uint32_t pad = (uint32_t)(q1 >> 32);
        if (pad != 0 || sz < 0x80U || sz > 0x200000U) continue;
        memcpy(&q0, buf + off, 8);
        memcpy(&q2, buf + off + 16, 8);
        if (!is_user_ptr(q0) || !is_user_ptr(q2)) continue;

        unsigned slot = (unsigned)(((q0 >> 3) ^ (q0 >> 15)) & 4095U);
        if (g_bad_names[slot] == q0) continue;
        if (!mapped_readable(maps, count, q0, TARGET_GSC_NAME_LEN) ||
            !mapped_readable(maps, count, q2, 0x68)) continue;

        memcpy(&q3, buf + off + 24, 8);
        g_scan_reads++;
        if (verify_entry_candidate(pid, addr + off, q0, sz, pad, q2, q3, out)) {
            return true;
        }
        char nb[36];
        if (!proc_read(pid, q0, nb, sizeof(nb)) ||
            memcmp(nb, TARGET_GSC_NAME, sizeof(nb)) != 0) {
            g_bad_names[slot] = q0;
        }
    }
    return false;
}

static bool scan_region_for_entry(pid_t pid, const vm_region_t *r, uint8_t *chunk_buf,
                                  const vm_region_t *maps, int count, gsc_entry_t *out) {
    uint64_t addr = r->start;
    while (addr < r->end) {
        uint64_t rem = r->end - addr;
        size_t to_read = rem > SCAN_CHUNK_SIZE ? SCAN_CHUNK_SIZE : (size_t)rem;
        if (to_read < 32) break;

        if (proc_read(pid, addr, chunk_buf, to_read)) {
            if (scan_buffer(pid, addr, chunk_buf, to_read, maps, count, out)) return true;
        } else {
            /* Retry smaller pages if part of a large mapping is unreadable. */
            memset(chunk_buf, 0, to_read);
            for (size_t off = 0; off < to_read; off += 0x4000) {
                size_t n = to_read - off;
                if (n > 0x4000) n = 0x4000;
                if (!proc_read(pid, addr + off, chunk_buf + off, n)) g_scan_failed++;
            }
            if (scan_buffer(pid, addr, chunk_buf, to_read, maps, count, out)) return true;
        }
        if (to_read == SCAN_CHUNK_SIZE && addr + to_read < r->end) {
            addr += to_read - 24;
        } else {
            addr += to_read;
        }
    }
    return false;
}

static bool find_clientids_entry(pid_t pid, uint8_t *chunk_buf, gsc_entry_t *out,
                                 unsigned attempt) {
    vm_region_t *maps = NULL;
    int count = 0;
    bool verbose = attempt == 1 || attempt % 10 == 0;
    if (enum_vm_maps(pid, &maps, &count) != 0) {
        logmsg("pid=%d memory map enumeration failed", pid);
        return false;
    }

    memset(g_bad_names, 0, sizeof(g_bad_names));
    g_scan_reads = 0;
    g_scan_failed = 0;
    bool found = false;
    uint64_t base = 0;

    for (int i = 0; i < count; i++) {
        if (strcmp(maps[i].name, "executable") == 0) {
            base = maps[i].start;
            break;
        }
    }
    if (!base) base = (uint64_t)kernel_dynlib_mapbase_addr(pid, 0);

    if (verbose) {
        logmsg("scan pid=%d attempt=%u maps=%d executable base=0x%llx vmspace offset=0x%llx",
               pid, attempt, count, ULL(base), ULL(KERNEL_OFFSET_PROC_P_VMSPACE));
        for (int i = 0; i < count; i++) {
            if (is_priority_region(&maps[i])) {
                logmsg("  map %.32s 0x%llx-0x%llx prot=%u scan=%d", maps[i].name,
                       ULL(maps[i].start), ULL(maps[i].end), maps[i].prot,
                       !is_skip_region(&maps[i]));
            }
        }
    }

    /* Fast path for the verified 14.42 layout; content must still match. */
    if (base) {
        uint64_t direct = base + 0x148B4E0ULL;
        for (int i = 0; i < count; i++) {
            vm_region_t *r = &maps[i];
            if (is_skip_region(r) || direct < r->start || direct >= r->end ||
                r->end - direct < 32) continue;
            uint8_t raw[32];
            if (proc_read(pid, direct, raw, sizeof(raw))) {
                uint64_t q0, q2, q3;
                uint32_t sz, pad;
                memcpy(&q0, raw, 8);
                memcpy(&sz, raw + 8, 4);
                memcpy(&pad, raw + 12, 4);
                memcpy(&q2, raw + 16, 8);
                memcpy(&q3, raw + 24, 8);
                if (pad == 0 && sz >= 0x80 && sz <= 0x200000 &&
                    mapped_readable(maps, count, q0, TARGET_GSC_NAME_LEN) &&
                    mapped_readable(maps, count, q2, 0x68) &&
                    verify_entry_candidate(pid, direct, q0, sz, pad, q2, q3, out)) {
                    found = true;
                    logmsg("direct executable entry verified at 0x%llx", ULL(direct));
                }
            }
            break;
        }
    }

    for (int pass = 0; pass < 2 && !found; pass++) {
        for (int i = 0; i < count; i++) {
            if (is_skip_region(&maps[i])) continue;
            bool prio = is_priority_region(&maps[i]);
            if ((pass == 0 && !prio) || (pass == 1 && prio)) continue;
            if (scan_region_for_entry(pid, &maps[i], chunk_buf, maps, count, out)) {
                found = true;
                break;
            }
        }
    }

    if (found || verbose) {
        logmsg("scan finished pid=%d found=%d candidate checks=%u unreadable pages=%u",
               pid, found, g_scan_reads, g_scan_failed);
    }
    free(maps);
    return found;
}

static bool entry_matches_exact(pid_t pid, const gsc_entry_t *e) {
    uint8_t raw[32];
    if (!proc_read(pid, e->entry_addr, raw, sizeof(raw))) return false;
    uint64_t np, bp, ep;
    uint32_t sz, pad;
    memcpy(&np, raw + 0, 8);
    memcpy(&sz, raw + 8, 4);
    memcpy(&pad, raw + 12, 4);
    memcpy(&bp, raw + 16, 8);
    memcpy(&ep, raw + 24, 8);
    if (np != e->name_ptr || sz != e->size || pad != e->pad ||
        bp != e->buf_ptr || ep != e->next_name_ptr) {
        return false;
    }
    uint8_t h12[12];
    if (!proc_read(pid, e->buf_ptr, h12, sizeof(h12))) return false;
    return memcmp(h12, e->header12, sizeof(h12)) == 0;
}

static int detach_game(pid_t pid) {
    int app = 0;
    if (_sceApplicationGetAppId(pid, &app) == 0 && app > 0) {
        sceApplicationContinue(app);
    }
    int res = -1;
    for (int i = 0; i < 3 && res != 0; i++) {
        res = pt_detach(pid, 0);
        if (res != 0) usleep(10000);
    }
    return res;
}

/* Leak-free cleanup of an allocation that the game never saw. */
static void release_unused(pid_t pid, uint64_t addr, size_t len) {
    if (!addr) return;
    if (pt_attach(pid) != 0) {
        logmsg("cleanup: could not attach pid=%d to free 0x%llx", pid, ULL(addr));
        return;
    }
    int rc = pt_munmap(pid, (intptr_t)addr, len);
    int dr = detach_game(pid);
    logmsg("cleanup: free 0x%llx rc=%d detach=%d", ULL(addr), rc, dr);
}

enum { INJECT_RETRY = 0, INJECT_DONE = 1, INJECT_STOP = 2 };

static int entry_failure_stop(pid_t pid, const char *why) {
    logmsg("STOP pid=%d: %s; not retrying to avoid repeated attachment", pid, why);
    notify("Jiggy Menu v1.0 failed: %s\nSee /data/jiggy-menu/log.txt", why);
    return INJECT_STOP;
}

static int try_inject_pid(pid_t pid, uint8_t *chunk_buf, unsigned attempt) {
    gsc_entry_t ent;
    if (!find_clientids_entry(pid, chunk_buf, &ent, attempt)) return INJECT_RETRY;

    logmsg("found entry pid=%d at 0x%llx name=0x%llx size=0x%x buf=0x%llx next=0x%llx runtime=%02x%02x%02x%02x",
           pid, ULL(ent.entry_addr), ULL(ent.name_ptr), ent.size, ULL(ent.buf_ptr),
           ULL(ent.next_name_ptr), ent.header12[8], ent.header12[9],
           ent.header12[10], ent.header12[11]);

    /* Stock _clientids is 0x12f bytes. The decision uses only this asset's
       own 24-byte entry, not the following asset entry. */
    bool is_stock = ent.size < 0x4000U;
    if (!is_stock) {
        notify("Jiggy Menu v1.0 already loaded - L2+R3 to open");
        return INJECT_DONE;
    }

    notify("Jiggy Menu: found _clientids entry at 0x%llx", ULL(ent.entry_addr));
    for (int step = 0; step < 5; step++) {
        usleep(500000);
        if (!kernel_get_proc(pid)) {
            logmsg("pid=%d exited during stability wait", pid);
            return INJECT_RETRY;
        }
    }
    if (!entry_matches_exact(pid, &ent)) {
        logmsg("entry changed during stability wait; rescanning");
        return INJECT_RETRY;
    }
    logmsg("entry stable; preparing embedded menu");

    size_t gsc_len = (size_t)((uintptr_t)jiggy_gsc_end - (uintptr_t)jiggy_gsc_start);
    if (gsc_len < 0x100 || gsc_len > 0x200000) {
        return entry_failure_stop(pid, "invalid embedded menu size");
    }

    uint8_t *local_gsc = (uint8_t *)malloc(gsc_len);
    uint8_t *verify_buf = (uint8_t *)malloc(gsc_len);
    if (!local_gsc || !verify_buf) {
        free(local_gsc);
        free(verify_buf);
        return entry_failure_stop(pid, "out of memory");
    }
    memcpy(local_gsc, jiggy_gsc_start, gsc_len);
    memcpy(local_gsc + 8, ent.header12 + 8, 4);

    size_t alloc_len = (gsc_len + 0x3FFFULL) & ~0x3FFFULL;
    logmsg("attaching to pid=%d for allocation of 0x%llx bytes", pid, ULL(alloc_len));
    if (pt_attach(pid) != 0) {
        free(local_gsc);
        free(verify_buf);
        return entry_failure_stop(pid, "could not attach to game");
    }

    intptr_t remote_buf = pt_mmap(pid, 0, alloc_len,
                                  PROT_READ | PROT_WRITE,
                                  MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    bool allocated = remote_buf > 0 && remote_buf != (intptr_t)MAP_FAILED &&
                     is_user_ptr((uint64_t)remote_buf);
    long lock_rc = -1;
    if (allocated) {
        lock_rc = pt_syscall(pid, SYS_mlock, (uint64_t)remote_buf, (uint64_t)alloc_len,
                             0ULL, 0ULL, 0ULL, 0ULL);
    }
    int detach_rc = detach_game(pid);
    logmsg("allocation=0x%llx mlock=%ld detach=%d", ULL(remote_buf), lock_rc, detach_rc);

    if (!allocated || detach_rc != 0) {
        free(local_gsc);
        free(verify_buf);
        return entry_failure_stop(pid, !allocated ? "memory allocation failed" : "could not detach from game");
    }

    bool ok = proc_write(pid, (uint64_t)remote_buf, local_gsc, gsc_len) &&
              proc_read(pid, (uint64_t)remote_buf, verify_buf, gsc_len) &&
              memcmp(local_gsc, verify_buf, gsc_len) == 0;
    free(local_gsc);
    free(verify_buf);
    logmsg("menu write and readback: %s", ok ? "verified" : "FAILED");

    if (!ok) {
        release_unused(pid, (uint64_t)remote_buf, alloc_len);
        return entry_failure_stop(pid, "menu write verification failed");
    }
    if (!entry_matches_exact(pid, &ent)) {
        logmsg("entry changed before repoint; leaving game entry untouched");
        release_unused(pid, (uint64_t)remote_buf, alloc_len);
        return INJECT_RETRY;
    }

    uint8_t patch16[16];
    uint32_t new_sz = (uint32_t)gsc_len;
    uint32_t zero_pad = 0;
    uint64_t new_bp = (uint64_t)remote_buf;
    memcpy(patch16, &new_sz, 4);
    memcpy(patch16 + 4, &zero_pad, 4);
    memcpy(patch16 + 8, &new_bp, 8);

    logmsg("repointing entry 0x%llx size=0x%x buf=0x%llx", ULL(ent.entry_addr), new_sz, ULL(new_bp));
    bool wrote = proc_write(pid, ent.entry_addr + 8ULL, patch16, sizeof(patch16));

    uint8_t rb[32] = {0};
    bool readback = proc_read(pid, ent.entry_addr, rb, sizeof(rb));
    uint64_t rb_np, rb_bp, rb_next;
    uint32_t rb_sz, rb_pad;
    memcpy(&rb_np, rb, 8);
    memcpy(&rb_sz, rb + 8, 4);
    memcpy(&rb_pad, rb + 12, 4);
    memcpy(&rb_bp, rb + 16, 8);
    memcpy(&rb_next, rb + 24, 8);
    logmsg("entry readback ok=%d write=%d name=0x%llx size=0x%x buf=0x%llx next=0x%llx",
           readback, wrote, ULL(rb_np), rb_sz, ULL(rb_bp), ULL(rb_next));

    if (!wrote || !readback || rb_np != ent.name_ptr || rb_sz != new_sz ||
        rb_pad != 0 || rb_bp != new_bp || rb_next != ent.next_name_ptr) {
        /* Keep the allocation: the game may already reference it. */
        return entry_failure_stop(pid, "entry update verification failed");
    }

    notify("Jiggy Menu v1.0 injected - L2+R3 to open");
    return INJECT_DONE;
}

int main(void) {
    unsigned char startup[0xC30];
    memset(startup, 0, sizeof(startup));
    memcpy(startup + 0x2D, "Jiggy Menu v1.0 starting - PS5 Remaster by Airxzia",
           sizeof("Jiggy Menu v1.0 starting - PS5 Remaster by Airxzia"));
    int startup_rc = sceKernelSendNotificationRequest(0, startup, sizeof(startup), 0);

    mkdir(LOG_DIR, 0777);
    chmod(LOG_DIR, 0777);
    struct stat st;
    if (stat(LOG_PATH, &st) == 0 && st.st_size > 1024 * 1024) {
        rename(LOG_PATH, LOG_DIR "/log.previous.txt");
    }
    logmsg("===== %s started; pid=%d firmware=0x%x startup notification rc=%d =====",
           BUILD_NAME, getpid(), kernel_get_fw_version(), startup_rc);
    chmod(LOG_PATH, 0666);

    int lock_fd = open(LOCK_PATH, O_CREAT | O_RDWR, 0644);
    if (lock_fd >= 0) {
        if (flock(lock_fd, LOCK_EX | LOCK_NB) != 0) {
            int e = errno;
            logmsg("single-instance lock failed errno=%d", e);
            notify("Jiggy Menu v1.0 is already running");
            close(lock_fd);
            return 0;
        }
        logmsg("single-instance lock acquired");
    } else {
        logmsg("could not open lock file errno=%d; continuing", errno);
    }

    uint8_t *chunk_buf = (uint8_t *)malloc(SCAN_CHUNK_SIZE);
    if (!chunk_buf) {
        notify("Jiggy Menu v1.0: out of memory");
        if (lock_fd >= 0) close(lock_fd);
        return 1;
    }

    notify("Jiggy Menu v1.0 - PS5 Remaster by Airxzia\nWaiting for BO2 Zombies...");

    pid_t last_pid = -1;
    unsigned attempt = 0;
    int injected = 0;
    for (;;) {
        prune_dead_pids();
        pid_t pid = find_target_pid();
        if (pid != last_pid) {
            if (pid > 0) {
                notify("Jiggy Menu: found codzm pid %d", pid);
            } else if (last_pid > 0) {
                logmsg("codzm pid=%d exited; waiting for BO2 Zombies", last_pid);
                if (injected) {
                    logmsg("exiting after codzm exit so the payload can be launched again");
                    free(chunk_buf);
                    if (lock_fd >= 0) close(lock_fd);
                    return 0;
                }
            }
            last_pid = pid;
            attempt = 0;
        }
        if (pid > 0 && !is_handled_pid(pid)) {
            attempt++;
            int result = try_inject_pid(pid, chunk_buf, attempt);
            if (result != INJECT_RETRY) {
                mark_handled_pid(pid);
                logmsg("pid=%d marked handled result=%d", pid, result);
                if (result == INJECT_DONE) injected = 1;
                if (result == INJECT_STOP) {
                    logmsg("exiting after injection failure so the payload can be launched again");
                    free(chunk_buf);
                    if (lock_fd >= 0) close(lock_fd);
                    return 1;
                }
            } else if (attempt == 1) {
                notify("Jiggy Menu: waiting for BO2 Zombies scripts");
            }
        }
        usleep(1500000);
    }
}
