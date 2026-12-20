#!/bin/bash
# walk.sh [ID]: after loading a test save with that farm (ROW=1 load-save.sh), send villager ID (default 3344) to (29,51.4), then across the farm at
# (39.5,52.5) to (47,52.5); print its x,y every 1.5 s and say whether it went through the farm (|y-52.5| < 1.2 while 38 < x < 41) or round.
Q=$(dirname "$0")/qa.sh; ID=${1:-3344}
pos() { $Q probe "objs 4" | grep " id $ID " | awk '{print $11}'; }
$Q probe "move 29 51.4 $ID" >/dev/null; for i in $(seq 1 12); do sleep 1.5; p=$(pos); done
$Q probe "move 47 52.5 $ID" >/dev/null; through=0
for i in $(seq 1 16); do sleep 1.5; p=$(pos); echo -n "$p "; x=${p%,*}; y=${p#*,}
  awk -v x=$x -v y=$y 'BEGIN{exit !(x>38.2 && x<40.8 && y>51.4 && y<53.6)}' && through=1; done; echo
[ $through = 1 ] && echo "WALKED THROUGH the farm" || echo "went round (blocked)"
