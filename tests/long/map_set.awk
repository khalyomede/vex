# A map of 20,000 keys, and a set of 20,000 values, all on one line.
BEGIN {
  print "platform console\n\nfrom vex import Integer\nfrom vex import Map\nfrom vex import Output\nfrom vex import Result\nfrom vex import Set\nfrom vex import String\n"
  print "variable ages: Map<String, Integer> = ["
  for (i = 1; i <= 20000; i++) print "    \"n" i "\": " i (i < 20000 ? "," : "")
  printf "]\n\nvariable size: String = match ["
  for (i = 1; i <= 20000; i++) printf "%s", i (i < 20000 ? ", " : "")
  print "].to_set() {\n    Result.Ok(set: Set<Integer>) -> set.length().to_string()\n    Result.Error -> \"twice\"\n}\n"
  print "variable keys: Integer = ages.length()\n"
  print "return match await Output.log(message = \"${keys} keys, ${size} values\") {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
