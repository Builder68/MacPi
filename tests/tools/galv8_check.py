# SPDX-License-Identifier: MPL-2.0
"""Decode a GAL16V8 or GAL20V8 JEDEC file and compare it, term by term, with a JED2EQN-style .EQN file.

Usage: python3 -I galv8_check.py FILE.jed FILE.EQN

GAL16V8: 64 rows x 32 columns (2194 fuses); rows 8n..8n+7 feed the OLMC of pin 19-n. XOR 2048-2055,
AC1 2120-2127 (pin order 19..12), PTD 2128-2191, SYN 2192, AC0 2193.
GAL20V8: 64 rows x 40 columns (2706 fuses); rows 8n.. feed the OLMC of pin 22-n. XOR 2560-2567,
AC1 2632-2639 (pin order 22..15), PTD 2640-2703, SYN 2704, AC0 2705.
A '0' fuse connects that column to the product term. Literals here are pin levels (True = pin high).
The 20V8 column maps for registered and complex mode were confirmed against BMU2 and CAS (Mac Plus);
the 20V8 simple-mode map is assumed by analogy with the 16V8 and is not yet confirmed.
"""
import re, sys
from itertools import product as iproduct

DEV = {2194: dict(name="GAL16V8", cols=32, top=19, xor=2048, ac1=2120, ptd=2128, syn=2192, ac0=2193),
       2706: dict(name="GAL20V8", cols=40, top=22, xor=2560, ac1=2632, ptd=2640, syn=2704, ac0=2705)}

def read_jed(path):
    txt = open(path, errors="replace").read()
    q = re.search(r"QF(\d+)", txt)
    n = int(q.group(1)) if q else 2194
    m = re.search(r"\*?\s*F([01])\s*\*", txt)
    default = m.group(1) if m else "0"
    fuses = [default] * n
    for addr, bits in re.findall(r"(?<![A-Za-z])L(\d+)\s+([01\s]+?)\s*(?=\*)", txt):
        bits = re.sub(r"\s", "", bits)
        a = int(addr)
        fuses[a:a + len(bits)] = list(bits)
    return [int(b) for b in fuses[:n]], DEV[n]

def columns(mode, dev):
    """Column pair k -> pin. mode: 'registered', 'complex', 'simple'."""
    if dev["name"] == "GAL16V8":
        cols = [2, 19, 3, 18, 4, 17, 5, 16, 6, 15, 7, 14, 8, 13, 9, 12]
        if mode in ("complex", "simple"):
            cols[1], cols[15] = 1, 11
        if mode == "simple":
            cols[7], cols[9] = None, None   # pins 16, 15: no feedback
    else:
        cols = [2, 23, 3, 22, 4, 21, 5, 20, 6, 19, 7, 18, 8, 17, 9, 16, 10, 15, 11, 14]
        if mode in ("complex", "simple"):
            cols[1], cols[3], cols[17], cols[19] = 1, 23, 14, 13
        if mode == "simple":
            cols[9], cols[11] = None, None  # pins 19, 18: no feedback (assumed)
    return cols

def row_term(f, row, cols):
    w = 2 * len(cols)
    bits = f[row * w:(row + 1) * w]
    if all(b == 1 for b in bits):
        return frozenset()            # no fuse connected: always true
    lits = set()
    for k, pin in enumerate(cols):
        t, c = bits[2 * k] == 0, bits[2 * k + 1] == 0
        if t and c:
            return None               # x * /x: always false
        if pin is None:
            continue
        if t: lits.add((pin, True))
        if c: lits.add((pin, False))
    return frozenset(lits)

def decode(path):
    f, dev = read_jed(path)
    syn, ac0 = f[dev["syn"]], f[dev["ac0"]]
    mode = {(0, 1): "registered", (1, 1): "complex", (1, 0): "simple"}[(syn, ac0)]
    cols = columns(mode, dev)
    out = {}
    for n in range(8):
        pin = dev["top"] - n
        xor, ac1 = f[dev["xor"] + n], f[dev["ac1"] + n]
        rows = range(8 * n, 8 * n + 8)
        live = [r for r in rows if f[dev["ptd"] + r] == 1]
        terms = [row_term(f, r, cols) for r in live]
        if mode == "registered" and ac1 == 0:
            kind, oe, sums = "reg", "pin11", terms
        elif mode == "simple":
            if ac1 == 1:
                kind, oe, sums = "input", None, []
            else:
                kind, oe, sums = "comb", "vcc", terms
        else:
            kind = "comb"
            oe = terms[0] if live and live[0] == 8 * n else "gnd"
            if oe is None: oe = "gnd"   # OE term never true
            sums = terms[1:] if live and live[0] == 8 * n else terms
        if kind == "comb" and not [t for t in sums if t is not None] and oe == "gnd":
            kind = "input"
        out[pin] = dict(dev=dev["name"], kind=kind, xor=xor, oe=oe,
                        sums=set(t for t in sums if t is not None))
    return f"{dev['name']} {mode}", out

def read_eqn(path):
    txt = open(path, errors="replace").read()
    txt = re.sub(r";.*", "", txt)
    head, eqs = re.split(r"\bequations\b", txt, 1)
    names = {}
    for neg, name, pin in re.findall(r"(/?)([A-Za-z_][\w]*)\s*=\s*(\d+)", head):
        names[name] = (int(pin), neg == "/")
    eqs = re.sub(r"\n\s*\+", " +", eqs)
    res = {}
    for line in eqs.splitlines():
        m = re.match(r"\s*(/?)(\w+)(\.oe)?\s*(:?=)\s*(.+)", line)
        if not m:
            continue
        neg, name, oe, op, rhs = m.groups()
        pin, decl_neg = names[name]
        terms = set()
        for t in rhs.split("+"):
            t = t.strip()
            if t == "vcc": terms.add(frozenset()); continue
            if t == "gnd": continue
            lits = set()
            for lit in t.split("*"):
                lit = lit.strip(); ln = lit.startswith("/"); lit = lit.lstrip("/")
                p, dn = names[lit]
                lits.add((p, not (ln ^ dn)))   # pin-level truth
            terms.add(frozenset(lits))
        d = res.setdefault(pin, {})
        if oe:
            d["oe"] = terms
        else:
            d["sums"] = terms
            d["reg"] = op == ":="
            d["active_low"] = (neg == "/") ^ decl_neg
    return res

def fmt(t, names):
    return " * ".join(("" if v else "/") + names.get(p, f"p{p}") for p, v in sorted(t)) or "vcc"

def main(jed, eqn):
    mode, dec = decode(jed)
    ref = read_eqn(eqn)
    pinname = {}
    for neg, name, pin in re.findall(r"(/?)([A-Za-z_]\w*)\s*=\s*(\d+)",
                                     re.split(r"\bequations\b", re.sub(r";.*", "", open(eqn).read()), 1)[0]):
        pinname[int(pin)] = name
    print(f"{jed}: mode {mode}")
    ok = True
    for pin in sorted(dec, reverse=True):
        d, r = dec[pin], ref.get(pin)
        if r is None or "sums" not in r:
            st = "ok" if d["kind"] == "input" or not d["sums"] else "EXTRA IN JED"
            if st != "ok": ok = False
            print(f"  pin {pin} {pinname.get(pin,'')}: {d['kind']} (no equation) {st}")
            continue
        issues = []
        if (d["kind"] == "reg") != r["reg"]: issues.append("reg/comb differs")
        if (d["xor"] == 0) != r["active_low"]: issues.append("polarity differs")
        miss, extra = r["sums"] - d["sums"], d["sums"] - r["sums"]
        for t in miss: issues.append("missing in JED: " + fmt(t, pinname))
        for t in extra: issues.append("extra in JED: " + fmt(t, pinname))
        if d["kind"] == "comb" and "oe" in r:
            doe = {d["oe"]} if isinstance(d["oe"], frozenset) else ({frozenset()} if d["oe"] == "vcc" else set())
            if doe != r["oe"]: issues.append("OE term differs")
        ok &= not issues
        print(f"  pin {pin} {pinname.get(pin,'')}: {d['kind']}, {len(d['sums'])} terms: " +
              ("ok" if not issues else "; ".join(issues)))
    print("  RESULT:", "MATCH" if ok else "DIFFERENCES")
    return ok

if __name__ == "__main__":
    sys.exit(0 if main(sys.argv[1], sys.argv[2]) else 1)
