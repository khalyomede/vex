# 5,000 matches, each read by the next one, and 5,000 functions given to map.
BEGIN {
  print "platform console\n\nfrom vex import Boolean\nfrom vex import Integer\nfrom vex import List\nfrom vex import Output\nfrom vex import Result\nfrom vex import String\n"
  print "function (start: Integer) last(): Integer {\n    variable v0: Integer = start\n"
  for (i = 1; i < 5000; i++) print "    variable v" i ": Integer = match v" (i - 1) ".is_less_than(value = 3) {\n        Boolean.True -> v" (i - 1) "\n        Boolean.False -> 1\n    }\n"
  print "    return v4999\n}\n\nvariable l0: List<Integer> = [7.last(), 2]\n"
  for (i = 1; i < 5000; i++) print "variable l" i ": List<Integer> = l" (i - 1) ".map(with = function (n: Integer): Integer {\n    return n\n})\n"
  print "variable items: String = l4999.length().to_string()\n"
  print "return match await Output.log(message = items) {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
