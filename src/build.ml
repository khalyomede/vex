(* Builds vexc, the Vex compiler, with nothing more than OCaml. From the repository's folder:

     ocaml src/build.ml                          writes vexc in this folder
     ocaml src/build.ml /usr/local/bin/vexc      writes it there instead
     ocaml src/build.ml --runtime runtime.ml     writes only the module Runtime, for another build

   The C runtime of Vex programs is in the files of src/runtime. vexc holds them, so it needs
   no file beside it: they become the texts of an OCaml module, Runtime, where Runtime.maps
   is src/runtime/maps.c. Each file starts with a comment for who reads it, and the #include
   of the file that comes before it in a program's C, for editors and C compilers (see
   src/runtime/check): Runtime leaves out all that, up to the first empty line.

   Runtime.timezone_clocks is src/timezones.txt, the clocks of each timezone (see tools/timezones.py).
   src/clock.c is no part of the programs: it is C that vexc itself calls. *)

let stop why =
  prerr_endline why;
  exit 2

(* Said here, before anything an older OCaml lacks. *)
let () =
  if Scanf.sscanf Sys.ocaml_version "%d.%d" (fun major minor -> (major, minor)) < (5, 5) then
    stop ("Building vexc needs OCaml 5.5 or newer, and this is OCaml " ^ Sys.ocaml_version ^ ". The README says how to install it.")

let ( / ) = Filename.concat
let source = Filename.dirname Sys.argv.(0)

let read path = In_channel.with_open_bin path In_channel.input_all
let write path text = Out_channel.with_open_bin path (fun file -> output_string file text)

(* What follows the first empty line. *)
let rec after_head path text from =
  match String.index_from_opt text from '\n' with
  | Some i when i + 1 < String.length text ->
      if text.[i + 1] = '\n' then String.sub text (i + 2) (String.length text - i - 2) else after_head path text (i + 1)
  | _ -> stop (path ^ " has no empty line after its first comment.")

let runtime () =
  let folder = source / "runtime" in
  let is_c file = Filename.check_suffix file ".c" || Filename.check_suffix file ".h" in
  let files = List.filter is_c (List.sort compare (Array.to_list (Sys.readdir folder))) in
  let text name contents = Printf.sprintf "let %s = %S\n" name contents in
  String.concat "" (List.map (fun file -> text (Filename.remove_extension file) (after_head file (read (folder / file)) 0)) files)
  ^ text "timezone_clocks" (read (source / "timezones.txt"))

let build vexc =
  let work = Filename.temp_dir "vexc" "" in
  write (work / "runtime.ml") (runtime ());
  (* Compiled there, so nothing else is left in src; its errors still name the file itself. *)
  write (work / "vexc.ml") (Printf.sprintf "# 1 %S\n%s" (source / "vexc.ml") (read (source / "vexc.ml")));
  let ocamlopt arguments = Sys.command (Filename.quote_command "ocamlopt" arguments) = 0 in
  let built =
    ocamlopt [ "-c"; source / "clock.c"; "-o"; work / "clock.o" ]
    && ocamlopt [ "-I"; "+unix"; "-I"; work; "unix.cmxa"; work / "clock.o"; work / "runtime.ml"; work / "vexc.ml"; "-o"; vexc ]
  in
  Array.iter (fun file -> Sys.remove (work / file)) (Sys.readdir work);
  Sys.rmdir work;
  if not built then stop "vexc was not built."

let () =
  match List.tl (Array.to_list Sys.argv) with
  | [] -> build "vexc"
  | [ "--runtime"; file ] -> write file (runtime ())
  | [ vexc ] when not (String.starts_with ~prefix:"-" vexc) -> build vexc
  | _ -> stop "Use: ocaml src/build.ml [<vexc>], or ocaml src/build.ml --runtime <file>"
