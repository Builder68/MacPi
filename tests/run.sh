#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Tests both MacPi firmwares against a simulated Macintosh Plus / 512Ke: runs that must pass, and runs that must fail.
# usage: tests/run.sh FOLDER_WITH_THE_JED_FILES PATH/TO/iwm.v [512|plus]
# Needs Icarus Verilog and Python 3. Neither the PLD Archive's .jed files nor iwm.v is included (docs/toolchain.md).
# IVERILOG and VVP name other programs; JOBS sets how many runs go side by side (default 6).
[ -d "$1" ] && [ -f "$2" ] || { sed -n 4,6p "$0"; exit 2; }
PLUS_PLD_DIR=$(cd "$1" && pwd); export PLUS_PLD_DIR
IWM=$(cd "$(dirname "$2")" && pwd)/$(basename "$2"); ONLY=${3:-both}
cd "$(dirname "$0")" || exit 1
IVERILOG=${IVERILOG:-iverilog}; VVP=${VVP:-vvp}; JOBS=${JOBS:-6}
W=work; mkdir -p $W/good $W/mut $W/log
rm -f $W/log/*.log $W/log/*.res
python3 -I tools/jed2v.py $W/good > $W/log/models.txt && cp models/mac_plus.v $W/good/ || exit 1
python3 -I tools/plus_mutants.py $W/mut >> $W/log/models.txt || exit 1
P=-Ptb_plus; T15="$P.TPD_PAL=15.0 $P.TCO_PAL=10.0"; T25="$P.TPD_PAL=25.0 $P.TCO_PAL=15.0"

one() { # name, expected result, firmware, models, settings
  n=$1; want=$2; fw=$3; m=$4; shift 4
  case $fw in 512) tb=tb/tb_card_512.v;; *) tb=tb/tb_card_plus_stock.v;; esac
  l=$W/log/$n.log
  "$IVERILOG" -g2005 -DSLOT_ONLY -DBGACK_5V -DNO_BGACK "$@" -o $W/$n.vvp $tb ../cpld/$fw/macpi_${fw}_cpld.v "$IWM" $m/*.v > $l 2>&1 \
    && "$VVP" -n $W/$n.vvp >> $l 2>&1
  if grep -q '^PASS$' $l; then g=PASS; elif grep -q '^FAIL$' $l; then g=FAIL; else g=ERROR; fi
  [ $g = $want ] && v="as expected" || v=UNEXPECTED
  printf '%-28s %-5s %-12s %s\n' $n $g "$v" "$(grep -E '^[0-9]+ checks' $l)" | tee $W/log/$n.res
}
k=0; go() { one "$@" & k=$((k+1)); [ $((k % JOBS)) -eq 0 ] && wait; }

for f in 512 plus; do
  [ $ONLY = both ] || [ $ONLY = $f ] || continue
  go ${f}_pal25            PASS $f $W/good $T25
  go ${f}_pal15            PASS $f $W/good $T15
  go ${f}_pal15_clock25    PASS $f $W/good $T15 $P.LAG=25.0
  go ${f}_pal15_slow_parts PASS $f $W/good $T15 $P.ROM_TACC=250.0 $P.SCC_TRD=250.0
  # wrong on purpose: each must fail
  go ${f}_bad_hold10       FAIL $f $W/good $T25 $P.HOLD_TICKS=2
  for x in tsm_dtack_early bmu2_245_no_dtack bmu1_iwm_no_as; do go ${f}_bad_$x FAIL $f $W/mut/mut_$x $T15; done
done
if [ $ONLY != 512 ]; then
  # a reference 68000 in the board's place, to check the checkers
  go ref68000_pal25        PASS plus $W/good $T25 $P.MASTER=1
  go ref68000_pal15        PASS plus $W/good $T15 $P.MASTER=1
  go bad_ref68000_hold6    FAIL plus $W/good $T25 $P.MASTER=1 $P.REF_DOH=6.0
fi
wait
cat $W/log/*.res > $W/log/SUMMARY.txt
awk '{n++; if ($0 ~ /UNEXPECTED/) u++; for (i=1;i<=NF;i++) if ($i=="checks,") c+=$(i-1)} END {printf "%d runs, %d unexpected, %d checks\n", n, u, c}' $W/log/SUMMARY.txt | tee -a $W/log/SUMMARY.txt
! grep -q UNEXPECTED $W/log/SUMMARY.txt
