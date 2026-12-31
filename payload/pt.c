/* SPDX-License-Identifier: GPL-3.0-or-later */
#include <errno.h>
#include <stdarg.h>
#include <string.h>
#include <unistd.h>
#include <sys/ptrace.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <sys/mman.h>
#include <ps5/kernel.h>

#include "pt.h"

#define PT_AUTHID 0x4800000000010003ULL

static int sys_ptrace(int request, pid_t pid, caddr_t addr, int data) {
    pid_t mypid = getpid();
    uint8_t saved_caps[16];
    uint8_t full_caps[16];
    uint64_t saved_authid = kernel_get_ucred_authid(mypid);

    if (!saved_authid || saved_authid == UINT64_MAX) {
        return -1;
    }
    if (kernel_get_ucred_caps(mypid, saved_caps)) {
        return -1;
    }

    memset(full_caps, 0xff, sizeof(full_caps));
    if (kernel_set_ucred_authid(mypid, PT_AUTHID)) {
        return -1;
    }
    if (kernel_set_ucred_caps(mypid, full_caps)) {
        kernel_set_ucred_authid(mypid, saved_authid);
        return -1;
    }

    int ret = (int)syscall(SYS_ptrace, request, pid, addr, data);

    int r1 = kernel_set_ucred_caps(mypid, saved_caps);
    int r2 = kernel_set_ucred_authid(mypid, saved_authid);
    if (r1 || r2) {
        return -1;
    }
    return ret;
}

intptr_t pt_resolve(pid_t pid, const char *nid) {
    intptr_t addr = kernel_dynlib_resolve(pid, 0x1, nid);
    if (addr) {
        return addr;
    }
    return kernel_dynlib_resolve(pid, 0x2001, nid);
}

int pt_attach(pid_t pid) {
    if (sys_ptrace(PT_ATTACH, pid, 0, 0) == -1) {
        return -1;
    }
    int status = 0;
    for (int attempt = 0; attempt < 2000; attempt++) {
        pid_t r = waitpid(pid, &status, WNOHANG | WUNTRACED);
        if (r == pid && WIFSTOPPED(status)) {
            return 0;
        }
        if (r < 0 && errno != EINTR) {
            break;
        }
        if (r == pid && (WIFEXITED(status) || WIFSIGNALED(status))) {
            break;
        }
        usleep(1000);
    }
    sys_ptrace(PT_DETACH, pid, (caddr_t)1, 0);
    return -1;
}

int pt_detach(pid_t pid, int sig) {
    return sys_ptrace(PT_DETACH, pid, 0, sig);
}

int pt_step(pid_t pid) {
    if (sys_ptrace(PT_STEP, pid, (caddr_t)1, 0)) {
        return -1;
    }
    if (waitpid(pid, 0, 0) < 0) {
        return -1;
    }
    return 0;
}

int pt_getregs(pid_t pid, struct reg *r) {
    return sys_ptrace(PT_GETREGS, pid, (caddr_t)r, 0);
}

int pt_setregs(pid_t pid, const struct reg *r) {
    return sys_ptrace(PT_SETREGS, pid, (caddr_t)r, 0);
}

long pt_syscall(pid_t pid, int sysno, ...) {
    intptr_t addr = pt_resolve(pid, "HoLVWNanBBc");
    struct reg jmp_reg;
    struct reg bak_reg;
    va_list ap;

    if (!addr) {
        return -1;
    }
    addr += 0xa;

    if (pt_getregs(pid, &bak_reg)) {
        return -1;
    }

    memcpy(&jmp_reg, &bak_reg, sizeof(jmp_reg));
    jmp_reg.r_rip = addr;
    jmp_reg.r_rax = sysno;

    va_start(ap, sysno);
    jmp_reg.r_rdi = va_arg(ap, uint64_t);
    jmp_reg.r_rsi = va_arg(ap, uint64_t);
    jmp_reg.r_rdx = va_arg(ap, uint64_t);
    jmp_reg.r_r10 = va_arg(ap, uint64_t);
    jmp_reg.r_r8  = va_arg(ap, uint64_t);
    jmp_reg.r_r9  = va_arg(ap, uint64_t);
    va_end(ap);

    if (pt_setregs(pid, &jmp_reg)) {
        return -1;
    }

    while (jmp_reg.r_rsp <= bak_reg.r_rsp) {
        if (pt_step(pid)) {
            pt_setregs(pid, &bak_reg);
            return -1;
        }
        if (pt_getregs(pid, &jmp_reg)) {
            pt_setregs(pid, &bak_reg);
            return -1;
        }
    }

    if (pt_setregs(pid, &bak_reg)) {
        return -1;
    }

    return jmp_reg.r_rax;
}

intptr_t pt_mmap(pid_t pid, intptr_t addr, size_t len, int prot, int flags, int fd, off_t off) {
    return pt_syscall(pid, SYS_mmap, (uint64_t)addr, (uint64_t)len,
                      (uint64_t)prot, (uint64_t)flags, (uint64_t)fd, (uint64_t)off);
}

int pt_munmap(pid_t pid, intptr_t addr, size_t len) {
    return (int)pt_syscall(pid, SYS_munmap, (uint64_t)addr, (uint64_t)len, 0ULL, 0ULL, 0ULL, 0ULL);
}
