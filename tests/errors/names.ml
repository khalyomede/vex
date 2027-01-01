(* What is wrong with the names of errors, from the root of the repository:
   - one that is not in the list of spec/0035-named-errors.md, or the reverse, or with another link there;
   - a link to a section of the documentation that does not exist;
   - one that no test gives, so nobody saw its message;
   - a sentence of a message with a colon, as only "error:", "message:" and "documentation:" have one. *)
open Printf

let read path = In_channel.with_open_bin path In_channel.input_all
let lines path = String.split_on_char '\n' (read path)
let count = ref 0

(* What is between each [before] and the next [after]. *)
let rec between before after text =
  let n = String.length text and k = String.length before in
  let rec find what from = if from + String.length what > n then None else if String.sub text from (String.length what) = what then Some from else find what (from + 1) in
  match find before 0 with
  | None -> []
  | Some i -> (
      match find after (i + k) with
      | None -> []
      | Some j ->
          let next = j + String.length after in
          String.sub text (i + k) (j - i - k) :: between before after (String.sub text next (n - next)))

(* ---------- The documentation ---------- *)

(* The links of the sections of a file, as GitHub writes them: a second Tcp is tcp-1. *)
let sections file =
  let seen = Hashtbl.create 1024 in
  let anchor title =
    String.concat ""
      (List.map
         (function
           | ('a' .. 'z' | '0' .. '9' | '_' | '-') as c -> String.make 1 c
           | 'A' .. 'Z' as c -> String.make 1 (Char.lowercase_ascii c)
           | ' ' -> "-"
           | _ -> "")
         (List.of_seq (String.to_seq title)))
  in
  let add (in_code, found) line =
    if String.starts_with ~prefix:"```" line then (not in_code, found)
    else if in_code || not (String.starts_with ~prefix:"#" line) then (in_code, found)
    else
      let level = Option.value ~default:0 (String.index_opt line ' ') in
      let name = anchor (String.sub line (level + 1) (String.length line - level - 1)) in
      let before = Option.value ~default:0 (Hashtbl.find_opt seen name) in
      Hashtbl.replace seen name (before + 1);
      (in_code, (file ^ "#" ^ if before = 0 then name else sprintf "%s-%d" name before) :: found)
  in
  snd (List.fold_left add (false, []) (lines file))

(* ---------- The names ---------- *)

(* | Missing_arm -> ("missing_arm", "README.md#conditions") *)
let in_compiler source =
  List.concat_map
    (fun table ->
      List.filter_map
        (fun line -> match between "\"" "\"" line with [ ""; _ ] -> None | [ name; link ] -> Some (name, link) | _ -> None)
        (String.split_on_char '\n' table))
    (between "let named_error = function\n" "\n\n" source)

(* | `missing_arm` | When | [conditions](../README.md#conditions) | *)
let in_spec () =
  List.filter_map
    (fun line ->
      if not (String.starts_with ~prefix:"| `" line) then None
      else
        let name = List.hd (between "`" "`" line) in
        Some (name, match List.rev (between "](../" ")" line) with link :: _ -> link | [] -> ""))
    (lines "spec/0035-named-errors.md")

(* ---------- The tests ---------- *)

let rec expected_files folder =
  List.concat_map
    (fun name ->
      let path = folder ^ "/" ^ name in
      if Sys.is_directory path then expected_files path else if Filename.check_suffix path ".expected" then [ path ] else [])
    (List.sort compare (Array.to_list (Sys.readdir folder)))

(* Whether a line of a message has a colon that is not in what it shows: a text between quotes, or what is in
   brackets. A line of code is indented. *)
let has_colon line =
  let n = String.length line in
  let closed c from = match String.index_from_opt line from c with Some j when c = '"' || not (String.contains (String.sub line from (j - from)) ' ') -> Some j | _ -> None in
  let rec go depth i =
    if i >= n then false
    else
      match line.[i] with
      | ('"' | '\'') as c -> ( match closed c (i + 1) with Some j -> go depth (j + 1) | None -> go depth (i + 1))
      | '(' | '[' | '{' -> go (depth + 1) (i + 1)
      | ')' | ']' | '}' -> go (max 0 (depth - 1)) (i + 1)
      | ':' when depth = 0 && (i + 1 = n || line.[i + 1] = ' ') -> true
      | _ -> go depth (i + 1)
  in
  (not (String.starts_with ~prefix:"    " line)) && go 0 0

(* main.vex:7:8, or 7:8 for the playground. *)
let is_place line =
  match List.rev (String.split_on_char ':' line) with
  | col :: line :: _ -> int_of_string_opt col <> None && int_of_string_opt line <> None
  | _ -> false

let strip prefix line = if String.starts_with ~prefix line then Some (String.sub line (String.length prefix) (String.length line - String.length prefix)) else None

(* The names that a result of a test shows, and the lines of its messages that have a colon. *)
let read_result path =
  (* What a program prints can start with "error: " too. *)
  let is_name = String.for_all (function 'a' .. 'z' | '0' .. '9' | '_' -> true | _ -> false) in
  let name_of line =
    match strip "error: " line with
    | Some name -> if is_name name then [ name ] else []
    | None -> between "\"source\":\"vex\",\"code\":\"" "\"" line
  in
  let rec go in_message names colons = function
    | [] -> (names, List.rev colons)
    | line :: rest -> (
        let names = name_of line @ names in
        let keep colon text = if colon && has_colon text then text :: colons else colons in
        match strip "message: " line with
        | Some text -> go true names (keep true text) rest
        | None ->
            let ends = is_place line || List.exists (fun prefix -> String.starts_with ~prefix line) [ "documentation: "; "error: "; "== "; "left: " ] in
            let in_message = in_message && not ends in
            go in_message names (keep in_message line) rest)
  in
  incr count;
  go false [] [] (lines path)

let () =
  let source = read "src/vexc.ml" in
  let names = in_compiler source and listed = in_spec () in
  let exists = sections "README.md" @ sections "STANDARD_LIBRARY.md" in
  let dead link = link <> "" && not (List.mem link exists) in
  List.iter
    (fun (name, link) ->
      if dead link then printf "%s leads to %s, which does not exist\n" name link;
      match List.assoc_opt name listed with
      | None -> printf "%s is not in spec/0035-named-errors.md\n" name
      | Some other when other <> link -> printf "%s leads to \"%s\", and to \"%s\" in spec/0035-named-errors.md\n" name link other
      | Some _ -> ())
    names;
  List.iter (fun (name, _) -> if not (List.mem_assoc name names) then printf "%s is only in spec/0035-named-errors.md\n" name) listed;
  List.iter
    (fun file ->
      List.iter
        (fun anchor ->
          let link = file ^ "#" ^ anchor in
          if dead link then printf "src/vexc.ml has a link to %s, which does not exist\n" link)
        (between ("\"" ^ file ^ "#") "\"" source))
    [ "README.md"; "STANDARD_LIBRARY.md" ];
  let given = Hashtbl.create 128 in
  List.iter
    (fun path ->
      let names, colons = read_result path in
      List.iter (fun name -> Hashtbl.replace given name ()) names;
      List.iter (printf "%s has a colon in a sentence: %s\n" path) colons)
    (expected_files "tests");
  List.iter (fun (name, _) -> if not (Hashtbl.mem given name || name = "compiler_failure") then printf "%s is given by no test\n" name) names;
  Hashtbl.iter (fun name () -> if not (List.mem_assoc name names) then printf "a test expects %s, which is no longer a name\n" name) given;
  (* Reading nothing must not look like finding nothing. *)
  print_endline (if List.length names > 100 && !count > 1000 then "Every name was read." else "Too few names or results were read.")
