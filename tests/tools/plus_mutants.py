# SPDX-License-Identifier: MPL-2.0
"""plus_mutants.py - copies of the Plus models with one equation changed, for run.sh: each must make
tb_card_plus.v fail, or the testbench does not look at what the change breaks. Written 14 December 2026.

usage: python3 -I tools/plus_mutants.py OUTDIR      (run.sh makes work/good first; prints the mutants' names)
"""
import os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.join(HERE, "..", "work", "good")

MUTANTS = {
    # TSM: /DTACK for a CPU RAM cycle no longer waits for C4M low: half a C4M clock early
    "tsm_dtack_early": ("pal_tsm.v",
        "!AS_n & !q_RAS_n & !q_C4M) |\n            (!C16M & !C8M & !RAM_n & !ROM_n",
        "!AS_n & !q_RAS_n) |\n            (!C16M & !C8M & !RAM_n & !ROM_n"),
    # BMU2: the 245s enabled for the whole of a RAM address, not from /DTACK
    "bmu2_245_no_dtack": ("pal_bmu2.v",
        "OE245_n = (!TSEN0) ? !(!RAM_n & ROM_n & !DTACK_n)",
        "OE245_n = (!TSEN0) ? !(!RAM_n & ROM_n)"),
    # BMU1: /IWM no longer qualified by /AS (the IWM selected by the address alone)
    "bmu1_iwm_no_as": ("pal_bmu1.v",
        "IWM_n = !(A23 & A22 & !A21 & !AS_n)",
        "IWM_n = !(A23 & A22 & !A21)"),
}

def main():
    out = sys.argv[1]
    for name, (fn, old, new) in MUTANTS.items():
        d = os.path.join(out, "mut_" + name)
        if os.path.isdir(d):
            shutil.rmtree(d)
        shutil.copytree(MODELS, d)
        p = os.path.join(d, fn)
        with open(p) as f:
            s = f.read()
        if s.count(old) != 1:
            sys.exit("plus_mutants: %s: the text to change is not in %s exactly once" % (name, fn))
        with open(p, "w") as f:
            f.write(s.replace(old, new))
        print(name)

if __name__ == "__main__":
    main()
