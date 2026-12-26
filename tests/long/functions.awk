# 10,000 functions, and a contract with 10,000 functions.
BEGIN {
  print "platform console\n\nfrom vex import Integer\nfrom vex import Output\nfrom vex import Result\n"
  print "function (count: Integer) f0(): Integer {\n    return count\n}\n"
  for (i = 1; i < 10000; i++) print "function (count: Integer) f" i "(): Integer {\n    return count.f" (i % 20 ? i - 1 : 0) "()\n}\n"
  print "contract Many {"
  for (i = 0; i < 10000; i++) print "    g" i "(): Integer"
  print "}\n\ntype One implements Many {\n    x: Integer\n}\n"
  for (i = 0; i < 10000; i++) print "function (one: One) g" i "(): Integer {\n    return one.x\n}\n"
  print "variable many: Many = One(x = 5)\nvariable first: Integer = 7.f9999()\nvariable second: Integer = many.g9999()\n"
  print "return match await Output.log(message = \"${first} and ${second}\") {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
