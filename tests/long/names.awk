# A type with 20,000 fields, a function with 20,000 parameters, and both given their values.
BEGIN {
  n = 20000
  print "platform console\n\nfrom vex import Integer\nfrom vex import Output\nfrom vex import Result\nfrom vex import String\n"
  print "type Wide {"
  for (i = 1; i <= n; i++) print "    f" i ": Integer"
  print "}\n\nfunction (wide: Wide) pick("
  for (i = 1; i <= n; i++) print "    p" i ": Integer" (i < n ? "," : "")
  print "): Integer {\n    return p" n "\n}\n\nvariable wide: Wide = Wide("
  for (i = 1; i <= n; i++) print "    f" i " = " i (i < n ? "," : "")
  print ")\n\nvariable picked: Integer = wide.pick("
  for (i = 1; i <= n; i++) print "    p" i " = " i (i < n ? "," : "")
  print ")\n\nvariable text: String = \"${wide.f" n "} and ${picked}\"\n"
  print "return match await Output.log(message = text) {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
