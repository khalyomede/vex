# A program that imports 10,000 files of a module: they are written in its folder.
BEGIN {
  system("mkdir -p app")
  print "platform console\n\nfrom vex import Output\nfrom vex import Result\nfrom vex import String\n"
  for (i = 10000; i < 20000; i++) {
    print "module app\n\nfrom vex import Integer\n\ntype T" i " {\n    x: Integer\n}" > ("app/T" i ".vex")
    close("app/T" i ".vex")
    print "from app import T" i
  }
  print ""
  for (i = 10000; i < 20000; i++) print "variable v" i ": T" i " = T" i "(x = " i ")"
  print "variable text: String = v19999.x.to_string()\n"
  print "return match await Output.log(message = text) {\n    Result.Ok -> 0\n    Result.Error -> 1\n}"
}
