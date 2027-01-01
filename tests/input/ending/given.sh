# Gives a line, then a text with no line break, then the end. The pauses let the program wait
# for each one: without them it would print the same. What it printed is printed.
exec 3> given
while IFS= read -r line; do
  echo "$line"
  case "$line" in
    "the steps start") sleep 0.1; echo 'one' >&3 ;;
    "a line: "*) sleep 0.1; printf 'two' >&3; sleep 0.1; exec 3>&- ;;
  esac
done
