(* The playground's bridge: gives the page a function vexCheck(code), which returns
   { ok: true, c: "..." } with the generated C, or
   { ok: false, line, col, message, errors } with the first error and, in errors, every
   error as { line, col, message } (line and col are 0 when an error has no position), and vexFormat(code), which returns { ok: true, code: "..." }
   with the program in its one layout, or the same error object, and vexRun(code), which
   returns { ok: true, output, exit } once the program ran, { ok: true, output, stopped }
   when it was stopped, or the same error object. Files and folders a program makes are
   kept in memory, and gone at the next run. Each line of input the program reads is asked
   with the browser's prompt dialog, showing what the program printed since the last
   one; Cancel ends the input.
   Built with js_of_ocaml: see docs/playground/build.sh. *)

open Js_of_ocaml

let field name value = (name, Js.Unsafe.inject value)

let error_object ((pos : Vexc.pos), message) =
  Js.Unsafe.obj [| field "line" pos.Vexc.line; field "col" pos.Vexc.col; field "message" (Js.string message) |]

(* Every error, in errors; the first one's line, col and message are also given directly. *)
let failure found =
  let pos, message = List.hd found in
  Js.Unsafe.obj
    [|
      field "ok" Js._false;
      field "line" pos.Vexc.line;
      field "col" pos.Vexc.col;
      field "message" (Js.string message);
      field "errors" (Js.array (Array.of_list (List.map error_object found)));
    |]

let format (code : Js.js_string Js.t) =
  match Vexc.format_playground "main.vex" (Js.to_string code) with
  | Ok formatted -> Js.Unsafe.obj [| field "ok" Js._true; field "code" (Js.string formatted) |]
  | Error found -> failure found

(* Files and folders: js_of_ocaml keeps them in memory, in the folder a program runs
   from. Each run starts with that folder empty. *)
let rec empty_folder path =
  Array.iter
    (fun name ->
      let p = Filename.concat path name in
      if Sys.is_directory p then begin
        empty_folder p;
        Sys.rmdir p
      end
      else Sys.remove p)
    (try Sys.readdir path with Sys_error _ -> [||])

let run (code : Js.js_string Js.t) =
  (try empty_folder (Sys.getcwd ()) with Sys_error _ -> ());
  match Vexc.run_source "main.vex" (Js.to_string code) with
  | Ok (Vexc.Ran (output, exit_code)) ->
      Js.Unsafe.obj [| field "ok" Js._true; field "output" (Js.string output); field "exit" exit_code |]
  | Ok (Vexc.Stopped (output, reason)) ->
      Js.Unsafe.obj [| field "ok" Js._true; field "output" (Js.string output); field "stopped" (Js.string reason) |]
  | Error found -> failure found

let check (code : Js.js_string Js.t) =
  match Vexc.check_source "main.vex" (Js.to_string code) with
  | Ok c -> Js.Unsafe.obj [| field "ok" Js._true; field "c" (Js.string c) |]
  | Error found -> failure found

let () =
  Js.Unsafe.set Js.Unsafe.global "vexCheck" (Js.wrap_callback check);
  Js.Unsafe.set Js.Unsafe.global "vexFormat" (Js.wrap_callback format);
  Js.Unsafe.set Js.Unsafe.global "vexRun" (Js.wrap_callback run);
  (* Random values from the browser's secure source. *)
  (* The browser gives at most 65536 bytes a call: Random.bytes asks in parts. *)
  let rec source n =
    if n > 65536 then source 65536 ^ source (n - 65536)
    else
      let bytes = Js.Unsafe.new_obj (Js.Unsafe.get Js.Unsafe.global "Uint8Array") [| Js.Unsafe.inject n |] in
      ignore (Js.Unsafe.meth_call (Js.Unsafe.get Js.Unsafe.global "crypto") "getRandomValues" [| Js.Unsafe.inject bytes |]);
      String.init n (fun i -> Char.chr (Js.Unsafe.get bytes i))
  in
  Vexc.random_source := source;
  (* The console's input, a line at a time, typed in the browser's prompt dialog. *)
  Vexc.playground_input :=
    fun printed ->
      let printed = String.trim printed in
      let message =
        (if printed = "" then "The program reads a line of input." else printed) ^ "\n\n(Cancel ends the input.)"
      in
      let answer = Js.Unsafe.fun_call (Js.Unsafe.get Js.Unsafe.global "prompt") [| Js.Unsafe.inject (Js.string message); Js.Unsafe.inject (Js.string "") |] in
      Js.Opt.case (answer : Js.js_string Js.t Js.opt) (fun () -> None) (fun text -> Some (Js.to_string text))
