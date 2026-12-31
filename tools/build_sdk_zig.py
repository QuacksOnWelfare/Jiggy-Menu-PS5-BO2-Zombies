#!/usr/bin/env python3
import concurrent.futures, os, pathlib, shutil, subprocess, sys

if len(sys.argv) not in (2, 3):
    print("Usage: build_sdk_zig.py <ps5-payload-sdk-source> [output-sdk]", file=sys.stderr)
    sys.exit(2)

root = pathlib.Path(__file__).resolve().parent.parent
src = pathlib.Path(sys.argv[1]).resolve()
dst = pathlib.Path(sys.argv[2] if len(sys.argv) == 3 else os.environ.get("PS5_PAYLOAD_SDK", root / "build" / "ps5-payload-sdk")).resolve()
work = root / "build" / "sdk-objects"
zig = os.environ.get("ZIG", "zig")
if os.sep in zig:
    zig = os.path.abspath(zig)

def run(args, cwd=None):
    p = subprocess.run([str(x) for x in args], cwd=cwd, text=True, capture_output=True)
    if p.returncode:
        raise RuntimeError(" ".join(map(str,args)) + "\n" + p.stdout + p.stderr)
    return p

for sub in ("target/lib", "target/include", "ldscripts"):
    (dst/sub).mkdir(parents=True, exist_ok=True)
for sub in ("freebsd", "khronos"):
    shutil.copytree(src/"include"/sub, dst/"target/include", dirs_exist_ok=True)
shutil.copytree(src/"include/ps5", dst/"target/include/ps5", dirs_exist_ok=True)
shutil.copy2(src/"host/elf_x86_64.x", dst/"ldscripts/elf_x86_64.x")

common = [zig,"cc","-target","x86_64-freebsd-none","-fPIC","-fno-stack-protector",
          "-femulated-tls","-O1","-D_FORTIFY_SOURCE=0"]
crt_flags = common + ["-ffreestanding","-fno-builtin","-nostdinc","-Wall","-Wextra",
 "-fms-extensions","-Wno-microsoft-anon-tag",
 "-I",src/"crt","-isystem",src/"include/freebsd","-isystem",src/"include"]
libc_flags = common + ["-nostdinc","-isystem",src/"include/freebsd","-isystem",src/"include"]

crt_names = "crt syscall klog nid kernel rtld rtld_so rtld_sprx rtld_payload rtld_dlfcn mdbg patch kernel_procio kernel_iommu _start".split()
jobs=[]
for n in crt_names:
 p=src/"crt"/(n+(".S" if n=="_start" else ".c"))
 jobs.append(("crt",p,crt_flags))
for p in sorted((src/"libc").glob("*.c")):
 if p.name in ("arc4random.c","no-locale.c"):
  print("Omitting unused incompatible libc file",p.name)
  continue
 jobs.append(("libc",p,libc_flags))
jobs.append(("libc",src/"libc/_setjmp.S",libc_flags))
for n in ("libkernel_web","libSceSysCore","libSceLibcInternal","libSceNet"):
 jobs.append(("stub",src/"sce_stubs"/(n+".c"),crt_flags))

def compile_one(j):
 kind,p,flags=j
 outdir=work/kind
 outdir.mkdir(parents=True,exist_ok=True)
 out=outdir/(p.stem+".o")
 extra=["-masm=intel"] if p.name=="_start.S" else []
 try:
  run(flags+extra+["-c",p,"-o",out],cwd=p.parent)
  return kind,p,out,None
 except RuntimeError as e:
  return kind,p,out,str(e)

results=[]
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
 for r in ex.map(compile_one,jobs):
  results.append(r)
  if r[3]:
   print("FAILED",r[1].name,r[3][-1800:],flush=True)

if any(r[3] for r in results):
 sys.exit(1)

lib=dst/"target/lib"
by={r[1].stem:r[2] for r in results if r[0]=="crt"}
run([zig,"ld.lld","-m","elf_x86_64","-r","-o",lib/"crt1.o"]+[by[n] for n in crt_names])
(lib/"libc.a").unlink(missing_ok=True)
run(["ar","rcs",lib/"libc.a"]+[r[2] for r in results if r[0]=="libc"])
for kind,p,out,err in results:
 if kind=="stub":
  run([zig,"ld.lld","-m","elf_x86_64","-shared","-soname",p.stem+".sprx","-o",lib/(p.stem+".so"),out])
print("Built SDK",len(results),"objects")
