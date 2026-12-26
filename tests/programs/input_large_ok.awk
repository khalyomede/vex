# The input of input_large_ok.vex: a line of 33,554,432 letters, 300,000 short ones, some
# empty, then the start of a line.
BEGIN {
  line = "x"
  for (i = 0; i < 25; i++) line = line line
  print line
  for (i = 0; i < 300000; i++) print i % 7 ? i : ""
  printf "end"
}
