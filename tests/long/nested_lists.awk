# 50,000 lists, each in the one before: this is nesting, and has its message.
BEGIN {
  print "platform console\n"
  for (i = 1; i <= 50000; i++) printf "["
  print ""
}
