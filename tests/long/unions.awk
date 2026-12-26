# 10,000 types, a union of all of them, and a match with an arm for each.
BEGIN {
  print "platform console\n\nfrom vex import Integer\nfrom vex import Output\nfrom vex import Result\nfrom vex import String\n"
  for (i = 1; i <= 10000; i++) print "type T" i " {\n    x: Integer\n}\n"
  print "union Any {"
  for (i = 1; i <= 10000; i++) print "    T" i
  print "}\n\nfunction (count: Integer) pick(any: Any): Integer {\n    return match any {"
  for (i = 1; i <= 10000; i++) print "        T" i " -> any.x"
  print "    }\n}\n\nvariable any: Any = T10000(x = 4)\nvariable text: String = 1.pick(any = any).to_string()\n"
  print "return match await Output.log(message = text) {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
