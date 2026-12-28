# sizes.sh: compiles the C of /a and /b, two folders written by c_of.sh, with gcc -O2, 8 at a time:
# size of the code, warnings and time. It runs in the image:
#   docker run --rm -v "$PWD/a/c":/a:ro -v "$PWD/b/c":/b:ro -v "$PWD/tools/checks":/t:ro --entrypoint bash test-vex-ocaml /t/sizes.sh
cd /tmp
for d in a b; do
  mkdir $d; start=$(date +%s%N)
  ls /$d/*.used.c | xargs -P 8 -I{} sh -c 'f=$(basename {} .used.c); gcc -std=gnu11 -O2 -Wall -Wno-unused-function -c {} -o /tmp/'$d'/$f.o 2>> /tmp/'$d'/warnings || echo FAILED $f'
  end=$(date +%s%N); echo "$d: $(( (end-start)/1000000 )) ms, $(size $d/*.o | awk 'NR>1 {t+=$1; d+=$2; b+=$3} END {print t, d, b}') text data bss, $(ls $d/*.o | wc -l) files, $(grep -c warning: $d/warnings) warnings"
done
size a/*.o | awk 'NR>1{print $1, $6}' | sed 's,a/,,' | sort -k2 > sa; size b/*.o | awk 'NR>1{print $1,$6}' | sed 's,b/,,' | sort -k2 > sb
paste sa sb | awk '{print $3-$1, $1, $2}' | sort -n > d; head -3 d; echo ...; tail -8 d
sed 's/:[0-9]*:[0-9]*//' a/warnings | grep warning: | sort | uniq -c | sort -rn | head -5; echo; sed 's/:[0-9]*:[0-9]*//' b/warnings | grep warning: | sort | uniq -c | sort -rn | head -5
