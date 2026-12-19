(* The playground's bridge: gives the page a function vexCheck(code), which returns
   { ok: true, c: "..." } with the generated C, or
   { ok: false, line, col, message } with the first error (line and col are 0 when the
   error has no position), and vexFormat(code), which returns { ok: true, code: "..." }
   with the program in its one layout, or the same error object, and vexRun(code), which
   returns { ok: true, output, exit } once the program ran, { ok: true, output, stopped }
   when it was stopped, or the same error object.
   Built with js_of_ocaml: see docs/playground/build.sh. *)

open Js_of_ocaml

let field name value = (name, Js.Unsafe.inject value)

let failure (pos : Vexc.pos) message =
  Js.Unsafe.obj
    [|
      field "ok" Js._false;
      field "line" pos.Vexc.line;
      field "col" pos.Vexc.col;
      field "message" (Js.string message);
    |]

let format (code : Js.js_string Js.t) =
  match Vexc.format_playground "main.vex" (Js.to_string code) with
  | Ok formatted -> Js.Unsafe.obj [| field "ok" Js._true; field "code" (Js.string formatted) |]
  | Error (pos, message) -> failure pos message

let run (code : Js.js_string Js.t) =
  match Vexc.run_source "main.vex" (Js.to_string code) with
  | Ok (Vexc.Ran (output, exit_code)) ->
      Js.Unsafe.obj [| field "ok" Js._true; field "output" (Js.string output); field "exit" exit_code |]
  | Ok (Vexc.Stopped (output, reason)) ->
      Js.Unsafe.obj [| field "ok" Js._true; field "output" (Js.string output); field "stopped" (Js.string reason) |]
  | Error (pos, message) -> failure pos message

let check (code : Js.js_string Js.t) =
  match Vexc.check_source "main.vex" (Js.to_string code) with
  | Ok c -> Js.Unsafe.obj [| field "ok" Js._true; field "c" (Js.string c) |]
  | Error (pos, message) -> failure pos message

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
  Vexc.random_source := source
