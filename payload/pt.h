/* SPDX-License-Identifier: GPL-3.0-or-later */
#pragma once

#include <stdint.h>
#include <sys/types.h>
#include <machine/reg.h>

int pt_attach(pid_t pid);
int pt_detach(pid_t pid, int sig);
int pt_step(pid_t pid);
int pt_getregs(pid_t pid, struct reg *r);
int pt_setregs(pid_t pid, const struct reg *r);
intptr_t pt_resolve(pid_t pid, const char *nid);
long pt_syscall(pid_t pid, int sysno, ...);
intptr_t pt_mmap(pid_t pid, intptr_t addr, size_t len, int prot, int flags, int fd, off_t off);
int pt_munmap(pid_t pid, intptr_t addr, size_t len);
