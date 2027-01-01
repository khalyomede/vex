# Gives the program's input as it asks for it: each part comes once the program printed a
# line, so nothing here depends on how fast the computer is. What it printed is printed.
exec 3> given
while IFS= read -r line; do
  echo "$line"
  case "$line" in
    "nothing came: "*) printf 'ha' >&3 ;;
    "half a line: "*) printf 'lf\n' >&3 ;;
    "the rest: "*) printf 'in time\n' >&3 ;;
    "no limit written: "*) printf 'two\nlines\n' >&3 ;;
    "a reader: "*) printf 'kept\n' >&3 ;;
    "two tasks wait") printf 'one\ntwo\n' >&3 ;;
    "two tasks: "*) exec 3>&- ;;
  esac
done
