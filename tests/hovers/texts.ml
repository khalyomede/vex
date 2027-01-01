(* Says which built-ins have no text in the documentation, so that a hover has nothing to say of them: each type, then
   each function of a type, of a value, and those of the types written in Vex. *)
open Printf
open Vexc

let count = ref 0
let has title = Hover.documented [ title ] <> None

let ask what titles =
  incr count;
  if Hover.documented titles = None then print_endline (what ^ " has no text in the documentation")

let of_type n m = ask (n ^ "." ^ m) [ sprintf "%s (%s, static)" m n; sprintf "%s (%s)" m n ]
let of_value n m = ask (sprintf "%s of %s" m n) (Hover.titles n m)

let () =
  List.iter
    (fun n ->
      ask n [ n ];
      List.iter (of_type n) (static_functions n);
      List.iter (of_value n) (value_functions_of n))
    importable;
  List.iter (fun (t, m, _, _) -> of_value (show_ty t) m) methods;
  List.iter (fun (n, m) -> of_value n m) [ ("Task", "all"); ("String", "parse_json"); ("HttpRequest", "json"); ("HttpRequest", "form"); ("HttpResponse", "json"); ("WebSocketRequest", "open") ];
  List.iter
    (fun library ->
      List.iter
        (fun (p : program) ->
          List.iter
            (fun (f : func) ->
              match f.owner with
              | Receiver (_, _, t) when List.mem t.tname importable -> of_value t.tname f.fname
              | Constructor (n, _) when List.mem n importable && f.fname <> "new" -> of_type n f.fname
              | _ -> ())
            p.funcs)
        (Lazy.force library))
    [ connection_library; postgresql_library; sqlite_library; form_library ];
  (* The general ones, which only have a section for every type. *)
  List.iter (fun title -> if not (has title) then print_endline (title ^ " has no text in the documentation")) [ "Equality"; "message (Error)"; "to_json" ];
  (* Asking nothing must not look like finding everything. *)
  print_endline (if !count > 700 then "asked" else "too few were asked")
