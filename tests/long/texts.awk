# A text of 1 MB on one line, one of 20,000 lines, one with 20,000 values inside, and
# 20,000 comments.
BEGIN {
  print "platform console\n\nfrom vex import Integer\nfrom vex import Output\nfrom vex import Result\nfrom vex import String\n"
  printf "variable name: String = \"a\"\nvariable wide: String = \""
  for (i = 1; i <= 100000; i++) printf "abcdefghi "
  print "\"\n\nvariable high: String = \"\"\""
  for (i = 1; i <= 20000; i++) print "    line " i " of the text"
  printf "    \"\"\"\n\nvariable filled: String = \""
  for (i = 1; i <= 20000; i++) printf "${name}b"
  print "\"\n"
  for (i = 1; i <= 20000; i++) print "// comment " i
  print "variable first: Integer = wide.length()\nvariable second: Integer = high.length()\nvariable third: Integer = filled.length()\n"
  print "return match await Output.log(message = \"${first}, ${second} and ${third}\") {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
