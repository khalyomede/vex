# A program that imports 10,000 files of its module: they are written next to it.
BEGIN {
  print "platform console\nmodule app\n\nfrom vex import Output\nfrom vex import Result\nfrom vex import String\n"
  for (i = 10000; i < 20000; i++) {
    print "module app\n\nfrom vex import Integer\n\ntype T" i " {\n    x: Integer\n}" > ("T" i ".vex")
    close("T" i ".vex")
    print "from app import T" i
  }
  print ""
  for (i = 10000; i < 20000; i++) print "variable v" i ": T" i " = T" i "(x = " i ")"
  print "variable text: String = v19999.x.to_string()\n"
  print "return match await Output.log(message = text) {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
