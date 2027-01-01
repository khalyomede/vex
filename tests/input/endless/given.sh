# Gives a line once the program printed one, then a line that never ends, as fast as the
# program reads it. What it printed is printed.
exec 3> given
while IFS= read -r line; do
  echo "$line"
  case "$line" in
    "nothing came: "*) echo 'a line' >&3 ;;
    "one came: "*)
      (while printf '%065536d' 0; do :; done) >&3 2>/dev/null &
      exec 3>&- ;;
  esac
done
