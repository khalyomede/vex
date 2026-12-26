# An enumerable with 20,000 variants, and a match with an arm for each.
BEGIN {
  print "platform console\n\nfrom vex import Integer\nfrom vex import Output\nfrom vex import Result\nfrom vex import String\n"
  print "enumerable Status {"
  for (i = 1; i <= 20000; i++) print "    V" i
  print "}\n\nfunction (status: Status) number(): Integer {\n    return match status {"
  for (i = 1; i <= 20000; i++) print "        Status.V" i " -> " i
  print "    }\n}\n\nvariable text: String = Status.V20000.number().to_string()\n"
  print "return match await Output.log(message = text) {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
