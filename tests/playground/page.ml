(* What the playground's page gets for a program, without a browser: what Check says, then
   what Run says and prints, twice, since a page is used again and again. Each says what it
   left behind for the next one: the todos of the program, once each, and nothing else.
   Built by tests/run.sh with src/vexc.ml, like docs/playground/build.sh does. *)

let print_errors = List.iter (fun ((pos : Vexc.pos), error) -> Printf.printf "%d:%d\n%s\n" pos.line pos.col (Vexc.shown_error error))

let left () =
  Printf.printf "left: todos %d, errors %d, unused names %d\n" (List.length !Vexc.todos) (List.length !Vexc.errors)
    (List.length !Vexc.unused_names)

(* Two lines of input, then its end. *)
let run source =
  match Vexc.run_start "main.vex" source with
  | Error found -> print_errors found
  | Ok session ->
      let lines = ref [ Some "one"; Some "two"; None ] in
      let rec go () =
        let step = Vexc.run_step session in
        print_string (Vexc.run_output session);
        match step with
        | Finished code -> Printf.printf "exit %d\n" code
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
