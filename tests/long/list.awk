# A list of 20,000 numbers, and one of 20,000 values of a type.
BEGIN {
  print "platform console\n\nfrom vex import Integer\nfrom vex import List\nfrom vex import Output\nfrom vex import Result\n"
  print "type Point {\n    x: Integer\n    y: Integer\n}\n"
  print "variable numbers: List<Integer> = ["
  for (i = 1; i <= 20000; i++) print "    " i (i < 20000 ? "," : "")
  print "]\n\nvariable points: List<Point> = ["
  for (i = 1; i <= 20000; i++) print "    Point(x = " i ", y = 2)" (i < 20000 ? "," : "")
  print "]\n\nvariable first: Integer = numbers.length()\nvariable second: Integer = points.length()\n"
  print "return match await Output.log(message = \"${first} numbers, ${second} points\") {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
