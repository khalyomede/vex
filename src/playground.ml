(* The playground's bridge: gives the page a function vexCheck(code), which returns
   { ok: true, c: "..." } with the generated C, or
   { ok: false, line, col, name, message, documentation, errors } with the first error and, in
   errors, every error as { line, col, name, message, documentation } (line and col are 0 when an
   error has no position, and documentation, the address of what explains it, is null when nothing
   does), and vexFormat(code), which returns { ok: true, code: "..." }
   with the program in its one layout, or the same error object, and vexRun(code, page),
   which gives the same error object, or runs the program without ever blocking the page
   and gives { ok: true, send(line), end(), stop() }. As it runs, page.output(text) gets
   what it prints, page.input() is called when it waits for a line of input, given with
   send(line) or ended with end(), page.noInput() when it no longer does, since its limit is
   over, and page.finish(result) once it ended, with { exit, error } or { stopped }, the reason
   it was stopped. error is what the program writes on its error output, when a try at the top
   level ended it, or null. stop() stops it, and so does the next vexRun.
   Files and folders a program makes are kept in memory, and gone at the next run.
   Built with js_of_ocaml: see docs/playground/build.sh. *)

open Js_of_ocaml

let field name value = (name, Js.Unsafe.inject value)

let error_fields ((pos : Vexc.pos), (error : Vexc.error)) =
  [|
    field "line" pos.Vexc.line;
    field "col" pos.Vexc.col;
    field "name" (Js.string (fst (Vexc.named_error error.Vexc.e_name)));
    field "message" (Js.string error.Vexc.e_said);
    field "documentation" (Js.Opt.map (Js.Opt.option (Vexc.documentation_of error)) Js.string);
  |]

(* Every error, in errors; what the first one has is also given directly. *)
let failure found =
  let every = List.map (fun error -> Js.Unsafe.obj (error_fields error)) found in
  Js.Unsafe.obj (Array.append (error_fields (List.hd found)) [| field "ok" Js._false; field "errors" (Js.array (Array.of_list every)) |])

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

(* One program runs at a time: a run started later makes the earlier one stop. *)
let current_run = ref 0

let later seconds f =
  ignore (Js.Unsafe.fun_call (Js.Unsafe.get Js.Unsafe.global "setTimeout") [| Js.Unsafe.inject (Js.wrap_callback f); Js.Unsafe.inject (seconds *. 1000.) |])

let run (code : Js.js_string Js.t) page =
  (try empty_folder (Sys.getcwd ()) with Sys_error _ -> ());
  match Vexc.run_start "main.vex" (Js.to_string code) with
  | Error found -> failure found
  | Ok session ->
      incr current_run;
      let id = !current_run in
      let running () = !current_run = id in
      let call name args = ignore (Js.Unsafe.meth_call page name args) in
      (* Whether the page was asked for a line, and how many steps ran: only the last one
         says when the next one does, a line given meanwhile having started another. *)
      let asked = ref false and steps = ref 0 in
      let rec step () =
        if running () then begin
          incr steps;
          let this = !steps in
          let result = Vexc.run_step session in
          let text = Vexc.run_output session in
          if text <> "" then call "output" [| Js.Unsafe.inject (Js.string text) |];
          match result with
          | Vexc.Finished { code; error } ->
              incr current_run;
              let error = Js.Opt.map (Js.Opt.option error) Js.string in
              call "finish" [| Js.Unsafe.inject (Js.Unsafe.obj [| field "exit" code; field "error" error |]) |]
          | Vexc.Stopped reason ->
              incr current_run;
              call "finish" [| Js.Unsafe.inject (Js.Unsafe.obj [| field "stopped" (Js.string reason) |]) |]
          | Vexc.Goes_on { input; after } ->
              if input <> !asked then begin
                asked := input;
                call (if input then "input" else "noInput") [||]
              end;
              (* setTimeout counts to 24 days. *)
              if after < infinity then later (min after 86400.) (fun () -> if !steps = this then step ())
        end
      in
      let give line () =
        if running () then begin
          asked := false;
          Vexc.run_input session line;
          step ()
        end
      in
      let stop () =
        if running () then begin
          incr current_run;
          Vexc.run_stop ()
        end
      in
      later 0.0 step;
      Js.Unsafe.obj
        [|
          field "ok" Js._true;
          field "send" (Js.wrap_callback (fun (line : Js.js_string Js.t) -> give (Some (Js.to_string line)) ()));
          field "end" (Js.wrap_callback (fun () -> give None ()));
          field "stop" (Js.wrap_callback (fun () -> stop ()));
        |]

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
  (* The page has no network: a server or a request stops the program, saying so. *)
  Vexc.http_network := false
