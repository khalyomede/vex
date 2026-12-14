(* The playground's bridge: gives the page a function vexCheck(code), which returns
   { ok: true, c: "..." } with the generated C, or
   { ok: false, line, col, message } with the first error (line and col are 0 when the
   error has no position). Built with js_of_ocaml: see docs/playground/build.sh. *)

open Js_of_ocaml

let check (code : Js.js_string Js.t) =
  let field name value = (name, Js.Unsafe.inject value) in
  match Vexc.check_source "main.vex" (Js.to_string code) with
  | Ok c -> Js.Unsafe.obj [| field "ok" Js._true; field "c" (Js.string c) |]
  | Error (pos, message) ->
      Js.Unsafe.obj
        [|
          field "ok" Js._false;
          field "line" pos.Vexc.line;
          field "col" pos.Vexc.col;
          field "message" (Js.string message);
        |]

let () = Js.Unsafe.set Js.Unsafe.global "vexCheck" (Js.wrap_callback check)
