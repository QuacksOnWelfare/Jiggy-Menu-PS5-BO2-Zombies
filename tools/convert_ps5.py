#!/usr/bin/env python3
"""Convert gsc-tool T6 PC compiled GSC to PS4/PS5 BO2 in-memory format.

Verified against 629 functions across stock PS5 BO2 scripts (_hud_util.gsc, _zm.gsc,
_zm_utility.gsc, _zm_weapons.gsc):
  - PC opcodes 0x00..0x07 (End..GetNegUnsignedShort) are UNSHIFTED (+0) on PS5.
  - PS5 opcode 0x08 is an inserted 64-bit opcode.
  - PC opcodes >= 0x08 (GetInteger..SkipDev) are SHIFTED BY +1 on PS5.
  - Call and GetFunction operands are 8-byte aligned 8-byte pointers.
"""
import struct
import subprocess
import os
import sys
import tempfile
from pathlib import Path

FULL_PATH = "maps/mp/gametypes_zm/_clientids.gsc"
DEFAULT_GSCTOOL = Path(os.environ.get("GSCTOOL", "gsc-tool"))

NOARG = {
    0x00, 0x01, 0x02, 0x03, 0x0D, 0x0E, 0x0F, 0x10, 0x11, 0x12, 0x14, 0x16,
    0x1A, 0x1C, 0x1D, 0x1E, 0x1F, 0x23, 0x25, 0x26, 0x28, 0x2B, 0x2C, 0x2D,
    0x36, 0x37, 0x38, 0x39, 0x3A, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47,
    0x48, 0x49, 0x4A, 0x4B, 0x4C, 0x4D, 0x4E, 0x4F, 0x50, 0x51, 0x52, 0x53,
    0x55, 0x56, 0x57, 0x58, 0x5B, 0x5D, 0x5F, 0x60, 0x61, 0x62, 0x63, 0x64,
    0x65, 0x66, 0x67, 0x68, 0x69, 0x6A, 0x6B, 0x6C, 0x6D, 0x6E, 0x6F, 0x70,
    0x71, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7A,
}
U8 = {0x04, 0x05, 0x18, 0x19, 0x1B, 0x24, 0x27, 0x2F, 0x31, 0x33, 0x35, 0x54, 0x5E}
U16 = {0x06, 0x07, 0x13}
I32 = {0x08, 0x09, 0x5C}
VEC3 = {0x0C}
FIELD = {0x20, 0x21, 0x22}
STRING = {0x0A, 0x0B}
GETFUNC = {0x15}
CALL = {0x29, 0x2A, 0x2E, 0x30, 0x32, 0x34}
JUMP = {0x3B, 0x3C, 0x3D, 0x3E, 0x3F, 0x40, 0x7B}
SAFE = {0x17}
SWITCH = {0x59}
ENDSWITCH = {0x5A}

PC_OP_NAMES = {
    0x00: "OP_End",
    0x01: "OP_Return",
    0x02: "OP_GetUndefined",
    0x03: "OP_GetZero",
    0x04: "OP_GetByte",
    0x05: "OP_GetNegByte",
    0x06: "OP_GetUnsignedShort",
    0x07: "OP_GetNegUnsignedShort",
    0x08: "OP_GetInteger",
    0x09: "OP_GetFloat",
    0x0A: "OP_GetString",
    0x0B: "OP_GetIString",
    0x0C: "OP_GetVector",
    0x0F: "OP_GetSelf",
    0x15: "OP_GetFunction",
    0x17: "OP_SafeCreateLocalVariables",
    0x19: "OP_EvalLocalVariableCached",
    0x1A: "OP_EvalArray",
    0x1C: "OP_EvalArrayRef",
    0x1E: "OP_EmptyArray",
    0x1F: "OP_GetSelfObject",
    0x20: "OP_EvalFieldVariable",
    0x21: "OP_EvalFieldVariableRef",
    0x22: "OP_ClearFieldVariable",
    0x26: "OP_CheckClearParams",
    0x27: "OP_EvalLocalVariableRefCached",
    0x28: "OP_SetVariableField",
    0x29: "OP_CallBuiltin",
    0x2A: "OP_CallBuiltinMethod",
    0x2D: "OP_PreScriptCall",
    0x2E: "OP_ScriptFunctionCall",
    0x30: "OP_ScriptMethodCall",
    0x36: "OP_DecTop",
    0x37: "OP_CastFieldObject",
    0x3B: "OP_JumpOnFalse",
    0x3C: "OP_JumpOnTrue",
    0x3D: "OP_JumpOnFalseExpr",
    0x3E: "OP_JumpOnTrueExpr",
    0x3F: "OP_Jump",
    0x41: "OP_Inc",
    0x42: "OP_Dec",
    0x46: "OP_Equal",
    0x47: "OP_NotEqual",
    0x48: "OP_LessThan",
    0x53: "OP_SizeOf",
    0x59: "OP_Switch",
    0x5A: "OP_EndSwitch",
    0x5B: "OP_Vector",
    0x5F: "OP_IsDefined",
}


def pc_to_ps5_op(op):
    """Map a T6 PC opcode byte to the PS4/PS5 BO2 VM opcode byte."""
    return op if op <= 0x07 else (op + 1) & 0xFF


def ps5_to_pc_op(op):
    """Inverse mapping from PS4/PS5 BO2 VM opcode byte to T6 PC opcode byte."""
    if op == 0x08:
        raise RuntimeError("unexpected PS5-only opcode 0x08")
    return op if op < 0x08 else op - 1


def u16(b, i):
    return struct.unpack_from("<H", b, i)[0]


def u32(b, i):
    return struct.unpack_from("<I", b, i)[0]


def align(pos, n):
    return (pos + n - 1) & ~(n - 1)


def sections(b):
    keys = ["include", "animtree", "cseg", "stf", "exports", "imports", "fixup", "profile", "cseg_size"]
    return dict(zip(keys, struct.unpack_from("<9I", b, 12)))


def decode_func(buf, start, end):
    pos = start
    insts = []
    while pos < end:
        op = buf[pos]
        op_at = pos
        pos += 1
        if op in (0x00, 0x01):
            insts.append({"at": op_at, "op": op, "ops": [], "end": pos})
            if all(x == 0 for x in buf[pos:end]):
                break
            continue
        if op in SAFE:
            count = buf[pos]
            pos += 1
            ops = [("count", bytes([count]), None)]
            for _ in range(count):
                pos = align(pos, 2)
                ops.append(("str", bytes(buf[pos:pos + 2]), pos))
                pos += 2
            insts.append({"at": op_at, "op": op, "ops": ops, "end": pos})
            continue
        if op in U8:
            insts.append({"at": op_at, "op": op, "ops": [("u8", bytes(buf[pos:pos + 1]), pos)], "end": pos + 1})
            pos += 1
            continue
        if op in U16:
            pos = align(pos, 2)
            insts.append({"at": op_at, "op": op, "ops": [("u16", bytes(buf[pos:pos + 2]), pos)], "end": pos + 2})
            pos += 2
            continue
        if op in I32:
            pos = align(pos, 4)
            insts.append({"at": op_at, "op": op, "ops": [("i32", bytes(buf[pos:pos + 4]), pos)], "end": pos + 4})
            pos += 4
            continue
        if op in VEC3:
            pos = align(pos, 4)
            insts.append({"at": op_at, "op": op, "ops": [("vec3", bytes(buf[pos:pos + 12]), pos)], "end": pos + 12})
            pos += 12
            continue
        if op in FIELD or op in STRING:
            pos = align(pos, 2)
            kind = "field" if op in FIELD else "str"
            insts.append({"at": op_at, "op": op, "ops": [(kind, bytes(buf[pos:pos + 2]), pos)], "end": pos + 2})
            pos += 2
            continue
        if op in GETFUNC:
            pos = align(pos, 4)
            insts.append({"at": op_at, "op": op, "ops": [("getfunc", bytes(buf[pos:pos + 4]), pos)], "end": pos + 4})
            pos += 4
            continue
        if op in CALL:
            param_byte = buf[pos]
            pos += 1
            pos = align(pos, 4)
            insts.append({"at": op_at, "op": op, "ops": [("imp", bytes(buf[pos:pos + 4]), pos, param_byte)], "end": pos + 4})
            pos += 4
            continue
        if op in JUMP:
            pos = align(pos, 2)
            rel = struct.unpack_from("<h", buf, pos)[0]
            target = rel + pos + 2
            insts.append({"at": op_at, "op": op, "ops": [("jump", bytes(buf[pos:pos + 2]), pos, target)], "end": pos + 2})
            pos += 2
            continue
        if op in SWITCH:
            pos = align(pos, 4)
            rel = struct.unpack_from("<i", buf, pos)[0]
            target = rel + pos + 4
            insts.append({"at": op_at, "op": op, "ops": [("switch", bytes(buf[pos:pos + 4]), pos, target)], "end": pos + 4})
            pos += 4
            continue
        if op in ENDSWITCH:
            pos = align(pos, 4)
            cnt = u32(buf, pos)
            pos += 4
            cases = []
            for _ in range(cnt):
                val, rel = struct.unpack_from("<Ii", buf, pos)
                tgt = rel + pos + 8
                cases.append((val, tgt))
                pos += 8
            insts.append({"at": op_at, "op": op, "ops": [("endswitch", cnt, cases)], "end": pos})
            continue
        if op in NOARG:
            insts.append({"at": op_at, "op": op, "ops": [], "end": pos})
            continue
        raise RuntimeError(f"unhandled PC opcode {op:#x} at {op_at:#x}")
    return insts


def parse_exports(buf):
    s = sections(buf)
    n = u16(buf, 0x34)
    i = s["exports"]
    out = []
    for _ in range(n):
        crc, off = struct.unpack_from("<II", buf, i)
        nm = u16(buf, i + 8)
        name = buf[nm:buf.find(b"\x00", nm)].decode("ascii", "replace")
        out.append({"crc": crc, "off": off, "name": name, "raw": bytes(buf[i:i + 12])})
        i += 12
    return out


def parse_imports(buf):
    s = sections(buf)
    n = u16(buf, 0x36)
    i = s["imports"]
    out = []
    for _ in range(n):
        head = bytes(buf[i:i + 8])
        cnt = u16(buf, i + 4)
        i += 8
        refs = [u32(buf, i + 4 * k) for k in range(cnt)]
        i += 4 * cnt
        out.append((head, refs))
    return out


def parse_strings(buf):
    s = sections(buf)
    n = u16(buf, 0x32)
    i = s["stf"]
    out = []
    for _ in range(n):
        head = bytes(buf[i:i + 4])
        cnt = buf[i + 2]
        i += 4
        refs = [u32(buf, i + 4 * k) for k in range(cnt)]
        i += 4 * cnt
        out.append((head, refs))
    return out


def _convert_unchecked(buf, new_name=FULL_PATH):
    s = sections(buf)
    inc_cnt = buf[0x3C]
    anim_cnt = buf[0x3D]
    if anim_cnt != 0:
        raise RuntimeError("animtrees not supported in this converter")

    exps = sorted(parse_exports(buf), key=lambda e: e["off"])
    decoded = []
    for idx, e in enumerate(exps):
        start = e["off"]
        end = exps[idx + 1]["off"] if idx + 1 < len(exps) else s["exports"]
        decoded.append((e, decode_func(buf, start, end)))

    orig_strings = buf[0x40:s["include"]]
    delta = 0
    if new_name is not None:
        z = orig_strings.find(b"\x00")
        old_name = orig_strings[:z]
        new_name_b = new_name.encode("ascii")
        delta = len(new_name_b) - len(old_name)
        strings = new_name_b + b"\x00" + orig_strings[z + 1:]
    else:
        strings = orig_strings

    includes = [u32(buf, s["include"] + 4 * k) + delta for k in range(inc_cnt)]

    out = bytearray(buf[:0x40])
    out += strings
    inc_off = len(out)
    for inc in includes:
        out += struct.pack("<I", inc)
    cseg_off = len(out)
    pad = (8 - (cseg_off % 8)) % 8
    out += b"\x00" * pad

    opmap = {}
    endswitch_count_map = {}
    operand_map = {}
    jump_fix = []
    switch_fix = []
    case_fix = []

    for e, insts in decoded:
        while len(out) % 4:
            out.append(0)
        e["new_off"] = len(out)
        for inst in insts:
            op = inst["op"]
            opmap[inst["at"]] = len(out)
            out.append(pc_to_ps5_op(op))
            if op in SAFE:
                out.append(inst["ops"][0][1][0])
                for kind, data, oldpos in inst["ops"][1:]:
                    while len(out) % 2:
                        out.append(0)
                    operand_map[oldpos] = len(out)
                    out += data
            elif op in U8:
                out += inst["ops"][0][1]
            elif op in U16:
                while len(out) % 2:
                    out.append(0)
                out += inst["ops"][0][1]
            elif op in I32 or op in VEC3:
                while len(out) % 4:
                    out.append(0)
                out += inst["ops"][0][1]
            elif op in FIELD or op in STRING:
                while len(out) % 2:
                    out.append(0)
                operand_map[inst["ops"][0][2]] = len(out)
                out += inst["ops"][0][1]
            elif op in GETFUNC:
                while len(out) % 8:
                    out.append(0)
                out += b"\x00" * 8
            elif op in CALL:
                out.append(inst["ops"][0][3])
                while len(out) % 8:
                    out.append(0)
                out += b"\x00" * 8
            elif op in JUMP:
                while len(out) % 2:
                    out.append(0)
                target = inst["ops"][0][3]
                jump_fix.append((len(out), target))
                out += b"\x00\x00"
            elif op in SWITCH:
                while len(out) % 4:
                    out.append(0)
                target = inst["ops"][0][3]
                switch_fix.append((len(out), target))
                out += b"\x00\x00\x00\x00"
            elif op in ENDSWITCH:
                while len(out) % 4:
                    out.append(0)
                old_cnt_pos = align(inst["at"] + 1, 4)
                endswitch_count_map[old_cnt_pos] = len(out)
                cnt = inst["ops"][0][1]
                out += struct.pack("<I", cnt)
                for val, tgt in inst["ops"][0][2]:
                    out += struct.pack("<I", val)
                    case_fix.append((len(out), tgt))
                    out += b"\x00\x00\x00\x00"

    while len(out) % 4:
        out.append(0)

    for pos, target in jump_fix:
        if target not in opmap:
            raise RuntimeError(f"jump target {target:#x} not mapped")
        rel = opmap[target] - (pos + 2)
        if not (-32768 <= rel <= 32767):
            raise RuntimeError(f"jump rel out of range: {rel}")
        struct.pack_into("<h", out, pos, rel)

    for pos, target in switch_fix:
        new_tgt = endswitch_count_map.get(target, opmap.get(target))
        if new_tgt is None:
            raise RuntimeError(f"switch target {target:#x} not mapped")
        struct.pack_into("<i", out, pos, new_tgt - (pos + 4))

    for pos, target in case_fix:
        if target not in opmap:
            raise RuntimeError(f"case target {target:#x} not mapped")
        struct.pack_into("<i", out, pos, opmap[target] - (pos + 4))

    exports_off = len(out)
    for e in exps:
        raw = bytearray(e["raw"])
        struct.pack_into("<I", raw, 4, e["new_off"])
        name_off = u16(raw, 8)
        struct.pack_into("<H", raw, 8, name_off + delta)
        out += raw

    imports_off = len(out)
    for head, refs in parse_imports(buf):
        h = bytearray(head)
        nm, sp = struct.unpack_from("<HH", h, 0)
        struct.pack_into("<H", h, 0, nm + delta)
        if sp:
            struct.pack_into("<H", h, 2, sp + delta)
        out += h
        for r in refs:
            if r not in opmap:
                raise RuntimeError(f"import ref {r:#x} not mapped")
            out += struct.pack("<I", opmap[r])

    stf_off = len(out)
    for head, refs in parse_strings(buf):
        h = bytearray(head)
        nm = u16(h, 0)
        struct.pack_into("<H", h, 0, nm + delta)
        out += h
        for r in refs:
            if r not in operand_map:
                raise RuntimeError(f"string ref {r:#x} not mapped")
            out += struct.pack("<I", operand_map[r])

    struct.pack_into("<I", out, 12, inc_off)
    struct.pack_into("<I", out, 16, stf_off)
    struct.pack_into("<I", out, 20, cseg_off)
    struct.pack_into("<I", out, 24, stf_off)
    struct.pack_into("<I", out, 28, exports_off)
    struct.pack_into("<I", out, 32, imports_off)
    struct.pack_into("<I", out, 36, len(out))
    struct.pack_into("<I", out, 40, len(out))
    struct.pack_into("<I", out, 44, exports_off - cseg_off)
    return bytes(out)



# PS5 renders font scales below 1.0 incorrectly. Check both source and bytecode.
import re
import ast
import operator
import math


def _font_numeric(expr):
    expr = expr.strip()
    try:
        tree = ast.parse(expr, mode="eval")
    except SyntaxError:
        return None
    binary = {
        ast.Add: operator.add, ast.Sub: operator.sub,
        ast.Mult: operator.mul, ast.Div: operator.truediv,
    }
    def ev(n):
        if isinstance(n, ast.Constant) and isinstance(n.value, (int, float)):
            return n.value
        if isinstance(n, ast.UnaryOp) and isinstance(n.op, (ast.USub, ast.UAdd)):
            v = ev(n.operand)
            return -v if isinstance(n.op, ast.USub) else v
        if isinstance(n, ast.BinOp) and type(n.op) in binary:
            return binary[type(n.op)](ev(n.left), ev(n.right))
        raise ValueError("not a constant")
    try:
        return ev(tree.body)
    except (ValueError, ZeroDivisionError, OverflowError):
        return None


def _font_mask_source(text):
    pattern = re.compile(r'"(?:\\.|[^"\\])*"|//[^\n]*|/\*[\s\S]*?\*/')
    return pattern.sub(lambda m: "".join("\n" if ch == "\n" else " " for ch in m.group()), text)


def lint_fontscale_source(text, filename="<source>"):
    masked = _font_mask_source(text)
    errors = []
    checked = 0

    def check(expr, pos, label):
        nonlocal checked
        expr = expr.strip()
        value = _font_numeric(expr)
        if value is None:
            return
        checked += 1
        if not math.isfinite(value) or value < 1.0:
            line = text.count("\n", 0, pos) + 1
            errors.append(f"{filename}:{line}: {label} = {expr} (font scales must be >= 1.0 on PS5)")

    functions = list(re.finditer(r"(?m)^[ \t]*([A-Za-z_]\w*)\s*\([^;{}]*\)\s*\{", masked))
    scopes = []
    for m in functions:
        depth = 0
        end = len(masked)
        for j in range(masked.index("{", m.start()), len(masked)):
            if masked[j] == "{":
                depth += 1
            elif masked[j] == "}":
                depth -= 1
                if depth == 0:
                    end = j + 1
                    break
        scopes.append((m.start(), end))

    def scope_at(pos):
        for a, b in scopes:
            if a <= pos < b:
                return a, b
        return 0, len(masked)

    seen_vars = set()

    def check_expr(expr, pos, label):
        check(expr, pos, label)
        expr = expr.strip()
        # Follow simple local variables assigned font scales, e.g. welcome scale.
        if re.fullmatch(r"[A-Za-z_]\w*(?:\.\w+)*", expr):
            a, b = scope_at(pos)
            key = (a, b, expr)
            if key in seen_vars:
                return
            seen_vars.add(key)
            body = masked[a:b]
            pat = re.compile(r"(?<![\w.])" + re.escape(expr) + r"\s*([+*/-]?=)\s*([^;]+);")
            for m in pat.finditer(body):
                rhs = m.group(2)
                if m.group(1) == "=":
                    check_expr(rhs, a + m.start(), expr)
                else:
                    v = _font_numeric(rhs)
                    if v is not None and ((m.group(1) == "*=" and v < 1) or (m.group(1) == "-=" and v > 0) or (m.group(1) == "/=" and v > 1)):
                        line = text.count("\n", 0, a + m.start()) + 1
                        errors.append(f"{filename}:{line}: {expr} {m.group(1)} {rhs.strip()} may reduce the font scale below 1.0")

    for m in re.finditer(r"\.\s*fontscale\s*([+*/-]?=)(?!=)\s*([^;]+);", masked, re.I):
        if m.group(1) == "=":
            check_expr(m.group(2), m.start(), "fontscale")

    for m in re.finditer(r"\bmake_text\s*\(", masked, re.I):
        start = m.end()
        depth = 0
        args = []
        arg_start = start
        end = None
        for j in range(start, len(masked)):
            ch = masked[j]
            if ch in "([{":
                depth += 1
            elif ch in ")]}":
                if depth == 0:
                    args.append(masked[arg_start:j])
                    end = j
                    break
                depth -= 1
            elif ch == "," and depth == 0:
                args.append(masked[arg_start:j])
                arg_start = j + 1
        if end is not None and len(args) >= 3:
            check_expr(args[2], m.start(), "make_text fontscale")

    # Also catch named font-scale variables that are only assigned for later use.
    for m in re.finditer(r"(?<![\w])(?:font_?scale|menu_font_?scale)\s*=(?!=)\s*([^;]+);", masked, re.I):
        check(m.group(1), m.start(), "fontscale")

    if errors:
        raise RuntimeError("FONTSCALE CHECK FAILED:\n" + "\n".join(dict.fromkeys(errors)))
    return checked


def lint_fontscale_bytecode(dis):
    errors = []
    checked = 0

    def number(ins):
        op, arg = ins[2], ins[3]
        if op == 0x03:
            return 0
        if op in (0x04, 0x06, 0x08, 0x09):
            return arg
        if op in (0x05, 0x07) and isinstance(arg, (int, float)):
            return -arg
        return None

    def check(name, ins):
        nonlocal checked
        v = number(ins)
        if v is not None:
            checked += 1
            if not math.isfinite(v) or v < 1.0:
                errors.append(f"{name}+{ins[0]:#x}: fontscale = {v:g} (must be >= 1.0 on PS5)")

    for name, ins in dis.items():
        variables = set()
        for i, x in enumerate(ins):
            arg = x[3]
            if x[2] == 0x21 and isinstance(arg, tuple) and str(arg[0]).lower() == "fontscale":
                # Walk back to the preceding statement; inspect the assigned value.
                j = i - 1
                while j >= 0 and ins[j][2] not in (0x28, 0x36, 0x2D) and i - j <= 24:
                    j -= 1
                segment = ins[j + 1:i]
                # The first value is the RHS; subsequent instructions read the target.
                if segment:
                    if segment[0][2] == 0x19:
                        variables.add(segment[0][3])
                    else:
                        # Locate the beginning of the object expression by scanning
                        # backward from the field: object, field..., CastFieldObject.
                        # Common forms: self.x, local.x, self.x.y.
                        k = len(segment) - 1
                        if k >= 0 and segment[k][2] == 0x37:
                            k -= 1
                            while k >= 0:
                                op = segment[k][2]
                                if op == 0x20:
                                    k -= 1
                                elif op in (0x0F, 0x19):
                                    k -= 1
                                    break
                                else:
                                    break
                        rhs = segment[:k + 1]
                        if len(rhs) == 1:
                            if rhs[0][2] == 0x19:
                                variables.add(rhs[0][3])
                            else:
                                check(name, rhs[0])
                        elif rhs:
                            # Reject numeric literals below one used directly in a
                            # font-scale expression.
                            for item in rhs:
                                check(name, item)
            if x[2] in CALL and isinstance(arg, tuple) and str(arg[1]).split("::")[-1].lower() == "make_text":
                j = i - 1
                while j >= 0 and ins[j][2] != 0x2D:
                    j -= 1
                segment = ins[j + 1:i]
                vectors = [k for k, item in enumerate(segment) if item[2] in (0x0C, 0x5B, 0x5E)]
                # make_text pushes arguments in reverse order: font, txt, sort,
                # alpha, galpha, glow, col, scale, y, x.
                if len(vectors) >= 2:
                    remaining = segment[vectors[1] + 1:]
                    if remaining:
                        first = remaining[0]
                        if first[2] == 0x19:
                            variables.add(first[3])
                        else:
                            check(name, first)
                elif len(vectors) == 1 and vectors[0] + 1 < len(segment):
                    remaining = segment[vectors[0] + 1:]
                    check(name, remaining[0])

        for i in range(1, len(ins) - 1):
            # Local assignment: value, SetLocalVariableCached.
            if ins[i][2] == 0x27 and ins[i][3] in variables:
                check(name, ins[i - 1])
    if errors:
        raise RuntimeError("FONTSCALE CHECK FAILED:\n" + "\n".join(dict.fromkeys(errors)))
    return checked


def lint_fontscale_file(path):
    path = Path(path)
    return lint_fontscale_source(path.read_text(encoding="utf-8-sig"), str(path))



def convert(buf, new_name=FULL_PATH):
    out = _convert_unchecked(buf, new_name)
    lint_fontscale_bytecode(disasm_ps5(out))
    return out


def disasm_ps5(buf):
    """Independent PS5 bytecode disassembler & structural verifier."""
    s = sections(buf)
    exps = sorted(parse_exports(buf), key=lambda e: e["off"])

    imp_map = {}
    for head, refs in parse_imports(buf):
        nm, sp = struct.unpack_from("<HH", head, 0)
        nm_s = buf[nm:buf.find(b"\x00", nm)].decode("ascii", "replace")
        sp_s = buf[sp:buf.find(b"\x00", sp)].decode("ascii", "replace") if sp else ""
        label = f"{sp_s}::{nm_s}" if sp_s else nm_s
        for r in refs:
            imp_map[r] = label

    str_map = {}
    for head, refs in parse_strings(buf):
        nm = u16(head, 0)
        typ = head[3]
        s_val = buf[nm:buf.find(b"\x00", nm)].decode("ascii", "replace")
        for r in refs:
            str_map[r] = (s_val, typ)

    result = {}
    seen_imp = set()
    seen_str = set()
    for idx, e in enumerate(exps):
        start = e["off"]
        end = exps[idx + 1]["off"] if idx + 1 < len(exps) else s["exports"]
        pos = start
        insts = []
        inst_starts = set()
        jumps = []
        endswitch_counts = set()
        while pos < end:
            op_at = pos
            ps5_op = buf[pos]
            pc_op = ps5_to_pc_op(ps5_op)
            inst_starts.add(op_at)
            pos += 1
            arg = None
            if pc_op in (0x00, 0x01):
                insts.append((op_at, ps5_op, pc_op, None))
                if all(x == 0 for x in buf[pos:end]):
                    break
                continue
            elif pc_op in SAFE:
                cnt = buf[pos]; pos += 1
                names = []
                for _ in range(cnt):
                    pos = align(pos, 2)
                    seen_str.add(pos)
                    names.append(str_map.get(pos, (f"@{pos:#x}", -1))[0])
                    pos += 2
                arg = names
            elif pc_op in U8:
                arg = buf[pos]; pos += 1
            elif pc_op in U16:
                pos = align(pos, 2); arg = u16(buf, pos); pos += 2
            elif pc_op in I32:
                pos = align(pos, 4)
                arg = struct.unpack_from("<f" if pc_op == 0x09 else "<i", buf, pos)[0]
                pos += 4
            elif pc_op in VEC3:
                pos = align(pos, 4)
                arg = struct.unpack_from("<3f", buf, pos)
                pos += 12
            elif pc_op in FIELD or pc_op in STRING:
                pos = align(pos, 2)
                seen_str.add(pos)
                arg = str_map.get(pos, (f"@{pos:#x}", -1))
                pos += 2
            elif pc_op in GETFUNC:
                seen_imp.add(op_at)
                pos = align(pos, 8)
                arg = imp_map.get(op_at, "?")
                pos += 8
            elif pc_op in CALL:
                seen_imp.add(op_at)
                nargs = buf[pos]; pos += 1
                pos = align(pos, 8)
                arg = (nargs, imp_map.get(op_at, "?"))
                pos += 8
            elif pc_op in JUMP:
                pos = align(pos, 2)
                rel = struct.unpack_from("<h", buf, pos)[0]
                tgt = rel + pos + 2
                jumps.append((op_at, tgt))
                arg = hex(tgt)
                pos += 2
            elif pc_op in SWITCH:
                pos = align(pos, 4)
                rel = struct.unpack_from("<i", buf, pos)[0]
                tgt = rel + pos + 4
                jumps.append((op_at, tgt))
                arg = hex(tgt)
                pos += 4
            elif pc_op in ENDSWITCH:
                pos = align(pos, 4)
                endswitch_counts.add(pos)
                cnt = u32(buf, pos); pos += 4
                cases = []
                for _ in range(cnt):
                    val, rel = struct.unpack_from("<Ii", buf, pos)
                    tgt = rel + pos + 8
                    jumps.append((op_at, tgt))
                    cases.append((val, hex(tgt)))
                    pos += 8
                arg = cases
            elif pc_op in NOARG:
                pass
            else:
                raise RuntimeError(f"disasm_ps5: unhandled ps5={ps5_op:#x} (pc={pc_op:#x}) at {op_at:#x} in {e['name']}")
            insts.append((op_at, ps5_op, pc_op, arg))

        valid_targets = inst_starts | endswitch_counts
        for jat, tgt in jumps:
            if tgt not in valid_targets:
                raise RuntimeError(f"disasm_ps5: bad jump at {jat:#x} -> {tgt:#x} in {e['name']}")
        result[e["name"]] = insts

    if set(imp_map.keys()) != seen_imp:
        raise RuntimeError(f"import ref mismatch: {len(imp_map)} table vs {len(seen_imp)} decoded")
    if set(str_map.keys()) != seen_str:
        raise RuntimeError(f"string ref mismatch: {len(str_map)} table vs {len(seen_str)} decoded")
    return result


def verify(b):
    s = sections(b)
    inc_cnt = b[0x3C]
    nexp = u16(b, 0x34)
    nimp = u16(b, 0x36)
    nst = u16(b, 0x32)
    name = b[0x40:b.find(b"\x00", 0x40)].decode("ascii")
    incs = []
    for k in range(inc_cnt):
        off = u32(b, s["include"] + 4 * k)
        incs.append(b[off:b.find(b"\x00", off)].decode("ascii"))
    exps = parse_exports(b)
    dis = disasm_ps5(b)
    print(f"OK len={len(b)} ({len(b):#x}) name={name!r} includes={incs} exports={nexp} imports={nimp} stf={nst} disasm_funcs={len(dis)}")
    return dis


def self_test(gsctool=DEFAULT_GSCTOOL):
    test_gsc = r"""
test_main()
{
    a = 0;
    b = 1;
    c = -1;
    d = 300;
    e = -300;
    f = 100000;
    g = 0.85;
    arr = [];
    for ( i = 0; i < 8; i++ )
    {
        arr[i] = i;
    }
    el = newclienthudelem( self );
    if ( isdefined( el ) )
    {
        el.horzalign = "left";
        el.x = 22;
        el.y = 46;
        el.alpha = 1;
        el.sort = 10;
        el.hidewheninmenu = 0;
        el setshader( "white", 188, 304 );
        el settext( "ok" );
    }
    self.menu_open = 1;
    return arr.size;
}
"""
    # FLOAT/VECTOR CHECK: PS5 GetFloat operands are 4-byte aligned (verified on 192
    # stock floats in _hud_util/_zm/_zm_utility/_zm_weapons); vectors are built from
    # three pushes (z, y, x) followed by OP_Vector, or OP_VectorConstant.
    fv_src = r"""
fv_main()
{
    a = 0.9;
    b = 0.13;
    c = 1.55;
    d = 0.5;
    e = 12.25;
    v = ( 0.13, 0.02, 0.24 );
    w = ( 1, 0.5, 0 );
    u = ( 1, 1, 1 );
    el = newclienthudelem( self );
    el.fontscale = 1.1;
    el.color = ( 0.92, 0.26, 0.98 );
    el.alpha = 0.85;
    return v;
}
"""
    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        src = td / "fvtest.gsc"
        src.write_text(fv_src, encoding="utf-8")
        subprocess.run([str(gsctool), "-m", "comp", "-g", "t6", "-s", "pc", str(src)], check=True, cwd=td, capture_output=True)
        pc_bin = list((td / "compiled" / "t6").rglob("*.gsc"))[0].read_bytes()
        ps5_bin = convert(pc_bin, "maps/mp/gametypes_zm/_fvtest.gsc")
        dis = disasm_ps5(ps5_bin)
        ins = dis["fv_main"]
        got = [round(arg, 4) for _, ps5, pc, arg in ins if pc == 0x09]
        want = [0.9, 0.13, 1.55, 0.5, 12.25, 0.24, 0.02, 0.13, 0.5, 0.98, 0.26, 0.92, 0.85]
        for wv in want:
            if not any(abs(g - wv) < 1e-3 for g in got):
                raise RuntimeError(f"FLOAT SELF-TEST FAILED: {wv} not found in {got}")
        if any(ps5 != 0x0A for _, ps5, pc, arg in ins if pc == 0x09):
            raise RuntimeError("FLOAT SELF-TEST FAILED: GetFloat is not PS5 opcode 0x0A")
        for _, ps5, pc, arg in ins:
            if pc == 0x09:
                opnd = align(_ + 1, 4)
                if opnd % 4:
                    raise RuntimeError("FLOAT SELF-TEST FAILED: operand not 4-aligned")
                val = struct.unpack_from("<f", ps5_bin, opnd)[0]
                if abs(val - arg) > 1e-6:
                    raise RuntimeError("FLOAT SELF-TEST FAILED: operand bytes mismatch")
                for pad in range(_ + 1, opnd):
                    if ps5_bin[pad] != 0:
                        raise RuntimeError("FLOAT SELF-TEST FAILED: non-zero alignment pad")
        vecs = []
        for k, (_, ps5, pc, arg) in enumerate(ins):
            if pc == 0x5B:
                vecs.append(tuple(ins[q][3] if ins[q][2] == 0x09 else (0 if ins[q][2] == 0x03 else ins[q][3]) for q in range(k - 3, k)))
        if len(vecs) < 3:
            raise RuntimeError(f"VECTOR SELF-TEST FAILED: only {len(vecs)} OP_Vector")
        if not any(ps5 == 0x5C for _, ps5, pc, arg in ins if pc == 0x5B):
            raise RuntimeError("VECTOR SELF-TEST FAILED: OP_Vector is not PS5 opcode 0x5C")
        consts = [arg for _, ps5, pc, arg in ins if pc == 0x5E]
        print(f"FLOAT/VECTOR SELF-TEST PASSED ({len(got)} floats, {len(vecs)} vectors, vector constants {consts})")

    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        src = td / "selftest.gsc"
        src.write_text(test_gsc, encoding="utf-8")
        subprocess.run([str(gsctool), "-m", "comp", "-g", "t6", "-s", "pc", str(src)], check=True, cwd=td, capture_output=True)
        pc_bin = list((td / "compiled" / "t6").rglob("*.gsc"))[0].read_bytes()
        ps5_bin = convert(pc_bin, "maps/mp/gametypes_zm/_selftest.gsc")
        dis = verify(ps5_bin)
        insts = dis["test_main"]

        # Assert exact PS5 opcodes for critical instructions
        checks = {
            "GetByte(1)": any(ps5 == 0x04 and pc == 0x04 and arg == 1 for _, ps5, pc, arg in insts),
            "GetNegByte(1)": any(ps5 == 0x05 and pc == 0x05 and arg == 1 for _, ps5, pc, arg in insts),
            "GetUnsignedShort(300)": any(ps5 == 0x06 and pc == 0x06 and arg == 300 for _, ps5, pc, arg in insts),
            "GetNegUnsignedShort(300)": any(ps5 == 0x07 and pc == 0x07 and arg == 300 for _, ps5, pc, arg in insts),
            "GetInteger(100000)": any(ps5 == 0x09 and pc == 0x08 and arg == 100000 for _, ps5, pc, arg in insts),
            "GetFloat(0.85)": any(ps5 == 0x0A and pc == 0x09 and abs(arg - 0.85) < 1e-5 for _, ps5, pc, arg in insts),
            "GetString('white')": any(ps5 == 0x0B and pc == 0x0A and arg == ("white", 0) for _, ps5, pc, arg in insts),
            "EmptyArray(0x1F)": any(ps5 == 0x1F and pc == 0x1E for _, ps5, pc, arg in insts),
            "EvalArrayRef(0x1D)": any(ps5 == 0x1D and pc == 0x1C for _, ps5, pc, arg in insts),
            "EvalFieldVariableRef('alpha')": any(ps5 == 0x22 and pc == 0x21 and arg == ("alpha", 1) for _, ps5, pc, arg in insts),
            "EvalFieldVariableRef('menu_open')": any(ps5 == 0x22 and pc == 0x21 and arg == ("menu_open", 1) for _, ps5, pc, arg in insts),
            "SetVariableField(0x29)": any(ps5 == 0x29 and pc == 0x28 for _, ps5, pc, arg in insts),
            "CastFieldObject(0x38)": any(ps5 == 0x38 and pc == 0x37 for _, ps5, pc, arg in insts),
            "SizeOf(0x54)": any(ps5 == 0x54 and pc == 0x53 for _, ps5, pc, arg in insts),
            "IsDefined(0x60)": any(ps5 == 0x60 and pc == 0x5F for _, ps5, pc, arg in insts),
        }
        for k, ok in checks.items():
            if not ok:
                raise RuntimeError(f"SELF-TEST FAILED: {k}")
        print(f"SELF-TEST PASSED ({len(checks)}/{len(checks)} opcode assertions, {len(insts)} instructions disassembled cleanly)")



    font_tests = [
        ('direct', 'test() { el = newclienthudelem(self); el.fontscale = 0.95; }', False),
        ('helper', 'make_text(x,y,scale,col,glow,galpha,alpha,sort,txt,font) { }\ntest() { el = make_text(6, 8, 0.95, (1,1,1), (0,0,1), 0.5, 1, 4, "x", "default"); }', False),
        ('variable', 'test() { scale = 0.8; el = newclienthudelem(self); el settext("x"); el.fontscale = scale; }', False),
        ('zero', 'test() { el = newclienthudelem(self); el.fontscale = 0; }', False),
        ('negative', 'test() { el = newclienthudelem(self); el.fontscale = -1; }', False),
        ('valid', 'test() { el = newclienthudelem(self); el.fontscale = 1.0; el.alpha = 0.5; }', True),
    ]
    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        for label, body, valid in font_tests:
            try:
                lint_fontscale_source(body, label)
                source_valid = True
            except RuntimeError:
                source_valid = False
            if source_valid != valid:
                raise RuntimeError(f"FONTSCALE SOURCE SELF-TEST FAILED: {label}")
            if label == "helper":
                continue
            src = td / "fonttest.gsc"
            src.write_text(body, encoding="utf-8")
            subprocess.run([str(gsctool), "-m", "comp", "-g", "t6", "-s", "pc", str(src)], check=True, cwd=td, capture_output=True)
            pc_bin = list((td / "compiled" / "t6").rglob("*.gsc"))[0].read_bytes()
            try:
                convert(pc_bin, "maps/mp/gametypes_zm/_fonttest.gsc")
                binary_valid = True
            except RuntimeError as e:
                if "FONTSCALE CHECK FAILED" not in str(e):
                    raise
                binary_valid = False
            if binary_valid != valid:
                raise RuntimeError(f"FONTSCALE BINARY SELF-TEST FAILED: {label}")
    print(f"FONTSCALE SELF-TEST PASSED ({len(font_tests)} cases)")


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "--self-test":
        self_test()
    elif len(sys.argv) == 3 and sys.argv[1] == "--lint":
        try:
            count = lint_fontscale_file(sys.argv[2])
        except RuntimeError as e:
            print(str(e), file=sys.stderr)
            sys.exit(1)
        print(f"FONTSCALE CHECK PASSED ({count} source values)")
    elif len(sys.argv) >= 3:
        src = Path(sys.argv[1])
        dst = Path(sys.argv[2])
        try:
            # Check the source used by the standard build command as well.
            sources = [Path(a) for a in sys.argv[3:]]
            if not sources:
                posix = src.as_posix().lower()
                suffix = "compiled/t6/maps/mp/gametypes_zm/_clientids.gsc"
                if posix.endswith("compiled/t6/_clientids.gsc"):
                    suffix = "compiled/t6/_clientids.gsc"
                if posix.endswith(suffix):
                    build_dir = Path(src.as_posix()[:-len(suffix)] or ".")
                    candidate = build_dir / "maps" / "mp" / "gametypes_zm" / "_clientids.gsc"
                    if candidate.is_file():
                        sources.append(candidate)
                if dst.name.lower() == "jiggy_menu_ps5.gsc":
                    for candidate in (dst.parent / "jiggy_menu_source.gsc",):
                        if candidate.is_file():
                            sources.append(candidate)
            for source in sources:
                lint_fontscale_file(source)
            out = convert(src.read_bytes(), FULL_PATH)
        except RuntimeError as e:
            if "FONTSCALE CHECK FAILED" not in str(e):
                raise
            print(str(e), file=sys.stderr)
            sys.exit(1)
        dst.write_bytes(out)
        verify(out)
    else:
        print("Usage: convert_ps5.py <pc.gsc> <ps5.gsc> [source.gsc] | --lint <source.gsc> | --self-test", file=sys.stderr)
        sys.exit(2)
