# 20,000 statements in a function, half of them with a try, then 20,000 out of any function.
BEGIN {
  print "platform console\n\nfrom vex import Integer\nfrom vex import Output\nfrom vex import OverflowError\nfrom vex import Result\nfrom vex import String\n"
  print "function (start: Integer) last(): Result<Integer, OverflowError> {\n    variable v0: Integer = start"
  for (i = 1; i < 10000; i++) print "    variable v" i ": Integer = v" (i - 1)
  for (i = 10000; i < 20000; i++) print "    variable v" i ": Integer = try v" (i - 1) ".plus(value = 1)"
  print "\n    return Result.Ok(value = v19999)\n}\n"
  print "variable w0: Integer = match 7.last() {\n    Result.Ok(last: Integer) -> last\n    Result.Error -> 0\n}\n"
  for (i = 1; i < 20000; i++) print "variable w" i ": Integer = w" (i - 1)
  print "variable text: String = w19999.to_string()\n"
  print "return match await Output.log(message = text) {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
