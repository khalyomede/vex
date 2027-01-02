(* What the playground's page gets for a program, without a browser: what Check says, then
   what Run says and prints, twice, since a page is used again and again. Each says what it
   left behind for the next one: the todos of the program, once each, and nothing else.
   Built by tests/run.sh with src/vexc.ml, like docs/playground/build.sh does. *)

let print_errors = List.iter (fun ((pos : Vexc.pos), error) -> Printf.printf "%d:%d\n%s\n" pos.line pos.col (Vexc.shown_error error))

let left () =
  Printf.printf "left: todos %d, errors %d, unused names %d\n" (List.length !Vexc.todos) (List.length !Vexc.errors)
    (List.length !Vexc.unused_names)

let holds text part =
  let n = String.length part in
  let rec at i = i + n <= String.length text && (String.sub text i n = part || at (i + 1)) in
  at 0

(* Two lines of input, then its end; or nothing, for a program with the comment "// the page
   gives no line": it then says when the page shows the field for a line, and when it hides it. *)
let run source =
  match Vexc.run_start "main.vex" source with
  | Error found -> print_errors found
  | Ok session ->
      let silent = holds source "// the page gives no line\n" in
      let lines = ref (if silent then [] else [ Some "one"; Some "two"; None ]) and asked = ref false in
      let rec go () =
        let step = Vexc.run_step session in
        print_string (Vexc.run_output session);
        (match step with
        | Goes_on { input; _ } when silent && input <> !asked ->
            asked := input;
            print_endline (if input then "-- the page asks for a line" else "-- the page no longer does")
        | _ -> ());
        match step with
        | Finished { code; error } ->
            Option.iter (Printf.printf "error output: %s\n") error;
            Printf.printf "exit %d\n" code
        | Stopped why -> print_endline why
        | Goes_on { input = true; _ } when !lines <> [] ->
            Vexc.run_input session (List.hd !lines);
            lines := List.tl !lines;
            go ()
        | Goes_on { after; _ } ->
            Unix.sleepf after;
            go ()
      in
      go ()

let () =
  (* A page has no network: see src/playground.ml. *)
  Vexc.http_network := false;
  let source = In_channel.with_open_bin Sys.argv.(1) In_channel.input_all in
  print_endline "== check ==";
  (match Vexc.check_source "main.vex" source with
   | Ok c -> print_endline (if String.length c > 0 then "its C" else "no C")
   | Error found -> print_errors found);
  left ();
  List.iter
    (fun title ->
      print_endline title;
      run source;
      left ())
    [ "== run =="; "== run again ==" ]
