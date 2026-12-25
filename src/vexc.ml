(* vexc.ml - minimal Vex compiler: Vex source -> C -> native binary.

   Build:  ocamlopt -I +unix unix.cmxa src/vexc.ml -o vexc
   Use:    ./vexc main.vex && ./main
           ./vexc --format main.vex rewrites the program in its one layout; a file in
           another layout does not compile (see Formatting).

   Supported (0.2, in progress):

     platform console

     // every built-in a file names is imported
     from vex import Integer
     from vex import Nothing
     from vex import Output
     from vex import OutputError
     from vex import OverflowError
     from vex import Result
     from vex import String

     // a union groups errors, one per line; nested unions are flattened
     union GreetError {
       OutputError
       OverflowError
     }

     // functions, sync or async, on a receiver, with typed parameters and a return type;
     // try passes on any error the function's own error type covers
     async function (name: String) greet(year: Integer): Result<Nothing, GreetError> {
       variable next: Integer = try year.plus(value = 1)
       try await Output.log(message = "hello ${name}, see you in ${next}")
       return Result.Ok
     }

     // top level: variables, await, match; no try; ends with an exit code.
     // An error is matched on its types, and the match must cover all of them. A value
     // a pattern holds is named with its type.
     return match await "Anwar".greet(year = 2026) {
       Result.Ok -> 0
       Result.Error(error: GreetError) -> match error {
         OutputError -> 1
         OverflowError -> 2
       }
     }

   Types: Integer (i64), Float (finite f64), Decimal (exact: 64-bit digits and a scale,
   rounded only as Rounding says), String (counted in symbols), Symbol (one character as people
   see it, by Unicode's grapheme clusters), Boolean, Nothing, Result<T, E>,
   declared types with validated constructors (Longitude.new) and other functions on the
   type itself (Receipt.from_text, called on the type's name), error types and unions of them, and
   List<T>, with [ ... ] literals and functions given to map, filter and aggregate.
   Map<K, V>, written ["apple": 1, "pear": 2] (written keys, none twice) or Map<String, Integer>(), or made
   with list.to_map() from a List<Entry<K, V>>, in the order the keys were added, with get,
   has, with, without, keys, values and entries. Its keys are Integer, String, Symbol,
   Boolean, Decimal or enumerables.
   Set<T>, Set<String>() or made with list.to_set(): the same values as a Map's keys,
   each once, in order, with has, with, without, union, intersection, difference and values.
   A repeat is never dropped silently: to_set() and to_map() give a Result, and
   list.unique() drops repeats on purpose.
   Bytes, raw data: Bytes(value = [104, 105]) (numbers written in the code, from 0 to 255),
   text.to_bytes() (UTF-8) or Bytes.from_integers (a Result), with length, is_empty, get,
   append, equals, to_integers, to_hex and to_string (UTF-8, a Result). Not in "${...}".
   Path, File and Directory: Path(value = "src/main.vex") (checked while compiling), or
   text.to_path(), parts.to_path() and Path.from_parts (a Result, InvalidPathError), with
   join, equals and to_string. File(path =) and Directory(path =) take a Path and never
   fail; their functions are async and give one union of errors each, like
   FileContentError: content, bytes, create, overwrite, append, exists, copy, move (never
   onto a file that exists), size (a FileSize, in bytes) and delete;
   files(recursive =), exists, create(parents =) and delete (only an empty folder). In
   the playground, js_of_ocaml keeps them in memory. Line by line: file.lines() gives a
   LineReader (a path and an offset, so it never changes), whose next() gives a Line
   (text(), next()); file.writer() gives a FileWriter, whose append_line(line =) adds a
   line; its file is closed after its last use.
   Input, the console's input a line at a time (stdin; a field under the output in the
   playground): Input.line() gives a Maybe<String>, None once the input ended, and
   Input.lines() an InputReader, read at its first next() and keeping what it read, so it
   never changes; its next() gives an InputLine (text(), next()). Both fail with an
   InputError (NotUtf8TextError or UnknownInputError).
   JSON: text.parse_json<Book>() reads a text into a type (Result<Book, JsonError>),
   request.json<Book>() and response.json<Book>() the body of an HttpRequest or an
   HttpResponse the same way, when its content type says it is JSON (Result<Book,
   JsonBodyError>), and
   value.to_json() writes one, without spaces. The compiler writes a reader and a writer for
   each type from its fields (json_reader, json_writer; json_read and json_write for vexc
   --run): String, Integer, Float, Decimal (its digits as written), Boolean, enumerables
   (their variant's name), List, Maybe (null or missing), Map<String, T> and declared types
   (an object; first_name: String json "firstName" gives another key). Unknown keys are
   left out; any other type is refused while compiling (json_refusal). Each JsonError says
   where, like $.books[2].title, or the line and column of a JsonSyntaxError.
   Random, from the system's secure source: integer and decimal (with scale =; a Result,
   EmptyRangeError for a range with no value), boolean, bytes (a Result,
   NegativeLengthError for a length below 0), pick (Maybe) and shuffle.
   Quantities, a number and its unit, never below 0 (see quantities): Duration(value = 10,
   unit = DurationUnit.Seconds) and FileSize(value = 2, unit = FileSizeUnit.MegaBytes), whose
   value and unit are read like fields. Like a constructor's new, one written in the code is
   checked while compiling and gives the value itself; one known only while running gives a
   Result with a DurationError (NegativeDurationError or OverflowError) or a FileSizeError
   (NegativeFileSizeError or OverflowError): its milliseconds, or bytes, fit in 64 bits. A
   Duration has to_milliseconds, equals, is_less_than and is_greater_than, comparing lengths
   whatever their units; a FileSize has byte_count and to_text. await Clock.sleep(duration =)
   waits at least that long, through the event loop (a timer of vex_loop, the scheduler of
   vexc --run, setTimeout in the playground), so the other tasks go on; it gives Nothing.
   Tasks: variable page: Task<Result<Page, FetchError>> = spawn site.fetch(url = ...) starts
   any async call as a task, which takes turns with the others at each await, on the one
   thread, and await page gives what the call gave. A task lives only in the variables of
   the function that spawned it: a spawn is the whole value of a variable, an item of a
   list in one, [spawn ..., spawn ...], or what the function given to map returns; the
   task is used only by its await, once on every path, and no try runs between the spawn
   and the await (check_tasks). A list of tasks is awaited all at once, await tasks.all(),
   giving what each one gave, failed or not.
   Channels: Channel<RoomMessage>(capacity = 64), the capacity written in the code, is a
   channel's receiving end: await channel.receive(within =) gives the oldest value sent,
   waiting for one up to the limit, a Result with a TimeoutError; channel.sender() gives a
   Sender, whose await send(value =, within =) waits while the channel is full, up to the
   limit, and gives Result<Nothing, TimeoutError>, the value freed when it was not sent.
   The limit is always written, until default values (0.4). A value there when the limit
   is over wins. A Channel is only the whole type of a variable or of a
   named function's parameter (channel_here), never inside a value nor captured, so no
   value holds its own channel's queue, and freeing the receiving end frees what waits in
   it. A Sender is a value like any other. When every task waits and none can go on, the
   program says so and ends with 1. The same in C (vex_Chan, vex_timers, vex_loop),
   vexc --run and the playground (chan, timed, run_tasks).
   Stopping: a program that runs until it is stopped is a return again await loop. Ctrl-C
   (SIGINT), SIGTERM or SIGHUP stops every task at its next await, or its next round of
   return again in an async function, the top level included; no arm runs for it and
   nothing is returned. Each task frees what it holds, and the tasks it spawned and has
   not awaited (vex_cancel_task), then the program ends by the signal: 130, 143 or 129. A
   second signal ends it at once; one ignored when the program started stays ignored.
   Generics: type Page<T> { ... }, with functions written once for every instance,
   (page: Page<T>) and function Page<T>.empty(), and functions with their own type
   parameters, map<U>(...). Type arguments come from the arguments or the expected type,
   or are written: Page<Book>.empty(). A T has no functions and cannot be compared until
   constraints exist. Only types are generic. The C code has one copy per instance.
   Built-in errors: OverflowError, DivisionByZeroError, DivisionError (both),
   AssertionError, ConversionError, DuplicateValueError, DuplicateKeyError, EmptyRangeError,
   NegativeLengthError, NegativeDurationError, TimeoutError (its message says the limit),
   RandomDecimalError (EmptyRangeError or OverflowError), DurationError
   (NegativeDurationError or OverflowError), FileSizeError (NegativeFileSizeError or
   OverflowError), and OutputError: a built-in
   union of DiskFullError, BrokenPipeError and the other output errors. The errors of
   files and folders (file_errors), like FileNotFoundError, and their unions (file_unions).
   Projects: the program (platform console, module app) imports its other files with
   "from app import Name"; each of them starts with "module app" and declares one thing,
   named like the file. A folder is a part of the module: geography/Longitude.vex says
   "module app.geography" and is imported "from app.geography import Longitude".
   Integer.vex (or Float, Decimal, Symbol, String, Boolean) adds functions to that built-in type and holds
   only them; "from app import Integer" gives the built-in with them. A file sees only the
   functions of the files it imports, and each is declared once in the project.
   Tests are programs next to what they test (Longitude_test.vex), built with Test,
   Assert and Test.run, which prints each result and gives the exit code.
   Error is a contract, never a type: a value is always a precise error or a union of
   them, and a match on errors names each one, so a new error is never missed.
   Result.Ok(value = x), Result.Error(value = e) and Maybe.Some(value = x) name their value
   like any argument. In a match, Result.Ok(total: Integer) -> names it with its type.
   Maybe<T> is Maybe.Some(value = ...) or Maybe.None, matched like a Result; list.get,
   first, last and find give one. A match is the only way to read it: it has no functions
   to unwrap or compare it.
   Patterns written one per line, binding nothing, share the arm after the last one.
   An enumerable declares its own variants, one per line, which are only names:
   enumerable InvoiceStatus { Pending  Paid }, written InvoiceStatus.Paid and matched the
   same way. A union joins existing types, one per line: errors, and it is an error, or
   declared types and enumerables, like union Color { Rgb  Rgba }, never both. A union of
   types is matched by its types (or a union of some of them); inside "Rgb -> ...", the
   variable matched is an Rgb. Its C value is the number of its type and a pointer.
   union Shape implements Describable { ... } keeps a contract that each of its types
   keeps: shape.describe() runs the function of the type the value really is.
   An enumerable has functions like a type, in its own file:
   function (status: InvoiceStatus) is_open(): Boolean { ... }, called status.is_open().
   Two enumerable values are compared with a.equals(value = b) or Assert.equal: the same
   variant. Two values of a declared type are compared field by field, deeply through
   lists, Maybe and unions, which compare the type of their values first.
   Lists and Booleans have equals too, but not a Maybe: match it, then compare its value.
   Assert.equal compares them all.
   A String has length() (in symbols), is_empty(), contains, starts_with, ends_with
   (value =), split(separator =), which gives a List<String>, and to_symbols().
   Any value with a to_string() can go inside "${...}".
   A multi-line text starts with a triple quote ending its line and ends with a triple
   quote alone on its line, whose indentation is the margin removed from every line;
   the text ends without a line break.
   Conversions: n.to_string(), n.to_float(), text.to_integer() and text.to_float() (a
   Result with ConversionError), and x.round(), x.floor(), x.ceil() (a Result with
   OverflowError).
   Names of variables, parameters, functions and fields are snake_case.
   Every function belongs to a type: function (receipt: Receipt) print(): ..., called
   receipt.print(). Functions on the type itself, like new or Receipt.from_text, are
   called on the type's name. Functions without a name, given to map or Test, are values
   and belong to no type.
   A contract lists functions that types promise to have, one signature per line:
   contract Logger { async log(message: String): Result<Nothing, OutputError> }.
   type FileLogger implements Logger { ... } must then declare them, exactly. A value of
   a type that implements Logger can be given where a Logger is expected, and
   logger.log(...) runs the function of the type it really is. Error is the built-in
   contract; a type can implement several: implements Error, Printable.
   A function type, function (clicks: Integer): Result<...>, is the type of a field
   (button.on_click(clicks = 1)) or of a parameter of a type's function
   (action(attempt = 1)), and nothing else: no variable or list holds a function.
   vexc --lsp is a language server: errors as you type, and formatting (see Language server).
   Every error at once: after an error, the checker goes on with the next statement and
   function (see recover), then lists them all; imports, then type declarations, come first,
   except an import never used, which hides nothing. A value an arm names and never uses,
   Result.Error(error: DivisionError) -> 0.0, is an error too, listed the same way, and so
   is a variable holding a Result or a Maybe that nothing reads, whose error would be lost.
   A match can stand alone, as a statement: its arms do something, or Nothing.
*)

open Printf

(* ---------- Positions and errors ---------- *)

(* Where something starts, and where it ends: just after its last character, maybe lines
   below. Lines and columns count from 1, columns in bytes. The terminal shows where an
   error starts; the language server underlines it up to its end. *)
type pos = { file : string; line : int; col : int; end_line : int; end_col : int }

let no_pos = { file = ""; line = 0; col = 0; end_line = 0; end_col = 0 }

(* From the start of [first] to the end of [last]. *)
let up_to (first : pos) (last : pos) = { first with end_line = last.end_line; end_col = last.end_col }

(* The first [length] bytes of [pos], like a name that starts a longer piece of code. *)
let first_bytes length (pos : pos) = { pos with end_line = pos.line; end_col = pos.col + length }

(* A whole line of a file, empty when the file has fewer. *)
let whole_line file (src : string) line =
  let text = Option.value ~default:"" (List.nth_opt (String.split_on_char '\n' src) (line - 1)) in
  { file; line; col = 1; end_line = line; end_col = String.length text + 1 }

(* Where the character starting at byte [i] ends: it may be several bytes long. *)
let char_end (src : string) i =
  let n = String.length src in
  let k = ref (min n (i + 1)) in
  while !k < n && Char.code src.[!k] land 0xC0 = 0x80 do incr k done;
  !k

exception Compile_error of pos * string

let fail pos msg = raise (Compile_error (pos, msg))

(* How many letters to add, remove, replace or swap with the next one to turn [a] into [b],
   whatever their case. *)
let typing_distance a b =
  let a = String.lowercase_ascii a and b = String.lowercase_ascii b in
  let la = String.length a and lb = String.length b in
  let d = Array.init (la + 1) (fun i -> Array.init (lb + 1) (fun j -> if i = 0 then j else if j = 0 then i else 0)) in
  for i = 1 to la do
    for j = 1 to lb do
      let replaced = d.(i - 1).(j - 1) + if a.[i - 1] = b.[j - 1] then 0 else 1 in
      d.(i).(j) <- min replaced (1 + min d.(i - 1).(j) d.(i).(j - 1));
      if i > 1 && j > 1 && a.[i - 1] = b.[j - 2] && a.[i - 2] = b.[j - 1] then
        d.(i).(j) <- min d.(i).(j) (1 + d.(i - 2).(j - 2))
    done
  done;
  d.(la).(lb)

(* The names closest to a mistyped one, several when they are as close: none when more than
   a third of its letters differ, as it is then likely another name, or when the name is one
   of them, as the mistake is then elsewhere. *)
let closest_names name names =
  let near =
    if List.mem name names then []
    else
      List.filter
        (fun (d, _) -> d <= String.length name / 3)
        (List.map (fun n -> (typing_distance name n, n)) (List.sort_uniq compare names))
  in
  let best = List.fold_left (fun m (d, _) -> min m d) max_int near in
  List.filter_map (fun (d, n) -> if d = best then Some n else None) near

(* The message of an error about a name that does not exist, with the closest of the [names]
   it could be, if any, after its first sentence. *)
let did_you_mean name names msg =
  match closest_names name names with
  | [] -> msg
  | near ->
      let hint = sprintf " Did you mean %s?" (String.concat " or " (List.map (sprintf "'%s'") near)) in
      let n = String.length msg in
      let rec first_end i =
        if i >= n then n
        else if msg.[i] = '.' && (i + 1 = n || msg.[i + 1] = ' ' || msg.[i + 1] = '\n') then i + 1
        else first_end (i + 1)
      in
      let i = first_end 0 in
      String.sub msg 0 i ^ hint ^ String.sub msg i (n - i)

(* Every error at once: where the compiler can go on after an error, it lists the error
   here and goes on, then reports them all. *)
let errors : (pos * string) list ref = ref []

(* Errors in the order of the files and of their lines, each once: the same message at the
   same place says nothing new, wherever it ends. The shortest is kept. *)
let sorted_errors (found : (pos * string) list) =
  let start ((p : pos), m) = (p.file, p.line, p.col, m) in
  let rec once = function
    | a :: b :: rest when start a = start b -> once (a :: rest)
    | a :: rest -> a :: once rest
    | [] -> []
  in
  once (List.sort (fun a b -> compare (start a, fst a) (start b, fst b)) found)

(* Several errors, in the order of the files and of their lines. *)
exception Compile_errors of (pos * string) list

(* An error that follows from one already listed, like a call to a function whose
   signature is wrong: listing it too would only repeat the first one. *)
exception Already_reported

(* Runs f; an error it meets is listed, and default is given instead. *)
let recover default f =
  try f () with
  | Compile_error (p, m) -> errors := (p, m) :: !errors; default
  | Compile_errors l -> errors := l @ !errors; default
  | Already_reported -> default

(* Stops when errors were listed, because what comes next depends on what they are about. *)
let stop_on_errors () =
  if !errors <> [] then begin
    let found = sorted_errors !errors in
    errors := [];
    raise (Compile_errors found)
  end

(* The imports never used, the values an arm names and never uses, and the variables
   holding a Result or a Maybe that nothing reads. They say nothing about the rest of the program, so it is still checked, and they are reported with its
   errors. *)
let unused_names : (pos * string) list ref = ref []

(* Stops when errors were listed or names are never used. *)
let stop_on_errors_and_unused () =
  errors := !unused_names @ !errors;
  unused_names := [];
  stop_on_errors ()

(* The names whose declaration failed, like a variable of an unknown type: using them
   says nothing new. *)
let failed_names : string list ref = ref []

(* The names of variables that do not exist, latest first: each may be another one, mistyped. *)
let unknown_names : string list ref = ref []

(* The functions whose signature is wrong, by type and name: calling them says nothing new. *)
let broken_functions : (string * string) list ref = ref []
let unless_broken n m = if List.mem (n, m) !broken_functions then raise Already_reported

(* ---------- Lexer ---------- *)

(* ${name} or ${name.field.field}. The checker records the type holding each field. The
   value is any type with to_string(): String, built-ins included; it is written with it. *)
type interp = { var : string; fields : string list; ipos : pos; mutable ity : ty option; mutable ipath : ty list }

and text_part = Lit of string | Interp of interp

(* Types as the checker sees them. Defined here because interpolations record theirs. *)
and ty =
  | T_integer
  | T_float
  | T_decimal  (* an exact number: 64-bit digits and a scale, Decimal(value = 2.50) *)
  | T_symbol  (* one character as people see it, held as its UTF-8 text: Symbol(value = "🇫🇷") *)
  | T_bytes  (* raw data, each byte from 0 to 255: Bytes(value = [104, 105]) *)
  | T_path  (* where a file or folder is, held as its text: Path(value = "src/main.vex") *)
  | T_file  (* a file, named by its path, held as the path's text: File(path = ...) *)
  | T_directory  (* a folder, named by its path, held as the path's text: Directory(path = ...) *)
  | T_file_size  (* a number of a FileSizeUnit, never negative *)
  | T_duration  (* a length of time, never negative: a number of a DurationUnit *)
  | T_line_reader  (* where the next line of a file starts: its path and a byte offset *)
  | T_line  (* a line of a file, and the reader of the lines after it *)
  | T_file_writer  (* a file open to add lines at its end, closed after its last use *)
  | T_input_reader  (* where the next line of the console's input is, read once and kept *)
  | T_input_line  (* a line of the console's input, and the reader of the lines after it *)
  | T_http_server  (* an HTTP server's settings: port, largest body, limits on headers and on stopping *)
  | T_http_request  (* a request, read by the server or built to send: method, path, query, headers, body *)
  | T_http_response  (* a response, given by a handler or read by a client: status, headers, body *)
  | T_stop  (* what stops a server: a signal, or a test calling stop.now() *)
  | T_web_socket  (* a WebSocket's connection, given to its handler: receive, send, close *)
  | T_web_socket_room  (* the WebSockets that hear each other: join, broadcast *)
  | T_string
  | T_boolean
  | T_nothing
  | T_exit_code
  | T_error of string  (* an error that holds no other error: built-in, or a type implementing Error *)
  | T_user of string * ty list  (* a declared type that is not an error, with its type arguments: Page<Book> *)
  | T_union of string  (* a declared union of errors *)
  | T_oneof of string  (* a declared union of other types: union Color { Rgb  Rgba } *)
  | T_enum of string  (* an enumerable: enumerable InvoiceStatus { Pending  Paid } *)
  | T_param of string  (* a type parameter, inside generic code: the T of type Page<T> *)
  | T_result of ty * ty
  | T_async of ty
  | T_task of ty  (* a task the function spawned, to await there: Task<Result<Page, FetchError>> *)
  | T_channel of ty  (* a channel's receiving end, only in variables and parameters: Channel<RoomMessage> *)
  | T_sender of ty  (* what sends to a channel, a value like any other: Sender<RoomMessage> *)
  | T_list of ty
  | T_map of ty * ty  (* keys in the order they were added, each with its value *)
  | T_entry of ty * ty  (* a key and its value: Entry(key = "apple", value = 1.20) *)
  | T_set of ty  (* values without duplicates, in the order they were added *)
  | T_test  (* a function that checks something, with a name: Test(name = ..., run = ...) *)
  | T_maybe of ty  (* Maybe.Some(value) or Maybe.None *)
  | T_contract of string  (* any value whose type implements the contract: contract Logger { ... } *)
  | T_func of bool * (string * ty) list * ty  (* a field's function: async, named parameters, result *)

type token =
  | Ident of string
  | Text_lit of text_part list
  | Int_lit of int64
  | Float_lit of float * string  (* the value, and the digits as written, without '_' *)
  | Sym of string
  | Eof

let is_letter c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c = '_'
let is_digit c = c >= '0' && c <= '9'
let is_upper c = c >= 'A' && c <= 'Z'

(* PascalCase: an uppercase letter, then only letters and digits. Type names never hold
   '_', because the generated C joins them to other names with '_': type Book with a
   function a_b and type Book_a with a function b would both become vex_m_Book_a_b. *)
let is_pascal name =
  String.length name > 0
  && is_upper name.[0]
  && String.for_all (fun c -> (c >= 'a' && c <= 'z') || is_upper c || is_digit c) name

(* "Book_a" -> "BookA", "first_name" -> "FirstName". *)
let to_pascal name =
  String.concat "" (List.map String.capitalize_ascii (String.split_on_char '_' name))

(* The error for a capitalized name that is not PascalCase: [what] is "Types", "Contracts",
   ..., and [write] puts the fixed name in the code to write. *)
let pascal_message what write name =
  sprintf "%s are written in PascalCase: capitalized words with no '_'. Write \"%s\"." what (write (to_pascal name))

(* The todos the lexer found, newest first: "// @todo Handle refunds" gives its position
   and "Handle refunds". vexc --todos lists them. *)
let todos : (pos * string) list ref = ref []

(* A comment starting like a todo must be one, written "// @todo" and saying what is
   left to do, so that none is missed by vexc --todos. [body] follows the "//". *)
let read_todo (at : pos) (body : string) =
  let body = String.trim body in
  let n = String.length body in
  let word_start = if n > 0 && body.[0] = '@' then 1 else 0 in
  let word_end = ref word_start in
  while !word_end < n && is_letter body.[!word_end] do incr word_end done;
  let word = String.lowercase_ascii (String.sub body word_start (!word_end - word_start)) in
  if List.mem word [ "todo"; "fixme" ] then begin
    let rest = String.sub body !word_end (n - !word_end) in
    let exact = String.sub body 0 !word_end = "@todo" in
    if exact && String.trim rest = "" then
      fail at "This todo says nothing. Write what is left to do, like: // @todo Handle refunds"
    else if exact && rest.[0] = ' ' then todos := (at, String.trim rest) :: !todos
    else
      fail at
        (sprintf "Write a todo as \"// @todo\" followed by what is left to do, so it is never missed:\n// @todo %s"
           (let r = String.trim rest in
            let r = if r <> "" && (r.[0] = ':' || r.[0] = '-') then String.trim (String.sub r 1 (String.length r - 1)) else r in
            if r = "" then "Handle refunds" else r))
  end

(* A file is UTF-8, without a byte order mark: the first byte that breaks it is an error. *)
let check_utf8 (file : string) (src : string) =
  let n = String.length src in
  if n >= 3 && String.sub src 0 3 = "\xEF\xBB\xBF" then
    fail { file; line = 1; col = 1; end_line = 1; end_col = 4 }
      "This file starts with a byte order mark (BOM). Save it as UTF-8 without a BOM.";
  let line = ref 1 and line_start = ref 0 and i = ref 0 in
  let bad () =
    fail { file; line = !line; col = !i - !line_start + 1; end_line = !line; end_col = char_end src !i - !line_start + 1 }
      "This file is not UTF-8 from here. Save it as UTF-8: Vex files are always UTF-8."
  in
  let cont k = !i + k < n && Char.code src.[!i + k] land 0xC0 = 0x80 in
  while !i < n do
    let c = Char.code src.[!i] in
    if c = 0x0A then (incr line; line_start := !i + 1; incr i)
    else if c < 0x80 then incr i
    else begin
      (* The length, and the smallest value it may encode, so no character has two forms. *)
      let len, low, first =
        if c land 0xE0 = 0xC0 then (2, 0x80, c land 0x1F)
        else if c land 0xF0 = 0xE0 then (3, 0x800, c land 0x0F)
        else if c land 0xF8 = 0xF0 then (4, 0x10000, c land 0x07)
        else bad ()
      in
      let code = ref first in
      for k = 1 to len - 1 do
        if not (cont k) then bad ();
        code := (!code lsl 6) lor (Char.code src.[!i + k] land 0x3F)
      done;
      if !code < low || !code > 0x10FFFF || (!code >= 0xD800 && !code <= 0xDFFF) then bad ();
      i := !i + len
    end
  done

let lex (file : string) (src : string) : (token * pos) array =
  check_utf8 file src;
  let n = String.length src in
  let tokens = ref [] in
  let line = ref 1 and line_start = ref 0 and token_on_line = ref false in
  (* From byte [start] to just before byte [stop], both on the current line. *)
  let span start stop =
    { file; line = !line; col = start - !line_start + 1; end_line = !line; end_col = stop - !line_start + 1 }
  in
  let pos_at i = span i (char_end src i) in
  let line_end i = match String.index_from_opt src i '\n' with Some e -> e | None -> n in
  let push tok start stop =
    tokens := (tok, span start stop) :: !tokens;
    token_on_line := true
  in
  let i = ref 0 in
  while !i < n do
    let c = src.[!i] in
    if c = '\n' then begin
      incr line; line_start := !i + 1; token_on_line := false; incr i
    end
    else if c = ' ' || c = '\t' || c = '\r' then incr i
    else if c = '/' && !i + 1 < n && src.[!i + 1] = '/' then begin
      (* Comment rule: "//" must be the first thing on its line. *)
      if !token_on_line then
        fail (span !i (line_end !i)) "A comment must be alone on its line. Move this \"//\" to its own line.";
      let start = !i in
      while !i < n && src.[!i] <> '\n' do incr i done;
      read_todo (span start !i) (String.sub src (start + 2) (!i - start - 2))
    end
    else if c = '"' && !i + 2 < n && src.[!i + 1] = '"' && src.[!i + 2] = '"' then begin
      (* A multi-line text: a triple quote ends its line, the lines follow, and a closing
         triple quote alone on its line sets the margin, removed from every line. The text ends with its
         last line, without a line break. *)
      let open_pos = span !i (!i + 3) in
      i := !i + 3;
      if !i >= n || src.[!i] <> '\n' then
        fail (span !i (line_end !i)) "A multi-line text starts on the next line: write nothing after its opening \"\"\".";
      (* The lines, as offsets, up to the closing one. *)
      let rec lines acc from =
        if from >= n then fail open_pos "This multi-line text is never closed: end it with \"\"\" alone on its line."
        else
          let stop = match String.index_from_opt src from '\n' with Some e -> e | None -> n in
          let k = ref from in
          while !k < stop && src.[!k] = ' ' do incr k done;
          if !k + 2 < n && !k + 2 < stop + 1 && src.[!k] = '"' && src.[!k + 1] = '"' && src.[!k + 2] = '"' && !k + 2 < stop
          then (List.rev acc, from, !k - from)
          else lines ((from, stop) :: acc) (stop + 1)
      in
      let content, close_line_start, margin = lines [] (!i + 1) in
      let parts = ref [] in
      let b = Buffer.create 64 in
      let flush () =
        if Buffer.length b > 0 then parts := Lit (Buffer.contents b) :: !parts;
        Buffer.clear b
      in
      List.iteri
        (fun idx (from, stop) ->
          incr line;
          line_start := from;
          if idx > 0 then Buffer.add_char b '\n';
          let blank = ref true in
          for k = from to stop - 1 do if src.[k] <> ' ' then blank := false done;
          if not !blank then begin
            for k = from to from + margin - 1 do
              if k >= stop || src.[k] <> ' ' then
                fail (pos_at k)
                  (sprintf "This line starts left of the closing \"\"\", which sets the margin: every line starts with its %d spaces." margin)
            done;
            if src.[stop - 1] = ' ' || src.[stop - 1] = '\t' || src.[stop - 1] = '\r' then
              fail (pos_at (stop - 1))
                "This line ends with spaces, which nobody sees. Remove them, or write the text another way.";
            let k = ref (from + margin) in
            while !k < stop do
              if src.[!k] = '$' && !k + 1 < stop && src.[!k + 1] = '{' then begin
                flush ();
                let open_at = !k in
                k := !k + 2;
                let bad () =
                  fail (span open_at !k)
                    "Inside \"${...}\" write a variable, or its fields, like ${name} or ${error.value}, then close it with }."
                in
                let read_name () =
                  let s = !k in
                  while !k < stop && (is_letter src.[!k] || is_digit src.[!k]) do incr k done;
                  if !k = s then bad ();
                  String.sub src s (!k - s)
                in
                let name_start = !k in
                let var = read_name () in
                let fields = ref [] in
                while !k < stop && src.[!k] = '.' do
                  incr k;
                  fields := read_name () :: !fields
                done;
                if !k >= stop || src.[!k] <> '}' then bad ();
                parts := Interp { var; fields = List.rev !fields; ipos = span name_start !k; ity = None; ipath = [] } :: !parts;
                incr k
              end
              else begin
                Buffer.add_char b src.[!k];
                incr k
              end
            done
          end)
        content;
      flush ();
      incr line;
      line_start := close_line_start;
      i := close_line_start + margin + 3;
      tokens := (Text_lit (List.rev !parts), up_to open_pos (span !i !i)) :: !tokens;
      token_on_line := true
    end
    else if c = '"' then begin
      let start = !i in
      let unterminated () =
        fail (span start (line_end start)) "This text is never closed. Add a closing \" on the same line."
      in
      incr i;
      let parts = ref [] in
      let b = Buffer.create 16 in
      let flush () =
        if Buffer.length b > 0 then parts := Lit (Buffer.contents b) :: !parts;
        Buffer.clear b
      in
      while !i < n && src.[!i] <> '"' do
        if src.[!i] = '\n' then unterminated ();
        if src.[!i] = '$' && !i + 1 < n && src.[!i + 1] = '{' then begin
          (* Interpolation: ${name}, where name is a variable. *)
          let open_at = !i in
          flush ();
          i := !i + 2;
          let name_start = !i in
          let bad () =
            fail (span open_at !i)
              "Inside \"${...}\" write a variable, or its fields, like ${name} or ${error.value}, then close it with }."
          in
          let read_name () =
            let start = !i in
            while !i < n && (is_letter src.[!i] || is_digit src.[!i]) do incr i done;
            if !i = start then bad ();
            String.sub src start (!i - start)
          in
          let var = read_name () in
          let fields = ref [] in
          while !i < n && src.[!i] = '.' do
            incr i;
            fields := read_name () :: !fields
          done;
          if !i >= n || src.[!i] <> '}' then bad ();
          parts :=
            Interp { var; fields = List.rev !fields; ipos = span name_start !i; ity = None; ipath = [] }
            :: !parts;
          incr i
        end
        else begin
          Buffer.add_char b src.[!i];
          incr i
        end
      done;
      if !i >= n then unterminated ();
      flush ();
      incr i;
      push (Text_lit (List.rev !parts)) start !i
    end
    else if c = '-' && !i + 1 < n && src.[!i + 1] = '>' then begin
      push (Sym "->") !i (!i + 2); i := !i + 2
    end
    else if String.contains "(){}[]=.,:<>|" c then begin
      push (Sym (String.make 1 c)) !i (!i + 1); incr i
    end
    else if is_digit c || (c = '-' && !i + 1 < n && is_digit src.[!i + 1]) then begin
      (* Vex has no operators, so a "-" before a digit can only start a negative number. *)
      let start = !i in
      if c = '-' then incr i;
      (* Underscores group digits, like 1_000_000: they change nothing to the number. *)
      let digits () =
        while !i < n && (is_digit src.[!i] || src.[!i] = '_') do
          if src.[!i] = '_' && not (is_digit src.[!i - 1] && !i + 1 < n && is_digit src.[!i + 1]) then
            fail (pos_at !i) "In a number, write each '_' between two digits, like 1_000_000.";
          incr i
        done
      in
      let written () = String.concat "" (String.split_on_char '_' (String.sub src start (!i - start))) in
      digits ();
      if !i + 1 < n && src.[!i] = '.' && is_digit src.[!i + 1] then begin
        (* A Float: digits, a dot, digits. "2.plus(...)" stays an Integer and a function. *)
        incr i;
        digits ();
        let text = written () in
        let f = float_of_string text in
        if not (Float.is_finite f) then fail (span start !i) "This number is too large for a Float.";
        (* -0.0 and 0.0 are the same Float. *)
        push (Float_lit ((if f = 0.0 then 0.0 else f), text)) start !i
      end
      else
      match Int64.of_string_opt (written ()) with
      | Some v -> push (Int_lit v) start !i
      | None -> fail (span start !i) "This number does not fit in an Integer (from -9223372036854775808 to 9223372036854775807)."
    end
    else if is_letter c then begin
      let start = !i in
      while !i < n && (is_letter src.[!i] || is_digit src.[!i]) do incr i done;
      push (Ident (String.sub src start (!i - start))) start !i
    end
    else fail (pos_at !i) (sprintf "Unexpected character '%c'." c)
  done;
  push Eof n n;
  Array.of_list (List.rev !tokens)

(* ---------- AST ---------- *)

(* A type as written. A function type, function (clicks: Integer): Result<...>, has the
   name "function" and its parts in [tfunc]: async, parameters, result. *)
(* The built-in types a project can add functions to: function (count: Integer) is_even(). *)
let extensible_names = [ "Integer"; "Float"; "Decimal"; "Symbol"; "String"; "Boolean" ]

type type_expr = { tname : string; targs : type_expr list; tpos : pos; tfunc : func_type option }

and func_type = bool * (string * pos * type_expr) list * type_expr

(* [pos] is what an error about the expression underlines, and [range] all of its code,
   from its first token to the end of its last one. They are the same, except when the
   expression holds a block, the arms of a match or the body of a function: [pos] then stops
   before it, so an error never underlines a whole block.
   [ty] is filled in by the checker and read by the code generator. *)
type expr = { mutable desc : desc; pos : pos; range : pos; mutable ty : ty option }

and desc =
  | Int of int64
  | Float of float * string  (* the value, and the digits as written: Decimal(value = 2.50) reads them *)
  | Decimal_lit of int64 * int  (* added by the checker for Decimal(value = 2.50): digits 250, scale 2 *)
  | Symbol_lit of string  (* added by the checker for Symbol(value = "é"): its UTF-8 text *)
  | Bytes_lit of string  (* added by the checker for Bytes(value = [104, 105]): the bytes themselves *)
  | Text of text_part list
  | Var of string
  | Call of string * arg list  (* a function, or a type's constructor: Longitude(value = 2.35) *)
  | Construct of string * arg list  (* the field form, Longitude { value = 2.35 } *)
  | Field of expr * string  (* error.value *)
  | Static of string * string * arg list  (* a function of a module object: Output.log(...) *)
  | Method of expr * string * arg list  (* a function of a value: age.plus(value = 1) *)
  | Variant of string * string * expr option  (* Result.Ok, Result.Ok(value) *)
  | Await of expr
  | Spawn of expr  (* spawn site.fetch(url = ...): starts an async call as a task, and goes on *)
  | Again of expr  (* return again rocket.countdown(...): the function runs again, as a loop *)
  | Try of expr
  | Match of expr * arm list
  | Nothing_value  (* Nothing, given by an arm with nothing to do, in a match that stands alone *)
  | List_lit of expr list  (* [1, 2, 3] *)
  | Lambda of lambda  (* function (n: Integer): Integer { ... }, given to a list function *)
  | Box of expr * string  (* added by the checker: a value given where its contract is expected *)
  | Widen of expr * string  (* added by the checker: a value given where its union is expected *)
  | Empty_set of type_expr  (* List<Book>(), Map<String, Decimal>(), Set<String>(): empty, the type says what it will hold *)
  | Static_of of type_expr * string * arg list option
      (* a generic type's function, with its type arguments written: Page<Book>.empty() *)
  | Method_of of expr * string * type_expr list * arg list
      (* a value's function with its type arguments written: text.parse_json<Book>(). The
         checker makes it a Method, whose type then says the rest. *)

(* An anonymous function. It can use the values around it: the checker records which. *)
and lambda = {
  l_async : bool;
  l_params : (string * pos * type_expr) list;
  l_ret : type_expr;
  l_body : stmt list;
  l_end : pos;
  mutable l_captures : (string * ty) list;
}

and arg = { arg_name : string; arg_pos : pos; value : expr }

(* Result.Ok / Result.Error for a Result, or an error type name for an error value. *)
and pattern = P_variant of string * string | P_type of string

and arm = {
  pattern : pattern;
  binding : (string * pos * type_expr option) option;  (* Result.Ok(total: Integer): the name and its type *)
  arm_pos : pos;
  body : body;
}

(* An arm gives a value directly (-> value), or runs a block that ends with yield. *)
and body = Value of expr | Block of stmt list * pos  (* statements, closing brace *)

and stmt =
  | Variable of pos * string * pos * type_expr * expr  (* keyword pos, name, name pos, type, value *)
  | Return of pos * expr  (* leaves the function, wherever it is *)
  | Yield of pos * expr  (* ends a block arm and gives the arm its value *)
  | Expr_stmt of expr

(* Who a function belongs to: nobody, a value of a type (a receiver), or a type itself (new). *)
type owner = Free | Receiver of string * pos * type_expr | Constructor of string * pos

type func = {
  owner : owner;
  owner_params : (string * pos) list;  (* function Page<T>.empty(): the T of its type *)
  tparams : (string * pos) list;  (* its own type parameters: function (page: Page<T>) map<U>(...) *)
  fname : string;
  fpos : pos;
  is_async : bool;
  params : (string * pos * type_expr) list;
  ret : type_expr;
  body : stmt list;
  fend : pos;  (* position of the closing brace *)
}

(* A union lists existing types; an enumerable declares its own variants, which are only
   names: enumerable InvoiceStatus { Pending  Paid }. *)
type union_decl = {
  uname : string;
  upos : pos;
  members : type_expr list;
  variants : (string * pos) list;
  uimplements : (string * pos) list;  (* contracts an enumerable keeps: enumerable Status implements Describable { ... } *)
}

type type_decl = {
  tdname : string;
  tdpos : pos;
  tparams_decl : (string * pos) list;  (* type Page<T>: its type parameters *)
  implements : (string * pos) list;  (* contracts: Error, or declared ones *)
  fields : (string * pos * type_expr) list;
  json_keys : (string * string * pos) list;  (* first_name: String json "firstName": field, key, where *)
}

(* One function a contract promises: async log(message: String): Result<Nothing, OutputError> *)
type signature = {
  s_name : string;
  s_pos : pos;
  s_async : bool;
  s_params : (string * pos * type_expr) list;
  s_ret : type_expr;
}

type contract_decl = { cname : string; cpos : pos; sigs : signature list }

(* How messages name a declaration of the union keyword family. *)
let union_kind d = if d.variants <> [] then "enumerable" else "union"
let union_kind_article d = if d.variants <> [] then "an enumerable" else "a union"

(* A type that implements Error is an error. *)
let is_error_decl d = List.exists (fun (i, _) -> i = "Error") d.implements

type program = {
  file : string;
  platform : string;  (* "" in a module file: a part of the program, not the program *)
  platform_pos : pos;
  module_name : (string * pos) option;
  imports : (string * string * pos) list;  (* module, name, position *)
  unions : union_decl list;
  types : type_decl list;
  contracts : contract_decl list;
  funcs : func list;
  main : stmt list;
  main_end : pos;
}

let keywords =
  [ "platform"; "module"; "from"; "import"; "return"; "variable"; "function"; "async"; "await"; "spawn"; "again"; "try"; "match"; "yield"; "union"; "enumerable"; "type"; "implements"; "contract" ]

let stmt_pos = function
  | Variable (p, _, _, _, _) | Return (p, _) | Yield (p, _) -> p
  | Expr_stmt e -> e.pos

(* All the code of a statement, from its first token to the end of its last one, over
   several lines if needed. [stmt_pos] is only what an error about it underlines. *)
let stmt_range = function
  | Variable (p, _, _, _, e) | Return (p, e) | Yield (p, e) -> up_to p e.range
  | Expr_stmt e -> e.range

(* ---------- Parser (recursive descent) ---------- *)

let parse (toks : (token * pos) array) : program =
  let p = ref 0 in
  let peek () = fst toks.(!p) in
  let peek2 () = if !p + 1 < Array.length toks then fst toks.(!p + 1) else Eof in
  let here () = snd toks.(!p) in
  let advance () = if peek () <> Eof then incr p in
  (* From the start of [first] to the end of the last token read. *)
  let through (first : pos) = up_to first (snd toks.(!p - 1)) in
  let holds_block (e : expr) = up_to e.range e.pos <> e.range in
  (* An expression starting at [first] and ending at the last token read. When one of its
     [parts] holds a block, errors only underline it up to the end of [head]: its name. *)
  let node ?head ?(parts = []) (first : pos) desc : expr =
    let range = through first in
    let pos = if List.exists holds_block parts then up_to first (Option.value ~default:first head) else range in
    { desc; pos; range; ty = None }
  in
  let values = List.map (fun a -> a.value) in
  let describe = function
    | Ident s -> sprintf "the name '%s'" s
    | Text_lit _ -> "a text"
    | Int_lit n -> sprintf "the number %Ld" n
    | Float_lit (_, text) -> sprintf "the number %s" text
    | Sym s -> sprintf "'%s'" s
    | Eof -> "the end of the file"
  in
  let expect_sym s =
    if peek () = Sym s then advance ()
    else fail (here ()) (sprintf "Expected '%s' but found %s." s (describe (peek ())))
  in
  let expect_keyword k =
    if peek () = Ident k then advance ()
    else fail (here ()) (sprintf "Expected '%s' but found %s." k (describe (peek ())))
  in
  let ident () =
    match peek () with
    | Ident s when List.mem s keywords ->
        fail (here ()) (sprintf "'%s' is a keyword, so it cannot be used as a name." s)
    | Ident s -> advance (); s
    | t -> fail (here ()) (sprintf "Expected a name but found %s." (describe t))
  in
  let rec type_expr () : type_expr =
    let tpos = here () in
    match (peek (), peek2 ()) with
    | Ident "function", _ | Ident "async", Ident "function" ->
        let is_async = peek () = Ident "async" in
        if is_async then advance ();
        advance ();
        expect_sym "(";
        let params = params_until_close () in
        if peek () <> Sym ":" then
          fail (here ()) "A function type gives its return type. Write: function (name: Type): Type";
        advance ();
        let ret = type_expr () in
        { tname = "function"; targs = []; tpos; tfunc = Some (is_async, params, ret) }
    | _ ->
    let tname = ident () in
    let targs =
      if peek () = Sym "<" then begin
        advance ();
        let args = ref [ type_expr () ] in
        while peek () = Sym "," do advance (); args := type_expr () :: !args done;
        expect_sym ">";
        List.rev !args
      end
      else []
    in
    { tname; targs; tpos; tfunc = None }
  (* Parameters after "(", up to and including ")". *)
  and params_until_close () =
    let params = ref [] in
    while peek () <> Sym ")" do
      let ppos = here () in
      let pname = ident () in
      if peek () <> Sym ":" then
        fail (here ()) (sprintf "The parameter \"%s\" needs a type. Write: %s: Type" pname pname);
      advance ();
      params := (pname, ppos, type_expr ()) :: !params;
      if peek () <> Sym ")" then expect_sym ","
    done;
    expect_sym ")";
    List.rev !params
  in
  let rec expr () : expr =
    let pos = here () in
    (* await, spawn or try, then a value. *)
    let before make =
      advance ();
      let e = expr () in
      node ~head:e.pos ~parts:[ e ] pos (make e)
    in
    match peek () with
    | Ident "await" -> before (fun e -> Await e)
    | Ident "spawn" -> before (fun e -> Spawn e)
    | Ident "again" ->
        fail pos
          "'again' runs the function again, as a loop, so it only follows return: return again rocket.countdown(seconds = next)"
    | Ident "try" -> before (fun e -> Try e)
    | Ident "match" ->
        advance ();
        let scrutinee = expr () in
        expect_sym "{";
        let arms = ref [] in
        while peek () <> Sym "}" do arms := List.rev_append (arms_sharing ()) !arms done;
        expect_sym "}";
        { desc = Match (scrutinee, List.rev !arms); pos; range = through pos; ty = None }
    | Ident "yield" ->
        fail pos
          "'yield' gives a block arm its value, so it starts a line inside an arm block: Result.Ok -> { ... yield value }"
    | Ident "return" ->
        fail pos
          "'return' is not a value: it leaves the whole function, right away. It starts a line of its own, followed by the value the function gives."
    | Ident "function" when peek2 () = Sym "(" -> lambda pos false
    | Ident "async" when peek2 () = Ident "function" -> advance (); lambda pos true
    | Ident ("function" | "async") ->
        fail pos "Functions can only be declared at the top level of a file, not inside another function."
    | Ident ("union" | "enumerable" | "type" | "contract") ->
        fail pos "Types, enumerables, unions and contracts can only be declared at the top level of a file."
    | Ident k when List.mem k keywords ->
        fail pos (sprintf "Expected a value but found the keyword '%s'." k)
    | Int_lit _ | Float_lit _ | Text_lit _ | Ident _ | Sym "[" -> postfix (primary ())
    | t -> fail pos (sprintf "Expected a value but found %s." (describe t))
  (* function (name: Type, ...): Type { ... }, after "async" if there is one, at [first]. *)
  and lambda (first : pos) is_async : expr =
    let pos = here () in
    expect_keyword "function";
    expect_sym "(";
    let params = params_until_close () in
    if peek () <> Sym ":" then
      fail (here ()) "An anonymous function needs a return type. Write: function (...): Type { ... }";
    advance ();
    let l_ret = type_expr () in
    expect_sym "{";
    let body = ref [] in
    while peek () <> Sym "}" && peek () <> Eof do body := stmt () :: !body done;
    let l_end = here () in
    expect_sym "}";
    {
      desc = Lambda { l_async = is_async; l_params = params; l_ret; l_body = List.rev !body; l_end; l_captures = [] };
      pos;
      range = through first;
      ty = None;
    }
  (* Functions and fields chain on any value: age.plus(value = 1), error.value, a.or(value = b).not() *)
  and postfix (e : expr) : expr =
    if peek () = Sym "." then begin
      advance ();
      (* A built-in function can be named like a keyword: tags.union(value = others).
         Names declared in a file never are, so this is never ambiguous. *)
      let member_pos = here () in
      let member = match peek () with Ident s -> advance (); s | _ -> ident () in
      (* A block in [e] comes before the function's name: the first one ends the underline. *)
      let chained args desc =
        let head = if holds_block e then e.pos else member_pos in
        postfix (node ~head ~parts:(e :: values args) e.range desc)
      in
      if peek () = Sym "(" then begin
        advance ();
        let args = args () in
        chained args (Method (e, member, args))
      end
      else if peek () = Sym "<" then begin
        (* Vex has no operators: a "<" after a function's name starts its type arguments. *)
        advance ();
        let targs = ref [ type_expr () ] in
        while peek () = Sym "," do advance (); targs := type_expr () :: !targs done;
        expect_sym ">";
        expect_sym "(";
        let args = args () in
        chained args (Method_of (e, member, List.rev !targs, args))
      end
      else chained [] (Field (e, member))
    end
    else e
  and primary () : expr =
    let pos = here () in
    let mk ?head ?parts desc = node ?head ?parts pos desc in
    match peek () with
    | Int_lit n -> advance (); mk (Int n)
    | Float_lit (f, text) -> advance (); mk (Float (f, text))
    | Text_lit parts -> advance (); mk (Text parts)
    (* A list, [1, 2], or a map, ["apple": 1.20]; [] and [:] are refused by the checker, which
       says what to write instead: List<String>(). A map is kept as a
       call to "[map]" with its entries, which no file can write itself. *)
    | Sym "[" when peek2 () = Sym ":" ->
        advance ();
        advance ();
        expect_sym "]";
        mk (Call ("[map]", [ { arg_name = "entries"; arg_pos = pos; value = mk (List_lit []) } ]))
    | Sym "[" ->
        advance ();
        let items = ref [] and pairs = ref [] in
        while peek () <> Sym "]" do
          let item = expr () in
          (if peek () = Sym ":" then begin
             if !items <> [] then
               fail (here ()) "A list holds values, and a map holds keys with their values: this one mixes both.";
             advance ();
             let value = expr () in
             pairs :=
               node ~head:item.pos ~parts:[ item; value ] item.range
                 (Call
                    ( "[entry]",
                      [ { arg_name = "key"; arg_pos = item.pos; value = item };
                        { arg_name = "value"; arg_pos = value.pos; value } ] ))
               :: !pairs
           end
           else begin
             if !pairs <> [] then
               fail item.pos "In a map, each key is followed by its value, like [\"apple\": 1.20, \"pear\": 2.10].";
             items := item :: !items
           end);
          if peek () <> Sym "]" then expect_sym ","
        done;
        expect_sym "]";
        if !pairs <> [] then
          let entries = mk ~parts:!pairs (List_lit (List.rev !pairs)) in
          mk ~parts:[ entries ] (Call ("[map]", [ { arg_name = "entries"; arg_pos = pos; value = entries } ]))
        else mk ~parts:!items (List_lit (List.rev !items))
    (* List<Book>(), Map<String, Integer>(), Set<String>(): empty, with what they will hold.
       Page<Book>.empty(): a type with its type arguments, then one of
       its functions. *)
    | Ident name when is_upper name.[0] && peek2 () = Sym "<" ->
        let t = type_expr () in
        if List.mem name [ "List"; "Map"; "Set" ] && peek () = Sym "(" then begin
          (* List<Book>(): an empty list, written with what it will hold. *)
          advance ();
          if peek () <> Sym ")" then
            fail (here ())
              (match name with
               | "List" -> "List<...>() is an empty list. A list with items is written [first, second]."
               | "Map" -> "Map<...>() is an empty map. A map with entries is written [\"apple\": 1.20]."
               | _ -> "Set<...>() is an empty set. A set with values is made from a list: [first, second].to_set()");
          advance ();
          mk (Empty_set t)
        end
        else if name = "Channel" && peek () = Sym "(" then begin
          (* Channel<RoomMessage>(capacity = 64): a new channel, its receiving end. *)
          advance ();
          let args = args () in
          mk ~parts:(values args) (Static_of (t, "", Some args))
        end
        else begin
        expect_sym ".";
        let head = here () in
        let member = match peek () with Ident s -> advance (); s | _ -> ident () in
        if peek () = Sym "(" then begin
          advance ();
          let args = args () in
          mk ~head ~parts:(values args) (Static_of (t, member, Some args))
        end
        else mk (Static_of (t, member, None))
        end
    | Ident name when is_upper name.[0] && peek2 () = Sym "{" ->
        advance ();
        advance ();
        let fields = args_until "}" in
        mk ~parts:(values fields) (Construct (name, fields))
    | Ident name when is_upper name.[0] && peek2 () = Sym "." ->
        advance ();
        if peek () = Sym "." then begin
          advance ();
          let head = here () in
          let member = ident () in
          if name = "Result" || name = "Boolean" || name = "Maybe" || peek () <> Sym "(" then begin
            let payload =
              if peek () = Sym "(" then begin
                advance ();
                (* The value is named, like every argument: Result.Ok(value = total) *)
                let holds_value = List.mem (name, member) [ ("Result", "Ok"); ("Result", "Error"); ("Maybe", "Some") ] in
                (match peek (), peek2 () with
                 | Ident "value", Sym "=" -> advance (); advance ()
                 | Ident _, Sym "=" when not holds_value -> advance (); advance ()
                 | _ when not holds_value -> ()
                 | Ident a, Sym "=" ->
                     fail (here ()) (sprintf "%s.%s holds its value under the name \"value\", not \"%s\". Write: %s.%s(value = ...)" name member a name member)
                 | _ -> fail (here ()) (sprintf "The value of %s.%s is named, like every argument. Write: %s.%s(value = ...)" name member name member));
                let e = expr () in
                expect_sym ")";
                Some e
              end
              else None
            in
            mk ~head ~parts:(Option.to_list payload) (Variant (name, member, payload))
          end
          else begin
            expect_sym "(";
            let args = args () in
            mk ~head ~parts:(values args) (Static (name, member, args))
          end
        end
        else assert false
    | Ident "Nothing" when peek2 () <> Sym "(" -> advance (); mk Nothing_value
    | Ident name ->
        advance ();
        if peek () = Sym "(" then begin
          advance ();
          let args = args () in
          mk ~parts:(values args) (Call (name, args))
        end
        else mk (Var name)
    | _ -> assert false
  and args () : arg list = args_until ")"
  (* Named values, called after the opening symbol, up to and including [close]. *)
  and args_until close : arg list =
    let acc = ref [] in
    while peek () <> Sym close do
      (match peek (), peek2 () with
       | Ident _, Sym "=" -> ()
       | Ident a, Sym ":" ->
           fail (here ())
             (sprintf "Named arguments use '=', because ':' means \"has type\". Write: %s = ..." a)
       | _ -> fail (here ()) "Arguments must be named, like: message = \"hello\".");
      let arg_pos = here () in
      let arg_name = ident () in
      expect_sym "=";
      acc := { arg_name; arg_pos; value = expr () } :: !acc;
      if peek () <> Sym close then expect_sym ","
    done;
    expect_sym close;
    List.rev !acc
  (* Patterns written one per line share the arm that follows them:
       InvoiceStatus.Pending
       InvoiceStatus.Paid -> ...
     Each becomes an arm of its own, with the same body. An arm naming a type gets a copy of
     it, since the checker writes types in it, and the variable matched has another type in
     each of these arms. *)
  and arms_sharing () : arm list =
    let first = arm_head () in
    let heads = ref [ first ] in
    while peek () <> Sym "->" do
      let (prev_pattern, prev_binding, prev_pos) = List.hd !heads in
      if (here ()).line = prev_pos.line then expect_sym "->";
      (* A type naming its value is refused later, with how to write it. *)
      (match (prev_pattern, prev_binding) with
       | P_variant _, Some (b, bpos, _) ->
           fail bpos
             (sprintf "This pattern binds \"%s\", so it has an arm of its own. Patterns sharing an arm bind nothing." b)
       | _ -> ());
      let next = arm_head () in
      (match next with
       | (P_variant _, Some (b, bpos, _), _) ->
           fail bpos
             (sprintf "This pattern binds \"%s\", so it has an arm of its own. Patterns sharing an arm bind nothing." b)
       | _ -> ());
      heads := next :: !heads
    done;
    expect_sym "->";
    let body = arm_body () in
    let copy () : body = Marshal.from_string (Marshal.to_string body []) 0 in
    List.mapi
      (fun i (pattern, binding, arm_pos) ->
        let body = match pattern with P_type _ when i > 0 -> copy () | _ -> body in
        { pattern; binding; arm_pos; body })
      (List.rev !heads)
  and arm_head () =
    let arm_pos = here () in
    let name = ident () in
    let pattern =
      if peek () = Sym "." then begin
        advance ();
        P_variant (name, ident ())
      end
      else if name = "Ok" then
        fail arm_pos (sprintf "The variant '%s' must be qualified. Write 'Result.%s'." name name)
      else if name = "Some" || name = "None" then
        fail arm_pos (sprintf "The variant '%s' must be qualified. Write 'Maybe.%s'." name name)
      else if name = "True" || name = "False" then
        fail arm_pos (sprintf "The variant '%s' must be qualified. Write 'Boolean.%s'." name name)
      else P_type name
    in
    (* The pattern without what it names: Result.Ok *)
    let arm_pos = through arm_pos in
    let binding =
      if peek () = Sym "(" then begin
        advance ();
        let bpos = here () in
        let b = ident () in
        let te = if peek () = Sym ":" then (advance (); Some (type_expr ())) else None in
        expect_sym ")";
        Some (b, bpos, te)
      end
      else None
    in
    (pattern, binding, arm_pos)
  (* What follows an arm's arrow: a block, or a value. "return" and "again" are neither, so
     they say what an arrow expects, and that leaving the function takes a block. *)
  and arm_body () =
    let block = "To leave the function, an arm needs a block: steps between braces, the last one being 'return'." in
    match peek () with
    | Sym "{" ->
        advance ();
        let stmts = ref [] in
        while peek () <> Sym "}" && peek () <> Eof do stmts := stmt () :: !stmts done;
        let close = here () in
        expect_sym "}";
        Block (List.rev !stmts, close)
    | Ident "return" ->
        fail (here ())
          ("Right after its arrow, an arm gives the match a value. 'return' gives it none: it leaves the whole function, right away.\n"
           ^ block)
    | Ident "again" ->
        fail (here ())
          ("Right after its arrow, an arm gives the match a value. 'again' gives it none: it runs the whole function again, as a loop, so it only follows 'return'.\n"
           ^ block)
    | _ -> Value (expr ())
  and stmt () : stmt =
    let pos = here () in
    match peek () with
    | Ident "variable" ->
        advance ();
        let npos = here () in
        let name = ident () in
        if peek () <> Sym ":" then
          fail (here ()) (sprintf "A variable needs a type. Write: variable %s: Type = ..." name);
        advance ();
        let t = type_expr () in
        if peek () <> Sym "=" then
          fail npos
            (sprintf
               "The variable \"%s\" has no value. Variables are immutable, so it can never receive one later.\n\
                Give it a value at declaration: variable %s: %s = ..."
               name name t.tname);
        advance ();
        Variable (pos, name, npos, t, expr ())
    | Ident "return" ->
        advance ();
        let e =
          match peek () with
          | Ident "again" ->
              let apos = here () in
              advance ();
              let e = expr () in
              node ~head:e.pos ~parts:[ e ] apos (Again e)
          | _ -> expr ()
        in
        if peek () = Sym "{" then
          fail (here ())
            "A block of arms cannot follow a value directly. Did you forget 'match' after 'return'?\n\
             Write: return match await Output.log(...) { ... }";
        Return (pos, e)
    | Ident "yield" ->
        advance ();
        (match peek () with
         | Ident "return" ->
             fail (here ())
               "'yield' gives the arm its value, and the function goes on. 'return' leaves the whole function, and the arm gives no value.\n\
                A block ends with one or the other, never both."
         | Ident "again" ->
             fail (here ())
               "'yield' gives the arm its value, and the function goes on. 'again' runs the whole function again, as a loop, so it only follows 'return'."
         | _ -> ());
        Yield (pos, expr ())
    | Ident "from" -> fail pos "Imports must come before any other code."
    | _ -> Expr_stmt (expr ())
  in
  (* <T, Item>: type parameters, after a type's or a function's name. *)
  let type_params () =
    if peek () <> Sym "<" then []
    else begin
      advance ();
      let acc = ref [] in
      let one () =
        let ppos = here () in
        let p = ident () in
        if not (is_pascal p) then fail ppos (pascal_message "Type parameters, like types," Fun.id p);
        if List.mem_assoc p !acc then fail ppos (sprintf "The type parameter \"%s\" is declared twice." p);
        acc := (p, ppos) :: !acc
      in
      one ();
      while peek () = Sym "," do advance (); one () done;
      expect_sym ">";
      List.rev !acc
    end
  in
  let func () : func =
    let is_async = peek () = Ident "async" in
    if is_async then advance ();
    expect_keyword "function";
    (* function name(...), function (receiver: Type) name(...), or function Type.new(...) *)
    let owner_params = ref [] in
    let owner =
      if peek () = Sym "(" then begin
        advance ();
        let rpos = here () in
        let rname = ident () in
        if peek () <> Sym ":" then
          fail (here ()) (sprintf "The receiver \"%s\" needs a type. Write: (%s: Type)" rname rname);
        advance ();
        let rty = type_expr () in
        expect_sym ")";
        Receiver (rname, rpos, rty)
      end
      else
        match (peek (), peek2 ()) with
        | Ident t, Sym "." when is_upper t.[0] ->
            let tpos = here () in
            advance ();
            advance ();
            Constructor (t, tpos)
        (* function Page<T>.empty(): a function of a generic type *)
        | Ident t, Sym "<" when is_upper t.[0] ->
            let tpos = here () in
            advance ();
            owner_params := type_params ();
            expect_sym ".";
            Constructor (t, tpos)
        | _ -> Free
    in
    let fpos = here () in
    let fname = ident () in
    let tparams = type_params () in
    expect_sym "(";
    let params = ref (params_until_close ()) in
    params := List.rev !params;
    if peek () <> Sym ":" then
      fail (here ())
        (sprintf "The function \"%s\" needs a return type. Write: function %s(...): Type {" fname fname);
    advance ();
    let ret = type_expr () in
    (* Every function belongs to a type: what it works on comes first, as its receiver. *)
    if owner = Free then begin
      let rec show (t : type_expr) =
        match t.tfunc with
        | Some (a, params, ret) ->
            sprintf "%sfunction (%s): %s" (if a then "async " else "")
              (String.concat ", " (List.map (fun (n, _, p) -> n ^ ": " ^ show p) params))
              (show ret)
        | None ->
            if t.targs = [] then t.tname else sprintf "%s<%s>" t.tname (String.concat ", " (List.map show t.targs))
      in
      let param (n, _, t) = sprintf "%s: %s" n (show t) in
      let async = if is_async then "async " else "" in
      fail fpos
        (match List.rev !params with
         | [] ->
             sprintf
               "Every function belongs to a type. Give \"%s\" a receiver, the value it works on:\n\
                %sfunction (value: Type) %s(): %s { ... }"
               fname async fname (show ret)
         | ((p, _, t) as first) :: rest ->
             let builtin = List.mem t.tname [ "List"; "Maybe"; "Result"; "Nothing" ] in
             let extensible = List.mem t.tname extensible_names in
             sprintf
               "Every function belongs to a type. Make %s the receiver of \"%s\":\n\
                %sfunction (%s) %s(%s): %s { ... }\n\
                and call it %s.%s(...).%s"
               p fname async (param first) fname (String.concat ", " (List.map param rest)) (show ret) p fname
               (if builtin then
                  sprintf "\n%s cannot have functions of your own yet: hold the value in a type of yours." t.tname
                else if extensible then
                  sprintf "\nIn a module, the functions of %s go in their own file: %s.vex." t.tname t.tname
                else ""))
    end;
    expect_sym "{";
    let body = ref [] in
    while peek () <> Sym "}" && peek () <> Eof do body := stmt () :: !body done;
    let fend = here () in
    expect_sym "}";
    { owner; owner_params = !owner_params; tparams; fname; fpos; is_async; params = List.rev !params; ret; body = List.rev !body; fend }
  in
  (* "platform console" starts the program; "module app" starts a part of it, and the
     program says it too when it imports from its own module. *)
  let platform, platform_pos =
    if peek () = Ident "platform" then begin
      advance ();
      let pp = here () in
      (ident (), pp)
    end
    else ("", here ())
  in
  (* app, or app.geography for the folder geography: every part is lowercase. *)
  let dotted () =
    let mp = here () in
    let parts = ref [ ident () ] in
    while peek () = Sym "." do
      advance ();
      parts := ident () :: !parts
    done;
    let m = String.concat "." (List.rev !parts) in
    if List.exists (fun part -> part <> "" && is_upper part.[0]) !parts then
      fail (through mp)
        (sprintf "Module names are lowercase, because capitalized names are types. Write \"%s\"."
           (String.lowercase_ascii m));
    m
  in
  let module_name =
    if peek () = Ident "module" then begin
      advance ();
      let mp = here () in
      let m = dotted () in
      Some (m, through mp)
    end
    else None
  in
  if platform = "" && module_name = None then
    fail (here ())
      "A file starts by saying what it is: \"platform console\" for the program,\n\
       or \"module app\" for a part of it that the program imports.";
  let imports = ref [] in
  while peek () = Ident "from" do
    advance ();
    let m = dotted () in
    expect_keyword "import";
    let ipos = here () in
    imports := (m, ident (), ipos) :: !imports
  done;
  (* implements Error, or several contracts: implements Error, Printable *)
  let implement_list () =
    if peek () = Ident "implement" then
      fail (here ()) "The keyword is \"implements\", with an s: type Name implements Contract { ... }";
    if peek () = Ident "implements" then begin
      advance ();
      let one () =
        let ipos = here () in
        (ident (), ipos)
      in
      let acc = ref [ one () ] in
      while peek () = Sym "," do
        advance ();
        acc := one () :: !acc
      done;
      List.rev !acc
    end
    else []
  in
  (* union joins existing types, one per line: union MathError { ConversionError  OverflowError }.
     enumerable declares its own variants, one per line: enumerable InvoiceStatus { Pending  Paid }. *)
  let union_decl keyword : union_decl =
    expect_keyword keyword;
    let upos = here () in
    let uname = ident () in
    let uparams = type_params () in
    if uparams <> [] then
      fail upos (sprintf "%s takes no type parameters: only a type can be generic, like type Page<T> { ... }."
        (if keyword = "union" then "A union" else "An enumerable"));
    let uimplements = implement_list () in
    let open_line = (here ()).line in
    expect_sym "{";
    if peek () = Sym "}" then
      fail (here ())
        (if keyword = "union" then
           sprintf "The union \"%s\" has no members. Write them one per line:\nunion %s {\n    FirstType\n    SecondType\n}" uname uname
         else
           sprintf "The enumerable \"%s\" has no variants. Write them one per line:\nenumerable %s {\n    First\n    Second\n}"
             uname uname);
    if keyword = "union" then begin
      let members = ref [] in
      let last_line = ref open_line in
      while peek () <> Sym "}" do
        (match peek () with
         | Sym "," | Sym "|" ->
             fail (here ())
               (sprintf "Union members are written one per line, without '%s':\nunion %s {\n    FirstType\n    SecondType\n}"
                  (match peek () with Sym c -> c | _ -> "") uname)
         | _ -> ());
        if (here ()).line = !last_line then
          fail (here ()) (sprintf "Union members are written one per line:\nunion %s {\n    FirstType\n    SecondType\n}" uname);
        last_line := (here ()).line;
        members := type_expr () :: !members
      done;
      expect_sym "}";
      { uname; upos; members = List.rev !members; variants = []; uimplements }
    end
    else begin
      let variants = ref [] in
      let last_line = ref open_line in
      while peek () <> Sym "}" do
        (match peek () with
         | Sym "," | Sym "|" ->
             fail (here ())
               (sprintf "Variants are written one per line, without '%s':\nenumerable %s {\n    First\n    Second\n}"
                  (match peek () with Sym c -> c | _ -> "") uname)
         | _ -> ());
        if (here ()).line = !last_line then
          fail (here ()) (sprintf "Variants are written one per line:\nenumerable %s {\n    First\n    Second\n}" uname);
        last_line := (here ()).line;
        let vpos = here () in
        let v = ident () in
        if peek () = Sym "(" then
          fail (here ())
            (sprintf "A variant holds no values. To give each case its own values, declare a type for each one and join them with a union:\n\
                      type %s {\n    ...\n}\n\n\
                      union %s {\n    %s\n    ...\n}" v uname v);
        variants := (v, vpos) :: !variants
      done;
      expect_sym "}";
      { uname; upos; members = []; variants = List.rev !variants; uimplements }
    end
  in
  let type_decl () : type_decl =
    expect_keyword "type";
    let tdpos = here () in
    let tdname = ident () in
    let tparams_decl = type_params () in
    let implements = implement_list () in
    expect_sym "{";
    let fields = ref [] and json_keys = ref [] in
    while peek () <> Sym "}" do
      let fpos = here () in
      let fname = ident () in
      if peek () <> Sym ":" then
        fail (here ()) (sprintf "The field \"%s\" needs a type. Write: %s: Type" fname fname);
      advance ();
      fields := (fname, fpos, type_expr ()) :: !fields;
      (* first_name: String json "firstName": the field's key in JSON. *)
      (if peek () = Ident "json" then
         match peek2 () with
         | Text_lit parts ->
             advance ();
             let kpos = here () in
             advance ();
             let key =
               String.concat ""
                 (List.map
                    (function
                      | Lit s -> s
                      | Interp _ -> fail kpos "A JSON key is written as it is, without ${...}.")
                    parts)
             in
             json_keys := (fname, key, kpos) :: !json_keys
         | _ -> fail (here ()) (sprintf "json gives the field's key in JSON, written as a text: %s: Type json \"key\"" fname));
      if peek () = Sym "," then fail (here ()) "Fields are written one per line, with no ','."
    done;
    expect_sym "}";
    { tdname; tdpos; tparams_decl; implements; fields = List.rev !fields; json_keys = List.rev !json_keys }
  in
  (* contract Logger { async log(message: String): Result<Nothing, OutputError> }:
     one function per line, written like a function without its receiver and body. *)
  let contract_decl () : contract_decl =
    expect_keyword "contract";
    let cpos = here () in
    let cname = ident () in
    expect_sym "{";
    let sigs = ref [] in
    while peek () <> Sym "}" do
      if peek () = Ident "function" || (peek () = Ident "async" && peek2 () = Ident "function") then
        fail (here ())
          "A contract lists its functions without the word \"function\", like:\n\
           contract Logger { async log(message: String): Result<Nothing, OutputError> }";
      if peek () = Sym "," then fail (here ()) "A contract's functions are written one per line, with no ','.";
      let s_async = peek () = Ident "async" in
      if s_async then advance ();
      let s_pos = here () in
      let s_name = ident () in
      if peek () = Sym ":" then
        fail (here ())
          (sprintf "A contract only lists functions, not fields. Write: %s(): Type" s_name);
      expect_sym "(";
      let s_params = params_until_close () in
      if peek () <> Sym ":" then
        fail (here ()) (sprintf "The function \"%s\" needs a return type. Write: %s(...): Type" s_name s_name);
      advance ();
      if peek () = Sym "{" then fail (here ()) "A contract only lists functions: their bodies go in the types that implement it.";
      let s_ret = type_expr () in
      if peek () = Sym "{" then
        fail (here ()) "A contract only lists functions: their bodies go in the types that implement it.";
      sigs := { s_name; s_pos; s_async; s_params; s_ret } :: !sigs
    done;
    expect_sym "}";
    { cname; cpos; sigs = List.rev !sigs }
  in
  let unions = ref [] and types = ref [] and contracts = ref [] and funcs = ref [] and main = ref [] in
  while peek () <> Eof do
    match peek () with
    | Ident ("function" | "async") -> funcs := func () :: !funcs
    | Ident "union" -> unions := union_decl "union" :: !unions
    | Ident "enumerable" -> unions := union_decl "enumerable" :: !unions
    | Ident "type" -> types := type_decl () :: !types
    | Ident "contract" -> contracts := contract_decl () :: !contracts
    | _ when platform = "" ->
        fail (here ())
          (sprintf
             "This file is a part of the module %s, so it only declares: a type, an enumerable, a union, a contract or a function.\n\
              The program itself goes in the file that starts with: platform console"
             (match module_name with Some (m, _) -> m | None -> ""))
    | _ -> main := stmt () :: !main
  done;
  {
    file = (snd toks.(0)).file;
    platform;
    platform_pos;
    module_name;
    imports = List.rev !imports;
    unions = List.rev !unions;
    types = List.rev !types;
    contracts = List.rev !contracts;
    funcs = List.rev !funcs;
    main = List.rev !main;
    main_end = here ();
  }

(* ---------- Checker ---------- *)

let rec show_ty = function
  | T_integer -> "Integer"
  | T_float -> "Float"
  | T_decimal -> "Decimal"
  | T_symbol -> "Symbol"
  | T_bytes -> "Bytes"
  | T_path -> "Path"
  | T_file -> "File"
  | T_directory -> "Directory"
  | T_file_size -> "FileSize"
  | T_duration -> "Duration"
  | T_line_reader -> "LineReader"
  | T_line -> "Line"
  | T_file_writer -> "FileWriter"
  | T_input_reader -> "InputReader"
  | T_input_line -> "InputLine"
  | T_http_server -> "HttpServer"
  | T_http_request -> "HttpRequest"
  | T_http_response -> "HttpResponse"
  | T_stop -> "Stop"
  | T_web_socket -> "WebSocket"
  | T_web_socket_room -> "WebSocketRoom"
  | T_string -> "String"
  | T_boolean -> "Boolean"
  | T_nothing -> "Nothing"
  | T_exit_code -> "an exit code"
  | T_error n | T_union n | T_oneof n -> n
  | T_user (n, []) | T_enum n | T_param n -> n
  | T_user (n, args) -> sprintf "%s<%s>" n (String.concat ", " (List.map show_ty args))
  | T_result (v, e) -> sprintf "Result<%s, %s>" (show_ty v) (show_ty e)
  | T_async t -> sprintf "Async<%s>" (show_ty t)
  | T_task t -> sprintf "Task<%s>" (show_ty t)
  | T_channel t -> sprintf "Channel<%s>" (show_ty t)
  | T_sender t -> sprintf "Sender<%s>" (show_ty t)
  | T_list t -> sprintf "List<%s>" (show_ty t)
  | T_map (k, v) -> sprintf "Map<%s, %s>" (show_ty k) (show_ty v)
  | T_entry (k, v) -> sprintf "Entry<%s, %s>" (show_ty k) (show_ty v)
  | T_set t -> sprintf "Set<%s>" (show_ty t)
  | T_test -> "Test"
  | T_maybe t -> sprintf "Maybe<%s>" (show_ty t)
  | T_contract n -> n
  | T_func (a, params, ret) ->
      sprintf "%sfunction (%s): %s" (if a then "async " else "")
        (String.concat ", " (List.map (fun (n, t) -> n ^ ": " ^ show_ty t) params))
        (show_ty ret)

let with_article s =
  match s.[0] with
  | 'A' | 'E' | 'I' | 'O' | 'U' -> "an " ^ s
  | 'H' when String.starts_with ~prefix:"Http" s -> "an " ^ s
  | _ -> "a " ^ s

(* Every way writing to the output can fail, from write(2) on Linux and macOS, and the
   errno values that produce each one. EINTR and EAGAIN are not failures: Output.log
   retries, and waits until the output can take data. *)
let output_errors =
  [
    ("BrokenPipeError", [ "EPIPE" ]);
    ("ConnectionResetError", [ "ECONNRESET" ]);
    ("DestinationUnavailableError", [ "EDESTADDRREQ" ]);
    ("DeviceError", [ "EIO" ]);
    ("DeviceNotFoundError", [ "ENXIO" ]);
    ("DiskFullError", [ "ENOSPC" ]);
    ("FileDescriptorUnavailableError", [ "EBADF" ]);
    ("FileNotDownloadedError", [ "EDEADLK" ]);
    ("FileTooLargeError", [ "EFBIG" ]);
    ("InvalidOutputError", [ "EINVAL" ]);
    ("NetworkDownError", [ "ENETDOWN" ]);
    ("NetworkUnreachableError", [ "ENETUNREACH" ]);
    ("PermissionDeniedError", [ "EPERM"; "EACCES" ]);
    ("QuotaExceededError", [ "EDQUOT" ]);
    ("SystemBuffersFullError", [ "ENOBUFS" ]);
    (* Linux documents that other errors may occur, depending on what the output is. *)
    ("UnknownOutputError", []);
  ]

(* The errors of files and folders, with their messages. A full disk is DiskFullError,
   shared with the output. *)
let file_errors =
  [
    ("FileNotFoundError", "The file does not exist.");
    ("DirectoryNotFoundError", "The folder does not exist.");
    ("FileAlreadyExistsError", "A file already exists at this path.");
    ("DirectoryAlreadyExistsError", "A folder already exists at this path.");
    ("NotAFileError", "The path names a folder, not a file.");
    ("NotADirectoryError", "The path names a file, not a folder.");
    ("ParentDirectoryNotFoundError", "The folder that should hold it does not exist.");
    ("DirectoryNotEmptyError", "The folder is not empty.");
    ("AccessDeniedError", "Access was denied: the program is not allowed to do this, or the disk is read-only.");
    ("NotUtf8TextError", "The text read is not UTF-8.");
    ("InvalidPathError", "The path is not valid: it is empty, one of its parts is empty (like in \"a//b\", or a \"/\" at its end), or a part holds a \"/\".");
    ("UnknownFileSystemError", "The file system failed.");
  ]

(* The errors of reading the console's input, besides NotUtf8TextError. *)
let input_errors = [ ("UnknownInputError", "Reading the input failed.") ]

(* The errors of reading JSON into a type. Each carries its own message, saying where in
   the text, like an AssertionError: these are the texts of the errors made without one. *)
let json_errors =
  [
    ("JsonSyntaxError", "The text is not JSON.");
    ("JsonMissingFieldError", "A field is missing from the JSON.");
    ("JsonTypeError", "A JSON value is not of the type expected.");
    ("JsonNumberError", "A JSON number does not fit in its type.");
    ("JsonVariantError", "A JSON text is not a variant of its enumerable.");
    ("JsonDuplicateKeyError", "A JSON object has the same key twice.");
  ]

(* What request.json<Book>() and response.json<Book>() add to them: a text is always UTF-8 and
   has no content type, so parse_json never gives these. A JsonContentTypeError carries its
   message, saying which content type came. *)
let json_body_errors =
  [
    ("JsonNotUtf8Error", "The body is not JSON: it is not UTF-8.");
    ("JsonContentTypeError", "The body is not said to be JSON by its content type.");
  ]

(* The errors of the HTTP server and client, with their messages. A connection reset is
   ConnectionResetError, shared with the output, and a client's limit a TimeoutError. *)
let http_errors =
  [
    ("PortInUseError", "The port is already used by another program.");
    ("PortPermissionError", "The program is not allowed to listen on this port: on most systems, ports below 1024 need special rights.");
    ("AddressError", "The server cannot listen there: the port is not from 1 to 65535, or the address cannot be used.");
    ( "InvalidHeaderError",
      "The header is not valid: its value holds a line break or another control character." );
    ("InvalidUrlError", "The URL is not valid: a plain HTTP address is written like http://localhost:8080/books (https comes later).");
    ("HostNotFoundError", "The host was not found.");
    ("ConnectionRefusedError", "The connection was refused: no server listens at this address.");
    ("InvalidResponseError", "The server's answer is not valid HTTP.");
  ]

(* A header's name: letters, digits and the characters HTTP allows in a token. *)
let http_header_name_valid n =
  n <> "" && String.for_all (fun c -> (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || String.contains "!#$%&'*+-.^_`|~" c) n

(* A header's value: no line break, nor another control character but a tab. *)
let http_header_value_valid v = String.for_all (fun c -> c = '\t' || (Char.code c >= 32 && Char.code c <> 127)) v

(* A content type: a type and a subtype made of token characters, like image/png, then
   parameters after a ";" with no line break. *)
let http_content_type_valid t =
  let main, rest = match String.index_opt t ';' with Some i -> (String.sub t 0 i, String.sub t i (String.length t - i)) | None -> (t, "") in
  let rec cut n = if n > 0 && (main.[n - 1] = ' ' || main.[n - 1] = '\t') then cut (n - 1) else n in
  let main = String.sub main 0 (cut (String.length main)) in
  http_header_value_valid rest
  &&
  match String.split_on_char '/' main with
  | [ a; b ] -> http_header_name_valid a && http_header_name_valid b
  | _ -> false

(* What a content type says when a body is JSON: application/json, text/json, or any type
   ending with +json, like application/scim+json, its case and parameters aside. *)
let http_json_type t =
  let main = match String.index_opt t ';' with Some i -> String.sub t 0 i | None -> t in
  let main = String.lowercase_ascii (String.trim main) in
  http_content_type_valid main
  && (main = "application/json" || main = "text/json" || (String.ends_with ~suffix:"+json" main && not (String.ends_with ~suffix:"/+json" main)))

(* The message of a JsonContentTypeError. *)
let json_type_missing = "The body is not said to be JSON: it has no content type."
let json_type_wrong = "The body is not said to be JSON: its content type is "

(* Why a WebSocket gives nothing more, each value carrying its message. *)
let websocket_errors =
  [
    ("WebSocketClosedError", "The WebSocket is closed.");
    ("ConnectionLostError", "The connection was lost.");
    ("WebSocketProtocolError", "The other side broke the WebSocket protocol.");
  ]

(* Why a WebSocketRequest opened no socket, besides what an HTTP request can meet. A refusal
   carries its message, with the status the server answered. *)
let websocket_refused = ("WebSocketRefusedError", "The server did not open a WebSocket.")
let websocket_connect_errors =
  [
    ("InvalidWebSocketUrlError", "The URL is not valid: a plain WebSocket address is written like ws://localhost:8080/chat (wss comes later).");
    websocket_refused;
  ]

(* An origin, as a browser writes it in the Origin header: http or https, a host in
   lowercase, a port unless it is the usual one, and nothing after; or "null", from a page
   with no site, like a file. *)
let origin_refusal o =
  let after p = if String.starts_with ~prefix:p o then Some (String.sub o (String.length p) (String.length o - String.length p)) else None in
  let like = "An origin is the start of a site's address, as browsers send it, like \"https://example.com\" or \"http://localhost:8080\"" in
  let host usual h =
    if h = "" || String.exists (fun c -> Char.code c <= 32 || Char.code c >= 127 || String.contains "/?#*@,\\" c) h then
      Some (sprintf "%s: no path, no \"/\" at its end and no \"*\"." like)
    else if String.lowercase_ascii h <> h then Some (sprintf "%s: in lowercase." like)
    else if String.ends_with ~suffix:usual h then Some (sprintf "Browsers leave out the usual port, so \"%s\" would never match: write it without \"%s\"." o usual)
    else None
  in
  if o = "null" then None
  else if o = "*" then
    Some
      "No \"*\" stands for every origin, since any site could then open this WebSocket as its visitors, with their cookies.\n\
       Write the origins of your pages, like \"https://example.com\"."
  else
    match (after "http://", after "https://") with
    | Some h, _ -> host ":80" h
    | _, Some h -> host ":443" h
    | None, None -> Some (sprintf "%s: it starts with http:// or https://, and never ws://." like)

(* The codes a program may close a WebSocket with: those of RFC 6455 and its registry that
   are sent, and 3000 to 4999, for libraries and programs. *)
let close_code_valid n = (n >= 1000L && n <= 1003L) || (n >= 1007L && n <= 1014L) || (n >= 3000L && n <= 4999L)

(* A close's reason: what fits in a control frame, after the code. *)
let close_reason_max = 123

(* The built-in errors whose message is carried by each value. *)
let message_errors = "AssertionError" :: "TimeoutError" :: "JsonContentTypeError" :: List.map fst json_errors @ List.map fst websocket_errors @ [ fst websocket_refused ]

(* Built-in errors that hold no other error. *)
let error_types =
  "OverflowError" :: "DivisionByZeroError" :: "AssertionError" :: "ConversionError"
  :: "DuplicateValueError" :: "DuplicateKeyError" :: "EmptyRangeError" :: "NegativeLengthError" :: "NegativeDurationError" :: "NegativeFileSizeError" :: "TimeoutError" :: List.map fst output_errors
  @ List.map fst file_errors @ List.map fst input_errors @ List.map fst json_errors @ List.map fst json_body_errors @ List.map fst http_errors
  @ List.map fst websocket_errors @ List.map fst websocket_connect_errors

(* What message() says for each built-in error. An AssertionError carries its own. *)
let builtin_messages =
  [
    ("OverflowError", "The result is too large for its type.");
    ("DivisionByZeroError", "A number was divided by zero.");
    ("AssertionError", "An assertion failed.");
    ("DuplicateValueError", "A value is there more than once. To keep each value once, use unique() first.");
    ("DuplicateKeyError", "Two entries have the same key.");
    ("EmptyRangeError", "The range holds no value: its minimum is above its maximum, or no value with that many digits after the dot lies between them.");
    ("NegativeLengthError", "The length is negative: a length counts something, from 0.");
    ("NegativeDurationError", "The duration is negative: a duration counts time, from 0.");
    ("NegativeFileSizeError", "The size is negative: a size counts bytes, from 0.");
    ("TimeoutError", "The wait took longer than its limit.");
    ("ConversionError", "The value cannot be converted: a text that is not a number, a number that does not fit, codes that do not make one symbol, or bytes that are not a text.");
    ("BrokenPipeError", "The output was closed before everything was written.");
    ("ConnectionResetError", "The connection was reset.");
    ("DestinationUnavailableError", "The output has no destination.");
    ("DeviceError", "The device failed to write.");
    ("DeviceNotFoundError", "The output device does not exist.");
    ("DiskFullError", "The disk is full.");
    ("FileDescriptorUnavailableError", "The output is not open.");
    ("FileNotDownloadedError", "The file is not downloaded yet.");
    ("FileTooLargeError", "The file is too large.");
    ("InvalidOutputError", "This output cannot be written to.");
    ("NetworkDownError", "The network is down.");
    ("NetworkUnreachableError", "The network cannot be reached.");
    ("PermissionDeniedError", "Writing was not permitted.");
    ("QuotaExceededError", "The disk quota is exceeded.");
    ("SystemBuffersFullError", "The system has no buffer space left.");
    ("UnknownOutputError", "Writing to the output failed.");
  ]
  @ file_errors @ input_errors @ json_errors @ json_body_errors @ http_errors @ websocket_errors @ websocket_connect_errors

(* The errors each function of files and folders can give, one union per function. *)
let file_unions =
  let read = [ "FileNotFoundError"; "NotAFileError"; "AccessDeniedError"; "UnknownFileSystemError" ] in
  [
    ("FileReadError", read);
    ("FileContentError", [ "FileNotFoundError"; "NotAFileError"; "NotUtf8TextError"; "AccessDeniedError"; "UnknownFileSystemError" ]);
    ("FileCreateError", [ "FileAlreadyExistsError"; "NotAFileError"; "ParentDirectoryNotFoundError"; "AccessDeniedError"; "DiskFullError"; "UnknownFileSystemError" ]);
    ("FileWriteError", [ "FileNotFoundError"; "NotAFileError"; "AccessDeniedError"; "DiskFullError"; "UnknownFileSystemError" ]);
    ( "FileCopyError",
      [ "FileNotFoundError"; "NotAFileError"; "FileAlreadyExistsError"; "ParentDirectoryNotFoundError"; "AccessDeniedError"; "DiskFullError"; "UnknownFileSystemError" ] );
    ( "FileMoveError",
      [ "FileNotFoundError"; "NotAFileError"; "FileAlreadyExistsError"; "ParentDirectoryNotFoundError"; "AccessDeniedError"; "DiskFullError"; "UnknownFileSystemError" ] );
    ("FileDeleteError", read);
    ("FileOpenError", read);
    ("DirectoryReadError", [ "DirectoryNotFoundError"; "NotADirectoryError"; "AccessDeniedError"; "UnknownFileSystemError" ]);
    ( "DirectoryCreateError",
      [ "DirectoryAlreadyExistsError"; "NotADirectoryError"; "ParentDirectoryNotFoundError"; "AccessDeniedError"; "DiskFullError"; "UnknownFileSystemError" ] );
    ("DirectoryDeleteError", [ "DirectoryNotFoundError"; "NotADirectoryError"; "DirectoryNotEmptyError"; "AccessDeniedError"; "UnknownFileSystemError" ]);
  ]

(* A path is not empty, and none of its parts is: no "//", and no "/" at its end, but
   "/" alone is the root. A text in Vex never holds the byte 0. *)
let path_valid p =
  let n = String.length p in
  n > 0
  && (p = "/" || p.[n - 1] <> '/')
  && not (List.exists (fun i -> p.[i] = '/' && p.[i + 1] = '/') (List.init (max 0 (n - 1)) Fun.id))

(* A part added to a path: not empty, and without "/". *)
let path_part_valid p = p <> "" && not (String.contains p '/')

(* A path from parts, or None when one is not valid. *)
let path_of_parts parts = if parts <> [] && List.for_all path_part_valid parts then Some (String.concat "/" parts) else None

let path_join base part = if not (path_part_valid part) then None else Some (if base = "/" then "/" ^ part else base ^ "/" ^ part)

(* A number and its unit: each unit, with how many of the smallest one it holds. The
   total, in the smallest unit, is never below 0 and fits in 64 bits. *)
let quantities =
  [
    ("Duration", [ ("Milliseconds", 1L); ("Seconds", 1000L); ("Minutes", 60_000L); ("Hours", 3_600_000L) ]);
    (* By powers of 1000, like FileSize's to_text. *)
    ( "FileSize",
      [ ("Bytes", 1L); ("KiloBytes", 1000L); ("MegaBytes", 1_000_000L); ("GigaBytes", 1_000_000_000L); ("TeraBytes", 1_000_000_000_000L) ] );
  ]

let quantity_total name (value : int64) unit = Int64.mul value (List.assoc unit (List.assoc name quantities))

(* Why a number of a unit makes no value of this type, or None when it does. *)
let quantity_error name (value : int64) unit =
  if value < 0L then Some ("Negative" ^ name ^ "Error")
  else if value > Int64.div Int64.max_int (List.assoc unit (List.assoc name quantities)) then Some "OverflowError"
  else None

(* The size of a file as people read it, by powers of 1000 like macOS: "512 bytes",
   "1.5 KB". Rounded to one digit after the dot, half up; "1 MB" rather than "1000 KB". *)
let file_size_text (n : int64) =
  if n < 1000L then if n = 1L then "1 byte" else sprintf "%Ld bytes" n
  else
    let rec pick unit names =
      match names with
      | [] -> assert false
      | name :: rest ->
          let d = Int64.div unit 10L in
          let tenths = Int64.add (Int64.div n d) (if Int64.rem n d >= Int64.div (Int64.add d 1L) 2L then 1L else 0L) in
          if tenths >= 10000L && rest <> [] then pick (Int64.mul unit 1000L) rest
          else if Int64.rem tenths 10L = 0L then sprintf "%Ld %s" (Int64.div tenths 10L) name
          else sprintf "%Ld.%Ld %s" (Int64.div tenths 10L) (Int64.rem tenths 10L) name
    in
    pick 1000L [ "KB"; "MB"; "GB"; "TB"; "PB"; "EB" ]

(* Built-in unions, available everywhere like the built-in errors. *)
let builtin_unions =
  [ ("OutputError", List.map fst output_errors); ("DivisionError", [ "DivisionByZeroError"; "OverflowError" ]);
    ("RandomDecimalError", [ "EmptyRangeError"; "OverflowError" ]);
    ("DurationError", [ "NegativeDurationError"; "OverflowError" ]);
    ("FileSizeError", [ "NegativeFileSizeError"; "OverflowError" ]); ("InputError", [ "NotUtf8TextError"; "UnknownInputError" ]);
    ("JsonError", List.map fst json_errors);
    ("JsonBodyError", List.map fst (json_errors @ json_body_errors));
    ("ServeError", [ "PortInUseError"; "PortPermissionError"; "AddressError" ]);
    ( "HttpError",
      [ "InvalidUrlError"; "HostNotFoundError"; "ConnectionRefusedError"; "ConnectionResetError"; "InvalidResponseError"; "TimeoutError" ] );
    ("WebSocketError", List.map fst websocket_errors @ [ "TimeoutError" ]);
    ( "WebSocketConnectError",
      [ "InvalidWebSocketUrlError"; "HostNotFoundError"; "ConnectionRefusedError"; "ConnectionResetError"; "InvalidResponseError"; "WebSocketRefusedError"; "TimeoutError" ] ) ]
  @ file_unions

let builtin_types =
  [ "Integer"; "Float"; "Decimal"; "Rounding"; "Symbol"; "Bytes"; "Path"; "File"; "Directory"; "FileSize"; "FileSizeUnit"; "Duration"; "DurationUnit"; "LineReader"; "Line"; "FileWriter"; "InputReader"; "InputLine"; "HttpServer"; "HttpRequest"; "HttpResponse"; "HttpMethod"; "HttpStatus"; "HttpHeader"; "Stop"; "WebSocket"; "WebSocketMessage"; "WebSocketText"; "WebSocketBytes"; "WebSocketClose"; "WebSocketRequest"; "WebSocketRoom"; "String"; "Boolean"; "Nothing"; "Result"; "Async"; "Task"; "Channel"; "Sender"; "Error"; "List"; "Map"; "Entry"; "Set"; "Test"; "Assert"; "Maybe" ]
  @ error_types @ List.map fst builtin_unions

let importable =
  [ "Output"; "Input"; "Random"; "Clock"; "Integer"; "Float"; "Decimal"; "Rounding"; "Symbol"; "Bytes"; "Path"; "File"; "Directory"; "FileSize"; "FileSizeUnit"; "Duration"; "DurationUnit"; "LineReader"; "Line"; "FileWriter"; "InputReader"; "InputLine"; "HttpServer"; "HttpRequest"; "HttpResponse"; "HttpMethod"; "HttpStatus"; "HttpHeader"; "Stop"; "WebSocket"; "WebSocketMessage"; "WebSocketText"; "WebSocketBytes"; "WebSocketClose"; "WebSocketRequest"; "WebSocketRoom"; "String"; "Boolean"; "Nothing"; "Result"; "Task"; "Channel"; "Sender"; "Error"; "List"; "Map"; "Entry"; "Set"; "Test"; "Assert"; "Maybe" ]
  @ error_types @ List.map fst builtin_unions

(* What WebSockets add to the program importing them, like types it would declare itself:
   a message is a text or bytes, a server's handler ends with a WebSocketClose, and a
   client starts with a WebSocketRequest. *)
let websocket_types : type_decl list =
  let field t n = (n, no_pos, { tname = t; targs = []; tpos = no_pos; tfunc = None }) in
  List.map
    (fun (n, fields) -> { tdname = n; tdpos = no_pos; tparams_decl = []; implements = []; fields; json_keys = [] })
    [
      ("WebSocketText", [ field "String" "text" ]);
      ("WebSocketBytes", [ field "Bytes" "bytes" ]);
      ("WebSocketClose", [ field "Integer" "code"; field "String" "reason" ]);
      ("WebSocketRequest", [ field "String" "url"; field "FileSize" "max_message_size"; field "Duration" "ping_every" ]);
    ]

let websocket_message : union_decl =
  {
    uname = "WebSocketMessage";
    upos = no_pos;
    members = List.map (fun n -> { tname = n; targs = []; tpos = no_pos; tfunc = None }) [ "WebSocketText"; "WebSocketBytes" ];
    variants = [];
    uimplements = [];
  }

let uses_websockets imports = List.exists (fun (m, n, _) -> m = "vex" && String.starts_with ~prefix:"WebSocket" n) imports

(* A checked program's types and unions, with those of WebSockets when it imports them. *)
let with_websockets (p : program) =
  if uses_websockets p.imports then { p with unions = p.unions @ [ websocket_message ]; types = p.types @ websocket_types } else p

let websocket_request = T_user ("WebSocketRequest", [])

let websocket_handler = T_func (true, [ ("socket", T_web_socket) ], T_user ("WebSocketClose", []))

(* What a room's join gives each text to: how to close the socket, or None to go on. *)
let room_on_message = T_func (true, [ ("text", T_string) ], T_maybe (T_user ("WebSocketClose", [])))

(* Declared unions, each one flattened to the errors it can hold, and declared types
   with their resolved fields. *)
type unions = {
  decls : (string, union_decl) Hashtbl.t;
  leaves_of : (string, string list) Hashtbl.t;
  oneof : (string, unit) Hashtbl.t;  (* the unions of types that are not errors *)
  enums : (string, union_decl) Hashtbl.t;  (* enumerables, with their variants *)
  types : (string, type_decl) Hashtbl.t;
  fields_of : (string, (string * ty) list) Hashtbl.t;
  contracts : (string, contract_decl) Hashtbl.t;
  (* each contract's functions, resolved: name -> (async, parameters, result) *)
  sigs_of : (string, (string * (bool * (string * ty) list * ty)) list) Hashtbl.t;
  params_of : (string, string list) Hashtbl.t;  (* a generic type's type parameters *)
}

let params_of u n = Option.value ~default:[] (Hashtbl.find_opt u.params_of n)

(* A type with its type parameters replaced: List<T> with T = Book is List<Book>. *)
let rec subst (s : (string * ty) list) t =
  if s = [] then t
  else
    match t with
    | T_param p -> ( match List.assoc_opt p s with Some t' -> t' | None -> t)
    | T_user (n, a) -> T_user (n, List.map (subst s) a)
    | T_result (a, b) -> T_result (subst s a, subst s b)
    | T_async a -> T_async (subst s a)
    | T_task a -> T_task (subst s a)
    | T_channel a -> T_channel (subst s a)
    | T_sender a -> T_sender (subst s a)
    | T_list a -> T_list (subst s a)
    | T_set a -> T_set (subst s a)
    | T_maybe a -> T_maybe (subst s a)
    | T_map (a, b) -> T_map (subst s a, subst s b)
    | T_entry (a, b) -> T_entry (subst s a, subst s b)
    | T_func (x, ps, r) -> T_func (x, List.map (fun (n, t) -> (n, subst s t)) ps, subst s r)
    | t -> t

(* Whether a type still names the type parameter p. *)
let rec mentions p = function
  | T_param q -> p = q
  | T_user (_, a) -> List.exists (mentions p) a
  | T_result (a, b) | T_map (a, b) | T_entry (a, b) -> mentions p a || mentions p b
  | T_async a | T_task a | T_channel a | T_sender a | T_list a | T_set a | T_maybe a -> mentions p a
  | T_func (_, ps, r) -> List.exists (fun (_, t) -> mentions p t) ps || mentions p r
  | _ -> false

(* The type arguments of Page<Book>, by parameter: [T = Book]. *)
let bind u n args =
  let ps = params_of u n in
  if List.length ps = List.length args then List.combine ps args else []

let fields_of_t u n args = List.map (fun (f, t) -> (f, subst (bind u n args) t)) (Hashtbl.find u.fields_of n)

(* The declared type a value belongs to, if any. Built-in errors have no declaration. *)
let declared u = function
  | (T_user (n, _) | T_error n) when Hashtbl.mem u.types n -> Some n
  (* An enumerable has functions too: function (status: InvoiceStatus) is_open() *)
  | T_enum n when Hashtbl.mem u.enums n -> Some n
  | _ -> None

let is_error = function T_error _ | T_union _ -> true | _ -> false

(* The key of a field in JSON: its own name, unless its type gives another one with json "...". *)
let json_key (u : unions) n f =
  match Hashtbl.find_opt u.types n with
  | Some d -> ( match List.find_opt (fun (g, _, _) -> g = f) d.json_keys with Some (_, k, _) -> k | None -> f)
  | None -> f

(* Why a type has no JSON form, or None when it has one: String, Integer, Float, Decimal,
   Boolean, enumerables (their variant's name), List, Maybe (null), Map<String, ...>
   (an object), and declared types made of them (an object of their fields). *)
let json_refusal (u : unions) (top : ty) : string option =
  (* The type with no JSON form, where it is, and why when its name does not say it. *)
  let says subject whole detail =
    match (subject, detail) with
    | None, "" -> Some (sprintf "%s has no JSON form." (show_ty top))
    | None, d -> Some (sprintf "%s has no JSON form: %s." (show_ty top) d)
    | Some s, d ->
        Some
          (sprintf "%s has no JSON form: %s is %s%s." (show_ty top) s (with_article (show_ty whole)) (if d = "" then "" else ", and " ^ d))
  in
  let rec go seen subject whole t =
    match t with
    | T_string | T_integer | T_float | T_decimal | T_boolean | T_enum _ -> None
    | T_list i -> go seen subject whole i
    | T_maybe (T_maybe _) ->
        says subject whole "in JSON, null would be both Maybe.None and Maybe.Some(value = Maybe.None), so a Maybe cannot hold a Maybe"
    | T_maybe i -> go seen subject whole i
    | T_map (T_string, v) -> go seen subject whole v
    | T_map _ -> says subject whole "the keys of a JSON object are texts, so only a Map<String, ...> has a JSON form"
    | T_user (n, args) ->
        if List.mem t seen then None
        else
          List.find_map
            (fun (f, ft) -> go (t :: seen) (Some (sprintf "the field \"%s\" of %s" f (show_ty t))) ft ft)
            (fields_of_t u n args)
    | T_oneof n -> says subject whole (if subject = None then "unions have none yet" else sprintf "%s is a union: unions have no JSON form yet" n)
    | T_param p -> says subject whole (sprintf "%s stands for any type: JSON needs the type itself" p)
    | _ -> says subject whole ""
  in
  go [] None top top

(* What a type with no JSON form is told: what JSON holds. *)
let json_hint =
  "JSON holds String, Integer, Float, Decimal, Boolean, enumerables, List, Maybe, Map<String, ...>, and types made of them."

let leaves (u : unions) = function
  | T_error n -> [ n ]
  | T_union n | T_oneof n -> Hashtbl.find u.leaves_of n
  | _ -> []

(* The types a pattern of a match on types stands for: a type, or every type of a union. *)
let type_leaves (u : unions) = function
  | T_user (n, []) | T_enum n -> [ n ]
  | t -> leaves u t

let subset a b = List.for_all (fun x -> List.mem x b) a
let minus a b = List.filter (fun x -> not (List.mem x b)) a

(* "AppError (OutputError, OverflowError)": a union shown with what it is declared with. *)
let show_full u t =
  match t with
  | T_union n when List.mem_assoc n builtin_unions || n = "Error" -> n
  | T_union n | T_oneof n ->
      sprintf "%s (%s)" n
        (String.concat ", " (List.map (fun (m : type_expr) -> m.tname) (Hashtbl.find u.decls n).members))
  | _ -> show_ty t

(* Names a list of built-in errors briefly: a union whose errors are all there is named
   instead of its errors, so "OutputError" stands for its sixteen members. *)
let name_errors u (err : ty) (names : string list) : string list =
  let candidates =
    (match err with T_union n -> [ n ] | _ -> []) @ List.map fst builtin_unions
  in
  List.fold_left
    (fun acc n ->
      let l = Hashtbl.find u.leaves_of n in
      if subset l acc && List.exists (fun x -> List.mem x l) acc then n :: minus acc l else acc)
    names candidates
  |> fun names -> List.sort_uniq compare names

let and_list = function
  | [] -> ""
  | [ x ] -> x
  | xs ->
      let rev = List.rev xs in
      String.concat ", " (List.rev (List.tl rev)) ^ " and " ^ List.hd rev

(* a can be used where b is expected. An error fits a wider error, and so does a Result
   carrying one. All errors share one representation, so widening costs nothing. *)
let rec subtype u a b =
  a = b
  ||
  match (a, b) with
  | _ when is_error a && is_error b -> subset (leaves u a) (leaves u b)
  | T_result (v1, e1), T_result (v2, e2) -> subtype u v1 v2 && subtype u e1 e2
  (* Lists never change, so a list of narrower values is a list of wider ones. *)
  | T_list a, T_list b -> subtype u a b
  (* A key is found by being equal, so keys must be of the same type. *)
  | T_map (k1, v1), T_map (k2, v2) | T_entry (k1, v1), T_entry (k2, v2) -> k1 = k2 && subtype u v1 v2
  | T_set a, T_set b -> a = b
  | T_maybe a, T_maybe b -> subtype u a b
  | _ -> false

(* Methods on values: receiver, name, named parameters, result. Each compiles to a C
   function named vex_<Receiver>_<name>. Comparing never fails, so it gives a Boolean. *)
let methods =
  [
    (T_integer, "plus", [ ("value", T_integer) ], T_result (T_integer, T_error "OverflowError"));
    (T_integer, "minus", [ ("value", T_integer) ], T_result (T_integer, T_error "OverflowError"));
    (T_integer, "multiplied_by", [ ("value", T_integer) ], T_result (T_integer, T_error "OverflowError"));
    (* Rounds toward zero: 7 / 2 is 3, -7 / 2 is -3. The smallest Integer divided by -1
       is one more than the largest, so dividing can also overflow. *)
    (T_integer, "divided_by", [ ("value", T_integer) ], T_result (T_integer, T_union "DivisionError"));
    (* What divided_by leaves, with the sign of the divided number: -7 / 2 leaves -1. *)
    (T_integer, "remainder", [ ("value", T_integer) ], T_result (T_integer, T_error "DivisionByZeroError"));
    (* A Float result that would be too large for a Float is an OverflowError. *)
    (T_float, "plus", [ ("value", T_float) ], T_result (T_float, T_error "OverflowError"));
    (T_float, "minus", [ ("value", T_float) ], T_result (T_float, T_error "OverflowError"));
    (T_float, "multiplied_by", [ ("value", T_float) ], T_result (T_float, T_error "OverflowError"));
    (T_float, "divided_by", [ ("value", T_float) ], T_result (T_float, T_union "DivisionError"));
    (T_integer, "equals", [ ("value", T_integer) ], T_boolean);
    (T_integer, "is_less_than", [ ("value", T_integer) ], T_boolean);
    (T_integer, "is_greater_than", [ ("value", T_integer) ], T_boolean);
    (T_integer, "is_between", [ ("minimum", T_integer); ("maximum", T_integer) ], T_boolean);
    (T_float, "equals", [ ("value", T_float) ], T_boolean);
    (T_float, "is_less_than", [ ("value", T_float) ], T_boolean);
    (T_float, "is_greater_than", [ ("value", T_float) ], T_boolean);
    (T_float, "is_between", [ ("minimum", T_float); ("maximum", T_float) ], T_boolean);
    (T_string, "equals", [ ("value", T_string) ], T_boolean);
    (* A String counts symbols, characters as people see them: "été🇫🇷" has a length of 4. *)
    (T_string, "length", [], T_integer);
    (T_string, "is_empty", [], T_boolean);
    (T_string, "contains", [ ("value", T_string) ], T_boolean);
    (T_string, "starts_with", [ ("value", T_string) ], T_boolean);
    (T_string, "ends_with", [ ("value", T_string) ], T_boolean);
    (* "a,b".split(separator = ",") is ["a", "b"]; an empty separator gives each symbol. *)
    (T_string, "split", [ ("separator", T_string) ], T_list T_string);
    (T_boolean, "equals", [ ("value", T_boolean) ], T_boolean);
    (* Conversions say in their type when they can fail. Text is read like a Vex literal:
       "-12" or "2.5", without spaces, exponents or a leading "+". *)
    (* Every built-in reads as a text with to_string(), and so goes inside "${...}". *)
    (T_integer, "to_string", [], T_string);
    (T_float, "to_string", [], T_string);
    (T_boolean, "to_string", [], T_string);
    (T_string, "to_string", [], T_string);
    (* Exact up to 2^53, the nearest Float above. *)
    (T_integer, "to_float", [], T_float);
    (T_string, "to_integer", [], T_result (T_integer, T_error "ConversionError"));
    (T_string, "to_float", [], T_result (T_float, T_error "ConversionError"));
    (* round goes half away from zero: 2.5 is 3, -2.5 is -3. *)
    (T_float, "round", [], T_result (T_integer, T_error "OverflowError"));
    (T_float, "floor", [], T_result (T_integer, T_error "OverflowError"));
    (T_float, "ceil", [], T_result (T_integer, T_error "OverflowError"));
    (T_boolean, "not", [], T_boolean);
    (T_boolean, "and", [ ("value", T_boolean) ], T_boolean);
    (T_boolean, "or", [ ("value", T_boolean) ], T_boolean);
    (* A Decimal is exact: 64-bit digits and a scale, from 0 to 18 digits after the dot.
       plus, minus and multiplied_by keep every digit, so 2.50 times 1.2 is 3.000; past 64
       bits or 18 digits after the dot, the result is an OverflowError. *)
    (T_decimal, "plus", [ ("value", T_decimal) ], T_result (T_decimal, T_error "OverflowError"));
    (T_decimal, "minus", [ ("value", T_decimal) ], T_result (T_decimal, T_error "OverflowError"));
    (T_decimal, "multiplied_by", [ ("value", T_decimal) ], T_result (T_decimal, T_error "OverflowError"));
    (* Dividing and rounding always say how many digits to keep, and how to round. *)
    ( T_decimal,
      "divided_by",
      [ ("value", T_decimal); ("scale", T_integer); ("rounding", T_enum "Rounding") ],
      T_result (T_decimal, T_union "DivisionError") );
    (T_decimal, "round", [ ("scale", T_integer); ("rounding", T_enum "Rounding") ], T_result (T_decimal, T_error "OverflowError"));
    (* Compared by value: 2.5 equals 2.50. *)
    (T_decimal, "equals", [ ("value", T_decimal) ], T_boolean);
    (T_decimal, "is_less_than", [ ("value", T_decimal) ], T_boolean);
    (T_decimal, "is_greater_than", [ ("value", T_decimal) ], T_boolean);
    (T_decimal, "is_between", [ ("minimum", T_decimal); ("maximum", T_decimal) ], T_boolean);
    (* Written with its scale: 2.50 reads "2.50". *)
    (T_decimal, "to_string", [], T_string);
    (T_decimal, "to_float", [], T_float);
    (T_integer, "to_decimal", [], T_decimal);
    (T_string, "to_decimal", [], T_result (T_decimal, T_error "ConversionError"));
    (* A Float is read as it is written, 0.1 and not its binary 0.1000000000000000055,
       then rounded to the scale. *)
    ( T_float,
      "to_decimal",
      [ ("scale", T_integer); ("rounding", T_enum "Rounding") ],
      T_result (T_decimal, T_error "OverflowError") );
    (* A Symbol is one character as people see it: 😇 and 🇫🇷 are one symbol each. *)
    (T_string, "to_symbols", [], T_list T_symbol);
    (T_symbol, "equals", [ ("value", T_symbol) ], T_boolean);
    (T_symbol, "to_string", [], T_string);
    (* Its Unicode code points: 🇫🇷 is [127467, 127479]. *)
    (T_symbol, "codes", [], T_list T_integer);
    (* Bytes are raw data, each byte from 0 to 255. A text gives its UTF-8 bytes. *)
    (T_string, "to_bytes", [], T_bytes);
    (T_bytes, "length", [], T_integer);
    (T_bytes, "is_empty", [], T_boolean);
    (T_bytes, "get", [ ("index", T_integer) ], T_maybe T_integer);
    (* The bytes of the value, after these ones. *)
    (T_bytes, "append", [ ("value", T_bytes) ], T_bytes);
    (T_bytes, "equals", [ ("value", T_bytes) ], T_boolean);
    (T_bytes, "to_integers", [], T_list T_integer);
    (* Two lowercase digits a byte: [104, 105] is "6869". *)
    (T_bytes, "to_hex", [], T_string);
    (* Read as UTF-8: a ConversionError when they are not, or when one byte is 0, which no
       text holds. Since it can fail, Bytes never go inside "${...}". *)
    (T_bytes, "to_string", [], T_result (T_string, T_error "ConversionError"));
    (* A path built while the program runs: an InvalidPathError when it is empty, or a part
       is empty. Whether a file or folder is there is seen only when it is used. *)
    (T_string, "to_path", [], T_result (T_path, T_error "InvalidPathError"));
    (* One more part, which holds no "/". *)
    (T_path, "join", [ ("part", T_string) ], T_result (T_path, T_error "InvalidPathError"));
    (T_path, "equals", [ ("value", T_path) ], T_boolean);
    (T_path, "to_string", [], T_string);
    (* Files: each function reads or changes the disk, so it is awaited. *)
    (T_file, "path", [], T_path);
    (T_file, "content", [], T_async (T_result (T_string, T_union "FileContentError")));
    (T_file, "bytes", [], T_async (T_result (T_bytes, T_union "FileReadError")));
    (* Writing: create makes a new file, overwrite replaces the text of one that exists,
       append adds to its end. None of them does what another does. *)
    (T_file, "create", [ ("content", T_string) ], T_async (T_result (T_nothing, T_union "FileCreateError")));
    (T_file, "overwrite", [ ("content", T_string) ], T_async (T_result (T_nothing, T_union "FileWriteError")));
    (T_file, "append", [ ("content", T_string) ], T_async (T_result (T_nothing, T_union "FileWriteError")));
    (* Whether a file is there now: a folder is not a file. *)
    (T_file, "exists", [], T_async T_boolean);
    (* Never onto a file that exists: a FileAlreadyExistsError instead. *)
    (T_file, "copy", [ ("to", T_file) ], T_async (T_result (T_nothing, T_union "FileCopyError")));
    (T_file, "move", [ ("to", T_file) ], T_async (T_result (T_nothing, T_union "FileMoveError")));
    (T_file, "size", [], T_async (T_result (T_file_size, T_union "FileReadError")));
    (T_file, "delete", [], T_async (T_result (T_nothing, T_union "FileDeleteError")));
    (T_directory, "path", [], T_path);
    (* The files it holds, not its folders, sorted by path; with recursive, those of the
       folders inside it too. *)
    (T_directory, "files", [ ("recursive", T_boolean) ], T_async (T_result (T_list T_file, T_union "DirectoryReadError")));
    (T_directory, "exists", [], T_async T_boolean);
    (* With parents, the missing folders that hold it are made first. *)
    (T_directory, "create", [ ("parents", T_boolean) ], T_async (T_result (T_nothing, T_union "DirectoryCreateError")));
    (* Only an empty folder. *)
    (T_directory, "delete", [], T_async (T_result (T_nothing, T_union "DirectoryDeleteError")));
    (* The exact number of bytes, and the size as people read it, by powers of 1000:
       "1.5 KB". *)
    (T_file_size, "byte_count", [], T_integer);
    (T_file_size, "to_text", [], T_string);
    (* Durations are compared by their lengths, whatever their units. *)
    (T_duration, "to_milliseconds", [], T_integer);
    (T_duration, "equals", [ ("value", T_duration) ], T_boolean);
    (T_duration, "is_less_than", [ ("value", T_duration) ], T_boolean);
    (T_duration, "is_greater_than", [ ("value", T_duration) ], T_boolean);
    (* Line by line, in constant memory: a reader holds only where the next line starts, so
       it never changes. Only "\n" ends a line; a "\r" stays in its text. *)
    (T_file, "lines", [], T_line_reader);
    (T_line_reader, "next", [], T_async (T_result (T_maybe T_line, T_union "FileContentError")));
    (T_line, "text", [], T_string);
    (T_line, "next", [], T_line_reader);
    (* Adds lines at the end of a file that exists, which stays open until the writer's last use. *)
    (T_file, "writer", [], T_async (T_result (T_file_writer, T_union "FileOpenError")));
    (T_file_writer, "append_line", [ ("line", T_string) ], T_async (T_result (T_nothing, T_union "FileWriteError")));
    (* The console's input, from Input.lines(): a reader reads its line once, at its first
       next(), and keeps it, so each next() on the same reader gives the same line. *)
    (T_input_reader, "next", [], T_async (T_result (T_maybe T_input_line, T_union "InputError")));
    (T_input_line, "text", [], T_string);
    (T_input_line, "next", [], T_input_reader);
    (* HTTP: a server runs until it is stopped, giving each request to its handler, which
       answers it; it fails only when it cannot start. *)
    ( T_http_server,
      "serve",
      [ ("until", T_stop); ("handler", T_func (true, [ ("request", T_http_request) ], T_http_response)) ],
      T_async (T_result (T_nothing, T_union "ServeError")) );
    (T_http_request, "method", [], T_enum "HttpMethod");
    (* Read from the request, decoded: "/caf%C3%A9" is "/café". *)
    (T_http_request, "path", [], T_string);
    (T_http_request, "query", [], T_map (T_string, T_string));
    (* Names in lowercase; a header given twice has its values joined with ", ". *)
    (T_http_request, "headers", [], T_map (T_string, T_string));
    (T_http_request, "body", [], T_bytes);
    (T_http_request, "text", [], T_result (T_string, T_error "NotUtf8TextError"));
    (T_http_request, "with_header", [ ("name", T_enum "HttpHeader"); ("value", T_string) ], T_result (T_http_request, T_error "InvalidHeaderError"));
    (* Sent to the server of its URL, a plain HTTP one, waiting at most for the limit. *)
    (T_http_request, "send", [ ("within", T_duration) ], T_async (T_result (T_http_response, T_union "HttpError")));
    (T_http_response, "status", [], T_enum "HttpStatus");
    (T_http_response, "headers", [], T_map (T_string, T_string));
    (T_http_response, "body", [], T_bytes);
    (T_http_response, "text", [], T_result (T_string, T_error "NotUtf8TextError"));
    (T_http_response, "with_header", [ ("name", T_enum "HttpHeader"); ("value", T_string) ], T_result (T_http_response, T_error "InvalidHeaderError"));
    (T_enum "HttpStatus", "code", [], T_integer);
    (* Each server serving until this Stop stops accepting, ends the requests it is
       answering, then gives Result.Ok. *)
    (T_stop, "now", [], T_async T_nothing);
    (* A WebSocket, shared by the tasks that read from it and write to it: a message, or why
       none came; a send that did not leave in time cuts the connection. close says why to
       the other side, once: the first close wins. *)
    (T_web_socket, "receive", [ ("within", T_duration) ], T_async (T_result (T_oneof "WebSocketMessage", T_union "WebSocketError")));
    (T_web_socket, "send", [ ("text", T_string); ("within", T_duration) ], T_async (T_result (T_nothing, T_union "WebSocketError")));
    (T_web_socket, "send_bytes", [ ("bytes", T_bytes); ("within", T_duration) ], T_async (T_result (T_nothing, T_union "WebSocketError")));
    (T_web_socket, "close", [ ("code", T_integer); ("reason", T_string) ], T_async T_nothing);
    (* A room, shared by the handlers of its sockets. join lasts as long as the socket is in
       it: until on_message says how to close it, or the error saying why it closed.
       broadcast waits for nobody: a socket with too many messages waiting is cut, and its
       own join says so. *)
    ( T_web_socket_room,
      "join",
      [ ("socket", T_web_socket); ("on_message", room_on_message) ],
      T_async (T_result (T_user ("WebSocketClose", []), T_union "WebSocketError")) );
    (T_web_socket_room, "broadcast", [ ("text", T_string); ("except", T_list T_web_socket) ], T_async T_nothing);
  ]

(* How Decimal.divided_by and round round, from the most common for money. *)
let rounding_variants = [ "HalfEven"; "HalfUp"; "Up"; "Down"; "Ceiling"; "Floor" ]

(* The methods of HTTP requests the server reads: another one is answered 501. *)
let http_methods = [ ("Get", "GET"); ("Head", "HEAD"); ("Post", "POST"); ("Put", "PUT"); ("Patch", "PATCH"); ("Delete", "DELETE"); ("Options", "OPTIONS") ]

(* The headers of HttpHeader, given to with_header, with the names written. Those the server
   and the client write themselves, like content-length, are not there. *)
let http_headers =
  [
    ("Accept", "accept"); ("AcceptLanguage", "accept-language"); ("AccessControlAllowCredentials", "access-control-allow-credentials"); ("AccessControlAllowHeaders", "access-control-allow-headers");
    ("AccessControlAllowMethods", "access-control-allow-methods"); ("AccessControlAllowOrigin", "access-control-allow-origin"); ("AccessControlExposeHeaders", "access-control-expose-headers"); ("AccessControlMaxAge", "access-control-max-age");
    ("Allow", "allow"); ("Authorization", "authorization"); ("CacheControl", "cache-control"); ("ContentDisposition", "content-disposition");
    ("ContentEncoding", "content-encoding"); ("ContentLanguage", "content-language"); ("ContentSecurityPolicy", "content-security-policy"); ("ContentType", "content-type");
    ("Cookie", "cookie"); ("ETag", "etag"); ("Expires", "expires"); ("IfMatch", "if-match");
    ("IfModifiedSince", "if-modified-since"); ("IfNoneMatch", "if-none-match"); ("LastModified", "last-modified"); ("Link", "link");
    ("Location", "location"); ("Origin", "origin"); ("Referer", "referer"); ("ReferrerPolicy", "referrer-policy");
    ("RetryAfter", "retry-after"); ("SetCookie", "set-cookie"); ("StrictTransportSecurity", "strict-transport-security"); ("UserAgent", "user-agent");
    ("Vary", "vary"); ("WwwAuthenticate", "www-authenticate"); ("XContentTypeOptions", "x-content-type-options"); ("XFrameOptions", "x-frame-options");
  ]

(* The status codes of HttpStatus, with the text written after the code. *)
let http_statuses =
  [
    ("Ok", 200, "OK"); ("Created", 201, "Created"); ("Accepted", 202, "Accepted"); ("NoContent", 204, "No Content");
    ("MovedPermanently", 301, "Moved Permanently"); ("Found", 302, "Found"); ("SeeOther", 303, "See Other");
    ("NotModified", 304, "Not Modified"); ("TemporaryRedirect", 307, "Temporary Redirect"); ("PermanentRedirect", 308, "Permanent Redirect");
    ("BadRequest", 400, "Bad Request"); ("Unauthorized", 401, "Unauthorized"); ("Forbidden", 403, "Forbidden");
    ("NotFound", 404, "Not Found"); ("MethodNotAllowed", 405, "Method Not Allowed"); ("NotAcceptable", 406, "Not Acceptable");
    ("RequestTimeout", 408, "Request Timeout"); ("Conflict", 409, "Conflict"); ("Gone", 410, "Gone");
    ("LengthRequired", 411, "Length Required"); ("ContentTooLarge", 413, "Content Too Large"); ("UriTooLong", 414, "URI Too Long");
    ("UnsupportedMediaType", 415, "Unsupported Media Type"); ("UnprocessableContent", 422, "Unprocessable Content");
    ("UpgradeRequired", 426, "Upgrade Required"); ("TooManyRequests", 429, "Too Many Requests"); ("RequestHeaderFieldsTooLarge", 431, "Request Header Fields Too Large");
    ("InternalServerError", 500, "Internal Server Error"); ("NotImplemented", 501, "Not Implemented"); ("BadGateway", 502, "Bad Gateway");
    ("ServiceUnavailable", 503, "Service Unavailable"); ("GatewayTimeout", 504, "Gateway Timeout");
    ("HttpVersionNotSupported", 505, "HTTP Version Not Supported");
  ]

(* A Decimal keeps at most 18 digits after the dot. *)
let max_scale = 18

(* "-2.50" -> digits -250, scale 2: a number written like a Vex literal, or a reason. *)
let decimal_of_text (s : string) : (int64 * int, string) result =
  let n = String.length s in
  let digits i = let j = ref i in while !j < n && s.[!j] >= '0' && s.[!j] <= '9' do incr j done; !j in
  let i = if n > 0 && s.[0] = '-' then 1 else 0 in
  let j = digits i in
  let whole = j > i in
  let k = if whole && j < n && s.[j] = '.' then digits (j + 1) else j in
  if not (whole && k = n && (k = j || k > j + 1)) then Error "not a number"
  else
    let scale = if k = j then 0 else k - j - 1 in
    if scale > max_scale then
      Error (sprintf "A Decimal keeps at most %d digits after the dot, but this one has %d." max_scale scale)
    else
      let text = String.sub s 0 j ^ if k = j then "" else String.sub s (j + 1) scale in
      match Int64.of_string_opt text with
      | Some d -> Ok (d, scale)
      | None ->
          Error
            "This number has too many digits for a Decimal: without the dot, its digits must fit in 64 bits,\n\
             from -9223372036854775808 to 9223372036854775807."

(* ---------- Symbols ----------

   A symbol is one character as people see it: "é", "😇" or "🇫🇷", even when it is made of
   several Unicode code points. Texts are cut into symbols by Unicode's extended grapheme
   clusters (UAX #29). The C runtime's vex_symbol_end follows the same steps. *)

(* Unicode 16.0.0, from tools/symbol_table.py: 1481 ranges of "start length value". *)
let symbol_table =
  "0 9 3 a 0 2 b 1 3 d 0 1 e 11 3 7f 20 3 a9 0 10 ad 0 3 ae 0 10 300 6f 64 483 6 64 591 2c 64 \
   5bf 0 64 5c1 1 64 5c4 1 64 5c7 0 64 600 5 7 610 a 64 61c 0 3 64b 14 64 670 0 64 6d6 6 64 6dd 0 7 \
   6df 5 64 6e7 1 64 6ea 3 64 70f 0 7 711 0 64 730 1a 64 7a6 a 64 7eb 8 64 7fd 0 64 816 3 64 \
   81b 8 64 825 2 64 829 4 64 859 2 64 890 1 7 897 8 64 8ca 17 64 8e2 0 7 8e3 1f 64 903 0 8 \
   915 24 40 93a 0 64 93b 0 8 93c 0 64 93e 2 8 941 7 64 949 3 8 94d 0 24 94e 1 8 951 6 64 958 7 40 \
   962 1 64 978 7 40 981 0 64 982 1 8 995 13 40 9aa 6 40 9b2 0 40 9b6 3 40 9bc 0 64 9be 0 64 9bf 1 8 \
   9c1 3 64 9c7 1 8 9cb 1 8 9cd 0 24 9d7 0 64 9dc 1 40 9df 0 40 9e2 1 64 9f0 1 40 9fe 0 64 a01 1 64 \
   a03 0 8 a3c 0 64 a3e 2 8 a41 1 64 a47 1 64 a4b 2 64 a51 0 64 a70 1 64 a75 0 64 a81 1 64 a83 0 8 \
   a95 13 40 aaa 6 40 ab2 1 40 ab5 4 40 abc 0 64 abe 2 8 ac1 4 64 ac7 1 64 ac9 0 8 acb 1 8 acd 0 24 \
   ae2 1 64 af9 0 40 afa 5 64 b01 0 64 b02 1 8 b15 13 40 b2a 6 40 b32 1 40 b35 4 40 b3c 0 64 \
   b3e 1 64 b40 0 8 b41 3 64 b47 1 8 b4b 1 8 b4d 0 24 b55 2 64 b5c 1 40 b5f 0 40 b62 1 64 b71 0 40 \
   b82 0 64 bbe 0 64 bbf 0 8 bc0 0 64 bc1 1 8 bc6 2 8 bca 2 8 bcd 0 64 bd7 0 64 c00 0 64 c01 2 8 \
   c04 0 64 c15 13 40 c2a f 40 c3c 0 64 c3e 2 64 c41 3 8 c46 2 64 c4a 2 64 c4d 0 24 c55 1 64 \
   c58 2 40 c62 1 64 c81 0 64 c82 1 8 cbc 0 64 cbe 0 8 cbf 1 64 cc1 0 8 cc2 0 64 cc3 1 8 cc6 2 64 \
   cca 3 64 cd5 1 64 ce2 1 64 cf3 0 8 d00 1 64 d02 1 8 d15 25 40 d3b 1 64 d3e 0 64 d3f 1 8 d41 3 64 \
   d46 2 8 d4a 2 8 d4d 0 24 d4e 0 7 d57 0 64 d62 1 64 d81 0 64 d82 1 8 dca 0 64 dcf 0 64 dd0 1 8 \
   dd2 2 64 dd6 0 64 dd8 6 8 ddf 0 64 df2 1 8 e31 0 64 e33 0 8 e34 6 64 e47 7 64 eb1 0 64 eb3 0 8 \
   eb4 8 64 ec8 6 64 f18 1 64 f35 0 64 f37 0 64 f39 0 64 f3e 1 8 f71 d 64 f7f 0 8 f80 4 64 f86 1 64 \
   f8d a 64 f99 23 64 fc6 0 64 102d 3 64 1031 0 8 1032 5 64 1039 1 64 103b 1 8 103d 1 64 1056 1 8 \
   1058 1 64 105e 2 64 1071 3 64 1082 0 64 1084 0 8 1085 1 64 108d 0 64 109d 0 64 1100 5f 9 \
   1160 47 a 11a8 57 b 135d 2 64 1712 3 64 1732 2 64 1752 1 64 1772 1 64 17b4 1 64 17b6 0 8 \
   17b7 6 64 17be 7 8 17c6 0 64 17c7 1 8 17c9 a 64 17dd 0 64 180b 2 64 180e 0 3 180f 0 64 1885 1 64 \
   18a9 0 64 1920 2 64 1923 3 8 1927 1 64 1929 2 8 1930 1 8 1932 0 64 1933 5 8 1939 2 64 1a17 1 64 \
   1a19 1 8 1a1b 0 64 1a55 0 8 1a56 0 64 1a57 0 8 1a58 6 64 1a60 0 64 1a62 0 64 1a65 7 64 1a6d 5 8 \
   1a73 9 64 1a7f 0 64 1ab0 1e 64 1b00 3 64 1b04 0 8 1b34 9 64 1b3e 3 8 1b42 2 64 1b6b 8 64 \
   1b80 1 64 1b82 0 8 1ba1 0 8 1ba2 3 64 1ba6 1 8 1ba8 5 64 1be6 0 64 1be7 0 8 1be8 1 64 1bea 2 8 \
   1bed 0 64 1bee 0 8 1bef 4 64 1c24 7 8 1c2c 7 64 1c34 1 8 1c36 1 64 1cd0 2 64 1cd4 c 64 1ce1 0 8 \
   1ce2 6 64 1ced 0 64 1cf4 0 64 1cf7 0 8 1cf8 1 64 1dc0 3f 64 200b 0 3 200c 0 4 200d 0 65 200e 1 3 \
   2028 6 3 203c 0 10 2049 0 10 2060 f 3 20d0 20 64 2122 0 10 2139 0 10 2194 5 10 21a9 1 10 \
   231a 1 10 2328 0 10 2388 0 10 23cf 0 10 23e9 a 10 23f8 2 10 24c2 0 10 25aa 1 10 25b6 0 10 \
   25c0 0 10 25fb 3 10 2600 5 10 2607 b 10 2614 71 10 2690 75 10 2708 a 10 2714 0 10 2716 0 10 \
   271d 0 10 2721 0 10 2728 0 10 2733 1 10 2744 0 10 2747 0 10 274c 0 10 274e 0 10 2753 2 10 \
   2757 0 10 2763 4 10 2795 2 10 27a1 0 10 27b0 0 10 27bf 0 10 2934 1 10 2b05 2 10 2b1b 1 10 \
   2b50 0 10 2b55 0 10 2cef 2 64 2d7f 0 64 2de0 1f 64 302a 5 64 3030 0 10 303d 0 10 3099 1 64 \
   3297 0 10 3299 0 10 a66f 3 64 a674 9 64 a69e 1 64 a6f0 1 64 a802 0 64 a806 0 64 a80b 0 64 \
   a823 1 8 a825 1 64 a827 0 8 a82c 0 64 a880 1 8 a8b4 f 8 a8c4 1 64 a8e0 11 64 a8ff 0 64 a926 7 64 \
   a947 a 64 a952 0 8 a953 0 64 a960 1c 9 a980 2 64 a983 0 8 a9b3 0 64 a9b4 1 8 a9b6 3 64 a9ba 1 8 \
   a9bc 1 64 a9be 1 8 a9c0 0 64 a9e5 0 64 aa29 5 64 aa2f 1 8 aa31 1 64 aa33 1 8 aa35 1 64 aa43 0 64 \
   aa4c 0 64 aa4d 0 8 aa7c 0 64 aab0 0 64 aab2 2 64 aab7 1 64 aabe 1 64 aac1 0 64 aaeb 0 8 aaec 1 64 \
   aaee 1 8 aaf5 0 8 aaf6 0 64 abe3 1 8 abe5 0 64 abe6 1 8 abe8 0 64 abe9 1 8 abec 0 8 abed 0 64 \
   ac00 0 c ac01 1a d ac1c 0 c ac1d 1a d ac38 0 c ac39 1a d ac54 0 c ac55 1a d ac70 0 c ac71 1a d \
   ac8c 0 c ac8d 1a d aca8 0 c aca9 1a d acc4 0 c acc5 1a d ace0 0 c ace1 1a d acfc 0 c acfd 1a d \
   ad18 0 c ad19 1a d ad34 0 c ad35 1a d ad50 0 c ad51 1a d ad6c 0 c ad6d 1a d ad88 0 c ad89 1a d \
   ada4 0 c ada5 1a d adc0 0 c adc1 1a d addc 0 c addd 1a d adf8 0 c adf9 1a d ae14 0 c ae15 1a d \
   ae30 0 c ae31 1a d ae4c 0 c ae4d 1a d ae68 0 c ae69 1a d ae84 0 c ae85 1a d aea0 0 c aea1 1a d \
   aebc 0 c aebd 1a d aed8 0 c aed9 1a d aef4 0 c aef5 1a d af10 0 c af11 1a d af2c 0 c af2d 1a d \
   af48 0 c af49 1a d af64 0 c af65 1a d af80 0 c af81 1a d af9c 0 c af9d 1a d afb8 0 c afb9 1a d \
   afd4 0 c afd5 1a d aff0 0 c aff1 1a d b00c 0 c b00d 1a d b028 0 c b029 1a d b044 0 c b045 1a d \
   b060 0 c b061 1a d b07c 0 c b07d 1a d b098 0 c b099 1a d b0b4 0 c b0b5 1a d b0d0 0 c b0d1 1a d \
   b0ec 0 c b0ed 1a d b108 0 c b109 1a d b124 0 c b125 1a d b140 0 c b141 1a d b15c 0 c b15d 1a d \
   b178 0 c b179 1a d b194 0 c b195 1a d b1b0 0 c b1b1 1a d b1cc 0 c b1cd 1a d b1e8 0 c b1e9 1a d \
   b204 0 c b205 1a d b220 0 c b221 1a d b23c 0 c b23d 1a d b258 0 c b259 1a d b274 0 c b275 1a d \
   b290 0 c b291 1a d b2ac 0 c b2ad 1a d b2c8 0 c b2c9 1a d b2e4 0 c b2e5 1a d b300 0 c b301 1a d \
   b31c 0 c b31d 1a d b338 0 c b339 1a d b354 0 c b355 1a d b370 0 c b371 1a d b38c 0 c b38d 1a d \
   b3a8 0 c b3a9 1a d b3c4 0 c b3c5 1a d b3e0 0 c b3e1 1a d b3fc 0 c b3fd 1a d b418 0 c b419 1a d \
   b434 0 c b435 1a d b450 0 c b451 1a d b46c 0 c b46d 1a d b488 0 c b489 1a d b4a4 0 c b4a5 1a d \
   b4c0 0 c b4c1 1a d b4dc 0 c b4dd 1a d b4f8 0 c b4f9 1a d b514 0 c b515 1a d b530 0 c b531 1a d \
   b54c 0 c b54d 1a d b568 0 c b569 1a d b584 0 c b585 1a d b5a0 0 c b5a1 1a d b5bc 0 c b5bd 1a d \
   b5d8 0 c b5d9 1a d b5f4 0 c b5f5 1a d b610 0 c b611 1a d b62c 0 c b62d 1a d b648 0 c b649 1a d \
   b664 0 c b665 1a d b680 0 c b681 1a d b69c 0 c b69d 1a d b6b8 0 c b6b9 1a d b6d4 0 c b6d5 1a d \
   b6f0 0 c b6f1 1a d b70c 0 c b70d 1a d b728 0 c b729 1a d b744 0 c b745 1a d b760 0 c b761 1a d \
   b77c 0 c b77d 1a d b798 0 c b799 1a d b7b4 0 c b7b5 1a d b7d0 0 c b7d1 1a d b7ec 0 c b7ed 1a d \
   b808 0 c b809 1a d b824 0 c b825 1a d b840 0 c b841 1a d b85c 0 c b85d 1a d b878 0 c b879 1a d \
   b894 0 c b895 1a d b8b0 0 c b8b1 1a d b8cc 0 c b8cd 1a d b8e8 0 c b8e9 1a d b904 0 c b905 1a d \
   b920 0 c b921 1a d b93c 0 c b93d 1a d b958 0 c b959 1a d b974 0 c b975 1a d b990 0 c b991 1a d \
   b9ac 0 c b9ad 1a d b9c8 0 c b9c9 1a d b9e4 0 c b9e5 1a d ba00 0 c ba01 1a d ba1c 0 c ba1d 1a d \
   ba38 0 c ba39 1a d ba54 0 c ba55 1a d ba70 0 c ba71 1a d ba8c 0 c ba8d 1a d baa8 0 c baa9 1a d \
   bac4 0 c bac5 1a d bae0 0 c bae1 1a d bafc 0 c bafd 1a d bb18 0 c bb19 1a d bb34 0 c bb35 1a d \
   bb50 0 c bb51 1a d bb6c 0 c bb6d 1a d bb88 0 c bb89 1a d bba4 0 c bba5 1a d bbc0 0 c bbc1 1a d \
   bbdc 0 c bbdd 1a d bbf8 0 c bbf9 1a d bc14 0 c bc15 1a d bc30 0 c bc31 1a d bc4c 0 c bc4d 1a d \
   bc68 0 c bc69 1a d bc84 0 c bc85 1a d bca0 0 c bca1 1a d bcbc 0 c bcbd 1a d bcd8 0 c bcd9 1a d \
   bcf4 0 c bcf5 1a d bd10 0 c bd11 1a d bd2c 0 c bd2d 1a d bd48 0 c bd49 1a d bd64 0 c bd65 1a d \
   bd80 0 c bd81 1a d bd9c 0 c bd9d 1a d bdb8 0 c bdb9 1a d bdd4 0 c bdd5 1a d bdf0 0 c bdf1 1a d \
   be0c 0 c be0d 1a d be28 0 c be29 1a d be44 0 c be45 1a d be60 0 c be61 1a d be7c 0 c be7d 1a d \
   be98 0 c be99 1a d beb4 0 c beb5 1a d bed0 0 c bed1 1a d beec 0 c beed 1a d bf08 0 c bf09 1a d \
   bf24 0 c bf25 1a d bf40 0 c bf41 1a d bf5c 0 c bf5d 1a d bf78 0 c bf79 1a d bf94 0 c bf95 1a d \
   bfb0 0 c bfb1 1a d bfcc 0 c bfcd 1a d bfe8 0 c bfe9 1a d c004 0 c c005 1a d c020 0 c c021 1a d \
   c03c 0 c c03d 1a d c058 0 c c059 1a d c074 0 c c075 1a d c090 0 c c091 1a d c0ac 0 c c0ad 1a d \
   c0c8 0 c c0c9 1a d c0e4 0 c c0e5 1a d c100 0 c c101 1a d c11c 0 c c11d 1a d c138 0 c c139 1a d \
   c154 0 c c155 1a d c170 0 c c171 1a d c18c 0 c c18d 1a d c1a8 0 c c1a9 1a d c1c4 0 c c1c5 1a d \
   c1e0 0 c c1e1 1a d c1fc 0 c c1fd 1a d c218 0 c c219 1a d c234 0 c c235 1a d c250 0 c c251 1a d \
   c26c 0 c c26d 1a d c288 0 c c289 1a d c2a4 0 c c2a5 1a d c2c0 0 c c2c1 1a d c2dc 0 c c2dd 1a d \
   c2f8 0 c c2f9 1a d c314 0 c c315 1a d c330 0 c c331 1a d c34c 0 c c34d 1a d c368 0 c c369 1a d \
   c384 0 c c385 1a d c3a0 0 c c3a1 1a d c3bc 0 c c3bd 1a d c3d8 0 c c3d9 1a d c3f4 0 c c3f5 1a d \
   c410 0 c c411 1a d c42c 0 c c42d 1a d c448 0 c c449 1a d c464 0 c c465 1a d c480 0 c c481 1a d \
   c49c 0 c c49d 1a d c4b8 0 c c4b9 1a d c4d4 0 c c4d5 1a d c4f0 0 c c4f1 1a d c50c 0 c c50d 1a d \
   c528 0 c c529 1a d c544 0 c c545 1a d c560 0 c c561 1a d c57c 0 c c57d 1a d c598 0 c c599 1a d \
   c5b4 0 c c5b5 1a d c5d0 0 c c5d1 1a d c5ec 0 c c5ed 1a d c608 0 c c609 1a d c624 0 c c625 1a d \
   c640 0 c c641 1a d c65c 0 c c65d 1a d c678 0 c c679 1a d c694 0 c c695 1a d c6b0 0 c c6b1 1a d \
   c6cc 0 c c6cd 1a d c6e8 0 c c6e9 1a d c704 0 c c705 1a d c720 0 c c721 1a d c73c 0 c c73d 1a d \
   c758 0 c c759 1a d c774 0 c c775 1a d c790 0 c c791 1a d c7ac 0 c c7ad 1a d c7c8 0 c c7c9 1a d \
   c7e4 0 c c7e5 1a d c800 0 c c801 1a d c81c 0 c c81d 1a d c838 0 c c839 1a d c854 0 c c855 1a d \
   c870 0 c c871 1a d c88c 0 c c88d 1a d c8a8 0 c c8a9 1a d c8c4 0 c c8c5 1a d c8e0 0 c c8e1 1a d \
   c8fc 0 c c8fd 1a d c918 0 c c919 1a d c934 0 c c935 1a d c950 0 c c951 1a d c96c 0 c c96d 1a d \
   c988 0 c c989 1a d c9a4 0 c c9a5 1a d c9c0 0 c c9c1 1a d c9dc 0 c c9dd 1a d c9f8 0 c c9f9 1a d \
   ca14 0 c ca15 1a d ca30 0 c ca31 1a d ca4c 0 c ca4d 1a d ca68 0 c ca69 1a d ca84 0 c ca85 1a d \
   caa0 0 c caa1 1a d cabc 0 c cabd 1a d cad8 0 c cad9 1a d caf4 0 c caf5 1a d cb10 0 c cb11 1a d \
   cb2c 0 c cb2d 1a d cb48 0 c cb49 1a d cb64 0 c cb65 1a d cb80 0 c cb81 1a d cb9c 0 c cb9d 1a d \
   cbb8 0 c cbb9 1a d cbd4 0 c cbd5 1a d cbf0 0 c cbf1 1a d cc0c 0 c cc0d 1a d cc28 0 c cc29 1a d \
   cc44 0 c cc45 1a d cc60 0 c cc61 1a d cc7c 0 c cc7d 1a d cc98 0 c cc99 1a d ccb4 0 c ccb5 1a d \
   ccd0 0 c ccd1 1a d ccec 0 c cced 1a d cd08 0 c cd09 1a d cd24 0 c cd25 1a d cd40 0 c cd41 1a d \
   cd5c 0 c cd5d 1a d cd78 0 c cd79 1a d cd94 0 c cd95 1a d cdb0 0 c cdb1 1a d cdcc 0 c cdcd 1a d \
   cde8 0 c cde9 1a d ce04 0 c ce05 1a d ce20 0 c ce21 1a d ce3c 0 c ce3d 1a d ce58 0 c ce59 1a d \
   ce74 0 c ce75 1a d ce90 0 c ce91 1a d ceac 0 c cead 1a d cec8 0 c cec9 1a d cee4 0 c cee5 1a d \
   cf00 0 c cf01 1a d cf1c 0 c cf1d 1a d cf38 0 c cf39 1a d cf54 0 c cf55 1a d cf70 0 c cf71 1a d \
   cf8c 0 c cf8d 1a d cfa8 0 c cfa9 1a d cfc4 0 c cfc5 1a d cfe0 0 c cfe1 1a d cffc 0 c cffd 1a d \
   d018 0 c d019 1a d d034 0 c d035 1a d d050 0 c d051 1a d d06c 0 c d06d 1a d d088 0 c d089 1a d \
   d0a4 0 c d0a5 1a d d0c0 0 c d0c1 1a d d0dc 0 c d0dd 1a d d0f8 0 c d0f9 1a d d114 0 c d115 1a d \
   d130 0 c d131 1a d d14c 0 c d14d 1a d d168 0 c d169 1a d d184 0 c d185 1a d d1a0 0 c d1a1 1a d \
   d1bc 0 c d1bd 1a d d1d8 0 c d1d9 1a d d1f4 0 c d1f5 1a d d210 0 c d211 1a d d22c 0 c d22d 1a d \
   d248 0 c d249 1a d d264 0 c d265 1a d d280 0 c d281 1a d d29c 0 c d29d 1a d d2b8 0 c d2b9 1a d \
   d2d4 0 c d2d5 1a d d2f0 0 c d2f1 1a d d30c 0 c d30d 1a d d328 0 c d329 1a d d344 0 c d345 1a d \
   d360 0 c d361 1a d d37c 0 c d37d 1a d d398 0 c d399 1a d d3b4 0 c d3b5 1a d d3d0 0 c d3d1 1a d \
   d3ec 0 c d3ed 1a d d408 0 c d409 1a d d424 0 c d425 1a d d440 0 c d441 1a d d45c 0 c d45d 1a d \
   d478 0 c d479 1a d d494 0 c d495 1a d d4b0 0 c d4b1 1a d d4cc 0 c d4cd 1a d d4e8 0 c d4e9 1a d \
   d504 0 c d505 1a d d520 0 c d521 1a d d53c 0 c d53d 1a d d558 0 c d559 1a d d574 0 c d575 1a d \
   d590 0 c d591 1a d d5ac 0 c d5ad 1a d d5c8 0 c d5c9 1a d d5e4 0 c d5e5 1a d d600 0 c d601 1a d \
   d61c 0 c d61d 1a d d638 0 c d639 1a d d654 0 c d655 1a d d670 0 c d671 1a d d68c 0 c d68d 1a d \
   d6a8 0 c d6a9 1a d d6c4 0 c d6c5 1a d d6e0 0 c d6e1 1a d d6fc 0 c d6fd 1a d d718 0 c d719 1a d \
   d734 0 c d735 1a d d750 0 c d751 1a d d76c 0 c d76d 1a d d788 0 c d789 1a d d7b0 16 a d7cb 30 b \
   fb1e 0 64 fe00 f 64 fe20 f 64 feff 0 3 ff9e 1 64 fff0 b 3 101fd 0 64 102e0 0 64 10376 4 64 \
   10a01 2 64 10a05 1 64 10a0c 3 64 10a38 2 64 10a3f 0 64 10ae5 1 64 10d24 3 64 10d69 4 64 \
   10eab 1 64 10efc 3 64 10f46 a 64 10f82 3 64 11000 0 8 11001 0 64 11002 0 8 11038 e 64 11070 0 64 \
   11073 1 64 1107f 2 64 11082 0 8 110b0 2 8 110b3 3 64 110b7 1 8 110b9 1 64 110bd 0 7 110c2 0 64 \
   110cd 0 7 11100 2 64 11127 4 64 1112c 0 8 1112d 7 64 11145 1 8 11173 0 64 11180 1 64 11182 0 8 \
   111b3 2 8 111b6 8 64 111bf 0 8 111c0 0 64 111c2 1 7 111c9 3 64 111ce 0 8 111cf 0 64 1122c 2 8 \
   1122f 2 64 11232 1 8 11234 3 64 1123e 0 64 11241 0 64 112df 0 64 112e0 2 8 112e3 7 64 11300 1 64 \
   11302 1 8 1133b 1 64 1133e 0 64 1133f 0 8 11340 0 64 11341 3 8 11347 1 8 1134b 1 8 1134d 0 64 \
   11357 0 64 11362 1 8 11366 6 64 11370 4 64 113b8 0 64 113b9 1 8 113bb 5 64 113c2 0 64 113c5 0 64 \
   113c7 2 64 113ca 0 8 113cc 1 8 113ce 2 64 113d1 0 7 113d2 0 64 113e1 1 64 11435 2 8 11438 7 64 \
   11440 1 8 11442 2 64 11445 0 8 11446 0 64 1145e 0 64 114b0 0 64 114b1 1 8 114b3 5 64 114b9 0 8 \
   114ba 0 64 114bb 1 8 114bd 0 64 114be 0 8 114bf 1 64 114c1 0 8 114c2 1 64 115af 0 64 115b0 1 8 \
   115b2 3 64 115b8 3 8 115bc 1 64 115be 0 8 115bf 1 64 115dc 1 64 11630 2 8 11633 7 64 1163b 1 8 \
   1163d 0 64 1163e 0 8 1163f 1 64 116ab 0 64 116ac 0 8 116ad 0 64 116ae 1 8 116b0 7 64 1171d 0 64 \
   1171e 0 8 1171f 0 64 11722 3 64 11726 0 8 11727 4 64 1182c 2 8 1182f 8 64 11838 0 8 11839 1 64 \
   11930 0 64 11931 4 8 11937 1 8 1193b 3 64 1193f 0 7 11940 0 8 11941 0 7 11942 0 8 11943 0 64 \
   119d1 2 8 119d4 3 64 119da 1 64 119dc 3 8 119e0 0 64 119e4 0 8 11a01 9 64 11a33 5 64 11a39 0 8 \
   11a3a 0 7 11a3b 3 64 11a47 0 64 11a51 5 64 11a57 1 8 11a59 2 64 11a84 5 7 11a8a c 64 11a97 0 8 \
   11a98 1 64 11c2f 0 8 11c30 6 64 11c38 5 64 11c3e 0 8 11c3f 0 64 11c92 15 64 11ca9 0 8 11caa 6 64 \
   11cb1 0 8 11cb2 1 64 11cb4 0 8 11cb5 1 64 11d31 5 64 11d3a 0 64 11d3c 1 64 11d3f 6 64 11d46 0 7 \
   11d47 0 64 11d8a 4 8 11d90 1 64 11d93 1 8 11d95 0 64 11d96 0 8 11d97 0 64 11ef3 1 64 11ef5 1 8 \
   11f00 1 64 11f02 0 7 11f03 0 8 11f34 1 8 11f36 4 64 11f3e 1 8 11f40 2 64 11f5a 0 64 13430 f 3 \
   13440 0 64 13447 e 64 1611e b 64 1612a 2 8 1612d 2 64 16af0 4 64 16b30 6 64 16d63 0 a 16d67 3 a \
   16f4f 0 64 16f51 36 8 16f8f 3 64 16fe4 0 64 16ff0 1 64 1bc9d 1 64 1bca0 3 3 1cf00 2d 64 \
   1cf30 16 64 1d165 4 64 1d16d 5 64 1d173 7 3 1d17b 7 64 1d185 6 64 1d1aa 3 64 1d242 2 64 \
   1da00 36 64 1da3b 31 64 1da75 0 64 1da84 0 64 1da9b 4 64 1daa1 e 64 1e000 6 64 1e008 10 64 \
   1e01b 6 64 1e023 1 64 1e026 4 64 1e08f 0 64 1e130 6 64 1e2ae 0 64 1e2ec 3 64 1e4ec 3 64 \
   1e5ee 1 64 1e8d0 6 64 1e944 6 64 1f000 ff 10 1f10d 2 10 1f12f 0 10 1f16c 5 10 1f17e 1 10 \
   1f18e 0 10 1f191 9 10 1f1ad 38 10 1f1e6 19 6 1f201 e 10 1f21a 0 10 1f22f 0 10 1f232 8 10 \
   1f23c 3 10 1f249 1b1 10 1f3fb 4 64 1f400 13d 10 1f546 109 10 1f680 7f 10 1f774 b 10 1f7d5 2a 10 \
   1f80c 3 10 1f848 7 10 1f85a 5 10 1f888 7 10 1f8ae 51 10 1f90c 2e 10 1f93c 9 10 1f947 1b8 10 \
   1fc00 3fd 10 e0000 1f 3 e0020 5f 64 e0080 7f 3 e0100 ef 64 e01f0 e0f 3"

(* The table, read once: start, end and value of each range, in order. *)
let grapheme_ranges =
  lazy
    (let parts = Array.of_list (List.filter (fun s -> s <> "") (String.split_on_char ' ' symbol_table)) in
     Array.init
       (Array.length parts / 3)
       (fun i ->
         let hex k = int_of_string ("0x" ^ parts.((3 * i) + k)) in
         (hex 0, hex 0 + hex 1, hex 2)))

let grapheme_value c =
  let table = Lazy.force grapheme_ranges in
  let rec find lo hi =
    if lo > hi then 0
    else
      let mid = (lo + hi) / 2 in
      let a, b, v = table.(mid) in
      if c < a then find lo (mid - 1) else if c > b then find (mid + 1) hi else v
  in
  find 0 (Array.length table - 1)

(* The code point starting at byte i, and where the next one starts. A byte that does
   not start a valid UTF-8 sequence counts as one code point. *)
let utf8_decode s i =
  let n = String.length s in
  let b = Char.code s.[i] in
  let cont k = i + k < n && Char.code s.[i + k] land 0xC0 = 0x80 in
  let low k = Char.code s.[i + k] land 0x3F in
  if b < 0x80 then (b, i + 1)
  else if b land 0xE0 = 0xC0 && cont 1 then (((b land 0x1F) lsl 6) lor low 1, i + 2)
  else if b land 0xF0 = 0xE0 && cont 1 && cont 2 then (((b land 0x0F) lsl 12) lor (low 1 lsl 6) lor low 2, i + 3)
  else if b land 0xF8 = 0xF0 && cont 1 && cont 2 && cont 3 then
    (((b land 0x07) lsl 18) lor (low 1 lsl 12) lor (low 2 lsl 6) lor low 3, i + 4)
  else (0xFFFD, i + 1)

let utf8_encode c =
  let b = Buffer.create 4 in
  let add x = Buffer.add_char b (Char.chr x) in
  if c < 0x80 then add c
  else if c < 0x800 then (add (0xC0 lor (c lsr 6)); add (0x80 lor (c land 0x3F)))
  else if c < 0x10000 then (add (0xE0 lor (c lsr 12)); add (0x80 lor ((c lsr 6) land 0x3F)); add (0x80 lor (c land 0x3F)))
  else begin
    add (0xF0 lor (c lsr 18));
    add (0x80 lor ((c lsr 12) land 0x3F));
    add (0x80 lor ((c lsr 6) land 0x3F));
    add (0x80 lor (c land 0x3F))
  end;
  Buffer.contents b

(* Grapheme_Cluster_Break values, in the table's low 4 bits. *)
let gb_cr = 1 and gb_lf = 2 and gb_control = 3 and gb_extend = 4 and gb_zwj = 5 and gb_ri = 6
and gb_prepend = 7 and gb_spacing = 8 and gb_l = 9 and gb_v = 10 and gb_t = 11 and gb_lv = 12 and gb_lvt = 13

(* Where the symbol starting at byte i ends. What came before a symbol never changes where
   it ends, so each symbol is read on its own. *)
let symbol_end s i =
  let n = String.length s in
  (* Regional indicators so far, and the sequences rules GB11 and GB9c look for. *)
  let ri = ref 0 and pictographic = ref false and after_zwj = ref false in
  let consonant = ref false and linker = ref false in
  let update v =
    let gb = v land 15 and incb = v land 96 in
    ri := if gb = gb_ri then !ri + 1 else 0;
    if v land 16 <> 0 then (pictographic := true; after_zwj := false)
    else if !pictographic && gb = gb_extend then ()
    else if !pictographic && gb = gb_zwj then (pictographic := false; after_zwj := true)
    else (pictographic := false; after_zwj := false);
    if incb = 64 then (consonant := true; linker := false)
    else if !consonant && incb = 32 then linker := true
    else if !consonant && incb = 96 then ()
    else (consonant := false; linker := false)
  in
  let breaks p v =
    let a = p land 15 and b = v land 15 in
    if a = gb_cr && b = gb_lf then false
    else if a = gb_control || a = gb_cr || a = gb_lf then true
    else if b = gb_control || b = gb_cr || b = gb_lf then true
    else if a = gb_l && (b = gb_l || b = gb_v || b = gb_lv || b = gb_lvt) then false
    else if (a = gb_lv || a = gb_v) && (b = gb_v || b = gb_t) then false
    else if (a = gb_lvt || a = gb_t) && b = gb_t then false
    else if b = gb_extend || b = gb_zwj || b = gb_spacing || a = gb_prepend then false
    else if v land 96 = 64 && !consonant && !linker then false
    else if a = gb_zwj && !after_zwj && v land 16 <> 0 then false
    else if a = gb_ri && b = gb_ri && !ri mod 2 = 1 then false
    else true
  in
  let c, j = utf8_decode s i in
  let prev = ref (grapheme_value c) in
  update !prev;
  let rec go j =
    if j >= n then j
    else
      let c, k = utf8_decode s j in
      let v = grapheme_value c in
      if breaks !prev v then j
      else begin
        update v;
        prev := v;
        go k
      end
  in
  go j

(* The symbols of a text, each as its own text. *)
let symbols_of s =
  let n = String.length s in
  let rec go i acc = if i >= n then List.rev acc else let j = symbol_end s i in go j (String.sub s i (j - i) :: acc) in
  go 0 []

(* The code points of a text. *)
let codes_of s =
  let n = String.length s in
  let rec go i acc = if i >= n then List.rev acc else let c, j = utf8_decode s i in go j (c :: acc) in
  go 0 []

(* The symbol made of these code points: each one is a character, never 0, and together
   they make exactly one symbol. *)
let symbol_of_codes codes =
  if codes = [] || List.exists (fun c -> c <= 0 || c > 0x10FFFF || (c >= 0xD800 && c <= 0xDFFF)) codes then None
  else
    let s = String.concat "" (List.map utf8_encode codes) in
    if symbol_end s 0 = String.length s then Some s else None

(* Built-in types a project can add functions to, in a file named after the type:
   Integer.vex holds function (number: Integer) is_even(): Boolean { ... }. *)
let extensible : (string * ty) list =
  [
    ("Integer", T_integer);
    ("Float", T_float);
    ("Decimal", T_decimal);
    ("Symbol", T_symbol);
    ("String", T_string);
    ("Boolean", T_boolean);
  ]
let () = assert (List.map fst extensible = extensible_names)
let extended_name t = List.find_map (fun (n, t') -> if t = t' then Some n else None) extensible

(* Filled by the module loader: the extension files (like geography/Integer.vex) each
   file imports, and the module each of them is imported from. A file sees the functions
   it declares, and those of the extension files it imports. *)
let extension_imports : (string, string list) Hashtbl.t = Hashtbl.create 8
let extension_module : (string, string) Hashtbl.t = Hashtbl.create 8

(* The declared type, enumerable or extended built-in whose own function m runs on a
   value of type t; None for a built-in function. *)
let owner_of_method u methods_tbl t m =
  match declared u t with
  | Some n -> Some n
  | None -> (
      match extended_name t with Some n when Hashtbl.mem methods_tbl (n, m) -> Some n | _ -> None)

(* A function added to a built-in type, called from [pos]: refused unless that file
   declares it or imports the file that does. *)
let check_extension_visible (pos : pos) (f : func) shown =
  let home = f.fpos.file in
  if home <> pos.file && not (List.mem home (Option.value ~default:[] (Hashtbl.find_opt extension_imports pos.file)))
  then
    fail pos
      (sprintf "%s is declared in %s. Import it: from %s import %s" shown (Filename.basename home)
         (Option.value ~default:"app" (Hashtbl.find_opt extension_module home))
         (Filename.remove_extension (Filename.basename home)))

(* The keys a Map accepts: values compared simply, so that finding a key is quick and
   never surprising. 2.5 and 2.50 are the same Decimal key. *)
let map_key ?(what = "The keys of a Map") pos t =
  match t with
  | T_integer | T_string | T_symbol | T_boolean | T_decimal | T_enum _ -> ()
  | t ->
      fail pos
        (sprintf "%s are Integer, String, Symbol, Boolean, Decimal or an enumerable, not %s."
           what (show_ty t))

(* Every type a file could name, for the hint of an unknown one. *)
let type_names u =
  let names t l = Hashtbl.fold (fun n _ l -> if n <> "" && is_upper n.[0] then n :: l else l) t l in
  List.filter (fun n -> n <> "Async") builtin_types |> names u.types |> names u.enums |> names u.decls |> names u.contracts

(* What can come before a dot: a type, or a built-in like Output. *)
let static_names u = importable @ type_names u

(* The functions declared for a type, in one of the checker's tables. *)
let functions_of tbl n = Hashtbl.fold (fun (t, m) _ l -> if t = n then m :: l else l) tbl []

(* A function type is only allowed as the type of a field: field_type resolves it. *)
(* The type parameters that can be named where code is being checked: inside type Page<T>
   or function (page: Page<T>) first(), T is one. *)
let type_params : string list ref = ref []

let with_type_params ps f =
  let saved = !type_params in
  type_params := ps;
  Fun.protect ~finally:(fun () -> type_params := saved) f

(* A Task lives only in the variables of the function that spawned it: while checking, the
   type is refused everywhere else, like a field, a parameter or what a function gives. *)
let refuse_task = ref false

let task_refusal =
  "A Task can only be the type of a variable, or of a list in a variable, like\n\
   variable page: Task<...> = spawn ... or variable pages: List<Task<...>> = [spawn ..., spawn ...]:\n\
   a task is awaited in the function that spawned it, so it cannot be returned, put in a field or given to a function."

let rec has_task = function
  | T_task _ -> true
  | T_async a | T_list a | T_set a | T_maybe a -> has_task a
  | T_result (a, b) | T_map (a, b) | T_entry (a, b) -> has_task a || has_task b
  | T_user (_, xs) -> List.exists has_task xs
  | T_func (_, ps, r) -> has_task r || List.exists (fun (_, t) -> has_task t) ps
  | _ -> false

(* Runs f with Task allowed, as the type of a variable or of the function given to map. *)
let allowing_task f =
  let saved = !refuse_task in
  refuse_task := false;
  Fun.protect ~finally:(fun () -> refuse_task := saved) f

(* A channel's receiving end, Channel<T>, is the whole type of a variable or of a function's
   parameter, never part of a value: so no value can carry it back into its own channel,
   and once the tasks holding it ended, what waits in it is freed. While checking, the type
   is refused everywhere else; resolve allows it only where channel_here says so. *)
let channel_here = ref false

(* Whether a program is being checked: the places of Channel are checked then. *)
let checking_types = ref false

let channel_refusal =
  "A Channel, the receiving end of a channel, can only be the type of a variable, or of a parameter of a function with a name:\n\
   it stays in the tasks that receive from it, so it cannot be returned, put in a field, a list or a Maybe,\n\
   sent, or used in an anonymous function. Give the others channel.sender(), a Sender<...>, which goes anywhere."

let rec has_channel = function
  | T_channel _ -> true
  | T_async a | T_task a | T_sender a | T_list a | T_set a | T_maybe a -> has_channel a
  | T_result (a, b) | T_map (a, b) | T_entry (a, b) -> has_channel a || has_channel b
  | T_user (_, xs) -> List.exists has_channel xs
  | T_func (_, ps, r) -> has_channel r || List.exists (fun (_, t) -> has_channel t) ps
  | _ -> false

(* A Channel inside another type, where it is never allowed. *)
let channel_inside = function T_channel t -> has_channel t | t -> has_channel t

(* Runs f with Channel allowed as the whole type it resolves, for a variable or a parameter. *)
let allowing_channel f =
  let saved = !channel_here in
  channel_here := true;
  Fun.protect ~finally:(fun () -> channel_here := saved) f

let rec resolve (u : unions) (t : type_expr) : ty =
  (* Only the whole type may be a Channel: not a type argument of it. *)
  let here = !channel_here in
  channel_here := false;
  Fun.protect ~finally:(fun () -> channel_here := here) (fun () -> resolve_here u t here)

and resolve_here (u : unions) (t : type_expr) (here : bool) : ty =
  if t.tfunc <> None then
    fail t.tpos
      "A function type can only be the type of a field, or of a parameter of a type's function, like:\n\
       type Button { on_click: function (clicks: Integer): Result<Nothing, OutputError> }\n\
       function (attempts: Integer) retry(action: function (attempt: Integer): Result<Nothing, OutputError>): ...";
  let arity n =
    if List.length t.targs <> n then
      fail t.tpos
        (if n = 0 then sprintf "'%s' takes no type arguments." t.tname
         else if n = 1 then sprintf "'%s' takes 1 type argument, like %s<String>." t.tname t.tname
         else sprintf "'%s' takes %d type arguments." t.tname n)
  in
  match t.tname with
  | n when List.mem n !type_params -> arity 0; T_param n
  | "Integer" -> arity 0; T_integer
  | "Float" -> arity 0; T_float
  | "Decimal" -> arity 0; T_decimal
  | "Symbol" -> arity 0; T_symbol
  | "Bytes" -> arity 0; T_bytes
  | "Path" -> arity 0; T_path
  | "File" -> arity 0; T_file
  | "Directory" -> arity 0; T_directory
  | "FileSize" -> arity 0; T_file_size
  | "Duration" -> arity 0; T_duration
  | "LineReader" -> arity 0; T_line_reader
  | "Line" -> arity 0; T_line
  | "FileWriter" -> arity 0; T_file_writer
  | "InputReader" -> arity 0; T_input_reader
  | "InputLine" -> arity 0; T_input_line
  | "HttpServer" -> arity 0; T_http_server
  | "HttpRequest" -> arity 0; T_http_request
  | "HttpResponse" -> arity 0; T_http_response
  | "Stop" -> arity 0; T_stop
  | "WebSocket" -> arity 0; T_web_socket
  | "WebSocketRoom" -> arity 0; T_web_socket_room
  | "String" -> arity 0; T_string
  | "Boolean" -> arity 0; T_boolean
  | "Nothing" -> arity 0; T_nothing
  | "List" -> arity 1; T_list (resolve u (List.hd t.targs))
  | "Task" ->
      arity 1;
      if !refuse_task then fail t.tpos task_refusal;
      let inner = List.hd t.targs in
      let r = resolve u inner in
      if has_task r then fail inner.tpos "A task gives a value, never another task.";
      T_task r
  | ("Channel" | "Sender") as n ->
      arity 1;
      if n = "Channel" && !checking_types && not here then fail t.tpos channel_refusal;
      let inner = List.hd t.targs in
      let r = resolve u inner in
      if !checking_types && has_channel r then fail inner.tpos channel_refusal;
      if !checking_types && has_task r then fail inner.tpos "A channel carries values, never a task: a task is awaited where it was spawned.";
      if r = T_nothing then
        fail inner.tpos "A channel carries values, so it cannot carry Nothing. To only say that something happened, send a Boolean or an enumerable.";
      if n = "Channel" then T_channel r else T_sender r
  | ("Map" | "Entry") as n ->
      arity 2;
      let k = resolve u (List.nth t.targs 0) and v = resolve u (List.nth t.targs 1) in
      map_key (List.nth t.targs 0).tpos k;
      if n = "Map" then T_map (k, v) else T_entry (k, v)
  | "Set" ->
      arity 1;
      let t' = resolve u (List.hd t.targs) in
      map_key ~what:"The values of a Set" (List.hd t.targs).tpos t';
      T_set t'
  | "Test" -> arity 0; T_test
  | "Maybe" -> (
      arity 1;
      match resolve u (List.hd t.targs) with
      | T_nothing -> fail t.tpos "Maybe<Nothing> could only say whether there is something: use a Boolean."
      | v -> T_maybe v)
  | "Result" ->
      arity 2;
      let v = resolve u (List.nth t.targs 0) in
      let e_expr = List.nth t.targs 1 in
      let e = resolve u e_expr in
      if not (is_error e) then
        fail e_expr.tpos
          "The second type of a Result must be an error type, such as OutputError, OverflowError or a union of errors.";
      T_result (v, e)
  | n when List.mem n error_types -> arity 0; T_error n
  | n when Hashtbl.mem u.enums n -> arity 0; T_enum n
  | "Error" ->
      fail t.tpos
        "Error is a contract that error types implement, not a type: a value is always a precise error,\n\
         so every match on it names a fixed list. Name the error, like OutputError, or declare the errors it can be:\n\
         union AppError {\n    OutputError\n    OverflowError\n}"
  | n when Hashtbl.mem u.decls n -> arity 0; if Hashtbl.mem u.oneof n then T_oneof n else T_union n
  | n when Hashtbl.mem u.contracts n -> arity 0; T_contract n
  | n when Hashtbl.mem u.types n ->
      arity (List.length (params_of u n));
      if is_error_decl (Hashtbl.find u.types n) then T_error n else T_user (n, List.map (resolve u) t.targs)
  | "Async" ->
      fail t.tpos
        "Async<...> cannot be written as a type. Declare the function 'async' and give the type of the value it produces after await."
  | n when n <> "" && not (is_upper n.[0]) ->
      let near = match closest_names n (type_names u) with [] -> [ String.capitalize_ascii n ] | near -> near in
      fail t.tpos (sprintf "Types are capitalized. Did you mean %s?" (String.concat " or " (List.map (sprintf "'%s'") near)))
  | n when String.length n > 5 && String.sub n (String.length n - 5) 5 = "Error" ->
      fail t.tpos
        (did_you_mean n (type_names u) (sprintf "Unknown type '%s'. To group errors, declare: union %s { ... | ... }" n n))
  | n -> fail t.tpos (did_you_mean n (type_names u) (sprintf "Unknown type '%s'." n))

(* The calls to a function parameter, action(attempt = 1), with the parameters of the
   function it holds: the code generator calls it through them. *)
let parameter_calls : (pos, (string * ty) list) Hashtbl.t = Hashtbl.create 8

(* A field's type, which may be a function: its parameters are named like any
   function's, and none of its parts is a function itself. *)
let field_type_of (u : unions) (t : type_expr) : ty =
  match t.tfunc with
  | None -> resolve u t
  | Some (is_async, params, ret) ->
      let seen = ref [] in
      let params =
        List.map
          (fun (n, ppos, te) ->
            if List.mem n !seen then fail ppos (sprintf "The parameter \"%s\" is declared twice." n);
            seen := n :: !seen;
            (n, resolve u te))
          params
      in
      let r = resolve u ret in
      if r = T_nothing then
        fail ret.tpos "A function returning Nothing could do nothing useful. Return Result<Nothing, ...> instead.";
      T_func (is_async, params, r)

(* snake_case: lowercase words of letters and digits, joined by single '_'. *)
let is_snake name =
  let n = String.length name in
  n > 0
  && name.[0] >= 'a' && name.[0] <= 'z'
  && name.[n - 1] <> '_'
  && String.for_all (fun c -> (c >= 'a' && c <= 'z') || is_digit c || c = '_') name
  && not (List.mem "" (String.split_on_char '_' name))

(* "firstName" -> "first_name", "Total__Price_" -> "total_price". *)
let to_snake name =
  let b = Buffer.create (String.length name + 4) in
  String.iteri
    (fun i ch ->
      if is_upper ch then begin
        if i > 0 && not (is_upper name.[i - 1]) then Buffer.add_char b '_';
        Buffer.add_char b (Char.lowercase_ascii ch)
      end
      else Buffer.add_char b ch)
    name;
  String.concat "_" (List.filter (fun w -> w <> "") (String.split_on_char '_' (Buffer.contents b)))

(* Variables, parameters, functions, fields: every name that is not a type. *)
let check_lowercase pos what name =
  if not (is_snake name) then
    if is_upper name.[0] then
      fail pos
        (sprintf "%s names are lowercase snake_case, because capitalized names are types. Write \"%s\"."
           what (to_snake name))
    else
      fail pos
        (sprintf "%s names are written in snake_case: lowercase words joined by '_'. Write \"%s\"."
           what (to_snake name))

let check_unions (decls : union_decl list) (types : type_decl list) (contracts : contract_decl list) : unions =
  let u =
    {
      decls = Hashtbl.create 8;
      leaves_of = Hashtbl.create 8;
      oneof = Hashtbl.create 8;
      enums = Hashtbl.create 8;
      types = Hashtbl.create 8;
      fields_of = Hashtbl.create 8;
      contracts = Hashtbl.create 8;
      sigs_of = Hashtbl.create 8;
      params_of = Hashtbl.create 8;
    }
  in
  (* Each name after implements is a contract, listed once. *)
  let check_implements implements =
    let seen = ref [] in
    List.iter
      (fun (i, ipos) ->
        if List.mem i !seen then fail ipos (sprintf "%s is listed twice after implements." i);
        seen := i :: !seen;
        if i <> "Error" && not (Hashtbl.mem u.contracts i) then
          fail ipos
            (if List.mem i builtin_types || List.exists (fun (t : type_decl) -> t.tdname = i) types then
               sprintf "%s is a type, not a contract, so it cannot be implemented.\nA type implements contracts: Error, or one declared with contract Name { ... }" i
             else if List.exists (fun (d : union_decl) -> d.uname = i) decls then
               sprintf "%s is %s, not a contract, so it cannot be implemented.\nA type implements contracts: Error, or one declared with contract Name { ... }" i
                 (union_kind_article (List.find (fun (d : union_decl) -> d.uname = i) decls))
             else
               did_you_mean i
                 ("Error" :: Hashtbl.fold (fun n _ l -> n :: l) u.contracts [])
                 (sprintf "There is no contract named %s. Declare it: contract %s { ... }" i i)))
      implements
  in
  (* Contracts first, so a type can say which ones it implements. *)
  List.iter
    (fun c ->
      if not (is_pascal c.cname) then
        fail c.cpos (pascal_message "Contracts" (sprintf "contract %s") c.cname);
      if List.mem c.cname builtin_types then
        fail c.cpos (sprintf "'%s' is a built-in type, so a contract cannot use that name." c.cname);
      if Hashtbl.mem u.contracts c.cname then fail c.cpos (sprintf "The contract \"%s\" is declared twice." c.cname);
      if c.sigs = [] then
        fail c.cpos
          (sprintf "The contract \"%s\" promises no function, so it would mean nothing. List its functions, one per line:\n\
                    contract %s { describe(): String }" c.cname c.cname);
      Hashtbl.add u.contracts c.cname c)
    contracts;
  List.iter
    (fun d ->
      if not (is_pascal d.tdname) then fail d.tdpos (pascal_message "Types" (sprintf "type %s") d.tdname);
      if List.mem d.tdname builtin_types && d.tdpos != no_pos then
        fail d.tdpos (sprintf "'%s' is a built-in type, so a type cannot use that name." d.tdname);
      if Hashtbl.mem u.types d.tdname then
        fail d.tdpos (sprintf "The type \"%s\" is declared twice." d.tdname);
      if Hashtbl.mem u.contracts d.tdname then
        fail d.tdpos (sprintf "\"%s\" is already a contract, so a type cannot use that name." d.tdname);
      check_implements d.implements;
      if d.tparams_decl <> [] then begin
        if is_error_decl d then
          fail d.tdpos (sprintf "An error cannot be generic: declare %s without type parameters." d.tdname);
        (match d.implements with
         | (c, ipos) :: _ ->
             fail ipos
               (sprintf "A generic type cannot implement %s yet: that comes with constraints on type parameters." c)
         | [] -> ())
      end;
      Hashtbl.add u.params_of d.tdname (List.map fst d.tparams_decl);
      Hashtbl.add u.types d.tdname d)
    types;
  let builtin_pos = no_pos in
  List.iter
    (fun (name, members) ->
      Hashtbl.add u.decls name
        {
          uname = name;
          upos = builtin_pos;
          members = List.map (fun m -> { tname = m; targs = []; tpos = builtin_pos; tfunc = None }) members;
          variants = [];
          uimplements = [];
        };
      Hashtbl.add u.leaves_of name members)
    builtin_unions;
  (* Error, as a type, is any error: every built-in one and every type implementing Error. *)
  let any = error_types @ List.filter_map (fun d -> if is_error_decl d then Some d.tdname else None) types in
  Hashtbl.add u.decls "Error"
    {
      uname = "Error";
      upos = builtin_pos;
      members = List.map (fun m -> { tname = m; targs = []; tpos = builtin_pos; tfunc = None }) any;
      variants = [];
      uimplements = [];
    };
  Hashtbl.add u.leaves_of "Error" any;
  List.iter
    (fun d ->
      let kind = union_kind d and article = union_kind_article d in
      if not (is_pascal d.uname) then fail d.upos (pascal_message "Types" (sprintf "%s %s" kind) d.uname);
      if List.mem d.uname builtin_types && d.upos != no_pos then
        fail d.upos (sprintf "'%s' is a built-in type, so %s cannot use that name." d.uname article);
      if Hashtbl.mem u.decls d.uname || Hashtbl.mem u.enums d.uname then
        fail d.upos (sprintf "The name \"%s\" is declared twice." d.uname);
      if Hashtbl.mem u.types d.uname then
        fail d.upos (sprintf "\"%s\" is already a type, so %s cannot use that name." d.uname article);
      if Hashtbl.mem u.contracts d.uname then
        fail d.upos (sprintf "\"%s\" is already a contract, so %s cannot use that name." d.uname article);
      check_implements d.uimplements;
      (match List.assoc_opt "Error" d.uimplements with
       | Some ipos when d.variants = [] ->
           fail ipos
             (sprintf "A union cannot implement Error: a union of errors is already one, through its members.\n\
                       Write implements Error on each member type instead.")
       | Some ipos ->
           fail ipos
             (sprintf "An enumerable cannot be an error. Declare each error as a type that implements Error,\n\
                       then join them:\nunion %s {\n    FirstError\n    SecondError\n}" d.uname)
       | None -> ());
      if d.variants <> [] then Hashtbl.add u.enums d.uname d else Hashtbl.add u.decls d.uname d)
    decls;
  (* A type parameter is a new name: it cannot be a type that already exists. *)
  let fresh_params ps =
    List.iter
      (fun (p, ppos) ->
        if List.mem p builtin_types || List.mem p importable || Hashtbl.mem u.types p || Hashtbl.mem u.decls p
           || Hashtbl.mem u.enums p || Hashtbl.mem u.contracts p
        then fail ppos (sprintf "%s is already a type, so it cannot name a type parameter. Choose another name, like T or Item." p))
      ps
  in
  List.iter (fun (d : type_decl) -> fresh_params d.tparams_decl) types;
  let enum_decls = List.filter (fun d -> d.variants <> []) decls in
  let decls = List.filter (fun d -> d.variants = []) decls in
  (* Flatten depth first; the path detects a union that contains itself. A union joins
     errors, and is then an error, or other declared types, and is then a union of types. *)
  let rec flatten path name =
    match Hashtbl.find_opt u.leaves_of name with
    | Some l -> l
    | None ->
        let d = Hashtbl.find u.decls name in
        if List.mem name path then
          fail d.upos
            (sprintf "The union \"%s\" contains itself: %s." name
               (String.concat " -> " (List.rev (name :: path))));
        let known (m : type_expr) =
          List.mem m.tname builtin_types || Hashtbl.mem u.types m.tname || Hashtbl.mem u.decls m.tname
          || Hashtbl.mem u.enums m.tname
        in
        let seen = ref [] and acc = ref [] and kinds = ref [] in
        List.iter
          (fun (m : type_expr) ->
            (* No member is a type at all: these were meant as variants. *)
            if not (List.exists known d.members) then
              fail m.tpos
                (did_you_mean m.tname (type_names u)
                   (sprintf "%s is not a type. A union joins existing types.\nTo declare your own variants, write: enumerable %s {\n%s}"
                      m.tname d.uname (String.concat "" (List.map (fun (m : type_expr) -> "    " ^ m.tname ^ "\n") d.members))));
            if List.mem m.tname !seen then
              fail m.tpos (sprintf "%s is listed twice in the union \"%s\"." m.tname name);
            seen := m.tname :: !seen;
            let is_error_member, l =
              if Hashtbl.mem u.decls m.tname && m.targs = [] then begin
                let l = flatten (name :: path) m.tname in
                (not (Hashtbl.mem u.oneof m.tname), l)
              end
              else
                match resolve u m with
                | t when is_error t -> (true, [ m.tname ])
                | T_user (n, []) | T_enum n -> (false, [ n ])
                | T_user _ ->
                    fail m.tpos
                      (sprintf "A union cannot hold a generic type like %s yet." (show_ty (resolve u m)))
                | t ->
                    fail m.tpos
                      (sprintf "A union joins declared types, enumerables, errors or other unions, but %s is none of them."
                         (show_ty t))
            in
            (match !kinds with
             | (k, other) :: _ when k <> is_error_member ->
                 let err, value = if is_error_member then (m.tname, other) else (other, m.tname) in
                 fail m.tpos
                   (sprintf "%s is an error, but %s is not: a union joins errors, or other types, but not both." err value)
             | _ -> ());
            kinds := (is_error_member, m.tname) :: !kinds;
            List.iter (fun x -> if not (List.mem x !acc) then acc := x :: !acc) l)
          d.members;
        let l = List.rev !acc in
        if List.length d.members < 2 then
          fail d.upos
            (sprintf "A union needs at least two members. With one, use %s directly."
               (List.hd d.members).tname);
        (match !kinds with (false, _) :: _ -> Hashtbl.replace u.oneof name () | _ -> ());
        Hashtbl.replace u.leaves_of name l;
        l
  in
  List.iter (fun d -> ignore (flatten [] d.uname)) decls;
  (* A union of types keeps a contract when each of its types does: a call runs the
     function of the type the value really is. A union of errors keeps none. *)
  List.iter
    (fun d ->
      match d.uimplements with
      | [] -> ()
      | (_, ipos) :: _ when not (Hashtbl.mem u.oneof d.uname) ->
          fail ipos
            (sprintf "%s is a union of errors: it is already an Error, through its members.\n\
                      To keep another promise, write implements on each member type." d.uname)
      | promises ->
          List.iter
            (fun (c, ipos) ->
              List.iter
                (fun leaf ->
                  let keeps, kind =
                    match Hashtbl.find_opt u.types leaf with
                    | Some t -> (List.mem_assoc c t.implements, "type")
                    | None -> (List.mem_assoc c (Hashtbl.find u.enums leaf).uimplements, "enumerable")
                  in
                  if not keeps then
                    fail ipos
                      (sprintf "%s implements %s, so each of its types must too, but %s does not.\n\
                                To promise it, write: %s %s implements %s { ... }" d.uname c leaf kind leaf c))
                (Hashtbl.find u.leaves_of d.uname))
            promises)
    decls;
  (* Variants: capitalized, each once, at least two. *)
  List.iter
    (fun d ->
      let seen = ref [] in
      List.iter
        (fun (v, vpos) ->
          if not (is_pascal v) then fail vpos (pascal_message "Variants" Fun.id v);
          if List.mem v !seen then fail vpos (sprintf "The variant \"%s\" is declared twice in %s." v d.uname);
          seen := v :: !seen;
          let is_type = List.mem v builtin_types || Hashtbl.mem u.types v || Hashtbl.mem u.decls v in
          if is_type then
            fail vpos
              (sprintf "%s is a type, so it cannot be a variant here. To join existing types, write: union %s {\n%s}" v
                 d.uname
                 (String.concat "" (List.map (fun (v, _) -> "    " ^ v ^ "\n") d.variants))))
        d.variants;
      if List.length d.variants < 2 then
        fail d.upos
          (sprintf "An enumerable needs at least two variants. With one, declare a type: type %s { ... }" d.uname))
    enum_decls;
  (* Rounding is a built-in enumerable: Rounding.HalfEven, given to Decimal.divided_by. *)
  Hashtbl.add u.enums "Rounding"
    {
      uname = "Rounding";
      upos = no_pos;
      members = [];
      variants = List.map (fun v -> (v, no_pos)) rounding_variants;
      uimplements = [];
    };
  (* The units of quantities, and HttpMethod, HttpStatus and HttpHeader for the HTTP
     server and client. *)
  List.iter
    (fun (n, vs) -> Hashtbl.add u.enums n { uname = n; upos = no_pos; members = []; variants = List.map (fun v -> (v, no_pos)) vs; uimplements = [] })
    (List.map (fun (n, units) -> (n ^ "Unit", List.map fst units)) quantities
    @ [ ("HttpMethod", List.map fst http_methods); ("HttpStatus", List.map (fun (v, _, _) -> v) http_statuses); ("HttpHeader", List.map fst http_headers) ]);
  u

(* Resolves every field, then refuses a type that holds itself: it could never be built. *)
let check_types (u : unions) (types : type_decl list) : unit =
  List.iter
    (fun d ->
      recover () @@ fun () ->
      let seen = ref [] in
      let fields =
        List.map
          (fun (f, fpos, te) ->
            check_lowercase fpos "Field" f;
            if List.mem f !seen then fail fpos (sprintf "The field \"%s\" is declared twice." f);
            seen := f :: !seen;
            (f, with_type_params (List.map fst d.tparams_decl) (fun () -> field_type_of u te)))
          d.fields
      in
      Hashtbl.add u.fields_of d.tdname fields;
      (* json "firstName": an error has no JSON form, a key is never its field's own name,
         and two fields never share a key. *)
      if d.json_keys <> [] && is_error_decl d then
        (let _, _, kpos = List.hd d.json_keys in
         fail kpos (sprintf "%s is an error, so it has no JSON form: its fields have no JSON key." d.tdname));
      List.iter
        (fun (f, key, kpos) ->
          if key = f then
            fail kpos (sprintf "The field \"%s\" already has the JSON key \"%s\", its own name: remove json \"%s\"." f key key))
        d.json_keys;
      let taken = ref [] in
      List.iter
        (fun (f, fpos, _) ->
          let key, kpos = match List.find_opt (fun (g, _, _) -> g = f) d.json_keys with Some (_, k, p) -> (k, p) | None -> (f, fpos) in
          (match List.assoc_opt key !taken with
           | Some other ->
               fail kpos (sprintf "The fields \"%s\" and \"%s\" of %s have the same JSON key, \"%s\". Give each its own." other f d.tdname key)
           | None -> ());
          taken := (key, f) :: !taken)
        d.fields)
    types;
  stop_on_errors ();
  let rec holds path t =
    match t with
    | (T_user (n, _) | T_error n) when Hashtbl.mem u.types n ->
        if List.mem n path then
          fail (Hashtbl.find u.types n).tdpos
            (sprintf "The type \"%s\" holds itself (%s), so it could never be built." n
               (String.concat " -> " (List.rev (n :: path))));
        List.iter (fun (_, ft) -> holds (n :: path) ft) (Hashtbl.find u.fields_of n)
    | T_result (v, e) -> holds path v; holds path e
    | _ -> ()
  in
  List.iter (fun d -> holds [] (if is_error_decl d then T_error d.tdname else T_user (d.tdname, []))) types

(* Resolves the functions each contract promises. *)
let check_contracts (u : unions) (contracts : contract_decl list) : unit =
  List.iter
    (fun c ->
      recover () @@ fun () ->
      let seen = ref [] in
      let sigs =
        List.map
          (fun sg ->
            check_lowercase sg.s_pos "Function" sg.s_name;
            if List.mem sg.s_name !seen then
              fail sg.s_pos (sprintf "The contract %s lists \"%s\" twice." c.cname sg.s_name);
            seen := sg.s_name :: !seen;
            if sg.s_name = "new" then
              fail sg.s_pos "A contract promises functions of values. new builds a value, so it cannot be in a contract.";
            if sg.s_name = "equals" then
              fail sg.s_pos "Every type already compares its values with equals, so a contract cannot promise it.";
            let pseen = ref [] in
            let params =
              List.map
                (fun (n, ppos, te) ->
                  check_lowercase ppos "Parameter" n;
                  if List.mem n !pseen then fail ppos (sprintf "The parameter \"%s\" is declared twice." n);
                  pseen := n :: !pseen;
                  (n, field_type_of u te))
                sg.s_params
            in
            let ret = resolve u sg.s_ret in
            if ret = T_nothing then
              fail sg.s_ret.tpos
                "A function returning Nothing could do nothing useful, because every effect can fail.\n\
                 Return Result<Nothing, ...> instead.";
            (sg.s_name, (sg.s_async, params, ret)))
          c.sigs
      in
      Hashtbl.add u.sigs_of c.cname sigs)
    contracts;
  stop_on_errors ()

(* How messages write a contract's function: async log(message: String): Result<...> *)
let show_sig name (is_async, params, ret) =
  sprintf "%s%s(%s): %s" (if is_async then "async " else "") name
    (String.concat ", " (List.map (fun (p, t) -> sprintf "%s: %s" p (show_ty t)) params))
    (show_ty ret)

(* A value of type t can be given where the contract c is expected. *)
let implements u t c =
  match t with
  | (T_user (n, _) | T_error n) when Hashtbl.mem u.types n -> List.mem_assoc c (Hashtbl.find u.types n).implements
  | T_enum n when Hashtbl.mem u.enums n -> List.mem_assoc c (Hashtbl.find u.enums n).uimplements
  | T_oneof n when Hashtbl.mem u.decls n -> List.mem_assoc c (Hashtbl.find u.decls n).uimplements
  | _ -> false

(* Why values of type t cannot be compared, or None when they can: two values are equal
   when they are the same variant, or hold the same fields, with equal values inside. *)
let not_comparable u t =
  let rec go seen t =
    match t with
    | T_integer | T_float | T_decimal | T_symbol | T_bytes | T_string | T_boolean | T_nothing | T_duration -> None
    | T_func _ -> Some "function"
    | T_list i | T_maybe i | T_map (_, i) | T_entry (_, i) -> go seen i
    | T_set _ -> None
    | T_enum _ -> None
    | T_oneof n when List.mem n seen -> None
    | T_oneof n ->
        List.find_map
          (fun l -> go (n :: seen) (if Hashtbl.mem u.enums l then T_enum l else T_user (l, [])))
          (Hashtbl.find u.leaves_of n)
    | T_user (n, _) when List.mem n seen -> None
    | T_user (n, args) -> List.find_map (fun (_, ft) -> go (n :: seen) ft) (fields_of_t u n args)
    | T_param p -> Some p
    | t -> Some (show_ty t)
  in
  go [] t

(* The variants of an enumerable, in order: a variant's tag is its place, from 1. *)
let variants_of u n = List.map fst (Hashtbl.find u.enums n).variants

let variant_tag u n v =
  let rec go i = function [] -> assert false | x :: rest -> if x = v then i else go (i + 1) rest in
  go 1 (variants_of u n)

let field_type u pos t f =
  match t with
  | T_enum n ->
      fail pos (sprintf "%s is an enumerable: its variants are only names, so it has no field \"%s\"." n f)
  | T_oneof n ->
      let first = List.hd (Hashtbl.find u.leaves_of n) in
      fail pos
        (sprintf "%s can be any of its types, so its fields are read by matching it first:\nmatch value {\n    %s -> value.%s\n    ...\n}"
           (show_full u t) first f)
  | T_contract n ->
      fail pos
        (sprintf "%s is a contract: it promises functions, not fields, since its values can be of any type that implements it." n)
  | T_entry (k, _) when f = "key" -> k
  | T_entry (_, v) when f = "value" -> v
  | T_entry _ -> fail pos (did_you_mean f [ "key"; "value" ] (sprintf "An Entry has no value \"%s\". Its values are: key, value." f))
  | (T_duration | T_file_size) when f = "value" -> T_integer
  | (T_duration | T_file_size) when f = "unit" -> T_enum (show_ty t ^ "Unit")
  | T_duration | T_file_size -> 
      fail pos (did_you_mean f [ "value"; "unit" ] (sprintf "%s has no field \"%s\". Its fields are: value, unit." (show_ty t) f))
  | _ ->
  match declared u t with
  | Some n -> (
      let fields = match t with T_user (_, args) -> fields_of_t u n args | _ -> Hashtbl.find u.fields_of n in
      match List.assoc_opt f fields with
      | Some ft -> ft
      | None ->
          fail pos
            (if fields = [] then sprintf "%s has no fields." n
             else
               did_you_mean f (List.map fst fields)
                 (sprintf "%s has no field \"%s\". Its fields are: %s." n f (String.concat ", " (List.map fst fields)))))
  | None -> fail pos (sprintf "%s has no fields." (with_article (show_ty t)) |> String.capitalize_ascii)

(* A value the compiler knows without running anything: a constructor given only these
   is checked at compile time. *)
let is_result = function T_result _ -> true | _ -> false

let rec is_literal (e : expr) =
  match e.desc with
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Variant ("Boolean", _, None) -> true
  | Text parts -> List.for_all (function Lit _ -> true | Interp _ -> false) parts
  | List_lit items -> List.for_all is_literal items
  | Box (inner, _) | Widen (inner, _) -> is_literal inner
  | Variant ("Maybe", "Some", Some p) -> is_literal p
  | Variant ("Maybe", "None", None) -> true
  | Variant (n, _, None) when n <> "Result" -> true
  | Static (n, v, args) when is_upper v.[0] && not (List.mem n [ "Output"; "Test"; "Assert" ]) ->
      List.for_all (fun a -> is_literal a.value) args
  (* A value of a declared type, built from literals: Size(width = 1) or Size { width = 1 }. *)
  | (Call (n, args) | Construct (n, args))
    when n <> "" && Char.uppercase_ascii n.[0] = n.[0] && not (List.mem n [ "Test"; "Entry" ]) ->
      List.for_all (fun a -> is_literal a.value) args
  | _ -> false

(* The matches whose value is the value of e: e itself, and those its arms give. *)
let rec returned_matches (e : expr) =
  match e.desc with
  | Match (_, arms) ->
      e
      :: List.concat_map
           (fun (a : arm) ->
             match a.body with
             | Value b -> returned_matches b
             | Block (ss, _) -> ( match List.rev ss with Yield (_, y) :: _ -> returned_matches y | _ -> []))
           arms
  | _ -> []

type ctx = {
  unions : unions;
  methods_tbl : (string * string, func * ty list * ty) Hashtbl.t;  (* (type, name): functions of values *)
  ctors : (string, func * ty list * ty) Hashtbl.t;  (* type: its new *)
  statics : (string * string, func * ty list * ty) Hashtbl.t;  (* (type, name): functions of the type itself *)
  self_type : string option;  (* the type whose function is being checked *)
  pending : (expr * string * arg list) list ref;  (* constructor calls to evaluate at compile time *)
  current : func option;  (* None at the top level *)
  ret_ty : ty;  (* expected return type; T_exit_code at the top level *)
  returned : expr list;  (* the matches whose value the return being checked gives: its own, and those its arms give *)
  async_ok : bool;  (* await is allowed: async functions and the console top level *)
  has_output : bool;
}

(* A variable whose type is to_handle, and that nothing reads. *)
let never_read ctx name t =
  let rec fails = function
    | T_result _ -> true
    | T_list t | T_set t | T_maybe t -> fails t
    | T_map (k, v) | T_entry (k, v) -> fails k || fails v
    | _ -> false
  in
  match t with
  | T_result _ ->
      sprintf "\"%s\" is never read, so its error would be lost. %s\nAn arm with nothing to do gives Nothing: Result.Error -> Nothing" name
        (if is_result ctx.ret_ty then "Use 'try' to pass the error on, or 'match' to handle it." else "Handle it with 'match'.")
  | T_maybe _ -> sprintf "\"%s\" is never read, so nothing handles its absence. Handle it with 'match', or remove this variable." name
  | t when fails t -> sprintf "\"%s\" is never read, so the errors it holds would be lost. Look for one, for example with find, and match it." name
  | _ -> sprintf "\"%s\" is never read. Use it, or remove this variable." name

(* Every function a value of type t can call, for the hint of an unknown one. *)
let value_functions ctx t =
  let declared_ones =
    match declared ctx.unions t with
    | Some n ->
        let fields = Option.value ~default:[] (Hashtbl.find_opt ctx.unions.fields_of n) in
        functions_of ctx.methods_tbl n @ List.filter_map (fun (f, ft) -> match ft with T_func _ -> Some f | _ -> None) fields
    | None -> ( match extended_name t with Some n -> functions_of ctx.methods_tbl n | None -> [])
  in
  let built_in = List.filter_map (fun (rt, m, _, _) -> if rt = t then Some m else None) methods in
  let compared = match t with T_enum _ | T_user _ | T_oneof _ -> [ "equals" ] | _ -> [] in
  let json =
    (if json_refusal ctx.unions t = None then [ "to_json" ] else [])
    @ match t with T_string -> [ "parse_json" ] | T_http_request | T_http_response -> [ "json" ] | _ -> []
  in
  declared_ones @ built_in @ compared @ json

(* A mistyped keyword before a value, like retrun 0, reads as a variable. *)
let unknown_variable u env pos name =
  unknown_names := name :: !unknown_names;
  if List.mem name !failed_names then raise Already_reported
  else if name = "Ok" || name = "Error" then
    fail pos (sprintf "Variants are qualified. Write Result.%s." name)
  else if List.mem name [ "True"; "False"; "true"; "false" ] then
    fail pos (sprintf "Booleans are written Boolean.%s." (String.capitalize_ascii name))
  else if name <> "" && is_upper name.[0] then
    fail pos (did_you_mean name (static_names u) (sprintf "'%s' is not imported or does not exist." name))
  else
    fail pos
      (did_you_mean name
         ([ "return"; "yield"; "await"; "match"; "spawn" ] @ List.map fst env)
         (sprintf "There is no variable named \"%s\"." name))

let never_awaited pos =
  fail pos "This call is async and is never awaited, so it never runs. Add 'await' before it."

(* "OutOfBoundError" -> "out_of_bound_error", to suggest a receiver name. *)
let snake_of name =
  let b = Buffer.create (String.length name + 4) in
  String.iteri
    (fun i ch ->
      if is_upper ch then begin
        if i > 0 then Buffer.add_char b '_';
        Buffer.add_char b (Char.lowercase_ascii ch)
      end
      else Buffer.add_char b ch)
    name;
  Buffer.contents b

(* "next_year" -> "NextYearError", to suggest a union name. *)
let union_name_for fname =
  String.concat "" (List.map String.capitalize_ascii (String.split_on_char '_' fname)) ^ "Error"

(* Every name an expression or statements use, in nested functions too. *)
let rec names_in_expr acc (e : expr) =
  match e.desc with
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Variant (_, _, None) | Empty_set _ | Static_of (_, _, None) -> acc
  | Static_of (_, _, Some args) -> List.fold_left (fun acc a -> names_in_expr acc a.value) acc args
  | Text parts -> List.fold_left (fun acc -> function Interp it -> it.var :: acc | Lit _ -> acc) acc parts
  | Var n -> n :: acc
  | Call (n, args) -> List.fold_left (fun acc a -> names_in_expr acc a.value) (n :: acc) args
  | Construct (_, args) | Static (_, _, args) ->
      List.fold_left (fun acc a -> names_in_expr acc a.value) acc args
  | Method (r, _, args) | Method_of (r, _, _, args) -> List.fold_left (fun acc a -> names_in_expr acc a.value) (names_in_expr acc r) args
  | Field (inner, _) | Await inner | Spawn inner | Again inner | Try inner | Variant (_, _, Some inner) | Box (inner, _) | Widen (inner, _) -> names_in_expr acc inner
  | Match (s, arms) ->
      List.fold_left
        (fun acc (a : arm) ->
          match a.body with Value b -> names_in_expr acc b | Block (stmts, _) -> names_in_stmts acc stmts)
        (names_in_expr acc s) arms
  | List_lit items -> List.fold_left names_in_expr acc items
  | Lambda l -> names_in_stmts acc l.l_body

and names_in_stmts acc stmts =
  List.fold_left
    (fun acc -> function
      | Variable (_, _, _, _, e) | Return (_, e) | Yield (_, e) | Expr_stmt e -> names_in_expr acc e)
    acc stmts

(* The value of an arm like Result.Error(error: DivisionError), when the arm never uses it. *)
let unused_value name pattern = sprintf "\"%s\" is never used in this arm. Leave it out: %s -> ..." name pattern

(* Whether a value of this type may be an error, or absent, or hold one that may. *)
let rec to_handle = function
  | T_result _ | T_maybe _ -> true
  | T_list t | T_set t -> to_handle t
  | T_map (k, v) | T_entry (k, v) -> to_handle k || to_handle v
  | _ -> false

(* How messages name a function: the function "greet", or this anonymous function. *)
let fn_label (f : func) =
  if f.fname = "anonymous" then "this anonymous function" else sprintf "the function \"%s\"" f.fname

(* Whether call, already checked, calls f itself, the way again can: the same function, on
   any value of the same type, with the same type arguments. The parameters' names are
   unique in a function, so env gives their types. *)
let calls_itself (f : func) env (call : expr) =
  let same_ty (x : expr) t = match x.ty with Some t' -> t' = t | None -> false in
  let generic = f.tparams <> [] || f.owner_params <> [] in
  let args_fit args =
    (not generic)
    || List.for_all
         (fun a -> match List.assoc_opt a.arg_name env with Some t -> same_ty a.value t | None -> false)
         args
  in
  match (f.owner, call.desc) with
  | Receiver (rname, _, _), Method (r, m, args) when m = f.fname ->
      (match List.assoc_opt rname env with Some t -> same_ty r t | None -> false) && args_fit args
  | Constructor (n, _), Static (n', m, args) when n' = n && m = f.fname && m <> "new" -> args_fit args
  | Constructor (n, _), Static_of (te, m, Some args) when te.tname = n && m = f.fname ->
      List.map (fun (t : type_expr) -> t.tname) te.targs = List.map fst f.owner_params && args_fit args
  | _ -> false

let not_a_value_function pos =
  fail pos
    "A function without a name can only be given to a list function, a Test, or a field or parameter\n\
     whose type is a function, like:\n\
     numbers.map(with = function (number: Integer): Integer { ... })"

(* [dead], the statements after [st] in its block, never run: the error covers them all. *)
let unreachable_after (st : stmt) (dead : stmt list) =
  fail (up_to (stmt_pos (List.hd dead)) (stmt_range (List.nth dead (List.length dead - 1))))
    (sprintf "This code comes after a %s, so it never runs. Remove it."
       (match st with Yield _ -> "yield" | _ -> "return"))

(* The keys of a map literal, once checked, are values written in the file, and no key is
   there twice: a literal cannot give a Result, so a repeat is found while compiling.
   Keys known only when running go through list.to_map(), which gives a Result. *)
let distinct_keys (entries : expr) =
  let items = match entries.desc with List_lit items -> items | _ -> assert false in
  let seen = Hashtbl.create 8 in
  List.iter
    (fun (entry : expr) ->
      let key = match entry.desc with Call (_, args) -> (List.find (fun a -> a.arg_name = "key") args).value | _ -> assert false in
      let rec strip d scale = if scale > 0 && Int64.rem d 10L = 0L then strip (Int64.div d 10L) (scale - 1) else (d, scale) in
      let id, shown =
        match key.desc with
        | Int n -> (sprintf "i%Ld" n, Int64.to_string n)
        | Text parts when List.for_all (function Lit _ -> true | Interp _ -> false) parts ->
            let t = String.concat "" (List.map (function Lit l -> l | Interp _ -> "") parts) in
            ("s" ^ t, sprintf "\"%s\"" t)
        | Decimal_lit (d, scale) ->
            let d', scale' = strip d scale in
            let digits = Int64.to_string (Int64.abs d) in
            let digits = String.make (max 0 (scale + 1 - String.length digits)) '0' ^ digits in
            let cut = String.length digits - scale in
            let written =
              (if d < 0L then "-" else "")
              ^ String.sub digits 0 cut
              ^ if scale > 0 then "." ^ String.sub digits cut scale else ""
            in
            (sprintf "d%Ld/%d" d' scale', sprintf "Decimal(value = %s)" written)
        | Symbol_lit t -> ("y" ^ t, sprintf "Symbol(value = \"%s\")" t)
        | Variant (n, c, None) -> (sprintf "v%s.%s" n c, n ^ "." ^ c)
        | _ ->
            fail key.pos
              "The keys of a map written with [ ] are values written here, like \"apple\" or 3, so the compiler can check that none is there twice.\n\
               For keys known only when the program runs, make a List<Entry<K, V>> and use to_map(), which gives a Result."
      in
      match Hashtbl.find_opt seen id with
      | Some (first : pos) ->
          fail key.pos (sprintf "The key %s is already in this map, at line %d." shown first.line)
      | None -> Hashtbl.add seen id key.pos)
    items

(* While a value is checked against a type, a generic call can take its type arguments
   from it: in variable page: Page<Book> = Page.empty(), T is Book. *)
let expected_hint : (expr * ty) option ref = ref None

(* The type arguments found for each generic call, for the code generator. *)
let call_targs : (expr * (string * ty) list) list ref = ref []

(* Matches a type written with parameters against a known one, adding what each
   parameter stands for: List<T> against List<Book> gives T = Book. *)
let rec unify (ps : string list) sol pt at =
  match (pt, at) with
  | T_param p, _ when List.mem p ps -> if List.mem_assoc p sol then sol else (p, at) :: sol
  | T_list a, T_list b | T_set a, T_set b | T_maybe a, T_maybe b | T_async a, T_async b -> unify ps sol a b
  | T_result (a, b), T_result (c, d) | T_map (a, b), T_map (c, d) | T_entry (a, b), T_entry (c, d) ->
      unify ps (unify ps sol a c) b d
  | T_user (n, xs), T_user (m, ys) when n = m && List.length xs = List.length ys ->
      List.fold_left2 (unify ps) sol xs ys
  | T_func (_, xs, r), T_func (_, ys, r') when List.length xs = List.length ys ->
      unify ps (List.fold_left2 (fun sol (_, a) (_, b) -> unify ps sol a b) sol xs ys) r r'
  | _ -> sol

(* The type parameters of a function: those of its type, then its own. *)
let func_type_params (u : unions) (f : func) =
  (match f.owner with
   | Receiver (_, _, rty) when params_of u rty.tname <> [] -> List.map (fun (a : type_expr) -> a.tname) rty.targs
   | _ -> List.map fst f.owner_params)
  @ List.map fst f.tparams

(* A WebSocket's close: a code that means something to the other side, so it is written in the
   code, and a reason that fits. *)
let check_close_args args =
  List.iter
    (fun a ->
      match (a.arg_name, a.value.desc) with
      | "code", Int n when not (close_code_valid n) ->
          fail a.value.pos
            (sprintf "%Ld is not a code to close a WebSocket with. Use 1000 for a normal end, 1008 for a rule of yours that was broken,\n\
                      1011 for an error of the program, or your own from 4000 to 4999." n)
      | "code", Int _ -> ()
      | "code", _ -> fail a.value.pos "A close's code is a number written in the code, like 1000, so it is checked before the program runs."
      | "reason", Text [ Lit t ] when String.length t > close_reason_max ->
          fail a.value.pos (sprintf "A close's reason takes at most %d bytes, and this one takes %d." close_reason_max (String.length t))
      | _ -> ())
    args

(* The settings of a WebSocket, those written in the code. *)
let check_socket_settings args =
  let written_zero = List.exists (fun a -> a.arg_name = "value" && a.value.desc = Int 0L) in
  List.iter
    (fun a ->
      match (a.arg_name, a.value.desc) with
      | "max_message_size", Call ("FileSize", q) when written_zero q ->
          fail a.value.pos "max_message_size is the size of the largest message, from 1 byte, so it cannot be 0."
      | "ping_every", Call ("Duration", q) when written_zero q ->
          fail a.value.pos "ping_every is how long the other side may stay silent before it is asked whether it is still there, so it cannot be 0."
      | _ -> ())
    args

let quantity_example n value =
  sprintf "%s(value = %Ld, unit = %sUnit.%s)" n value n (if n = "Duration" then "Seconds" else "Bytes")

let rec infer (ctx : ctx) (env : (string * ty) list) (e : expr) : ty =
  let t = infer_desc ctx env e in
  (* A value holding a channel's receiving end, like [inbox] or Maybe.Some(value = inbox). *)
  if channel_inside t then fail e.pos channel_refusal;
  e.ty <- Some t;
  t

and infer_desc ctx env e : ty =
  match e.desc with
  | Int _ -> T_integer
  | Float _ -> T_float
  | Decimal_lit _ -> T_decimal
  | Nothing_value ->
      fail e.pos
        "Nothing is not a value, so it cannot be used here. It is what an arm with nothing to do gives, in a match that stands alone:\n\
         match printed {\n    Result.Ok -> Nothing\n    Result.Error -> Nothing\n}"
  | Symbol_lit _ -> T_symbol
  | Bytes_lit _ -> T_bytes
  | Text parts ->
      List.iter
        (function
          | Lit _ -> ()
          | Interp it -> (
              let start =
                match List.assoc_opt it.var env with Some t -> t | None -> unknown_variable ctx.unions env it.ipos it.var
              in
              let path = ref [] in
              let t =
                List.fold_left
                  (fun t f ->
                    path := t :: !path;
                    field_type ctx.unions it.ipos t f)
                  start it.fields
              in
              it.ipath <- List.rev !path;
              let shown = String.concat "." (it.var :: it.fields) in
              match t with
              | T_integer | T_string | T_float | T_decimal | T_symbol | T_boolean | T_path -> it.ity <- Some t
              | T_file | T_directory ->
                  fail it.ipos
                    (sprintf "\"%s\" is a %s, which cannot go inside \"${...}\" itself. Its path can: put it in a variable first,\n\
                              variable path: Path = %s.path(), then write ${path}." shown (show_ty t) shown)
              | T_contract c -> (
                  match List.assoc_opt "to_string" (Hashtbl.find ctx.unions.sigs_of c) with
                  | Some (false, [], T_string) -> it.ity <- Some t
                  | _ ->
                      fail it.ipos
                        (sprintf "\"%s\" is a %s, which does not promise to_string(), so it cannot go inside \"${...}\".\n\
                                  To promise it, add to the contract: to_string(): String" shown c))
              | T_bytes ->
                  fail it.ipos
                    (sprintf "\"%s\" is Bytes, which may not be a text, so it cannot go inside \"${...}\".\n\
                              Write its bytes as hexadecimal digits with %s.to_hex(), or read them as UTF-8 with\n\
                              %s.to_string(), which gives a Result." shown shown shown)
              | T_oneof n
                when List.exists
                       (fun (c, _) -> List.assoc_opt "to_string" (Hashtbl.find ctx.unions.sigs_of c) = Some (false, [], T_string))
                       (Hashtbl.find ctx.unions.decls n).uimplements ->
                  it.ity <- Some t
              | t -> (
                  match declared ctx.unions t with
                  | Some n -> (
                      match Hashtbl.find_opt ctx.methods_tbl (n, "to_string") with
                      | Some (f, [], T_string) when not f.is_async -> it.ity <- Some t
                      | Some _ ->
                          fail it.ipos
                            (sprintf "\"%s\" is %s, whose to_string() cannot write it inside \"${...}\". It must be:\n\
                                      function (%s: %s) to_string(): String { ... }"
                               shown (with_article n) (snake_of n) n)
                      | None ->
                          fail it.ipos
                            (sprintf "\"%s\" is %s, which has no to_string(), so it cannot go inside \"${...}\".\n\
                                      To choose how it reads, write:\n\
                                      function (%s: %s) to_string(): String { ... }"
                               shown (with_article n) (snake_of n) n))
                  | None ->
                      fail it.ipos
                        (sprintf "Only values with a to_string() function can go inside \"${...}\", but \"%s\" is %s."
                           shown (show_ty t)))))
        parts;
      T_string
  | Var name -> (
      match List.assoc_opt name env with
      | Some (T_func (_, params, _) as t) ->
          fail e.pos
            (sprintf "\"%s\" is a function: call it, %s(%s), or give it to a parameter or field of type %s." name name
               (String.concat ", " (List.map (fun (n, _) -> n ^ " = ...") params))
               (show_ty t))
      | Some (T_task _) ->
          fail e.pos
            (sprintf "\"%s\" is a task: it can only be awaited, with await %s. A task is awaited in the function that spawned it,\n\
                      so it cannot be returned, put in a field or a list, or given to a function." name name)
      | Some (T_list (T_task _)) ->
          fail e.pos
            (sprintf "\"%s\" is a list of tasks: it can only be awaited, all at once, with await %s.all(). A task is awaited in the\n\
                      function that spawned it, so it cannot be returned, put in a field or a list, or given to a function." name name)
      | Some t -> t
      | None -> unknown_variable ctx.unions env e.pos name)
  | Lambda _ -> not_a_value_function e.pos
  | Box (_, c) -> T_contract c
  | Widen (_, n) -> T_oneof n
  | List_lit [] ->
      fail e.pos "An empty list is written with what it will hold, like List<String>()."
  | List_lit (first :: rest) ->
      let t =
        match infer ctx env first with T_async _ -> never_awaited first.pos | t -> t
      in
      List.iter (fun item -> check ctx env item t) rest;
      T_list t
  | Call ("Test", args) ->
      let arg = named_args e.pos "Test" [ "name"; "run" ] args in
      check ctx env (arg "name") T_string;
      let f = arg "run" in
      (match f.desc with
       | Lambda { l_params = _ :: _; _ } -> fail f.pos "A test's function takes no parameters: Test.run calls it with nothing."
       | _ -> ());
      (match callback ctx env f [] with
       | T_result (T_nothing, err), _ when is_error err -> ()
       | t, _ ->
           fail f.pos
             (sprintf "A test's function returns Result<Nothing, ...> with the errors it can fail with, like\nResult<Nothing, AssertionError>: Result.Ok when it passes, an error when it fails.\nThis one returns %s."
                (show_ty t)));
      T_test
  (* Only a number written in the code: its digits are read as written, so 2.50 keeps its
     0 and 0.1 is exactly 0.1. A Float value may already have lost digits. *)
  (* Only a text written in the code, holding exactly one symbol. *)
  | Call ("Symbol", args) -> (
      let v = (named_args e.pos "Symbol" [ "value" ] args) "value" in
      match v.desc with
      | Text [ Lit text ] -> (
          match symbols_of text with
          | [ _ ] ->
              e.desc <- Symbol_lit text;
              T_symbol
          | symbols ->
              fail v.pos
                (sprintf "Symbol(value = ...) takes one character, but \"%s\" holds %d: %s.\n\
                          To cut a text into symbols, write: \"%s\".to_symbols()"
                   text (List.length symbols) (String.concat ", " symbols) text))
      | Text [] -> fail v.pos "Symbol(value = \"\") holds no character. A symbol is one character, like Symbol(value = \"é\")."
      | _ ->
          let shown = match v.desc with Var x -> x | _ -> "text" in
          fail v.pos
            (sprintf "Symbol(value = ...) takes a text written in the code, like Symbol(value = \"é\").\n%s"
               (match infer ctx env v with
                | T_string -> sprintf "To cut a text into symbols, write: %s.to_symbols()" shown
                | T_symbol -> sprintf "%s is already a Symbol: use it directly." shown
                | t -> sprintf "This is %s." (with_article (show_ty t)))))
  (* Only numbers written in the code, each from 0 to 255: Bytes(value = [104, 105]). *)
  | Call ("Bytes", args) -> (
      let v = (named_args e.pos "Bytes" [ "value" ] args) "value" in
      match v.desc with
      | List_lit items ->
          let b = Buffer.create (List.length items) in
          List.iter
            (fun (item : expr) ->
              match item.desc with
              | Int n when n >= 0L && n <= 255L -> Buffer.add_char b (Char.chr (Int64.to_int n))
              | Int n -> fail item.pos (sprintf "A byte is from 0 to 255, but this one is %Ld." n)
              | _ ->
                  fail item.pos
                    "Bytes(value = [...]) takes numbers written in the code, each from 0 to 255, like Bytes(value = [104, 105]).\n\
                     For numbers known only when the program runs, write: Bytes.from_integers(integers = ...), which gives a Result.")
            items;
          e.desc <- Bytes_lit (Buffer.contents b);
          T_bytes
      | _ ->
          let shown = match v.desc with Var x -> x | _ -> "value" in
          fail v.pos
            (sprintf "Bytes(value = ...) takes a list written in the code, like Bytes(value = [104, 105]).\n%s"
               (match infer ctx env v with
                | T_list T_integer -> sprintf "To make bytes from a List<Integer>, write: Bytes.from_integers(integers = %s), which gives a Result." shown
                | T_string -> sprintf "To get the UTF-8 bytes of a text, write: %s.to_bytes()" shown
                | T_bytes -> sprintf "%s is already Bytes: use it directly." shown
                | t -> sprintf "This is %s." (with_article (show_ty t)))))
  (* A path written in the code, checked now, so it cannot fail: Path(value = "src/main.vex"). *)
  | Call ("Path", args) -> (
      let v = (named_args e.pos "Path" [ "value" ] args) "value" in
      match v.desc with
      | Text ([] | [ Lit _ ]) ->
          let text = match v.desc with Text [ Lit t ] -> t | _ -> "" in
          if not (path_valid text) then
            fail v.pos
              (sprintf "\"%s\" is not a valid path: a path is not empty, and none of its parts is empty, so it has no \"//\" and does not end with \"/\"." text);
          T_path
      | _ ->
          let shown = match v.desc with Var x -> x | _ -> "value" in
          fail v.pos
            (sprintf "Path(value = ...) takes a text written in the code, like Path(value = \"src/main.vex\").\n%s"
               (match infer ctx env v with
                | T_string -> sprintf "For a text known only when the program runs, write: %s.to_path(), which gives a Result." shown
                | T_list T_string -> sprintf "For parts known only when the program runs, write: %s.to_path(), which gives a Result." shown
                | T_path -> sprintf "%s is already a Path: use it directly." shown
                | t -> sprintf "This is %s." (with_article (show_ty t)))))
  (* A file or a folder, named by its path. Nothing is read: making one never fails. *)
  | Call ((("File" | "Directory") as n), args) -> (
      let v = (named_args e.pos n [ "path" ] args) "path" in
      match infer ctx env v with
      | T_path -> if n = "File" then T_file else T_directory
      | T_string ->
          fail v.pos
            (sprintf "%s(path = ...) takes a Path, not a String. Write the path in the code with Path(value = \"...\"),\n\
                      or make one from a text with .to_path(), which gives a Result." n)
      | T_async _ -> never_awaited v.pos
      | t -> fail v.pos (sprintf "%s(path = ...) takes a Path, but this is %s." n (with_article (show_ty t))))
  (* A number and its unit. Like a constructor's new, one written in the code is checked here
     and gives the value itself; one known only while running gives a Result. *)
  | Call ((("Duration" | "FileSize") as n), args) -> (
      let t = if n = "Duration" then T_duration else T_file_size in
      check_args ctx env e.pos n [ ("value", T_integer); ("unit", T_enum (n ^ "Unit")) ] args;
      match (List.find (fun a -> a.arg_name = "value") args, List.find (fun a -> a.arg_name = "unit") args) with
      | { value = { desc = Int value; _ }; _ }, { value = { desc = Variant (_, unit, None); _ }; _ } -> (
          let written = sprintf "%s(value = %Ld, unit = %sUnit.%s)" n value n unit in
          match quantity_error n value unit with
          | None -> t
          | Some "OverflowError" ->
              fail e.pos
                (sprintf "%s is too %s, which holds up to %Ld %s." written
                   (if n = "Duration" then "long for a Duration" else "large for a FileSize")
                   Int64.max_int
                   (if n = "Duration" then "milliseconds (about 292 million years)" else "bytes (about 9 million terabytes)"))
          | Some _ ->
              fail e.pos (sprintf "%s is negative: a %s, from 0." written (if n = "Duration" then "duration counts time" else "size counts bytes")))
      | _ -> T_result (t, T_union (n ^ "Error")))
  | Construct ((("Duration" | "FileSize") as n), _) ->
      fail e.pos (sprintf "%s checks its values, so build it with %s(...), like %s." n n (quantity_example n 10L))
  (* An HTTP server's settings. A port written in the code is checked here; one
     known only while running is checked when the server starts. *)
  | Call ("HttpServer", args) ->
      check_args ctx env e.pos "HttpServer"
        [ ("port", T_integer); ("max_body_size", T_file_size); ("header_timeout", T_duration); ("stop_timeout", T_duration) ]
        args;
      List.iter
        (fun a ->
          match (a.arg_name, a.value.desc) with
          | "port", Int n when n < 1L || n > 65535L -> fail a.value.pos (sprintf "%Ld is not a port: a port is from 1 to 65535." n)
          | _ -> ())
        args;
      T_http_server
  (* A request to send: its URL is read when it is sent, which gives an InvalidUrlError for
     one that is not a plain HTTP address. *)
  | Call ("HttpRequest", args) ->
      check_args ctx env e.pos "HttpRequest" [ ("method", T_enum "HttpMethod"); ("url", T_string); ("body", T_bytes) ] args;
      T_http_request
  | Call ("Stop", args) ->
      check_args ctx env e.pos "Stop" [] args;
      T_stop
  (* How a WebSocket's handler ends: a code and a reason for the other side. *)
  | (Call ("WebSocketClose", args) | Construct ("WebSocketClose", args)) when Hashtbl.mem ctx.unions.types "WebSocketClose" ->
      check_args ctx env e.pos "WebSocketClose" [ ("code", T_integer); ("reason", T_string) ] args;
      check_close_args args;
      T_user ("WebSocketClose", [])
  (* A client's side: where, and the socket's settings. *)
  | (Call ("WebSocketRequest", args) | Construct ("WebSocketRequest", args)) when Hashtbl.mem ctx.unions.types "WebSocketRequest" ->
      check_args ctx env e.pos "WebSocketRequest" [ ("url", T_string); ("max_message_size", T_file_size); ("ping_every", T_duration) ] args;
      check_socket_settings args;
      websocket_request
  (* The WebSockets that hear each other: how many messages may wait for each one. *)
  | Call ("WebSocketRoom", args) -> (
      check_args ctx env e.pos "WebSocketRoom" [ ("capacity", T_integer) ] args;
      match args with
      | [ { value = { desc = Int n; _ }; _ } ] when n >= 1L -> T_web_socket_room
      | [ { value = { desc = Int n; _ }; _ } ] ->
          fail e.pos (sprintf "A room lets at least 1 message wait for each WebSocket in it, so its capacity cannot be %Ld." n)
      | [ a ] ->
          fail a.value.pos
            "A room's capacity is a number written in the code, like WebSocketRoom(capacity = 64):\n\
             it says how many messages can wait for a WebSocket that reads slowly, before it is cut."
      | _ -> assert false)
  | Call ("WebSocket", _) ->
      fail e.pos "A WebSocket is not made, it is given to a handler: HttpResponse.websocket(...) opens one on a server, and WebSocketRequest(...).open(...) one to a server."
  | Call ("Decimal", args) -> (
      let v = (named_args e.pos "Decimal" [ "value" ] args) "value" in
      let text =
        match v.desc with
        | Int n -> Int64.to_string n
        | Float (_, text) -> text
        | _ ->
            let shown = match v.desc with Var x -> x | _ -> "value" in
            fail v.pos
              (sprintf "Decimal(value = ...) takes a number written in the code, like Decimal(value = 2.50).\n%s"
                 (match infer ctx env v with
                  | T_float ->
                      sprintf "A Float may already have lost digits, so converting one says how to round:\n\
                               %s.to_decimal(scale = 2, rounding = Rounding.HalfEven)" shown
                  | T_integer -> sprintf "To convert an Integer, write: %s.to_decimal()" shown
                  | T_string -> sprintf "To read a text, write: %s.to_decimal(), which gives a Result." shown
                  | T_decimal -> sprintf "%s is already a Decimal: use it directly." shown
                  | t -> sprintf "This is %s." (with_article (show_ty t))))
      in
      match decimal_of_text text with
      | Ok (d, scale) ->
          e.desc <- Decimal_lit (d, scale);
          T_decimal
      | Error msg -> fail v.pos msg)
  (* ["apple": 1.20]: the types come from the entries. *)
  | Call ("[map]", args) -> (
      let entries = named_args e.pos "Map" [ "entries" ] args "entries" in
      match entries.desc with
      | List_lit [] ->
          fail e.pos "An empty map is written with what it will hold, like Map<String, Decimal>()."
      | _ -> (
          match infer ctx env entries with
          | T_list (T_entry (k, v)) ->
              distinct_keys entries;
              T_map (k, v)
          | _ -> assert false))
  | Method ({ desc = List_lit []; _ }, "to_set", _) ->
      fail e.pos "An empty set is written with what it will hold, like Set<String>()."
  | Empty_set t -> (
      match resolve ctx.unions t with
      | (T_set _ | T_list _) as s -> s
      | T_map _ as m -> m
      | r -> fail e.pos (sprintf "Only a List, a Map or a Set is written empty with (), not %s." (with_article (show_ty r))))
  | Call ("Map", _) ->
      fail e.pos
        "A map is written with its keys and values, like [\"apple\": 1.20], or Map<String, Decimal>() when empty.\n\
         To make one from a List<Entry<K, V>>, write: entries.to_map()"
  | Call (("Entry" | "[entry]"), args) ->
      let arg = named_args e.pos "Entry" [ "key"; "value" ] args in
      let part n = match infer ctx env (arg n) with T_async _ -> never_awaited (arg n).pos | t -> t in
      let k = part "key" in
      map_key (arg "key").pos k;
      T_entry (k, part "value")
  | Call (name, args) when is_upper name.[0] -> (
      let u = ctx.unions in
      match Hashtbl.find_opt u.types name with
      | None when Hashtbl.mem u.contracts name ->
          fail e.pos
            (sprintf "%s is a contract, so it has no values of its own. Build a value of a type that implements it: type Name implements %s { ... }"
               name name)
      | None ->
          if List.mem name builtin_types then
            fail e.pos (sprintf "%s has no constructor: its values are written directly." name)
          else fail e.pos (did_you_mean name (type_names ctx.unions) (sprintf "There is no type named %s." name))
      | Some _ -> (
          unless_broken name "new";
          match Hashtbl.find_opt ctx.ctors name with
          | Some (f, param_tys, ret) ->
              (match ctx.current with
               | Some { owner = Constructor (t, _); fname = "new"; _ } when t = name ->
                   fail e.pos
                     (sprintf
                        "Inside %s.new, %s(...) would call new again, forever. Build the value with its fields: %s { ... }"
                        name name name)
               | _ -> ());
              let params = List.map2 (fun (n, _, _) t -> (n, t)) f.params param_tys in
              let ret =
                if params_of u name = [] then (check_args ctx env e.pos name params args; ret)
                else generic_call ctx env e name (List.map fst f.owner_params) [] params ret args
              in
              (* With literals only, the compiler runs new itself: it either fails to compile
                 or proves the value valid, so the call gives the value, not a Result. *)
              if List.for_all (fun a -> is_literal a.value) args then begin
                ctx.pending := (e, name, args) :: !(ctx.pending);
                match ret with T_result (v, _) -> v | _ -> ret
              end
              else ret
          | None when params_of u name <> [] ->
              let ps = params_of u name in
              generic_call ctx env e name ps [] (Hashtbl.find u.fields_of name) (T_user (name, List.map (fun p -> T_param p) ps)) args
          | None ->
              (* No new: the type cannot reject a value, so building it cannot fail. *)
              check_args ctx env e.pos name (Hashtbl.find u.fields_of name) args;
              resolve u { tname = name; targs = []; tpos = e.pos; tfunc = None }))
  | Construct (name, args) ->
      let u = ctx.unions in
      if not (Hashtbl.mem u.types name) then fail e.pos (did_you_mean name (type_names ctx.unions) (sprintf "There is no type named %s." name));
      let home = (Hashtbl.find u.types name).tdpos.file in
      if Hashtbl.mem ctx.ctors name && ctx.self_type <> Some name && home <> e.pos.file && home <> "" then
        fail e.pos
          (sprintf
             "%s checks its values in %s.new, so build it with %s(...).\n\
              The field form %s { ... } is only allowed in %s, where %s is declared."
             name name name name (Filename.basename home) name);
      if Hashtbl.mem ctx.ctors name && ctx.self_type <> Some name then
        fail e.pos
          (sprintf
             "%s checks its values in %s.new, so build it with %s(...).\n\
              The field form %s { ... } is only allowed in the functions of %s."
             name name name name name);
      if params_of u name <> [] then
        let ps = params_of u name in
        generic_call ctx env e name ps [] (Hashtbl.find u.fields_of name) (T_user (name, List.map (fun p -> T_param p) ps)) args
      else begin
        check_args ctx env e.pos name (Hashtbl.find u.fields_of name) args;
        resolve u { tname = name; targs = []; tpos = e.pos; tfunc = None }
      end
  | Field (inner, f) -> (
      match infer ctx env inner with
      | T_async _ -> never_awaited inner.pos
      | t -> (
          match field_type ctx.unions e.pos t f with
          | T_func (_, params, _) ->
              let target = match inner.desc with Var v -> v | _ -> "value" in
              fail e.pos
                (sprintf "\"%s\" holds a function, which is only called, never read: %s.%s(%s)" f target f
                   (String.concat ", " (List.map (fun (n, _) -> n ^ " = ...") params)))
          | ft -> ft))
  | Call (name, args) when (match List.assoc_opt name env with Some (T_func _) -> true | _ -> false) -> (
      match List.assoc name env with
      | T_func (is_async, params, ret) ->
          check_args ctx env e.pos name params args;
          Hashtbl.replace parameter_calls e.pos params;
          if is_async then T_async ret else ret
      | _ -> assert false)
  | Call (name, _) ->
      if List.mem_assoc name env then fail e.pos (sprintf "\"%s\" is a variable, not a function." name)
      else
        let functions = List.filter_map (fun (n, t) -> match t with T_func _ -> Some n | _ -> None) env in
        fail e.pos (did_you_mean name functions (sprintf "There is no function named \"%s\"." name))
  | Variant (n, v, None) when Hashtbl.mem ctx.unions.enums n ->
      if not (List.mem v (variants_of ctx.unions n)) then no_variant ctx.unions e.pos n v;
      T_enum n
  | Static (n, m, args) when Hashtbl.mem ctx.statics (n, m) ->
      let f, param_tys, ret = Hashtbl.find ctx.statics (n, m) in
      if List.mem_assoc n extensible then check_extension_visible e.pos f (n ^ "." ^ m);
      let params = List.map2 (fun (pn, _, _) t -> (pn, t)) f.params param_tys in
      let ret =
        match func_type_params ctx.unions f with
        | [] -> check_args ctx env e.pos (n ^ "." ^ m) params args; ret
        | ps -> generic_call ctx env e (n ^ "." ^ m) ps [] params ret args
      in
      if f.is_async then T_async ret else ret
  (* Channel<RoomMessage>(capacity = 64): a channel holding up to that many values not
     received yet, the number written in the code. *)
  | Static_of (te, "", args) when te.tname = "Channel" -> (
      let t = allowing_channel (fun () -> resolve ctx.unions te) in
      let args = Option.value ~default:[] args in
      check_args ctx env e.pos "Channel" [ ("capacity", T_integer) ] args;
      match args with
      | [ { value = { desc = Int n; _ }; _ } ] when n >= 1L -> t
      | [ { value = { desc = Int n; _ }; _ } ] ->
          fail e.pos (sprintf "A channel holds at least 1 value waiting to be received, so its capacity cannot be %Ld." n)
      | [ a ] ->
          fail a.value.pos
            "A channel's capacity is a number written in the code, like Channel<RoomMessage>(capacity = 64):\n\
             it says how many values can wait in it, and is known before the program runs."
      | _ -> assert false)
  (* Page<Book>.empty(): a generic type's function, with its type arguments written. *)
  | Static_of (te, m, args) -> (
      let u = ctx.unions in
      let t = resolve u te in
      let shown = show_ty t in
      match t with
      | T_user (n, targs) when targs <> [] && Hashtbl.mem ctx.statics (n, m) -> (
          let f, param_tys, ret = Hashtbl.find ctx.statics (n, m) in
          match args with
          | None -> fail e.pos (sprintf "%s.%s is a function: call it with (...)." shown m)
          | Some args ->
              let params = List.map2 (fun (pn, _, _) t -> (pn, t)) f.params param_tys in
              let known = List.combine (List.map fst f.owner_params) targs in
              let ret = generic_call ctx env e (shown ^ "." ^ m) (List.map fst f.owner_params @ List.map fst f.tparams) known params ret args in
              if f.is_async then T_async ret else ret)
      | T_user _ | T_enum _ ->
          unless_broken te.tname m;
          fail e.pos
            (did_you_mean m (functions_of ctx.statics te.tname)
               (sprintf "%s has no function \"%s\". To add one, write:\nfunction %s.%s(...): Type { ... }" shown m
                  (match te.targs with [] -> te.tname | _ -> sprintf "%s<%s>" te.tname (String.concat ", " (List.map (fun _ -> "T") te.targs))) m))
      | (T_list _ | T_map _ | T_set _) when m = "empty" ->
          fail e.pos (sprintf "An empty %s is written with what it will hold: %s()" (String.lowercase_ascii te.tname) shown)
      | T_list _ | T_map _ | T_set _ ->
          fail e.pos
            (sprintf "%s has no function \"%s\" written this way. An empty %s is written with what it will hold: %s()" shown m
               (String.lowercase_ascii te.tname) shown)
      | _ -> fail e.pos (sprintf "%s has no function \"%s\" written this way." shown m))
  | Static (n, "new", _) when Hashtbl.mem ctx.unions.types n ->
      fail e.pos (sprintf "new is called through the type's name: %s(...)." n)
  | Static (n, m, _) when (Hashtbl.mem ctx.unions.types n || Hashtbl.mem ctx.unions.enums n) && not (is_upper m.[0]) ->
      unless_broken n m;
      fail e.pos
        (if Hashtbl.mem ctx.methods_tbl (n, m) then
           sprintf "%s is a function of %s values, so it is called on a value: value.%s(...)." m n m
         else
           did_you_mean m (functions_of ctx.statics n)
             (sprintf "%s has no function \"%s\". To add one, write:\nfunction %s.%s(...): Type { ... }" n m n m))
  | Static (n, v, _) when Hashtbl.mem ctx.unions.enums n ->
      if not (List.mem v (variants_of ctx.unions n)) then no_variant ctx.unions e.pos n v;
      fail e.pos
        (sprintf "%s.%s holds no value: the variants of an enumerable are only names. Write: %s.%s\n\
                  To give each case its own values, declare a type for each one and join them with a union."
           n v n v)
  | Variant (n, _, _) when not (List.mem n [ "Result"; "Boolean"; "Maybe" ]) ->
      fail e.pos (did_you_mean n (static_names ctx.unions) (sprintf "'%s' is not imported or does not exist." n))
  | Static ("Output", "log", args) ->
      if not ctx.has_output then fail e.pos "'Output' is not imported. Add: from vex import Output";
      check_args ctx env e.pos "Output.log" [ ("message", T_string) ] args;
      T_async (T_result (T_nothing, T_union "OutputError"))
  | Static ("Output", m, _) ->
      fail e.pos (did_you_mean m [ "log" ] (sprintf "Output has no function \"%s\". Available: Output.log(message = <String>)." m))
  (* The console's input, a line at a time: Maybe.None once it ended. *)
  | Static ("Input", "line", args) ->
      check_args ctx env e.pos "Input.line" [] args;
      T_async (T_result (T_maybe T_string, T_union "InputError"))
  | Static ("Input", "lines", args) ->
      check_args ctx env e.pos "Input.lines" [] args;
      T_input_reader
  | Static ("Input", m, _) -> fail e.pos (did_you_mean m [ "line"; "lines" ] (sprintf "Input has no function \"%s\". Available: Input.line(), Input.lines()." m))
  | Static ((("Duration" | "FileSize") as n), m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> show_ty t = n && name = m) methods then
           sprintf "%s is a function of %s values, so it is called on a value: %s.%s(...)." m n (if n = "Duration" then "duration" else "size") m
         else sprintf "%s has no function \"%s\". Make one with its value and its unit: %s." n m (quantity_example n 10L))
  (* Waits for a duration, while the other tasks go on. It cannot fail. *)
  | Static ("Clock", "sleep", args) ->
      check_args ctx env e.pos "Clock.sleep" [ ("duration", T_duration) ] args;
      T_async T_nothing
  | Static ("Clock", m, _) -> fail e.pos (did_you_mean m [ "sleep" ] (sprintf "Clock has no function \"%s\". Available: Clock.sleep(duration = <Duration>)." m))
  (* A handler's answer: a text, a page, a value written as JSON, or bytes of a type it names. *)
  | Static ("HttpResponse", "text", args) ->
      check_args ctx env e.pos "HttpResponse.text" [ ("status", T_enum "HttpStatus"); ("content", T_string) ] args;
      T_http_response
  | Static ("HttpResponse", "html", args) ->
      check_args ctx env e.pos "HttpResponse.html" [ ("status", T_enum "HttpStatus"); ("content", T_string) ] args;
      T_http_response
  | Static ("HttpResponse", "json", args) ->
      let arg = named_args e.pos "HttpResponse.json" [ "status"; "content" ] args in
      check ctx env (arg "status") (T_enum "HttpStatus");
      let t = infer ctx env (arg "content") in
      (match t with T_async _ -> never_awaited (arg "content").pos | _ -> ());
      (match json_refusal ctx.unions t with Some why -> fail (arg "content").pos (why ^ "\n" ^ json_hint) | None -> ());
      T_http_response
  | Static ("HttpResponse", "bytes", args) ->
      check_args ctx env e.pos "HttpResponse.bytes" [ ("status", T_enum "HttpStatus"); ("content", T_bytes); ("content_type", T_string) ] args;
      List.iter
        (fun a ->
          match (a.arg_name, a.value.desc) with
          | "content_type", Text ([] | [ Lit _ ]) ->
              let v = match a.value.desc with Text [ Lit t ] -> t | _ -> "" in
              if not (http_content_type_valid v) then
                fail a.value.pos
                  (sprintf "\"%s\" is not a content type: write a type and a subtype like \"image/png\", then any parameters after a \";\"." (String.escaped v))
          | _ -> ())
        args;
      T_http_response
  (* Takes the connection over for a WebSocket, given to its handler, once the request asked
     for one from an origin of the list. *)
  | Static ("HttpResponse", "websocket", args) ->
      if not (Hashtbl.mem ctx.unions.types "WebSocketClose") then
        fail e.pos
          "HttpResponse.websocket(...) takes a handler, an async function given the WebSocket, which ends with a WebSocketClose.\n\
           Import them: from vex import WebSocket, then from vex import WebSocketClose";
      check_args ctx env e.pos "HttpResponse.websocket"
        [ ("origins", T_list T_string); ("max_message_size", T_file_size); ("ping_every", T_duration); ("handler", websocket_handler) ]
        args;
      check_socket_settings args;
      List.iter
        (fun a ->
          match (a.arg_name, a.value.desc) with
          | "origins", List_lit items ->
              List.iter
                (fun (i : expr) ->
                  match i.desc with
                  | Text ([] | [ Lit _ ]) -> (
                      match origin_refusal (match i.desc with Text [ Lit t ] -> t | _ -> "") with Some why -> fail i.pos why | None -> ())
                  | _ -> ())
                items
          | _ -> ())
        args;
      T_http_response
  | Static ("WebSocket", m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> t = T_web_socket && name = m) methods then
           sprintf "%s is a function of WebSocket values, so it is called on a value: socket.%s(...)." m m
         else sprintf "WebSocket has no function \"%s\". A WebSocket is given to the handler of HttpResponse.websocket(...)." m)
  | Static ("WebSocketRoom", m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> t = T_web_socket_room && name = m) methods then
           sprintf "%s is a function of WebSocketRoom values, so it is called on a value: room.%s(...)." m m
         else sprintf "WebSocketRoom has no function \"%s\". Make one with WebSocketRoom(capacity = 64)." m)
  | Static ("HttpResponse", m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> t = T_http_response && name = m) methods then
           sprintf "%s is a function of HttpResponse values, so it is called on a value: response.%s(...)." m m
         else
           did_you_mean m [ "text"; "html"; "json"; "bytes"; "websocket" ] (sprintf
             "HttpResponse has no function \"%s\". Available: HttpResponse.text(status =, content =), HttpResponse.html(status =, content =),\n\
              HttpResponse.json(status =, content =), HttpResponse.bytes(status =, content =, content_type =),\n\
              HttpResponse.websocket(origins =, max_message_size =, ping_every =, handler =)." m))
  | Static ("Stop", "on_signal", args) ->
      check_args ctx env e.pos "Stop.on_signal" [] args;
      T_stop
  | Static ((("Stop" | "HttpServer" | "HttpRequest") as n), m, _) ->
      let t = List.assoc n [ ("Stop", T_stop); ("HttpServer", T_http_server); ("HttpRequest", T_http_request) ] in
      fail e.pos
        (if List.exists (fun (t', name, _, _) -> t' = t && name = m) methods then
           sprintf "%s is a function of %s values, so it is called on a value: %s.%s(...)." m n (snake_of n) m
         else
           match n with
           | "Stop" -> did_you_mean m [ "on_signal" ] (sprintf "Stop has no function \"%s\". Available: Stop.on_signal(), or Stop() for a test to call stop.now()." m)
           | "HttpServer" -> sprintf "HttpServer has no function \"%s\". Make one with HttpServer(port =, max_body_size =, header_timeout =, stop_timeout =)." m
           | _ -> sprintf "HttpRequest has no function \"%s\". Make one with HttpRequest(method =, url =, body =)." m)
  (* Random: the system's secure source. Each call gives a new value, so none is known
     while compiling. *)
  | Static ("Random", "integer", args) ->
      check_args ctx env e.pos "Random.integer" [ ("minimum", T_integer); ("maximum", T_integer) ] args;
      T_result (T_integer, T_error "EmptyRangeError")
  | Static ("Random", "decimal", args) ->
      check_args ctx env e.pos "Random.decimal" [ ("minimum", T_decimal); ("maximum", T_decimal); ("scale", T_integer) ] args;
      T_result (T_decimal, T_union "RandomDecimalError")
  | Static ("Random", "boolean", args) ->
      check_args ctx env e.pos "Random.boolean" [] args;
      T_boolean
  (* Secure random bytes, for tokens and keys: a NegativeLengthError for a length below 0. *)
  | Static ("Random", "bytes", args) ->
      check_args ctx env e.pos "Random.bytes" [ ("length", T_integer) ] args;
      T_result (T_bytes, T_error "NegativeLengthError")
  | Static ("Random", (("pick" | "shuffle") as m), args) -> (
      let l = named_args e.pos ("Random." ^ m) [ "list" ] args "list" in
      match infer ctx env l with
      | T_list t -> if m = "pick" then T_maybe t else T_list t
      | t -> fail l.pos (sprintf "Random.%s takes a List, but this is %s." m (with_article (show_ty t))))
  | Static ("Random", m, _) ->
      fail e.pos
        (did_you_mean m [ "integer"; "decimal"; "boolean"; "bytes"; "pick"; "shuffle" ] (sprintf
           "Random has no function \"%s\". Available: Random.integer(minimum =, maximum =), Random.decimal(minimum =, maximum =, scale =),\n\
            Random.boolean(), Random.bytes(length =), Random.pick(list =), Random.shuffle(list =)." m))
  | Static ("Test", "run", args) ->
      check ctx env ((named_args e.pos "Test.run" [ "tests" ] args) "tests") (T_list T_test);
      (* It prints each test, then gives the exit code: 0 when every test passed. *)
      T_async T_exit_code
  | Static ("Test", m, _) -> fail e.pos (did_you_mean m [ "run" ] (sprintf "Test has no function \"%s\". Available: Test.run(tests = <List<Test>>)." m))
  | Static ("Assert", (("true" | "false") as m), args) ->
      check ctx env ((named_args e.pos ("Assert." ^ m) [ "value" ] args) "value") T_boolean;
      T_result (T_nothing, T_error "AssertionError")
  | Static ("Assert", "fail", args) ->
      check ctx env ((named_args e.pos "Assert.fail" [ "message" ] args) "message") T_string;
      T_result (T_nothing, T_error "AssertionError")
  | Static ("Assert", "equal", args) ->
      let arg = named_args e.pos "Assert.equal" [ "actual"; "expected" ] args in
      let t = infer ctx env (arg "actual") in
      (match t with
       | T_integer | T_float | T_decimal | T_symbol | T_bytes | T_string | T_boolean | T_duration -> ()
       | T_enum _ | T_user _ | T_oneof _ | T_list _ | T_maybe _ | T_map _ | T_entry _ | T_set _ -> comparable ctx.unions (arg "actual").pos t
       | T_async _ -> never_awaited (arg "actual").pos
       | t ->
           fail (arg "actual").pos
             (sprintf "Assert.equal compares Integer, Float, Decimal, Symbol, Bytes, String, Boolean, Duration, lists, maps, sets, Maybe, declared types or enumerable values, not %s." (show_ty t)));
      check ctx env (arg "expected") t;
      T_result (T_nothing, T_error "AssertionError")
  | Static ("Assert", m, _) ->
      fail e.pos
        (did_you_mean m [ "true"; "false"; "equal"; "fail" ] (sprintf "Assert has no function \"%s\". Available: Assert.true(value =), Assert.false(value =), Assert.equal(actual =, expected =), Assert.fail(message =)." m))
  (* A symbol from its code points: 🇫🇷 is [127467, 127479]. *)
  | Static ("Symbol", "from_codes", args) ->
      check ctx env ((named_args e.pos "Symbol.from_codes" [ "codes" ] args) "codes") (T_list T_integer);
      T_result (T_symbol, T_error "ConversionError")
  (* Bytes from numbers known when the program runs: a ConversionError for one that is not
     from 0 to 255. *)
  | Static ("Bytes", "from_integers", args) ->
      check ctx env ((named_args e.pos "Bytes.from_integers" [ "integers" ] args) "integers") (T_list T_integer);
      T_result (T_bytes, T_error "ConversionError")
  (* A path from its parts: ["tests", "a.txt"] is tests/a.txt. *)
  | Static ("Path", "from_parts", args) ->
      check ctx env ((named_args e.pos "Path.from_parts" [ "parts" ] args) "parts") (T_list T_string);
      T_result (T_path, T_error "InvalidPathError")
  | Static ((("Path" | "File" | "Directory" | "LineReader" | "Line" | "FileWriter" | "InputReader" | "InputLine") as n), m, _) ->
      let t =
        List.assoc n
          [ ("Path", T_path); ("File", T_file); ("Directory", T_directory); ("LineReader", T_line_reader);
            ("Line", T_line); ("FileWriter", T_file_writer); ("InputReader", T_input_reader); ("InputLine", T_input_line) ]
      in
      fail e.pos
        (if List.exists (fun (t', name, _, _) -> t' = t && name = m) methods then
           sprintf "%s is a function of %s values, so it is called on a value: %s.%s(...)." m n (snake_of n) m
         else
           match n with
           | "Path" -> did_you_mean m [ "from_parts" ] (sprintf "Path has no function \"%s\". Available: Path.from_parts(parts = <List<String>>), or Path(value = \"src/main.vex\")." m)
           | "LineReader" -> sprintf "LineReader has no function \"%s\". A LineReader comes from file.lines()." m
           | "Line" -> sprintf "Line has no function \"%s\". A Line comes from reader.next()." m
           | "FileWriter" -> sprintf "FileWriter has no function \"%s\". A FileWriter comes from file.writer()." m
           | "InputReader" -> sprintf "InputReader has no function \"%s\". An InputReader comes from Input.lines()." m
           | "InputLine" -> sprintf "InputLine has no function \"%s\". An InputLine comes from reader.next()." m
           | _ -> sprintf "%s has no function \"%s\". Make one with %s(path = <Path>), then call its functions on it." n m n)
  | Static ("Bytes", m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> t = T_bytes && name = m) methods then
           sprintf "%s is a function of Bytes values, so it is called on a value: bytes.%s(...)." m m
         else did_you_mean m [ "from_integers" ] (sprintf "Bytes has no function \"%s\". Available: Bytes.from_integers(integers = <List<Integer>>), or Bytes(value = [104, 105])." m))
  | Static ("Symbol", m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> t = T_symbol && name = m) methods then
           sprintf "%s is a function of Symbol values, so it is called on a value: symbol.%s(...)." m m
         else did_you_mean m [ "from_codes" ] (sprintf "Symbol has no function \"%s\". Available: Symbol.from_codes(codes = <List<Integer>>), or Symbol(value = \"é\")." m))
  | Static (target, m, _) when Hashtbl.mem ctx.unions.contracts target ->
      fail e.pos
        (sprintf "%s is a contract, so its functions are called on a value: give a %s as a parameter, then call value.%s(...)."
           target target m)
  | Static (target, _, _) -> 
      fail e.pos (did_you_mean target (static_names ctx.unions) (sprintf "'%s' is not imported or does not exist." target))
  (* text.parse_json<Book>(): the text read as JSON into the type written, and
     request.json<Book>() or response.json<Book>(), the body read the same way, once its
     content type says it is JSON. Once checked, it is a Method, whose type, like
     Result<Book, JsonError>, says which type to read. *)
  | Method_of (receiver, (("parse_json" | "json") as m), targs, args) -> (
      let example = if m = "json" then "request.json<Book>()" else "text.parse_json<Book>()" in
      (match (infer ctx env receiver, m) with
       | T_string, "parse_json" | (T_http_request | T_http_response), "json" -> ()
       | T_async _, _ -> fail receiver.pos "This call is async and is never awaited, so it never runs. Write: (await ...).function(...)"
       | (T_http_request | T_http_response as t), _ ->
           fail e.pos (sprintf "parse_json reads a String, but this is %s. To read its body, write: json<Book>()" (with_article (show_ty t)))
       | T_string, _ -> fail e.pos "json reads the body of an HttpRequest or an HttpResponse. To read a String, write: text.parse_json<Book>()"
       | t, "parse_json" -> fail e.pos (sprintf "parse_json reads a String, but this is %s." (with_article (show_ty t)))
       | t, _ -> fail e.pos (sprintf "json reads the body of an HttpRequest or an HttpResponse, but this is %s." (with_article (show_ty t))));
      let (_ : string -> expr) = named_args e.pos m [] args in
      match targs with
      | [ te ] ->
          let t = resolve ctx.unions te in
          (match json_refusal ctx.unions t with Some why -> fail te.tpos (why ^ "\n" ^ json_hint) | None -> ());
          e.desc <- Method (receiver, m, args);
          T_result (t, T_union (if m = "json" then "JsonBodyError" else "JsonError"))
      | _ -> fail e.pos (sprintf "%s reads one type, written after its name: %s" m example))
  | Method_of (_, m, _, _) ->
      fail e.pos
        (did_you_mean m [ "parse_json"; "json" ] @@ sprintf "%s takes no type written after its name: only parse_json<Type>() and json<Type>() do. The types of other functions come from their arguments, or from where the value goes." m)
  | Method (receiver, m, args) -> (
      let t =
        match infer ctx env receiver with
        | T_async _ -> fail receiver.pos "This call is async and is never awaited, so it never runs. Write: (await ...).function(...)"
        | t -> t
      in
      let target = match receiver.desc with Var v -> v | _ -> show_ty t in
      (* A union that keeps a contract has its functions: the value is given as the
         contract, which runs the function of the type it really is. *)
      let t =
        match t with
        | T_oneof n when m <> "equals" -> (
            let promised =
              List.find_opt
                (fun (c, _) -> List.mem_assoc m (Hashtbl.find ctx.unions.sigs_of c))
                (Hashtbl.find ctx.unions.decls n).uimplements
            in
            match promised with
            | Some (c, _) ->
                let inner = { receiver with ty = Some t; desc = receiver.desc } in
                receiver.desc <- Box (inner, c);
                receiver.ty <- Some (T_contract c);
                T_contract c
            | None -> t)
        | t -> t
      in
      match t with
      | T_param p ->
          fail e.pos
            (sprintf "%s stands for any type, so its values have no functions here: they can be stored, passed and given back.\n\
                      Constraints on type parameters, to say what %s must have, come later." p p)
      (* Every type with a JSON form has to_json(), written in one line, with no spaces. *)
      | _ when m = "to_json" ->
          let (_ : string -> expr) = named_args e.pos (target ^ ".to_json") [] args in
          (match json_refusal ctx.unions t with Some why -> fail e.pos (why ^ "\n" ^ json_hint) | None -> ());
          T_string
      | T_string when m = "parse_json" && args = [] && (match e.ty with Some (T_result _) -> true | _ -> false) -> Option.get e.ty
      | T_string when m = "parse_json" ->
          fail e.pos "parse_json reads the text into a type, written after its name: text.parse_json<Book>()"
      | (T_http_request | T_http_response) when m = "json" && args = [] && (match e.ty with Some (T_result _) -> true | _ -> false) -> Option.get e.ty
      | T_http_request when m = "json" -> fail e.pos "json reads the body into a type, written after its name: request.json<Book>()"
      | T_http_response when m = "json" -> fail e.pos "json reads the body into a type, written after its name: response.json<Book>()"
      | (T_enum _ | T_user _ | T_oneof _ | T_list _ | T_map _ | T_entry _ | T_set _) when m = "equals" ->
          check ctx env ((named_args e.pos (target ^ ".equals") [ "value" ] args) "value") t;
          comparable ctx.unions e.pos t;
          T_boolean
      | T_contract n -> (
          let sigs = Hashtbl.find ctx.unions.sigs_of n in
          match List.assoc_opt m sigs with
          | Some (is_async, params, ret) ->
              check_args ctx env e.pos (target ^ "." ^ m) params args;
              if is_async then T_async ret else ret
          | None when m = "equals" ->
              fail e.pos
                (sprintf "Values of the contract %s cannot be compared: two of them can be of different types." n)
          | None ->
              fail e.pos
                (did_you_mean m (List.map fst sigs)
                   (sprintf "The contract %s has no function \"%s\". It promises: %s." n m
                      (String.concat ", " (List.map (fun (name, s) -> show_sig name s) sigs)))))
      (* A channel's receiving end gives the next value sent, waiting for one up to its
         limit, which is always written (until default values come in 0.4). *)
      | T_channel item -> (
          match m with
          | "receive" ->
              check ctx env ((named_args e.pos (target ^ ".receive") [ "within" ] args) "within") T_duration;
              T_async (T_result (item, T_error "TimeoutError"))
          | "sender" ->
              let (_ : string -> expr) = named_args e.pos (target ^ ".sender") [] args in
              T_sender item
          | _ ->
              fail e.pos
                (did_you_mean m [ "receive"; "sender" ] (sprintf "A Channel has no function \"%s\". It has: receive(within = ...), to wait for the next value, and sender(), to give others a Sender." m)))
      (* Waits while the channel is full, up to its limit, then puts the value in it. *)
      | T_sender item -> (
          match m with
          | "send" ->
              let arg = named_args e.pos (target ^ ".send") [ "value"; "within" ] args in
              check ctx env (arg "value") item;
              check ctx env (arg "within") T_duration;
              T_async (T_result (T_nothing, T_error "TimeoutError"))
          | _ -> fail e.pos (did_you_mean m [ "send" ] (sprintf "A Sender has no function \"%s\". It has: send(value = ..., within = ...)." m)))
      | T_list item -> list_method ctx env e (target ^ "." ^ m) item m args
      | T_map (k, v) -> map_method ctx env e (target ^ "." ^ m) k v m args
      | T_set t -> set_method ctx env e (target ^ "." ^ m) t m args
      (* A Maybe is read with a match, never unwrapped or compared by a function. *)
      | T_maybe inner ->
          fail e.pos
            (did_you_mean m [ "to_json" ]
               (sprintf "A Maybe has no function \"%s\".\nTo see what it holds, match it: Maybe.Some(value: %s) -> ... Maybe.None -> ..." m (show_ty inner)))
      | t when is_error t && m = "message" && declared ctx.unions t = None ->
          (* Every error describes itself: built-in ones with a built-in text. *)
          let (_ : string -> expr) = named_args e.pos (target ^ ".message") [] args in
          T_string
      (* A built-in enumerable's own functions, like status.code(). *)
      | T_enum _ when List.exists (fun (r, name, _, _) -> r = t && name = m) methods ->
          let _, _, params, ret = List.find (fun (r, name, _, _) -> r = t && name = m) methods in
          check_args ctx env e.pos (target ^ "." ^ m) params args;
          ret
      (* Opens a WebSocket, given to a handler, whose result open gives. *)
      | t when t = websocket_request && not (Hashtbl.mem ctx.methods_tbl ("WebSocketRequest", m)) ->
          if m <> "open" then
            fail e.pos (did_you_mean m [ "open" ] (sprintf "A WebSocketRequest has no function \"%s\". It has: open(within = <Duration>, handler = async function (socket: WebSocket): ... { ... })." m));
          let arg = named_args e.pos (target ^ ".open") [ "within"; "handler" ] args in
          check ctx env (arg "within") T_duration;
          let handler = arg "handler" in
          let ret =
            match handler.desc with
            | Lambda l -> resolve ctx.unions l.l_ret
            | _ -> (
                match infer ctx env handler with
                | T_func (_, _, ret) -> ret
                | t -> fail handler.pos (sprintf "open takes a handler, an async function given the WebSocket, but this is %s." (with_article (show_ty t))))
          in
          check ctx env handler (T_func (true, [ ("socket", T_web_socket) ], ret));
          T_async (T_result (ret, T_union "WebSocketConnectError"))
      | _ ->
      match declared ctx.unions t with
      | Some n -> (
          match Hashtbl.find_opt ctx.methods_tbl (n, m) with
          | Some (f, param_tys, ret) ->
              let params = List.map2 (fun (pn, _, _) pt -> (pn, pt)) f.params param_tys in
              let targs = match t with T_user (_, a) -> a | _ -> [] in
              let rparams = match f.owner with Receiver (_, _, rty) when targs <> [] -> List.map (fun (a : type_expr) -> a.tname) rty.targs | _ -> [] in
              let ret =
                match (rparams, f.tparams) with
                | [], [] -> check_args ctx env e.pos (target ^ "." ^ m) params args; ret
                | _ -> generic_call ctx env e (target ^ "." ^ m) (rparams @ List.map fst f.tparams) (List.combine rparams targs) params ret args
              in
              if f.is_async then T_async ret else ret
          | None when (match List.assoc_opt m (match t with T_user (_, a) -> fields_of_t ctx.unions n a | _ -> Option.value ~default:[] (Hashtbl.find_opt ctx.unions.fields_of n)) with
                       | Some (T_func _) -> true
                       | _ -> false) -> (
              match List.assoc m (match t with T_user (_, a) -> fields_of_t ctx.unions n a | _ -> Hashtbl.find ctx.unions.fields_of n) with
              | T_func (is_async, params, ret) ->
                  check_args ctx env e.pos (target ^ "." ^ m) params args;
                  if is_async then T_async ret else ret
              | _ -> assert false)
          | None ->
              if List.mem_assoc m (Option.value ~default:[] (Hashtbl.find_opt ctx.unions.fields_of n)) then
                fail e.pos (sprintf "\"%s\" is a field, not a function. Write it without (): %s.%s" m target m)
              else begin
                unless_broken n m;
                fail e.pos
                  (did_you_mean m (value_functions ctx t)
                     (sprintf "%s has no function \"%s\". Add one: function (%s: %s) %s(...): Type { ... }" n m
                        (snake_of n) n m))
              end)
      | None when (match extended_name t with Some n -> Hashtbl.mem ctx.methods_tbl (n, m) | None -> false) ->
          let n = Option.get (extended_name t) in
          let f, param_tys, ret = Hashtbl.find ctx.methods_tbl (n, m) in
          check_extension_visible e.pos f m;
          let params = List.map2 (fun (pn, _, _) pt -> (pn, pt)) f.params param_tys in
          check_args ctx env e.pos (target ^ "." ^ m) params args;
          if f.is_async then T_async ret else ret
      | None ->
      let available = List.filter (fun (rt, _, _, _) -> rt = t) methods in
      match List.find_opt (fun (_, name, _, _) -> name = m) available with
      | Some (_, _, params, result) ->
          check_args ctx env e.pos (target ^ "." ^ m) params args;
          (* A scale written directly is checked now; another one when the program runs. *)
          List.iter
            (fun a ->
              match a.value.desc with
              | Int n when a.arg_name = "scale" && (n < 0L || n > Int64.of_int max_scale) ->
                  fail a.value.pos
                    (sprintf "A Decimal keeps from 0 to %d digits after the dot, so the scale cannot be %Ld." max_scale n)
              | _ -> ())
            args;
          if t = T_web_socket && m = "close" then check_close_args args;
          result
      | None when available = [] -> (
          match t with
          | T_oneof n ->
              let promised = List.concat_map (fun (c, _) -> Hashtbl.find ctx.unions.sigs_of c) (Hashtbl.find ctx.unions.decls n).uimplements in
              fail e.pos
                (if promised = [] then
                   sprintf "%s is a union, so it has no functions of its own: match it on its types first.\n\
                            To call the same function on each of its types, make them implement a contract, then: union %s implements Contract { ... }" n n
                 else
                   did_you_mean m (List.map fst promised @ value_functions ctx t)
                     (sprintf "%s is a union, so its functions are those of its contracts: %s.\n\
                               For another one, match it on its types first." n
                        (String.concat ", " (List.sort_uniq compare (List.map (fun (m, _) -> m ^ "()") promised)))))
          | t when is_error t ->
              fail e.pos
                (did_you_mean m [ "message" ]
                   (sprintf "%s has no function \"%s\". It has: message()." (String.capitalize_ascii (with_article (show_ty t))) m))
          | _ -> fail e.pos (sprintf "A value of type %s has no functions." (show_ty t)))
      | None ->
          (match extended_name t with Some n -> unless_broken n m | None -> ());
          let show (_, name, params, _) =
            sprintf "%s(%s)" name
              (String.concat ", " (List.map (fun (p, pt) -> sprintf "%s = <%s>" p (show_ty pt)) params))
          in
          fail e.pos
            (did_you_mean m (value_functions ctx t)
            @@ sprintf "%s has no function \"%s\". It has: %s.%s"
               (String.capitalize_ascii (with_article (show_ty t)))
               m
               (String.concat ", " (List.map show available))
               (match extended_name t with
                | Some n ->
                    sprintf "\nTo add one, write in %s.vex: function (%s: %s) %s(...): Type { ... }" n (snake_of n) n m
                | None -> "")))
  | Variant ("Boolean", v, payload) ->
      if v <> "True" && v <> "False" then
        fail e.pos (did_you_mean v [ "True"; "False" ] (sprintf "'Boolean.%s' does not exist. Use Boolean.True or Boolean.False." v));
      (match payload with
       | Some p -> fail p.pos (sprintf "Boolean.%s takes no value." v)
       | None -> ());
      T_boolean
  | Variant ("Maybe", "Some", Some p) -> (
      match infer ctx env p with T_async _ -> never_awaited p.pos | t -> T_maybe t)
  | Variant ("Maybe", "Some", None) -> fail e.pos "Maybe.Some needs a value. Write: Maybe.Some(value = ...)"
  | Variant ("Maybe", "None", Some p) -> fail p.pos "Maybe.None holds no value. Write: Maybe.None"
  | Variant ("Maybe", "None", None) ->
      fail e.pos
        "The compiler cannot tell what this Maybe holds here. Give it a type, for example: variable nickname: Maybe<String> = Maybe.None"
  | Variant ("Maybe", v, _) -> 
      fail e.pos (did_you_mean v [ "Some"; "None" ] (sprintf "'Maybe.%s' does not exist. Use Maybe.Some(value = ...) or Maybe.None." v))
  | Variant _ ->
      fail e.pos
        "The compiler cannot tell which Result type this is here. Put it in a place with a known type, for example: variable x: Result<Integer, OverflowError> = ..."
  | Await inner -> (
      if not ctx.async_ok then
        fail e.pos
          (match ctx.current with
           | Some f ->
               sprintf "'await' can only be used inside an async function. Declare it: async function %s(...)"
                 (if f.fname = "anonymous" then "" else f.fname)
           | None -> "'await' cannot be used here.");
      match inner.desc with
      (* A task, or a list of tasks all at once: what the tasks give. *)
      | Var x when (match List.assoc_opt x env with Some (T_task _) -> true | _ -> false) -> (
          match List.assoc x env with
          | T_task t as tt -> inner.ty <- Some tt; t
          | _ -> assert false)
      (* A task with a limit: what it gives, or a TimeoutError once the limit is over, the
         task then cancelled. Written like a call, task(within = ...), it is kept as a
         function "within" of the task. *)
      | (Call (x, args) | Method ({ desc = Var x; _ }, "within", args))
        when (match List.assoc_opt x env with Some (T_task _) -> true | _ -> false) -> (
          match List.assoc x env with
          | T_task t as tt ->
              check ctx env ((named_args inner.pos (x ^ "(...)") [ "within" ] args) "within") T_duration;
              let rt = T_result (t, T_error "TimeoutError") in
              inner.desc <- Method ({ desc = Var x; pos = inner.pos; range = inner.range; ty = Some tt }, "within", args);
              inner.ty <- Some (T_async rt);
              rt
          | _ -> assert false)
      | Method (({ desc = Var x; _ } as v), m, args) when (match List.assoc_opt x env with Some (T_list (T_task _)) -> true | _ -> false) -> (
          if m <> "all" || args <> [] then
            fail inner.pos (sprintf "A list of tasks can only be awaited all at once, with await %s.all()." x);
          match List.assoc x env with
          | T_list (T_task t) as lt ->
              v.ty <- Some lt;
              inner.ty <- Some (T_async (T_list t));
              T_list t
          | _ -> assert false)
      | _ -> (
          match infer ctx env inner with
          | T_async t -> t
          | t -> fail inner.pos (sprintf "Only an async call can be awaited, but this is %s." (show_ty t))))
  | Spawn inner -> (
      match infer ctx env inner with
      | T_async t -> T_task t
      | t ->
          fail inner.pos
            (sprintf "spawn starts an async call as a task, which goes on while this function does, but this is %s.\n\
                      Call it directly, without spawn." (show_ty t)))
  | Again inner ->
      let f =
        match ctx.current with
        | None -> fail e.pos "'again' runs a function again, as a loop, so it can only be used inside a function."
        | Some f when f.owner = Free ->
            fail e.pos
              "'again' runs the function it is written in again, so it cannot be used in an anonymous function."
        | Some f -> f
      in
      let call =
        match inner.desc with
        | Await call -> call
        | _ when f.is_async ->
            fail inner.pos
              (sprintf "%s is async, so its next round is awaited like any async call: return again await ..."
                 (String.capitalize_ascii (fn_label f)))
        | _ -> inner
      in
      let t = infer ctx env inner in
      if not (calls_itself f env call) then
        fail call.pos
          (sprintf
             "'again' runs %s again, as a loop, so it can only call that function itself, on a value of the same type%s."
             (fn_label f)
             (if f.tparams <> [] || f.owner_params <> [] then " and with the same types" else ""));
      t
  | Try inner -> (
      let f =
        match ctx.current with
        | None ->
            fail e.pos
              "'try' cannot be used at the top level. Handle the Result with 'match' and return an exit code."
        | Some f -> f
      in
      let caller_err =
        match ctx.ret_ty with
        | T_result (_, err) -> err
        | t ->
            fail e.pos
              (sprintf "'try' can only be used in a function that returns a Result, but %s returns %s."
                 (fn_label f) (show_ty t))
      in
      match infer ctx env inner with
      | T_result (v, err) ->
          let u = ctx.unions in
          let missing = minus (leaves u err) (leaves u caller_err) in
          if missing <> [] then begin
            let missing =
              match err with
              | T_union n when List.length missing > 3 -> [ n ]
              | _ -> name_errors u err missing
            in
            let together = List.sort_uniq compare (leaves u err @ leaves u caller_err) in
            let builtin_fit =
              List.find_opt (fun (_, l) -> List.sort_uniq compare l = together) builtin_unions
            in
            let fix =
              match (caller_err, builtin_fit) with
              | _, Some (n, _) -> sprintf "Return Result<..., %s>, the built-in union of both, or handle this error with 'match'." n
              | T_union n, _ when not (List.mem_assoc n builtin_unions) ->
                  sprintf "Add %s to the union %s, or handle this error with 'match'." (and_list missing) n
              | _, _ ->
                  let name = union_name_for (if f.fname = "anonymous" then "total" else f.fname) in
                  sprintf "Handle this error with 'match', or declare a union that holds both and return Result<..., %s>:\nunion %s {\n%s}"
                    name name
                    (String.concat "" (List.map (fun m -> "    " ^ m ^ "\n") (show_ty caller_err :: missing)))
            in
            fail e.pos
              (sprintf "This 'try' can pass on %s, but %s can only fail with %s.\n%s"
                 (and_list missing) (fn_label f) (show_full u caller_err) fix)
          end;
          v
      | T_async _ ->
          fail inner.pos "This call is async and is never awaited, so it never runs. Write: try await ..."
      | t -> fail inner.pos (sprintf "Only a Result can be tried, but this is %s." (show_ty t)))
  | Match (scrutinee, arms) -> check_match ctx env e scrutinee arms None

and check (ctx : ctx) env (e : expr) (expected : ty) : unit =
  (match (e.desc, expected) with
   | Call ("[map]", [ { value = { desc = List_lit []; _ }; _ } ]), T_map _ ->
       fail e.pos (sprintf "An empty map is written with what it will hold: %s()" (show_ty expected))
   | Call ("[map]", args), T_map (k, v) ->
       let entries = named_args e.pos "Map" [ "entries" ] args "entries" in
       check ctx env entries (T_list (T_entry (k, v)));
       distinct_keys entries
   | Call (("Entry" | "[entry]"), args), T_entry (k, v) ->
       let arg = named_args e.pos "Entry" [ "key"; "value" ] args in
       check ctx env (arg "key") k;
       check ctx env (arg "value") v
   | _, T_func (is_async, params, ret) ->
       (* The same parameter names and types, in the same order, and the same result. *)
       let shown = show_ty expected in
       let mismatch why = fail e.pos (sprintf "Expected %s, but %s." shown why) in
       let compare given_params given_ret given_async =
         if List.map fst given_params <> List.map fst params then
           mismatch
             (sprintf "this function's parameters are (%s): the names must be the same, in the same order"
                (String.concat ", " (List.map fst given_params)));
         List.iter2
           (fun (n, t) (_, t') ->
             if t <> t' then mismatch (sprintf "its parameter \"%s\" is %s, not %s" n (show_ty t) (show_ty t')))
           given_params params;
         if not (subtype ctx.unions given_ret ret) then mismatch (sprintf "this function returns %s" (show_ty given_ret));
         if given_async <> is_async then
           mismatch (if given_async then "this function is async" else "this function is not async")
       in
       (match e.desc with
        | Lambda l ->
            compare
              (List.map (fun (n, _, te) -> (n, resolve ctx.unions te)) l.l_params)
              (resolve ctx.unions l.l_ret) l.l_async;
            ignore (callback ctx env e (List.map snd params))
        | Var n when (match List.assoc_opt n env with Some (T_func _) -> true | _ -> false) -> (
            match List.assoc n env with
            | T_func (a, ps, r) -> compare ps r a
            | _ -> assert false)
        | _ ->
            fail e.pos
              (sprintf "Expected %s: give a function written here, like %s { ... }" shown
                 shown));
       e.ty <- Some expected
   | Int n, T_exit_code ->
       if n < 0L || n > 255L then
         fail e.pos (sprintf "%Ld is not a valid exit code. It must be between 0 and 255." n)
   | Variant ("Result", variant, payload), T_result (vt, et) -> (
       match (variant, payload) with
       | "Ok", None ->
           if vt <> T_nothing then
             fail e.pos (sprintf "Result.Ok needs %s value here. Write: Result.Ok(value = ...)" (with_article (show_ty vt)))
       | "Ok", Some p ->
           if vt = T_nothing then
             fail p.pos "This Result carries Nothing, so Result.Ok takes no value. Write: Result.Ok";
           check ctx env p vt
       | "Error", Some p -> check ctx env p et
       | "Error", None ->
           fail e.pos
             "Result.Error needs an error value, for example one bound in a match arm: Result.Error(value = error)"
       | v, _ -> 
           fail e.pos (did_you_mean v [ "Ok"; "Error" ] (sprintf "'Result.%s' does not exist. Use Result.Ok or Result.Error." v)))
   | Variant ("Result", _, _), t ->
       fail e.pos (sprintf "Expected %s, but this is a Result." (show_ty t))
   | Variant ("Maybe", "Some", Some p), T_maybe t -> check ctx env p t
   | Variant ("Maybe", "None", None), T_maybe _ -> ()
   | Nothing_value, T_maybe _ -> fail e.pos "Nothing is not a value. For a value that is absent, write: Maybe.None"
   | Variant ("Maybe", _, _), T_maybe _ -> ignore (infer ctx env e)
   | Variant ("Maybe", _, _), t -> fail e.pos (sprintf "Expected %s, but this is a Maybe." (show_ty t))
   | Variant (enum, variant, _), _ when enum = "Result" ->
       fail e.pos (sprintf "'%s.%s' is not a variant of Result." enum variant)
   | Match (scrutinee, arms), _ -> ignore (check_match ctx env e scrutinee arms (Some expected))
   | List_lit [], T_list _ -> fail e.pos (sprintf "An empty list is written with what it will hold: %s()" (show_ty expected))
   | List_lit items, T_list t -> List.iter (fun item -> check ctx env item t) items
   | List_lit [], t -> fail e.pos (sprintf "Expected %s, but this is an empty list." (show_full ctx.unions t))
   | _ -> (
       expected_hint := Some (e, expected);
       let t = infer ctx env e in
       let u = ctx.unions in
       match (t, expected) with
       | _, T_oneof n when t <> expected && type_leaves u t <> [] && subset (type_leaves u t) (leaves u expected) ->
           (* The value keeps its own type inside, so a match finds it again. *)
           let inner = { e with ty = Some t } in
           (match List.assq_opt e !call_targs with Some s -> call_targs := (inner, s) :: !call_targs | None -> ());
           e.desc <- Widen (inner, n)
       | _, T_contract c when implements u t c ->
           (* The value keeps its own type inside, so its functions are found when called. *)
           let inner = { e with ty = Some t } in
           (match List.assq_opt e !call_targs with Some s -> call_targs := (inner, s) :: !call_targs | None -> ());
           e.desc <- Box (inner, c)
       | _ ->
       if not (subtype u t expected) then
         match (t, expected) with
         | T_async _, _ -> never_awaited e.pos
         | (T_user (n, _) | T_error n), T_contract c when Hashtbl.mem u.types n ->
             fail e.pos
               (sprintf "Expected %s, but this is %s, which does not implement it.\nTo promise it, write: type %s implements %s { ... }"
                  c n n (String.concat ", " (List.map fst (Hashtbl.find u.types n).implements @ [ c ])))
         | T_enum n, T_contract c when Hashtbl.mem u.enums n ->
             fail e.pos
               (sprintf "Expected %s, but this is %s, which does not implement it.\nTo promise it, write: enumerable %s implements %s { ... }"
                  c n n (String.concat ", " (List.map fst (Hashtbl.find u.enums n).uimplements @ [ c ])))
         | T_oneof n, T_contract c ->
             fail e.pos
               (sprintf "Expected %s, but this is %s, which does not implement it.\nTo promise it, write: union %s implements %s { ... }\n\
                         Each of its types must implement %s too."
                  c n n (String.concat ", " (List.map fst (Hashtbl.find u.decls n).uimplements @ [ c ])) c)
         | (T_list a, T_list (T_contract c) | T_maybe a, T_maybe (T_contract c)) when implements u a c ->
             fail e.pos
               (sprintf "Expected %s, but this is %s. Only a single value is given as its contract.\nGive this one the type %s where it is made."
                  (show_ty expected) (show_ty t) (show_ty expected))
         | (T_list a, T_list (T_oneof n) | T_maybe a, T_maybe (T_oneof n))
           when type_leaves u a <> [] && subset (type_leaves u a) (leaves u (T_oneof n)) ->
             fail e.pos
               (sprintf "Expected %s, but this is %s. Only a single value is given as its union.\nGive this one the type %s where it is made."
                  (show_ty expected) (show_ty t) (show_ty expected))
         | _, T_exit_code ->
             fail e.pos
               "The console platform requires the program to return an exit code: a number from 0 to 255, written directly."
         | T_string, T_symbol when (match e.desc with Text [ Lit _ ] -> true | _ -> false) ->
             fail e.pos
               (sprintf "Expected Symbol, but this is a String. Texts are never converted: write Symbol(value = %s)"
                  (match e.desc with Text [ Lit l ] -> "\"" ^ l ^ "\"" | _ -> ""))
         | (T_integer | T_float), T_decimal when (match e.desc with Int _ | Float _ -> true | _ -> false) ->
             fail e.pos
               (sprintf "Expected Decimal, but this is %s. Numbers are never converted: write Decimal(value = %s)"
                  (with_article (show_ty t))
                  (match e.desc with Int n -> Int64.to_string n | Float (_, text) -> text | _ -> ""))
         | T_integer, (T_duration | T_file_size) ->
             fail e.pos
               (sprintf "Expected %s, but this is an Integer. A number alone does not say its unit, so write it too: %s" (show_ty expected)
                  (match e.desc with
                   | Int n -> quantity_example (show_ty expected) n
                   | _ -> sprintf "%s(value = ..., unit = %sUnit.%s)" (show_ty expected) (show_ty expected) (if expected = T_duration then "Seconds" else "Bytes")))
         | T_integer, T_float when (match e.desc with Int _ -> true | _ -> false) ->
             fail e.pos
               (sprintf "Expected Float, but this is an Integer. Numbers are never converted: write %s.0"
                  (match e.desc with Int n -> Int64.to_string n | _ -> ""))
         | _, T_result (v, _) when subtype u t v && (match e.desc with Call (n, _) -> is_upper n.[0] | _ -> false) ->
             fail e.pos
               (sprintf "Expected %s, but this is %s.\nEvery argument is a literal, so the compiler already checked this value: it cannot fail. Write the type %s."
                  (show_full u expected) (show_full u t) (show_full u t))
         | T_result (v, _), _ when subtype u v expected ->
             fail e.pos
               (sprintf "Expected %s, but this is %s: it can fail.\nHandle the failure first, with 'try' inside a function or with 'match'."
                  (show_full u expected) (show_full u t))
         | _ ->
             fail e.pos
               (sprintf "Expected %s, but this is %s." (show_full u expected) (show_full u t))));
  e.ty <- Some expected

(* Arms of a discriminated union (Result, Boolean). [variants] gives each variant the
   type its binding gets. Returns each arm with that type. *)
and variant_arms match_pos enum (variants : (string * ty) list) arms : (arm * ty) list =
  let names = List.map fst variants in
  let use = String.concat " and " (List.map (fun v -> enum ^ "." ^ v) names) in
  let seen = ref [] in
  let typed =
    List.map
      (fun a ->
        match a.pattern with
        | P_type "Error" when enum = "Result" ->
            (* On an error, "Error ->" matches any error; on a Result, Error is a variant. *)
            fail a.arm_pos "The variant 'Error' must be qualified. Write 'Result.Error'."
        | P_type n ->
            fail a.arm_pos (sprintf "This is %s, so it is matched with %s, not %s." (with_article enum) use n)
        | P_variant (other, variant) ->
            if other <> enum then
              fail a.arm_pos
                (sprintf "This is %s, so it is matched with %s, not %s.%s." (with_article enum) use other variant);
            let t =
              match List.assoc_opt variant variants with
              | Some t -> t
              | None ->
                  fail a.arm_pos
                    (did_you_mean variant names
                       (sprintf "'%s.%s' does not exist. Use %s." enum variant
                          (String.concat " or " (List.map (fun v -> enum ^ "." ^ v) names))))
            in
            if List.mem variant !seen then
              fail a.arm_pos (sprintf "'%s.%s' is matched twice." enum variant);
            seen := variant :: !seen;
            if a.binding <> None && t = T_nothing then
              fail a.arm_pos
                (sprintf "%s.%s carries nothing here, so there is nothing to bind. Write: %s.%s ->" enum
                   variant enum variant);
            (a, t))
      arms
  in
  List.iter
    (fun v ->
      if not (List.mem v !seen) then
        fail match_pos (sprintf "This match is not exhaustive: %s.%s is missing." enum v))
    names;
  typed

(* Arms of a match on types: an error, or a union of types. Each arm names a type, or
   a union of some of them, and the arms cover every type the value can be. *)
and error_arms ctx match_pos arms st : (arm * ty) list =
  let u = ctx.unions in
  let errors = is_error st in
  let all = leaves u st in
  let covered = ref [] in
  let typed =
    List.map
      (fun a ->
        match a.pattern with
        | P_variant (enum, variant) ->
            fail a.arm_pos
              (if errors then
                 sprintf "This value is the error %s, so '%s.%s' cannot match it. Match its error types instead, like: %s ->"
                   (show_full u st) enum variant (List.hd all)
               else
                 sprintf "This value is %s, so '%s.%s' cannot match it. Match its types instead, like: %s ->"
                   (show_full u st) enum variant (List.hd all))
        | P_type n ->
            if n = "Error" && errors then
              fail a.arm_pos
                (sprintf "A match on errors names each one, so a new error is never missed: Error cannot stand for the rest.\nStill to match here: %s."
                   (String.concat ", " (name_errors u st (minus all !covered))));
            let t = resolve u { tname = n; targs = []; tpos = a.arm_pos; tfunc = None } in
            if errors && not (is_error t) then
              fail a.arm_pos (sprintf "%s is not an error type, so it cannot match an error." n);
            if (not errors) && type_leaves u t = [] then
              fail a.arm_pos (sprintf "%s can never be here, because this value is %s." n (show_full u st));
            let l = type_leaves u t in
            if not (subset l all) then
              fail a.arm_pos
                (sprintf "%s can never be here, because this value is %s." n (show_full u st));
            if subset l !covered then
              fail a.arm_pos (sprintf "This arm never runs: %s is already matched above." n);
            (* A union whose members were partly matched above would stand for the rest. *)
            (match List.filter (fun x -> List.mem x !covered) l with
             | [] -> ()
             | matched ->
                 fail a.arm_pos
                   (sprintf "%s holds %s, already matched above, so here it would stand for the rest.\nName each one left instead: %s."
                      n (and_list matched) (String.concat ", " (minus l !covered))));
            covered := !covered @ minus l !covered;
            (a, t))
      arms
  in
  (match minus all !covered with
   | [] -> ()
   | [ m ] -> fail match_pos (sprintf "This match is not exhaustive: %s is missing." m)
   | ms when List.length ms <= 3 ->
       fail match_pos (sprintf "This match is not exhaustive: %s are missing." (and_list ms))
   | ms ->
       fail match_pos
         (sprintf
            "This match is not exhaustive: %d %s are missing: %s.\nAdd an arm for each one."
            (List.length ms) (if errors then "errors" else "types") (String.concat ", " (name_errors u st ms))));
  typed

(* Every arm of a match leaves the function, so the match has no value. When the match is
   already returned, its arms only have to give their values: the message shows how, with
   its arms, or the first of each shape (several steps, or only a value) when they are many.
   An arm leaving with
   "return again" has no value to give. *)
and no_arm_gives ctx (e : expr) arms =
  let problem = "No arm gives this match a value: they all use return, which leaves the function." in
  if not (List.memq e ctx.returned) then
    problem ^ "\nReturn the match instead: return match ... { ... -> <value> }"
  else
    let steps (a : arm) =
      match a.body with
      | Value _ -> None
      | Block (ss, _) -> (
          match List.rev ss with
          | Return (_, { desc = Again _; _ }) :: _ -> None
          | [ _ ] -> Some `Value
          | _ -> Some `Steps)
    in
    let shown (a : arm) =
      let name = match a.pattern with P_variant (n, v) -> n ^ "." ^ v | P_type n -> n in
      match a.binding with
      | Some (b, _, Some te) -> sprintf "%s(%s: %s)" name b (show_ty (resolve ctx.unions te))
      | _ -> name
    in
    let example (a : arm) =
      match steps a with
      | Some `Steps -> sprintf "    %s -> {\n        ...\n        yield <value>\n    }\n" (shown a)
      | _ -> sprintf "    %s -> <value>\n" (shown a)
    in
    let first shape = List.find_opt (fun a -> steps a = Some shape) arms in
    let giving = List.filter (fun a -> steps a <> None) arms in
    let examples =
      if List.length giving <= 4 then giving
      else List.filter (fun a -> List.memq a (List.filter_map first [ `Steps; `Value ])) giving
    in
    if examples = [] then problem ^ "\nAt least one arm must give a value, or the function would run again forever."
    else
      sprintf "%s\nThe match is already returned, so its arms only give their value, with yield or right after the arrow:\nmatch ... {\n%s%s}"
        problem
        (String.concat "" (List.map example examples))
        (if List.length examples < List.length arms then "    ...\n" else "")

and check_match ctx env e scrutinee arms expected : ty =
  (* A call that is never awaited still says what it gives: the error is listed, and the
     arms are checked against that. *)
  let st =
    match infer ctx env scrutinee with
    | T_async t ->
        errors := (scrutinee.pos, "This call is async and is never awaited, so it never runs. Write: match await ...") :: !errors;
        t
    | t -> t
  in
  let typed =
    match st with
    | T_result (ok_ty, err_ty) -> variant_arms e.pos "Result" [ ("Ok", ok_ty); ("Error", err_ty) ] arms
    | T_boolean -> variant_arms e.pos "Boolean" [ ("True", T_nothing); ("False", T_nothing) ] arms
    | T_maybe t -> variant_arms e.pos "Maybe" [ ("Some", t); ("None", T_nothing) ] arms
    | T_enum n -> variant_arms e.pos n (List.map (fun v -> (v, T_nothing)) (variants_of ctx.unions n)) arms
    | T_error _ | T_union _ | T_oneof _ -> error_arms ctx e.pos arms st
    | t ->
        fail scrutinee.pos
          (sprintf "Only a Result, a Maybe, a Boolean, an enumerable, a union or an error can be matched, but this is %s." (show_ty t))
  in
  (* Inside an arm naming a type, the variable matched is that type: in "Rgb -> ...",
     color is an Rgb. *)
  let narrowed (a, t) =
    match (scrutinee.desc, a.pattern) with
    | Var x, P_type _ when t <> st && type_leaves ctx.unions t <> [] && subset (type_leaves ctx.unions t) (leaves ctx.unions st) ->
        Some (x, t)
    | _ -> None
  in
  let arm_env (a, t) =
    let env = match narrowed (a, t) with Some n -> n :: env | None -> env in
    match (a.binding, a.pattern) with
    | None, _ -> env
    (* The variable matched is already the arm's type, so a second name for the same value
       is refused. A value with no name, like a call's, gets a variable first. *)
    | Some (_, bpos, _), P_type n -> (
        match scrutinee.desc with
        | Var x ->
            fail bpos
              (sprintf "Inside this arm, \"%s\" is already %s, so it needs no second name. Write: %s -> ... and use %s."
                 x n n x)
        | _ ->
            fail bpos
              (sprintf
                 "An arm naming a type does not name its value. Give the value a variable first, and match it:\n\
                  variable value: %s = ...\n\
                  match value {\n    %s -> ... value is %s here\n}"
                 (show_ty st) n n))
    | Some (b, bpos, te), P_variant (n, v) ->
        check_lowercase bpos "Variable" b;
        let shown = n ^ "." ^ v in
        (match te with
         | None -> (
             match Sys.getenv_opt "VEX_BINDINGS" with
             | Some log ->
                 let oc = open_out_gen [ Open_append; Open_creat ] 0o644 log in
                 Printf.fprintf oc "%s\t%d\t%d\t%s\n" (Filename.concat (Sys.getcwd ()) bpos.file) bpos.line (bpos.col + String.length b) (show_ty t);
                 close_out oc
             | None ->
                 fail bpos
                   (sprintf "Write the type of \"%s\", like a variable's: %s(%s: %s) ->" b shown b (show_ty t)))
         | Some te ->
             let written = resolve ctx.unions te in
             if written <> t then
               fail te.tpos
                 (sprintf "\"%s\" is %s here, not %s. Write: %s(%s: %s) ->" b (show_ty t) (show_ty written) shown b
                    (show_ty t)));
        if List.mem_assoc b env then
          fail bpos
            (sprintf "\"%s\" already exists. Names cannot be reused, so pick another one." b);
        (b, t) :: env
  in
  (* An arm naming a value it never uses leaves the name out. An expression can be checked
     several times: the name is listed once. *)
  let check_used (a : arm) =
    match (a.binding, a.pattern) with
    | Some (b, bpos, _), P_variant (n, v) ->
        let used = match a.body with Value e -> names_in_expr [] e | Block (stmts, _) -> names_in_stmts [] stmts in
        let unused = (bpos, unused_value b (n ^ "." ^ v)) in
        if not (List.mem b used || List.mem unused !unused_names) then unused_names := unused :: !unused_names
    | _ -> ()
  in
  (* The values given by the arms of a match that stands alone, though nothing uses them. *)
  let unused = ref [] in
  (* The type an arm gives, or None when its block ends with return instead. *)
  let body_ty ((a, _) as at) expected =
    let env = arm_env at in
    match a.body with
    | Value b -> Some (check_given ctx env ~unused b expected)
    | Block (stmts, close) -> check_block ctx env ~unused stmts close expected
  in
  (* With no expected type, the first arm that gives a value sets it, and the arms after
     it must match. A match whose every arm returns would never give a value. *)
  (* An arm with an error is listed, and the next arms are still checked. *)
  let found = ref expected and gives = ref 0 and failed = ref false in
  List.iter
    (fun at ->
      let before = List.length !errors in
      let gave = recover `Failed (fun () -> match body_ty at !found with Some t -> `Gives t | None -> `Returns) in
      (* With an error in the arm, like a name mistyped, the value may be meant to be used. *)
      if gave <> `Failed && List.length !errors = before then check_used (fst at);
      match gave with
      | `Gives t ->
          incr gives;
          if !found = None then found := Some t
      | `Returns -> ()
      | `Failed -> failed := true)
    typed;
  (* When every arm gives a value, the match is what nothing uses. *)
  (match List.rev !unused with
   | (_, t) :: _ when List.length !unused = !gives && not !failed -> never_used ctx e.pos t
   | l -> List.iter (fun (p, t) -> recover () (fun () -> never_used ~arm:true ctx p t)) (List.sort_uniq compare l));
  let result =
    match !found with
    | Some t when !gives > 0 || !failed -> t
    | None when !failed -> raise Already_reported
    | _ -> fail e.pos (no_arm_gives ctx e arms)
  in
  e.ty <- Some result;
  result

(* The value an arm gives, directly or with yield. In a match that stands alone, it is
   Nothing, another match like this one, or a call giving Nothing, like
   await Clock.sleep(...); any other value is added to [unused], with its type. *)
and check_given ctx env ~unused (e : expr) (expected : ty option) : ty =
  let add t = unused := (e.pos, t) :: !unused in
  match (expected, e.desc) with
  | None, _ -> infer ctx env e
  | Some T_nothing, Nothing_value -> e.ty <- Some T_nothing; T_nothing
  | Some T_nothing, Match _ -> check ctx env e T_nothing; T_nothing
  (* Its type would come from the place it goes to, and it goes nowhere. *)
  | Some T_nothing, Variant ("Result", _, _) -> add (T_result (T_nothing, T_error "Error")); T_nothing
  | Some T_nothing, Variant ("Maybe", "None", None) -> add (T_maybe T_nothing); T_nothing
  | Some T_nothing, _ ->
      (match infer ctx env e with
       | T_nothing -> ()
       | (T_async _ | T_task _) as t -> never_used ctx e.pos t
       | t -> add t);
      T_nothing
  | Some t, _ -> check ctx env e t; t

(* A value that no variable, call or return takes: a statement's, or, with [arm], an arm's
   in a match that stands alone. *)
and never_used : 'a. ?arm:bool -> ctx -> pos -> ty -> 'a =
 fun ?(arm = false) ctx pos t ->
  match t with
  | T_result _ ->
      fail pos
        (if is_result ctx.ret_ty then "This Result is never handled. Use 'try' to pass its error on, or 'match' to handle it."
         else "This Result is never handled. Handle it with 'match'.")
  | T_maybe _ -> fail pos "This Maybe is never handled. Handle it with 'match', or remove it."
  | T_async _ -> never_awaited pos
  | T_task _ ->
      fail pos
        "This task is never awaited, so its result would be lost. Keep it in a variable, and await it:\n\
         variable page: Task<...> = spawn ..., then await page."
  | t when arm ->
      fail pos
        (sprintf "This match stands alone, so nothing uses the %s this arm gives. Write Nothing instead, or store the match with 'variable'."
           (show_ty t))
  | t -> fail pos (sprintf "This %s value is never used. Store it with 'variable', or remove it." (show_ty t))

(* The arguments of a call must be exactly [names]; gives each name its value. *)
and comparable u pos t =
  match not_comparable u t with
  | None -> ()
  | Some p when List.mem p !type_params ->
      fail pos
        (sprintf "%s cannot be compared: %s stands for any type, and some types cannot be compared.\n\
                  Constraints on type parameters, to say what %s must allow, come later." (show_ty t) p p)
  | Some what ->
      fail pos (sprintf "%s cannot be compared, because it can hold %s, which cannot be compared." (show_ty t) (with_article what))

(* A call to generic code: finds each type parameter from the expected type and the
   arguments, then checks the arguments against what the parameters stand for. *)
and generic_call ctx env (e : expr) callee (tparams : string list) known (params : (string * ty) list) ret (args : arg list) : ty =
  let sol = ref known in
  let unsolved t = List.exists (fun p -> (not (List.mem_assoc p !sol)) && mentions p t) tparams in
  (match !expected_hint with
   | Some (h, x) when h == e && unsolved ret -> sol := unify tparams !sol ret x
   | _ -> ());
  (* A value that takes its type from where it goes: [] or [:]. *)
  let needs_expected (x : expr) =
    match x.desc with
    | List_lit [] -> true
    | Call ("[map]", [ { value = { desc = List_lit []; _ }; _ } ]) -> true
    | _ -> false
  in
  List.iter
    (fun a ->
      match List.assoc_opt a.arg_name params with
      | Some pt when unsolved pt && not (needs_expected a.value) ->
          let at =
            match a.value.desc with
            | Lambda l ->
                T_func
                  ( l.l_async,
                    List.map (fun (n, _, te) -> (n, resolve ctx.unions te)) l.l_params,
                    resolve ctx.unions l.l_ret )
            | _ -> ( match infer ctx env a.value with T_async _ -> never_awaited a.value.pos | t -> t)
          in
          sol := unify tparams !sol pt at
      | _ -> ())
    args;
  (match List.find_opt (fun p -> not (List.mem_assoc p !sol)) tparams with
   | Some p ->
       fail e.pos
         (sprintf "The compiler cannot tell what %s stands for in this call to %s. Give the value its type where it goes, like:\n\
                   variable name: Type<...> = ..." p callee)
   | None -> ());
  check_args ctx env e.pos callee (List.map (fun (n, t) -> (n, subst !sol t)) params) args;
  call_targs := (e, !sol) :: !call_targs;
  subst !sol ret

and no_variant u pos n v =
  fail pos
    (did_you_mean v (variants_of u n)
       (sprintf "'%s.%s' does not exist. The variants of %s are: %s." n v n (String.concat ", " (variants_of u n))))

and named_args pos callee names (args : arg list) : string -> expr =
  let given = ref [] in
  List.iter
    (fun a ->
      if List.mem a.arg_name !given then fail a.arg_pos (sprintf "The argument \"%s\" is given twice." a.arg_name);
      given := a.arg_name :: !given;
      if not (List.mem a.arg_name names) then
        fail a.arg_pos
          (if names = [] then sprintf "\"%s\" takes no arguments." callee
           else
             did_you_mean a.arg_name names
               (sprintf "\"%s\" has no argument named \"%s\". Its arguments are: %s." callee a.arg_name
                  (String.concat ", " names))))
    args;
  List.iter
    (fun n ->
      if not (List.mem n !given) then fail pos (sprintf "The call to \"%s\" is missing the argument \"%s\"." callee n))
    names;
  fun n -> (List.find (fun a -> a.arg_name = n) args).value

(* Functions of a List<item>. The ones taking a function call it with the items, in order,
   one after the other; given an async function, they are async too. *)
and list_method ctx env e callee item m args : ty =
  let u = ctx.unions in
  let arg = named_args e.pos callee in
  let async_if is_async t = if is_async then T_async t else t in
  match m with
  | "length" -> let (_ : string -> expr) = arg [] args in (); T_integer
  | "is_empty" -> let (_ : string -> expr) = arg [] args in (); T_boolean
  | "get" ->
      (* An index outside the list is not a failure: there is simply no item there. *)
      check ctx env (arg [ "index" ] args "index") T_integer;
      T_maybe item
  | "first" | "last" ->
      let (_ : string -> expr) = arg [] args in
      T_maybe item
  | "find" ->
      let f = arg [ "with" ] args "with" in
      let r, is_async = callback ctx env f [ item ] in
      if r <> T_boolean then
        fail f.pos (sprintf "find gives the first item for which its function gives Boolean.True, but this function returns %s." (show_ty r));
      async_if is_async (T_maybe item)
  | "append" ->
      check ctx env (arg [ "value" ] args "value") item;
      T_list item
  | "sum" -> (
      let (_ : string -> expr) = arg [] args in ();
      match item with
      | T_integer | T_float | T_decimal -> T_result (item, T_error "OverflowError")
      | t ->
          fail e.pos
            (sprintf "Only a List<Integer>, a List<Float> or a List<Decimal> can be summed, but this is a List<%s>." (show_ty t)))
  (* A value there twice is a DuplicateValueError: unique() drops the repeats first. *)
  | "to_set" ->
      let (_ : string -> expr) = arg [] args in ();
      map_key ~what:"The values of a Set" e.pos item;
      T_result (T_set item, T_error "DuplicateValueError")
  | "unique" ->
      let (_ : string -> expr) = arg [] args in ();
      map_key ~what:"The values unique() compares" e.pos item;
      T_list item
  | "to_map" -> (
      let (_ : string -> expr) = arg [] args in ();
      match item with
      | T_entry (k, v) -> T_result (T_map (k, v), T_error "DuplicateKeyError")
      | t ->
          fail e.pos
            (sprintf "Only a List<Entry<K, V>> becomes a Map, but this is a List<%s>. Make entries first, with map:\n\
                      items.map(with = function (item: %s): Entry<K, V> { return Entry(key = ..., value = ...) })"
               (show_ty t) (show_ty t)))
  (* A path from its parts: ["tests", "a.txt"].to_path() is tests/a.txt. *)
  | "to_path" -> (
      let (_ : string -> expr) = arg [] args in ();
      match item with
      | T_string -> T_result (T_path, T_error "InvalidPathError")
      | t -> fail e.pos (sprintf "Only a List<String> becomes a Path, but this is a List<%s>." (show_ty t)))
  | "join" -> (
      check ctx env (arg [ "separator" ] args "separator") T_string;
      match item with
      | T_string -> T_string
      | t ->
          fail e.pos
            (sprintf "Only a List<String> can be joined, but this is a List<%s>. Make texts first, with map." (show_ty t)))
  | "map" ->
      let r, is_async = callback ctx env (arg [ "with" ] args "with") [ item ] in
      async_if is_async (T_list r)
  | "filter" ->
      let f = arg [ "with" ] args "with" in
      let r, is_async = callback ctx env f [ item ] in
      if r <> T_boolean then
        fail f.pos (sprintf "filter keeps the items for which its function gives Boolean.True, but this function returns %s." (show_ty r));
      async_if is_async (T_list item)
  | "aggregate" ->
      (* with gets each item and the total so far, and gives the next total. A total that
         can fail is a Result: aggregate stops at the first error, which it gives back. *)
      let get = arg [ "start"; "with" ] args in
      let f = get "with" in
      let total_of r = match r with T_result (v, _) -> v | r -> r in
      let r, is_async =
        match f.desc with
        | Lambda { l_params = [ _; (_, _, te) ]; _ } -> callback ctx env f [ item; resolve u te ]
        | _ -> callback ctx env f [ item; item ]
      in
      let total = total_of r in
      (match f.desc with
       | Lambda { l_params = [ _; (_, p, te) ]; _ } when resolve u te <> total ->
           fail p
             (sprintf "This function returns the next total, %s, so the total it receives is %s too: this parameter must be %s, not %s."
                (with_article (show_ty total)) (with_article (show_ty total)) (show_ty total) (show_ty (resolve u te)))
       | _ -> ());
      check ctx env (get "start") total;
      async_if is_async r
  | _ ->
      fail e.pos
        (did_you_mean m [ "length"; "is_empty"; "equals"; "get"; "first"; "last"; "append"; "map"; "filter"; "find"; "aggregate"; "sum"; "join"; "unique"; "to_map"; "to_set"; "to_json" ] (sprintf
           "A List has no function \"%s\". It has: length(), is_empty(), equals(value = <List>), get(index = <Integer>), first(), last(), append(value = <item>),\n\
            map(with = <function>), filter(with = <function>), find(with = <function>), aggregate(start = <total>, with = <function>),\n\
            sum(), join(separator = <String>), unique(), to_map(), to_set()."
           m))

(* The functions of a Map. A map never changes: with and without give a new one. *)
and map_method ctx env e callee k v m args : ty =
  let arg = named_args e.pos callee in
  match m with
  | "length" -> let (_ : string -> expr) = arg [] args in (); T_integer
  | "is_empty" -> let (_ : string -> expr) = arg [] args in (); T_boolean
  | "get" ->
      (* A missing key is not a failure: there is simply no value for it. *)
      check ctx env (arg [ "key" ] args "key") k;
      T_maybe v
  | "has" ->
      check ctx env (arg [ "key" ] args "key") k;
      T_boolean
  | "with" ->
      let get = arg [ "key"; "value" ] args in
      check ctx env (get "key") k;
      check ctx env (get "value") v;
      T_map (k, v)
  | "without" ->
      check ctx env (arg [ "key" ] args "key") k;
      T_map (k, v)
  | "keys" -> let (_ : string -> expr) = arg [] args in (); T_list k
  | "values" -> let (_ : string -> expr) = arg [] args in (); T_list v
  | "entries" -> let (_ : string -> expr) = arg [] args in (); T_list (T_entry (k, v))
  | _ ->
      fail e.pos
        (did_you_mean m [ "length"; "is_empty"; "equals"; "get"; "has"; "with"; "without"; "keys"; "values"; "entries"; "to_json" ] (sprintf
           "A Map has no function \"%s\". It has: length(), is_empty(), equals(value = <Map>), get(key = <key>), has(key = <key>),\n\
            with(key = <key>, value = <value>), without(key = <key>), keys(), values(), entries()."
           m))

(* The functions of a Set. A set never changes: with, without and the others give a new one. *)
and set_method ctx env e callee t m args : ty =
  let arg = named_args e.pos callee in
  match m with
  | "length" -> let (_ : string -> expr) = arg [] args in (); T_integer
  | "is_empty" -> let (_ : string -> expr) = arg [] args in (); T_boolean
  | "has" -> check ctx env (arg [ "value" ] args "value") t; T_boolean
  | "with" | "without" -> check ctx env (arg [ "value" ] args "value") t; T_set t
  | "union" | "intersection" | "difference" -> check ctx env (arg [ "value" ] args "value") (T_set t); T_set t
  | "values" -> let (_ : string -> expr) = arg [] args in (); T_list t
  | _ ->
      fail e.pos
        (did_you_mean m [ "length"; "is_empty"; "equals"; "has"; "with"; "without"; "union"; "intersection"; "difference"; "values"; "to_json" ] (sprintf
           "A Set has no function \"%s\". It has: length(), is_empty(), equals(value = <Set>), has(value = <value>),\n\
            with(value = <value>), without(value = <value>), union(value = <Set>), intersection(value = <Set>),\n\
            difference(value = <Set>), values()."
           m))

(* An anonymous function given to a list function, a Test, a field or a parameter.
   It receives [inputs] in order. Gives what it returns, and whether it is async. *)
and callback ctx env (f : expr) (inputs : ty list) : ty * bool =
  let u = ctx.unions in
  let count = List.length inputs in
  let plural = if count = 1 then "1 value" else sprintf "%d values" count in
  let parameters n = if n = 1 then "1 parameter" else sprintf "%d parameters" n in
  let expect_types where (tys : ty list) =
    List.iter2
      (fun given (input : ty) ->
        let pos, t = given in
        if not (subtype u input t) then
          fail pos (sprintf "This list function gives it %s here, so this parameter must be %s, not %s." (with_article (show_ty input)) (show_ty input) (show_ty t)))
      (List.map2 (fun p t -> (p, t)) where tys) inputs
  in
  match f.desc with
  | Lambda l ->
      if List.length l.l_params <> count then
        fail f.pos (sprintf "This function takes %s, but this list function gives it %s." (parameters (List.length l.l_params)) plural);
      let params =
        List.map
          (fun (n, ppos, te) ->
            check_lowercase ppos "Parameter" n;
            if List.mem_assoc n env then
              fail ppos (sprintf "\"%s\" already exists. Names cannot be reused, so pick another one." n);
            (n, ppos, resolve u te))
          l.l_params
      in
      expect_types (List.map (fun (_, p, _) -> p) params) (List.map (fun (_, _, t) -> t) params);
      (* The function given to map can spawn a task for each item: see check_tasks. *)
      let ret = allowing_task (fun () -> resolve u l.l_ret) in
      (match ret with
       | T_task _ when l.l_async ->
           fail l.l_ret.tpos "A function giving a Task is not async: it spawns the task and goes on, like function (url: String): Task<...> { return spawn ... }"
       | T_task _ -> ()
       | t when has_task t -> fail l.l_ret.tpos task_refusal
       | _ -> ());
      if ret = T_nothing then
        fail l.l_ret.tpos "A function returning Nothing could do nothing useful. Return Result<Nothing, ...> instead.";
      let pseudo =
        { owner = Free; owner_params = []; tparams = []; fname = "anonymous"; fpos = f.pos; is_async = l.l_async; params = l.l_params; ret = l.l_ret;
          body = l.l_body; fend = l.l_end }
      in
      let inner = { ctx with current = Some pseudo; ret_ty = ret; returned = []; async_ok = l.l_async } in
      check_stmts inner (List.rev_map (fun (n, _, t) -> (n, t)) params @ env) l.l_body l.l_end;
      let used = names_in_stmts [] l.l_body in
      (* Inside an arm naming a type, the variable matched is there twice: the arm's comes
         first and hides the union's, so only it is captured. *)
      l.l_captures <-
        List.rev
          (List.fold_left
             (fun captured (n, t) -> if List.mem n used && not (List.mem_assoc n captured) then (n, t) :: captured else captured)
             [] env);
      List.iter
        (fun (n, t) ->
          if has_task t then
            fail f.pos
              (sprintf "This function uses the task \"%s\", which only the function that spawned it can await. Await it first,\n\
                        and use its result here." n);
          if has_channel t then
            fail f.pos
              (sprintf "This function uses \"%s\", the receiving end of a channel, which stays in the tasks that receive from it.\n\
                        To send to the channel from here, make a sender first: variable sender: Sender<...> = %s.sender(), and use it instead." n n))
        l.l_captures;
      (ret, l.l_async)
  | Var n when List.mem_assoc n env ->
      fail f.pos (sprintf "\"%s\" is a variable, not a function." n)
  | _ ->
      fail f.pos "Expected a function without a name, like with = function (item: Type): Type { ... }"

and check_args ctx env pos callee (params : (string * ty) list) (args : arg list) : unit =
  let given = ref [] in
  List.iter
    (fun a ->
      if List.mem a.arg_name !given then
        fail a.arg_pos (sprintf "The argument \"%s\" is given twice." a.arg_name);
      given := a.arg_name :: !given;
      match List.assoc_opt a.arg_name params with
      | None ->
          fail a.arg_pos
            (if params = [] then sprintf "\"%s\" takes no arguments." callee
             else
               did_you_mean a.arg_name (List.map fst params)
                 (sprintf "\"%s\" has no argument named \"%s\". Its arguments are: %s." callee a.arg_name
                    (String.concat ", " (List.map fst params))))
      | Some t -> check ctx env a.value t)
    args;
  List.iter
    (fun (n, _) ->
      if not (List.mem n !given) then
        fail pos (sprintf "The call to \"%s\" is missing the argument \"%s\"." callee n))
    params

(* One statement that is not the last of its block; returns the scope after it. *)
and check_stmt ctx env (st : stmt) : (string * ty) list =
  match st with
  | Variable (_, name, npos, te, e) ->
      check_lowercase npos "Variable" name;
      if List.mem_assoc name env then
        fail npos
          (sprintf "\"%s\" already exists. Values are immutable and names cannot be reused, so pick another one."
             name);
      let t = allowing_task (fun () -> allowing_channel (fun () -> resolve ctx.unions te)) in
      (match t with
       | T_task _ | T_list (T_task _) -> ()
       | t when has_task t -> fail te.tpos task_refusal
       | _ -> ());
      (match (t, e.desc) with
       | T_nothing, Match _ -> fail npos (sprintf "This match gives Nothing, so \"%s\" would hold no value. Let the match stand alone: match ... { ... }" name)
       | _ -> ());
      check ctx env e t;
      (name, t) :: env
  (* A match that stands alone: its arms do something, or Nothing, and give no value. *)
  | Expr_stmt ({ desc = Match _; _ } as e) -> check ctx env e T_nothing; env
  | Expr_stmt { desc = Nothing_value; pos; _ } -> fail pos "Nothing does nothing here. Remove it."
  | Expr_stmt e ->
      (match infer ctx env e with T_nothing -> () | t -> never_used ctx e.pos t);
      env
  | Return _ | Yield _ -> assert false

(* A function whose last step calls itself is a loop: it must say so with again, so every
   loop shows in the code. The last steps are the value returned, and the value of each
   arm of a match returned. *)
and no_hidden_loop ctx env (e : expr) =
  match ctx.current with
  | None -> ()
  | Some f ->
      let again = if f.is_async then "return again await" else "return again" in
      let rec last_step where (e : expr) =
        match e.desc with
        | Match (_, arms) ->
            List.iter
              (fun (a : arm) ->
                match a.body with
                | Value b -> last_step `Arm b
                | Block (ss, _) -> (match List.rev ss with Yield (_, y) :: _ -> last_step `Yield y | _ -> ()))
              arms
        | _ ->
            let call = match e.desc with Await c -> c | _ -> e in
            if calls_itself f env call then
              let loop = sprintf "This last step calls %s again, so the function is a loop." (fn_label f) in
              fail e.pos
                (match where with
                 | `Return -> sprintf "%s Say so with again: %s ..." loop again
                 | `Yield -> sprintf "%s Say so: leave the function with %s ... instead of yield." loop again
                 | `Arm -> sprintf "%s Say so: make the arm a block that leaves with again, like:\n... -> { %s ... }" loop again)
      in
      last_step `Return e

(* The body of a function or of the program: it must end with return. *)
and check_stmts ctx env (stmts : stmt list) (end_pos : pos) : unit =
  match stmts with
  | [] ->
      fail end_pos
        (match ctx.current with
         | Some f -> sprintf "%s must end with a return." (String.capitalize_ascii (fn_label f))
         | None ->
             "The console platform requires the program to end with: return <exit code from 0 to 255>.")
  | [ Return (_, e) ] ->
      recover () (fun () ->
          check { ctx with returned = returned_matches e } env e ctx.ret_ty;
          no_hidden_loop ctx env e)
  | (Return _ as st) :: (_ :: _ as dead) -> unreachable_after st dead
  | Yield (p, _) :: _ ->
      fail p
        "'yield' can only end a block arm, to give the arm its value. To leave the function, use return."
  | st :: rest -> followed ctx env st rest (fun env -> check_stmts ctx env rest end_pos)

(* A statement, then those after it, [rest], checked by [check_rest]. A variable that may
   hold an error, or no value, is read by one of them: stored and never read, a Result
   would hide its error. When its own statement has an error, that one comes first. When a
   statement after it reads a variable that does not exist, it may be this one, mistyped. *)
and followed : 'a. ctx -> (string * ty) list -> stmt -> stmt list -> ((string * ty) list -> 'a) -> 'a =
 fun ctx env st rest check_rest ->
  let before = List.length !errors in
  let env = checked_stmt ctx env st in
  let right = List.length !errors = before and unknown = !unknown_names in
  let checked = check_rest env in
  (match st with
   | Variable (_, name, npos, _, _) when right && !unknown_names == unknown -> (
       match List.assoc_opt name env with
       | Some t when to_handle t && not (List.mem name (names_in_stmts [] rest)) ->
           let unread = (npos, never_read ctx name t) in
           if not (List.mem unread !unused_names) then unused_names := unread :: !unused_names
       | _ -> ())
   | _ -> ());
  checked

(* A statement, then the names after it. When it has an error, the error is listed and the
   statements after it are still checked: a variable it declares keeps its declared type,
   or, when that type is wrong too, its uses are not reported again. *)
and checked_stmt ctx env (st : stmt) : (string * ty) list =
  let after_failure () =
    match st with
    | Variable (_, name, _, te, _) when not (List.mem_assoc name env) -> (
        match allowing_task (fun () -> allowing_channel (fun () -> resolve ctx.unions te)) with
        | t -> (name, t) :: env
        | exception (Compile_error _ | Already_reported) ->
            failed_names := name :: !failed_names;
            env)
    | _ -> env
  in
  match check_stmt ctx env st with
  | env -> env
  | exception Compile_error (p, m) -> errors := (p, m) :: !errors; after_failure ()
  | exception Compile_errors l -> errors := l @ !errors; after_failure ()
  | exception Already_reported -> after_failure ()

(* The block of an arm: it ends with yield, giving the arm its value, or with return,
   leaving the function (then it gives no value: None). Its names stay inside it. *)
and check_block ctx env ~unused (stmts : stmt list) (close : pos) (expected : ty option) : ty option =
  match stmts with
  | [] ->
      fail close
        "This arm block must end with 'yield <value>' to give the arm its value, or with 'return' to leave the function."
  | [ Yield (_, e) ] -> Some (check_given ctx env ~unused e expected)
  | [ Return (_, e) ] ->
      check { ctx with returned = returned_matches e } env e ctx.ret_ty;
      no_hidden_loop ctx env e;
      None
  | ((Yield _ | Return _) as st) :: (_ :: _ as dead) -> unreachable_after st dead
  | st :: rest -> followed ctx env st rest (fun env -> check_block ctx env ~unused rest close expected)

(* Tasks: each task a function spawns is awaited there, once, on every path, and no try
   runs between its spawn and its await, since leaving early would lose its result. A
   spawn is the whole value of a variable, an item of a list that is, or what the function
   given to map returns, for a list of tasks; a task is used only by its await (see infer).
   The body is walked in the order it runs, with the tasks not awaited yet. Anonymous
   functions are their own functions, walked apart. *)
let rec check_tasks (body : stmt list) =
  let task_ty = function Some (T_task _ | T_list (T_task _)) -> true | _ -> false in
  let awaited = ref [] in
  let quoted names = String.concat ", " (List.map (fun (n, _) -> "\"" ^ n ^ "\"") names) in
  let plural l one many = if List.length l = 1 then one else many in
  let spawn_place pos =
    fail pos
      "spawn starts a task that must be awaited in this function, so it is the whole value of a variable:\n\
       variable page: Task<...> = spawn ..., an item of a list in a variable: variable pages: List<Task<...>> = [spawn ..., spawn ...],\n\
       or what the function given to map returns, to spawn a task for each item."
  in
  let rec stmts pending = function
    | [] -> Some pending
    | st :: rest -> ( match stmt pending st with None -> None | Some p -> stmts p rest)
  (* None: the statement leaves the function. *)
  and stmt pending = function
    | Variable (_, name, npos, _, e) ->
        let p = value pending e in
        Some (if task_ty e.ty then p @ [ (name, npos) ] else p)
    | Expr_stmt e | Yield (_, e) -> Some (expr pending e)
    | Return (p, e) ->
        let left = expr pending e in
        if left <> [] then
          fail p
            (sprintf "This return leaves before the %s %s %s awaited, and %s result would be lost. Await %s first."
               (plural left "task" "tasks") (quoted left) (plural left "is" "are") (plural left "its" "their")
               (plural left "it" "them"));
        None
  (* A variable's whole value, where a spawn can be. *)
  and value pending e =
    match e.desc with
    | Spawn call -> expr pending call
    | List_lit items when task_ty e.ty ->
        List.fold_left (fun p i -> match i.desc with Spawn call -> expr p call | _ -> spawn_place i.pos) pending items
    | Method (r, "map", [ { value = { desc = Lambda l; _ }; _ } ]) when task_ty e.ty ->
        let p = expr pending r in
        spawning l.l_body;
        p
    | _ -> expr pending e
  and expr pending e =
    let args p args = List.fold_left (fun p a -> expr p a.value) p args in
    match e.desc with
    | Spawn _ -> spawn_place e.pos
    | (List_lit _ | Method _) when task_ty e.ty ->
        fail e.pos
          "A list of tasks is the whole value of a variable, written [spawn ..., spawn ...] or made by map, so it is awaited there:\n\
           variable pages: List<Task<...>> = [spawn ..., spawn ...], then await pages.all()."
    | Await
        {
          desc = Var x | Method ({ desc = Var x; _ }, "all", []) | Method ({ desc = Var x; ty = Some (T_task _); _ }, "within", _);
          ty = Some (T_task _ | T_async (T_list _) | T_async (T_result _));
          _;
        }
      when List.mem_assoc x pending || List.mem x !awaited ->
        if not (List.mem_assoc x pending) then
          fail e.pos
            (sprintf "\"%s\" was already awaited: a task gives its result once. Keep the result in a variable to use it again." x);
        awaited := x :: !awaited;
        List.remove_assoc x pending
    | Try inner ->
        let p = expr pending inner in
        if p <> [] then
          fail e.pos
            (sprintf "This try could leave the function before the %s %s %s awaited, and %s result would be lost.\n\
                      Match the error by hand here instead, or await %s before."
               (plural p "task" "tasks") (quoted p) (plural p "is" "are") (plural p "its" "their") (plural p "it" "them"));
        p
    | Match (s, arms) -> (
        let p = expr pending s in
        let outs =
          List.filter_map
            (fun (a : arm) -> match a.body with Value b -> Some (expr p b) | Block (ss, _) -> block p ss)
            arms
        in
        match outs with
        | [] -> p
        | first :: rest ->
            let names o = List.sort compare (List.map fst o) in
            List.iter
              (fun o ->
                if names o <> names first then
                  let differ = List.filter (fun t -> not (List.mem t o && List.mem t first)) (List.sort_uniq compare (first @ o)) in
                  fail e.pos
                    (sprintf "The %s %s %s awaited in some arms of this match and not in others. Await %s in each arm, or after the match."
                       (plural differ "task" "tasks") (quoted differ) (plural differ "is" "are") (plural differ "it" "them")))
              rest;
            first)
    | Lambda l ->
        check_tasks l.l_body;
        pending
    | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Text _ | Var _ | Empty_set _ | Variant (_, _, None)
    | Static_of (_, _, None) ->
        pending
    | Call (_, a) | Construct (_, a) | Static (_, _, a) | Static_of (_, _, Some a) -> args pending a
    | Method (r, _, a) | Method_of (r, _, _, a) -> args (expr pending r) a
    | Field (x, _) | Await x | Again x | Box (x, _) | Widen (x, _) | Variant (_, _, Some x) -> expr pending x
    | List_lit xs -> List.fold_left expr pending xs
  (* An arm's block: the tasks it spawns are awaited inside it. *)
  and block pending ss =
    match stmts pending ss with
    | None -> None
    | Some p ->
        let inner = List.filter (fun t -> not (List.mem t pending)) p in
        if inner <> [] then
          fail (snd (List.hd inner))
            (sprintf "The %s %s %s never awaited in this block. Await %s before yield."
               (plural inner "task" "tasks") (quoted inner) (plural inner "is" "are") (plural inner "it" "them"));
        Some p
  (* The function given to map for a list of tasks: what it gives is a spawn, or a match
     whose arms each give one. *)
  and spawning ss =
    let rec given pending e =
      match e.desc with
      | Spawn call -> expr pending call
      | Match (s, arms) ->
          let p = expr pending s in
          List.iter (fun (a : arm) -> match a.body with Value b -> ignore (given p b) | Block (ss, _) -> go p ss) arms;
          p
      | _ -> expr pending e
    and go pending = function
      | [] -> ()
      | ((Return (_, e) | Yield (_, e)) as st) :: _ ->
          let left = given pending e in
          (match st with Return _ -> ignore (stmt left (Return (stmt_pos st, { e with desc = Int 0L }))) | _ -> ())
      | st :: rest -> ( match stmt pending st with None -> () | Some p -> go p rest)
    in
    go [] ss
  in
  match stmts [] body with
  | None -> ()
  | Some left ->
      if left <> [] then
        fail (snd (List.hd left))
          (sprintf "The %s %s %s never awaited, and %s result would be lost." (plural left "task" "tasks") (quoted left)
             (plural left "is" "are") (plural left "its" "their"))

type checked = {
  u : unions;
  methods_tbl : (string * string, func * ty list * ty) Hashtbl.t;
  ctors : (string, func * ty list * ty) Hashtbl.t;
  statics : (string * string, func * ty list * ty) Hashtbl.t;
  pending : (expr * string * arg list) list;
}

let rec check (prog : program) : checked =
  refuse_task := true;
  checking_types := true;
  Fun.protect ~finally:(fun () -> refuse_task := false; checking_types := false) (fun () -> check_program prog)

and check_program (prog : program) : checked =
  if prog.platform <> "console" then
    fail prog.platform_pos
      (sprintf "Unknown platform '%s'. This compiler only supports 'console'." prog.platform);
  (* Each file's imports were checked when it was loaded. *)
  let has_output = List.exists (fun (m, n, _) -> m = "vex" && n = "Output") prog.imports in
  Hashtbl.reset parameter_calls;
  errors := [];
  failed_names := [];
  broken_functions := [];
  let unions = check_unions prog.unions prog.types prog.contracts in
  check_types unions prog.types;
  check_contracts unions prog.contracts;
  let methods_tbl = Hashtbl.create 16 and ctors = Hashtbl.create 8
  and statics = Hashtbl.create 8 in
  let declared_type pos (te : type_expr) =
    match declared unions (resolve unions te) with
    | Some n -> n
    | None when te.targs = [] && List.mem_assoc te.tname extensible -> te.tname
    | None ->
        fail pos
          (match resolve unions te with
           | T_contract c ->
               sprintf "%s is a contract, so its functions are written by each type that implements it:\nfunction (value: SomeType) name(...): Type { ... }" c
           | T_union _ ->
               sprintf "%s is a union, so it has no functions of its own. Functions can be added to declared types and enumerables." te.tname
           | T_oneof _ ->
               sprintf "%s is a union, so it has no functions of its own. Functions can be added to declared types and enumerables.\n\
                        To call the same function on each of its types, make them implement a contract, then: union %s implements Contract { ... }" te.tname te.tname
           | _ ->
               sprintf "Functions can only be added to declared types, enumerables, %s, and %s is not one of them."
                 (and_list extensible_names) te.tname)
  in
  let signature f =
    check_lowercase f.fpos "Function" f.fname;
    let seen = ref (match f.owner with Receiver (r, _, _) -> [ r ] | _ -> []) in
    let param_tys =
      List.map
        (fun (n, ppos, te) ->
          check_lowercase ppos "Parameter" n;
          if List.mem n !seen then fail ppos (sprintf "The parameter \"%s\" is declared twice." n);
          seen := n :: !seen;
          (* A parameter can be a channel's receiving end, like a variable. *)
          if te.tfunc = None then allowing_channel (fun () -> field_type_of unions te) else field_type_of unions te)
        f.params
    in
    let ret = resolve unions f.ret in
    if ret = T_nothing then
      fail f.ret.tpos
        "A function returning Nothing could do nothing useful, because every effect can fail.\n\
         Return Result<Nothing, ...> instead.";
    (f, param_tys, ret)
  in
  (* The type parameters a function names: those of its type, written again, then its own. *)
  let fresh_param (p, ppos) =
    if List.mem p builtin_types || List.mem p importable || Hashtbl.mem unions.types p || Hashtbl.mem unions.decls p
       || Hashtbl.mem unions.enums p || Hashtbl.mem unions.contracts p
    then fail ppos (sprintf "%s is already a type, so it cannot name a type parameter. Choose another name, like T or Item." p)
  in
  let check_type_params f =
    let tps n = params_of unions n in
    let shape n = sprintf "%s<%s>" n (String.concat ", " (tps n)) in
    (match f.owner with
     | Receiver (rname, _, rty) when tps rty.tname <> [] ->
         if List.length rty.targs <> List.length (tps rty.tname) then
           fail rty.tpos (sprintf "%s takes %d type parameter(s). Write the receiver like (%s: %s)." rty.tname
                            (List.length (tps rty.tname)) rname (shape rty.tname));
         let seen = ref [] in
         List.iter
           (fun (a : type_expr) ->
             if a.targs <> [] || Hashtbl.mem unions.types a.tname || Hashtbl.mem unions.enums a.tname
                || List.mem a.tname builtin_types || List.mem a.tname importable then
               fail a.tpos
                 (sprintf "A function of %s works for every %s, so its receiver names type parameters: (%s: %s)."
                    rty.tname rty.tname rname (shape rty.tname));
             if List.mem a.tname !seen then fail a.tpos (sprintf "The type parameter \"%s\" is named twice." a.tname);
             seen := a.tname :: !seen)
           rty.targs
     | Constructor (n, tpos) when tps n <> [] && f.owner_params = [] ->
         fail tpos (sprintf "%s takes type parameters, so its functions name them: function %s.%s(...)" n (shape n) f.fname)
     | Constructor (n, tpos) when f.owner_params <> [] && List.length f.owner_params <> List.length (tps n) ->
         fail tpos
           (if tps n = [] then sprintf "%s takes no type parameters. Write: function %s.%s(...)" n n f.fname
            else sprintf "%s takes %d type parameter(s): function %s.%s(...)" n (List.length (tps n)) (shape n) f.fname)
     | _ -> ());
    List.iter fresh_param f.owner_params;
    List.iter fresh_param f.tparams;
    let type_side = func_type_params unions f in
    List.iter
      (fun (p, ppos) ->
        if List.mem p (List.filteri (fun i _ -> i < List.length type_side - List.length f.tparams) type_side) then
          fail ppos (sprintf "%s already names a type parameter of %s. Choose another name." p
                       (match f.owner with Receiver (_, _, rty) -> rty.tname | Constructor (n, _) -> n | Free -> "")))
      f.tparams
  in
  (* A function whose signature is wrong is listed once: its body is not checked, and
     calling it is not reported again. *)
  let skipped = ref [] in
  List.iter
    (fun f ->
      let before = List.length !errors in
      recover () (fun () ->
      check_type_params f;
      with_type_params (func_type_params unions f) @@ fun () ->
      let ((_, _, ret) as sig_) = signature f in
      match f.owner with
      (* The parser refuses a function without a receiver. *)
      | Free -> assert false
      | Receiver (_, _, rty) when f.fname = "new" ->
          fail f.fpos
            (sprintf
               "new builds a %s from nothing, so it has no receiver. Write: function %s.new(...): ..."
               rty.tname rty.tname)
      | Receiver (rname, rpos, rty) ->
          check_lowercase rpos "Receiver" rname;
          let n = declared_type rty.tpos rty in
          if f.fname = "to_json" then
            fail f.fpos "to_json is built in: every type with a JSON form has it, so it cannot be declared.";
          if f.fname = "parse_json" && n = "String" then
            fail f.fpos "String already has parse_json<Type>(), so it cannot be declared again. Choose another name.";
          if f.fname = "equals" && Hashtbl.mem unions.enums n then
            fail f.fpos
              (sprintf "%s already has equals(value = <%s>): it compares the variants." n n);
          if f.fname = "equals" && (match Hashtbl.find_opt unions.types n with Some d -> not (is_error_decl d) | None -> false) then
            fail f.fpos
              (sprintf "%s already has equals(value = <%s>): it compares the fields one by one." n n);
          (match List.assoc_opt n extensible with
           | Some t ->
               (match List.find_opt (fun (rt, name, _, _) -> rt = t && name = f.fname) methods with
                | Some _ ->
                    fail f.fpos
                      (sprintf "%s already has a built-in function named \"%s\", so it cannot be declared again. Choose another name." n
                         f.fname)
                | None -> ());
               (* A project declares each function once, whichever file adds it. *)
               (match Hashtbl.find_opt methods_tbl (n, f.fname) with
                | Some (other, _, _) when other.fpos.file <> f.fpos.file ->
                    fail f.fpos
                      (sprintf "%s already has a function named \"%s\", declared in %s. A function is declared once in a project."
                         n f.fname other.fpos.file)
                | _ -> ())
           | None -> ());
          if Hashtbl.mem methods_tbl (n, f.fname) then
            fail f.fpos (sprintf "%s already has a function named \"%s\"." n f.fname);
          (match List.assoc_opt f.fname (Option.value ~default:[] (Hashtbl.find_opt unions.fields_of n)) with
           | Some (T_func _) ->
               fail f.fpos
                 (sprintf "%s already has a field \"%s\" holding a function, called like this one would be. Choose another name."
                    n f.fname)
           | _ -> ());
          Hashtbl.add methods_tbl (n, f.fname) sig_
      (* A function of the type itself: function Receipt.from_text(text: String): ... *)
      | Constructor (tname, tpos) when f.fname <> "new" ->
          let n = declared_type tpos { tname; targs = List.map (fun (p, ppos) -> { tname = p; targs = []; tpos = ppos; tfunc = None }) f.owner_params; tpos; tfunc = None } in
          (match Hashtbl.find_opt statics (n, f.fname) with
           | Some (other, _, _) when other.fpos.file <> f.fpos.file ->
               fail f.fpos
                 (sprintf "%s.%s is already declared in %s. A function is declared once in a project." n f.fname other.fpos.file)
           | _ -> ());
          if Hashtbl.mem statics (n, f.fname) then fail f.fpos (sprintf "%s.%s is declared twice." n f.fname);
          if n = "Symbol" && f.fname = "from_codes" then
            fail f.fpos "Symbol already has a built-in function named \"from_codes\", so it cannot be declared again. Choose another name.";
          Hashtbl.add statics (n, f.fname) sig_
      | Constructor (n, tpos) ->
          let owner_targs = List.map (fun (p, ppos) -> { tname = p; targs = []; tpos = ppos; tfunc = None }) f.owner_params in
          ignore (declared_type tpos { tname = n; targs = owner_targs; tpos; tfunc = None });
          if n = "Decimal" then fail tpos "Decimal is built with Decimal(value = 2.50), so it has no new.";
          if n = "Symbol" then fail tpos "Symbol is built with Symbol(value = \"é\"), so it has no new.";
          if List.mem_assoc n extensible then
            fail tpos (sprintf "%s values are written directly, so %s has no new." n n);
          if Hashtbl.mem unions.enums n then
            fail tpos
              (sprintf "An enumerable is built from its variants, like %s.%s, so it has no new." n
                 (List.hd (variants_of unions n)));
          if Hashtbl.mem ctors n then fail f.fpos (sprintf "%s.new is declared twice." n);
          if f.is_async then
            fail f.fpos
              (sprintf "%s.new cannot be async: a constructor must be able to run at compile time." n);
          let self = resolve unions { tname = n; targs = owner_targs; tpos; tfunc = None } in
          (match ret with
           | t when t = self -> ()
           | T_result (t, _) when t = self -> ()
           | _ ->
               fail f.ret.tpos
                 (sprintf "%s.new must return %s, or Result<%s, SomeError> when it can reject a value." n n n));
          Hashtbl.add ctors n sig_);
      if List.length !errors > before then begin
        skipped := f :: !skipped;
        let owner = match f.owner with Receiver (_, _, rty) -> rty.tname | Constructor (n, _) -> n | Free -> "" in
        broken_functions := (owner, f.fname) :: !broken_functions
      end)
    prog.funcs;
  (* implement Error: the type must say what went wrong, as a text. *)
  List.iter
    (fun d ->
      if is_error_decl d && not (List.mem (d.tdname, "message") !broken_functions) then
        recover () @@ fun () ->
        match Hashtbl.find_opt methods_tbl (d.tdname, "message") with
        | Some (f, [], T_string) when not f.is_async -> ()
        | _ ->
            fail d.tdpos
              (sprintf
                 "%s implements Error, so it needs a function that describes it:\n\
                  function (error: %s) message(): String { ... }"
                 d.tdname d.tdname))
    prog.types;
  (* Every other contract: the type has each function it promises, with the same
     parameters, in the same order, and the same result. A result may be narrower when
     nothing changes at runtime, like an error that fits the promised one. *)
  let keepers =
    List.map (fun (d : type_decl) -> (d.tdname, d.implements)) prog.types
    @ List.filter_map (fun (d : union_decl) -> if d.variants <> [] then Some (d.uname, d.uimplements) else None) prog.unions
  in
  List.iter
    (fun (name, implements) ->
      List.iter
        (fun (c, ipos) ->
          if c <> "Error" then
            List.iter
              (fun (m, ((is_async, params, ret) as promised)) ->
                if not (List.mem (name, m) !broken_functions) then
                recover () @@ fun () ->
                let receiver = snake_of name in
                let write = sprintf "%sfunction (%s: %s) %s" (if is_async then "async " else "") receiver name
                    (show_sig m (false, params, ret)) in
                match Hashtbl.find_opt methods_tbl (name, m) with
                | None ->
                    fail ipos
                      (sprintf "%s implements %s, so it needs the function \"%s\":\n%s { ... }" name c m write)
                | Some (f, param_tys, fret) ->
                    let given = List.map2 (fun (n, _, _) t -> (n, t)) f.params param_tys in
                    (* subtype only widens errors, which all share one representation. *)
                    let fits = subtype unions fret ret in
                    if f.is_async <> is_async || given <> params || not fits then
                      fail f.fpos
                        (sprintf "%s implements %s, which promises:\n%s\nbut this function is:\n%sfunction (%s: %s) %s"
                           name c (show_sig m promised)
                           (if f.is_async then "async " else "") receiver name
                           (show_sig m (false, given, fret))
                         |> fun msg -> if f.is_async <> is_async then
                             msg ^ (if is_async then "\nThe contract's function is async, so this one must be too." else "\nThe contract's function is not async, so this one cannot be.")
                           else msg))
              (Hashtbl.find unions.sigs_of c))
        implements)
    keepers;
  let pending = ref [] in
  let ctx_for f ret owner =
    { unions; methods_tbl; ctors; statics; self_type = owner; pending; current = f; ret_ty = ret; returned = [];
      async_ok = (match f with Some f -> f.is_async | None -> true); has_output }
  in
  List.iter
    (fun f ->
      if not (List.memq f !skipped) then
      recover () @@ fun () ->
      failed_names := [];
      with_type_params (func_type_params unions f) @@ fun () ->
      let _, param_tys, ret, owner, receiver =
        match f.owner with
        | Free -> assert false
        | Receiver (rname, _, rty) ->
            let n = declared_type rty.tpos rty in
            let _, p, r = Hashtbl.find methods_tbl (n, f.fname) in
            ((), p, r, Some n, [ (rname, resolve unions rty) ])
        | Constructor (n, _) when f.fname <> "new" ->
            let _, p, r = Hashtbl.find statics (n, f.fname) in
            ((), p, r, Some n, [])
        | Constructor (n, _) ->
            let _, p, r = Hashtbl.find ctors n in
            ((), p, r, Some n, [])
      in
      let env = List.rev (List.map2 (fun (n, _, _) t -> (n, t)) f.params param_tys) @ receiver in
      let before = List.length !errors in
      check_stmts (ctx_for (Some f) ret owner) env f.body f.fend;
      if List.length !errors = before then check_tasks f.body)
    prog.funcs;
  failed_names := [];
  recover () (fun () ->
      let before = List.length !errors in
      check_stmts (ctx_for None T_exit_code None) [] prog.main prog.main_end;
      if List.length !errors = before then check_tasks prog.main);
  stop_on_errors ();
  { u = unions; methods_tbl; ctors; statics; pending = List.rev !pending }

(* ---------- Compile-time evaluation of constructors ----------

   A constructor called with literals only, like Longitude(value = 200.0), is run here.
   If it always fails, the program is rejected with the error's own message. new is never
   async, and every I/O function is, so running it cannot print or wait. A budget of
   steps stops a constructor that would not end; the check is then left to runtime. *)

(* A reader of the console's input: read at its first next(), then it keeps what it read. *)
type input_node = { mutable state : input_state }

and input_state =
  | Unread
  | Read of string * input_node  (* the line's text, and the node of the line after it *)
  | Ended
  | Failed of string  (* the error's name *)

type task_cell = { mutable task_result : value option; mutable task_cancel : unit -> unit }

(* A channel, in vexc --run and the playground: the values sent and not received yet, and
   the tasks waiting on it, to receive or to send while it is full, each parked with what
   resumes it. OCaml frees it once no task holds it. See Tasks below. *)
and chan = {
  items : value Queue.t;
  capacity : int64;
  mutable receivers : parked list;
  mutable senders : parked list;
}

(* A task waiting on a channel, to receive or to send, until a time on Unix.gettimeofday. *)
and parked = { mutable resume : unit -> unit; mutable timed_out : bool; on : chan; until : float; gone : unit -> bool  (* its task was cancelled *);
  receives : bool option  (* on a channel, whether to receive or to send; None on a WebSocket, which gives turns itself *) }

(* HTTP, in vexc --run: a request (the method as its variant's name, the URL of one built to
   send), a response, and a Stop, which servers look at while they wait. *)
and http_request = { r_method : string; r_url : string option; r_path : string; r_query : (string * string) list; r_headers : (string * string) list; r_body : string }
and http_response = { s_status : string; s_broken : bool; s_headers : (string * string) list; s_body : string; s_open : ws_open option }

(* A response taking the connection over for a WebSocket: its settings, and what runs its handler. *)
and ws_open = { o_origins : string list; o_max : int64; o_ping : int64; o_handler : web_socket -> int * string }

(* A WebSocket: see WebSockets below, and the C runtime's vex_WsCell. *)
and web_socket = {
  mutable w_fd : Unix.file_descr option;
  w_client : bool;
  w_max : int;
  w_ping : int64;
  w_stop : stop option;
  w_gate : chan;  (* where tasks wait to receive, or for their turn to send *)
  w_flush : chan;  (* where a task waits for its message to be written *)
  mutable w_poked : bool;  (* its pump has something to look at *)
  mutable w_turn : (parked * (unit -> bool)) option;
  mutable w_taker : (parked * (unit -> bool)) option;
  mutable w_handled : bool;
  w_head : Buffer.t;
  mutable w_in_payload : bool;
  mutable w_left : int;
  mutable w_mask_at : int;
  mutable w_message : int;
  w_data : Buffer.t;
  w_control : Buffer.t;
  mutable w_rest : string;
  mutable w_ready : value option;
  mutable w_out : string;
  mutable w_at : int;
  mutable w_queued : int;
  mutable w_written : int;
  mutable w_pong : string option;
  mutable w_pinged : bool;
  mutable w_heard : float;
  mutable w_close_sent : bool;
  mutable w_close_got : bool;
  mutable w_failing : bool;
  mutable w_broken : bool;
  mutable w_close_by : float;
  mutable w_why : (string * string) option;
  w_marks : int Queue.t;  (* where each message of a room not written yet ends, in all that was queued *)
  mutable w_told : int;  (* the last broadcast that reached it, or left it out *)
}

(* A WebSocketRoom: a member for each join, in the order they came. *)
and room = { room_capacity : int; mutable members : room_member list }
and room_member = { m_socket : web_socket }

and stop = { mutable fired : bool; on_signal : bool }

and value =
  | V_int of int64
  | V_float of float
  | V_decimal of int64 * int  (* digits and scale: 2.50 is (250, 2) *)
  | V_symbol of string  (* its UTF-8 text *)
  | V_bytes of string  (* the bytes themselves *)
  | V_path of string
  | V_file of string  (* its path *)
  | V_directory of string  (* its path *)
  | V_quantity of string * int64 * string  (* a Duration or a FileSize: its type, its number and its unit *)
  | V_line_reader of string * int64  (* a path, and where the next line starts *)
  | V_line of string * string * int64  (* its text, then the reader of the lines after it *)
  | V_file_writer of out_channel
  | V_input_reader of input_node
  | V_input_line of string * input_node  (* its text, then the reader of the lines after it *)
  | V_string of string
  | V_bool of bool
  | V_nothing
  | V_ok of value
  | V_error of value
  | V_record of string * (string * value) list  (* a value of a declared type *)
  | V_builtin_error of string
  | V_list of value list
  | V_lambda of lambda * (string * value) list  (* with the values it was created among *)
  | V_some of value
  | V_variant of string  (* a variant of an enumerable *)
  | V_none
  (* Only when running a whole program: *)
  | V_enum of string * string  (* an enumerable's variant, knowing its enumerable *)
  | V_map of (value * value) list  (* in the order the keys came *)
  | V_set of value list
  | V_test of string * value  (* a test's name and function *)
  | V_message_error of string * string  (* an AssertionError or a JSON error: its kind, and its message *)
  | V_task of task_cell  (* a spawned task: what it gave, once it ended *)
  | V_channel of chan  (* a channel's receiving end *)
  | V_sender of chan
  | V_http_server of int64 * int64 * int64 * int64  (* port, largest body, header and stop limits in milliseconds *)
  | V_http_request of http_request
  | V_http_response of http_response
  | V_stop of stop
  | V_web_socket of web_socket
  | V_web_socket_room of room
  | V_socket of Unix.file_descr  (* a server already listening, spawned: see Spawn *)

(* Duration(value =, unit =) or FileSize(value =, unit =), from its arguments' values: the
   value itself when it was checked while compiling, and a Result otherwise. *)
let make_quantity name args ~checked =
  let unit = match List.assoc "unit" args with V_variant u | V_enum (_, u) -> u | _ -> failwith name in
  let value = match List.assoc "value" args with V_int n -> n | _ -> failwith name in
  if checked then V_quantity (name, value, unit)
  else
    match quantity_error name value unit with
    | None -> V_ok (V_quantity (name, value, unit))
    | Some error -> V_error (V_builtin_error error)

(* The milliseconds of a Duration, or the bytes of a FileSize. *)
let total_of = function V_quantity (n, value, unit) -> quantity_total n value unit | _ -> failwith "a quantity"

exception Give_up
exception Returned of value
(* return again: the function runs again, on this receiver and with these values. *)
exception Again_round of value option * (string * value) list
exception Tried of value  (* a try met an error: the function gives that error back *)

(* Whether a text reads as a number the way Vex writes one: -12, or 2.5 when decimals
   are allowed. Same rule as the C runtime's vex_number_text. *)
let number_text decimals s =
  let n = String.length s in
  let digits i = let j = ref i in while !j < n && s.[!j] >= '0' && s.[!j] <= '9' do incr j done; !j in
  let i = if n > 0 && s.[0] = '-' then 1 else 0 in
  let j = digits i in
  j > i && (j = n || (decimals && s.[j] = '.' && (let k = digits (j + 1) in k > j + 1 && k = n)))

(* The same text as the C runtime's vex_float_to_text: 15 significant digits, and always
   a dot, so 200.0 reads "200.0" and not "200". *)
let float_text f =
  let s = sprintf "%.15g" f in
  if String.exists (fun c -> c = '.' || c = 'e') s then s else s ^ ".0"

(* ---------- Decimal arithmetic ----------

   The same steps as the C runtime's vex_decimal_* functions, on 64-bit integers only.
   A Decimal is (digits, scale): its value is digits / 10^scale, with scale 0 to 18.
   Dividing works on magnitudes, unsigned, so the smallest Integer has one too. *)

let pow10 k = let r = ref 1L in for _ = 1 to k do r := Int64.mul !r 10L done; !r

let checked_add a b =
  let sum = Int64.add a b in
  if a >= 0L = (b >= 0L) && sum >= 0L <> (a >= 0L) then None else Some sum

let checked_sub a b =
  let d = Int64.sub a b in
  if a >= 0L <> (b >= 0L) && d >= 0L <> (a >= 0L) then None else Some d

let checked_mul a b =
  let p = Int64.mul a b in
  if (a = -1L && b = Int64.min_int) || (b = -1L && a = Int64.min_int) || (a <> 0L && Int64.div p a <> b) then None
  else Some p

let decimal_rescale (d, s) s' = checked_mul d (pow10 (s' - s))

let decimal_add op (da, sa) (db, sb) =
  let s = max sa sb in
  match (decimal_rescale (da, sa) s, decimal_rescale (db, sb) s) with
  | Some x, Some y -> Option.map (fun r -> (r, s)) (op x y)
  | _ -> None

let decimal_multiply (da, sa) (db, sb) =
  if sa + sb > max_scale then None else Option.map (fun r -> (r, sa + sb)) (checked_mul da db)

(* Whole parts first, then the parts after the dot, which always fit side by side. *)
let decimal_compare (da, sa) (db, sb) =
  let ia = Int64.div da (pow10 sa) and ib = Int64.div db (pow10 sb) in
  if ia <> ib then compare ia ib
  else
    let s = max sa sb in
    compare
      (Int64.mul (Int64.rem da (pow10 sa)) (pow10 (s - sa)))
      (Int64.mul (Int64.rem db (pow10 sb)) (pow10 (s - sb)))

(* What a division leaves after the kept digits, compared with half of the last one. *)
type rest = Exact | Below_half | Half | Above_half

let unsigned_less a b = Int64.unsigned_compare a b < 0

(* The magnitude of ua / ub * 10^e, cut to a whole number, and what it leaves; None
   when it cannot fit. e is from -18 to 36. *)
let magnitude_divide ua ub e =
  if e >= 0 then begin
    let q = ref (Int64.unsigned_div ua ub) and r = ref (Int64.unsigned_rem ua ub) in
    let fits = ref true in
    for _ = 1 to e do
      if !fits then begin
        if unsigned_less 922337203685477580L !q then fits := false
        else begin
          (* The next digit: 10 * r over ub, added ten times so it never overflows. *)
          let r10 = ref 0L and digit = ref 0L in
          for _ = 1 to 10 do
            r10 := Int64.add !r10 !r;
            if not (unsigned_less !r10 ub) then begin
              r10 := Int64.sub !r10 ub;
              digit := Int64.add !digit 1L
            end
          done;
          q := Int64.add (Int64.mul !q 10L) !digit;
          r := !r10
        end
      end
    done;
    if not !fits then None
    else
      let rest =
        if !r = 0L then Exact
        else
          let other = Int64.sub ub !r in
          if unsigned_less !r other then Below_half else if !r = other then Half else Above_half
      in
      Some (!q, rest)
  end
  else
    let p = pow10 (-e) in
    let t = Int64.unsigned_div ua ub and r = Int64.unsigned_rem ua ub in
    let m = Int64.unsigned_rem t p and half = Int64.div p 2L in
    let rest =
      if m = 0L && r = 0L then Exact
      else if unsigned_less m half then Below_half
      else if m = half then if r = 0L then Half else Above_half
      else Above_half
    in
    Some (Int64.unsigned_div t p, rest)

(* The rounded magnitude q, given its sign, as digits; None when it cannot fit. *)
let decimal_rounded rounding negative (q, rest) =
  let up =
    rest <> Exact
    &&
    match rounding with
    | "Up" -> true
    | "Down" -> false
    | "HalfUp" -> rest <> Below_half
    | "HalfEven" -> rest = Above_half || (rest = Half && Int64.logand q 1L = 1L)
    | "Ceiling" -> not negative
    | _ -> negative
  in
  let q = if up then Int64.add q 1L else q in
  if negative then if unsigned_less Int64.min_int q then None else Some (Int64.neg q)
  else if unsigned_less q Int64.min_int then Some q
  else None

let magnitude d = if d < 0L then Int64.neg d else d

(* a / b, kept to [scale] digits after the dot. *)
let decimal_divide (da, sa) (db, sb) scale rounding =
  if db = 0L then Error "DivisionByZeroError"
  else if scale < 0 || scale > max_scale then Error "OverflowError"
  else
    match magnitude_divide (magnitude da) (magnitude db) (scale + sb - sa) with
    | None -> Error "OverflowError"
    | Some qr -> (
        match decimal_rounded rounding (da < 0L <> (db < 0L)) qr with
        | Some d -> Ok (d, scale)
        | None -> Error "OverflowError")

(* A Float, read as it is written with 15 digits, then rounded to [scale]. *)
let decimal_of_float f scale rounding =
  if scale < 0 || scale > max_scale then Error "OverflowError"
  else
    (* d.dddddddddddddde±x: the 15 digits Float.to_string writes, times 10^(x - 14). *)
    let text = sprintf "%.14e" f in
    let e_at = String.index text 'e' in
    let mantissa = String.sub text 0 e_at in
    let exponent = String.sub text (e_at + 1) (String.length text - e_at - 1) in
    let exponent = int_of_string (if exponent.[0] = '+' then String.sub exponent 1 (String.length exponent - 1) else exponent) in
    let digits = Int64.of_string (String.concat "" (String.split_on_char '.' mantissa)) in
    let e = exponent - 14 + scale in
    if digits = 0L then Ok (0L, scale)
    else if e >= 0 then
      if e > max_scale then Error "OverflowError"
      else match checked_mul digits (pow10 e) with Some d -> Ok (d, scale) | None -> Error "OverflowError"
    else
      let qr = if -e > max_scale then (0L, Below_half) else Option.get (magnitude_divide (magnitude digits) 1L e) in
      match decimal_rounded rounding (digits < 0L) qr with Some d -> Ok (d, scale) | None -> Error "OverflowError"

(* 2.50 reads "2.50": every digit of the scale is written. *)
let decimal_text (d, s) =
  if s = 0 then Int64.to_string d
  else
    let digits = sprintf "%Lu" (magnitude d) in
    let digits = String.make (max 0 (s + 1 - String.length digits)) '0' ^ digits in
    let cut = String.length digits - s in
    (if d < 0L then "-" else "") ^ String.sub digits 0 cut ^ "." ^ String.sub digits cut s

(* Bytes from numbers, each from 0 to 255, or a ConversionError. *)
let bytes_of_integers items =
  if List.for_all (function V_int n -> n >= 0L && n <= 255L | _ -> false) items then
    V_ok (V_bytes (String.concat "" (List.map (function V_int n -> String.make 1 (Char.chr (Int64.to_int n)) | _ -> "") items)))
  else V_error (V_builtin_error "ConversionError")

(* Bytes as Vex writes them: Bytes(value = [104, 105]). *)
let bytes_text b =
  "Bytes(value = [" ^ String.concat ", " (List.init (String.length b) (fun i -> string_of_int (Char.code b.[i]))) ^ "])"

(* Built-in functions of values, as the C runtime computes them. *)
(* A path from a list of texts: an InvalidPathError when one is not a valid part. *)
let path_from_values items =
  match path_of_parts (List.map (function V_string x -> x | _ -> "") items) with
  | Some p -> V_ok (V_path p)
  | None -> V_error (V_builtin_error "InvalidPathError")

let builtin_method rv m av =
  let arg n = match List.assoc_opt n av with Some v -> v | None -> raise Give_up in
  let int n = match arg n with V_int v -> v | _ -> raise Give_up in
  let flt n = match arg n with V_float v -> v | _ -> raise Give_up in
  let dec n = match arg n with V_decimal (d, s) -> (d, s) | _ -> raise Give_up in
  let rounding () = match arg "rounding" with V_variant v | V_enum (_, v) -> v | _ -> raise Give_up in
  let scale () = match arg "scale" with V_int n when n >= 0L && n <= 18L -> Int64.to_int n | V_int _ -> -1 | _ -> raise Give_up in
  let decimal_result = function
    | Ok (d, s) -> V_ok (V_decimal (d, s))
    | Error er -> V_error (V_builtin_error er)
  in
  let overflow = function Some (d, s) -> Ok (d, s) | None -> Error "OverflowError" in
  match (rv, m) with
  | V_decimal (d, s), "plus" -> decimal_result (overflow (decimal_add checked_add (d, s) (dec "value")))
  | V_decimal (d, s), "minus" -> decimal_result (overflow (decimal_add checked_sub (d, s) (dec "value")))
  | V_decimal (d, s), "multiplied_by" -> decimal_result (overflow (decimal_multiply (d, s) (dec "value")))
  | V_decimal (d, s), "divided_by" -> decimal_result (decimal_divide (d, s) (dec "value") (scale ()) (rounding ()))
  | V_decimal (d, s), "round" -> decimal_result (decimal_divide (d, s) (1L, 0) (scale ()) (rounding ()))
  | V_decimal (d, s), "equals" -> V_bool (decimal_compare (d, s) (dec "value") = 0)
  | V_decimal (d, s), "is_less_than" -> V_bool (decimal_compare (d, s) (dec "value") < 0)
  | V_decimal (d, s), "is_greater_than" -> V_bool (decimal_compare (d, s) (dec "value") > 0)
  | V_decimal (d, s), "is_between" ->
      V_bool (decimal_compare (d, s) (dec "minimum") >= 0 && decimal_compare (d, s) (dec "maximum") <= 0)
  | V_decimal (d, s), "to_string" -> V_string (decimal_text (d, s))
  | V_decimal (d, s), "to_float" -> V_float (float_of_string (decimal_text (d, s)))
  | V_int a, "to_decimal" -> V_decimal (a, 0)
  | V_string a, "to_decimal" -> (
      match decimal_of_text a with
      | Ok (d, s) -> V_ok (V_decimal (d, s))
      | Error _ -> V_error (V_builtin_error "ConversionError"))
  | V_float a, "to_decimal" -> decimal_result (decimal_of_float a (scale ()) (rounding ()))
  | V_int a, "plus" ->
      let b = int "value" in
      let sum = Int64.add a b in
      if a >= 0L = (b >= 0L) && sum >= 0L <> (a >= 0L) then V_error (V_builtin_error "OverflowError")
      else V_ok (V_int sum)
  | V_int a, "minus" ->
      let b = int "value" in
      let d = Int64.sub a b in
      if a >= 0L <> (b >= 0L) && d >= 0L <> (a >= 0L) then V_error (V_builtin_error "OverflowError")
      else V_ok (V_int d)
  | V_int a, "multiplied_by" ->
      let b = int "value" in
      let p = Int64.mul a b in
      if (a = -1L && b = Int64.min_int) || (b = -1L && a = Int64.min_int) || (a <> 0L && Int64.div p a <> b)
      then V_error (V_builtin_error "OverflowError")
      else V_ok (V_int p)
  | V_int a, "divided_by" ->
      let b = int "value" in
      if b = 0L then V_error (V_builtin_error "DivisionByZeroError")
      else if a = Int64.min_int && b = -1L then V_error (V_builtin_error "OverflowError")
      else V_ok (V_int (Int64.div a b))
  | V_int a, "remainder" ->
      let b = int "value" in
      if b = 0L then V_error (V_builtin_error "DivisionByZeroError")
      else if b = -1L then V_ok (V_int 0L)
      else V_ok (V_int (Int64.rem a b))
  | V_float a, ("plus" | "minus" | "multiplied_by" | "divided_by") ->
      let b = flt "value" in
      if m = "divided_by" && b = 0.0 then V_error (V_builtin_error "DivisionByZeroError")
      else
        let x =
          match m with "plus" -> a +. b | "minus" -> a -. b | "multiplied_by" -> a *. b | _ -> a /. b
        in
        if Float.is_finite x then V_ok (V_float (if x = 0.0 then 0.0 else x))
        else V_error (V_builtin_error "OverflowError")
  | V_int a, "equals" -> V_bool (a = int "value")
  | V_int a, "is_less_than" -> V_bool (a < int "value")
  | V_int a, "is_greater_than" -> V_bool (a > int "value")
  | V_int a, "is_between" -> V_bool (a >= int "minimum" && a <= int "maximum")
  | V_float a, "equals" -> V_bool (a = flt "value")
  | V_float a, "is_less_than" -> V_bool (a < flt "value")
  | V_float a, "is_greater_than" -> V_bool (a > flt "value")
  | V_float a, "is_between" -> V_bool (a >= flt "minimum" && a <= flt "maximum")
  | V_string a, "equals" -> V_bool (match arg "value" with V_string b -> a = b | _ -> raise Give_up)
  | V_string a, "length" -> V_int (Int64.of_int (List.length (symbols_of a)))
  | V_string a, "to_symbols" -> V_list (List.map (fun r -> V_symbol r) (symbols_of a))
  | V_symbol a, "equals" -> V_bool (match arg "value" with V_symbol b -> a = b | _ -> raise Give_up)
  | V_symbol a, "to_string" -> V_string a
  | V_symbol a, "codes" -> V_list (List.map (fun c -> V_int (Int64.of_int c)) (codes_of a))
  | V_string a, "to_bytes" -> V_bytes a
  | V_string a, "to_path" -> if path_valid a then V_ok (V_path a) else V_error (V_builtin_error "InvalidPathError")
  | V_path a, "join" -> (
      match arg "part" with
      | V_string part -> (
          match path_join a part with Some p -> V_ok (V_path p) | None -> V_error (V_builtin_error "InvalidPathError"))
      | _ -> raise Give_up)
  | V_path a, "equals" -> ( match arg "value" with V_path b -> V_bool (a = b) | _ -> raise Give_up)
  | V_path a, "to_string" -> V_string a
  | (V_file a | V_directory a), "path" -> V_path a
  | V_quantity (n, value, unit), ("byte_count" | "to_milliseconds") -> V_int (quantity_total n value unit)
  | V_quantity (n, value, unit), "to_text" -> V_string (file_size_text (quantity_total n value unit))
  | V_quantity (n, value, unit), (("equals" | "is_less_than" | "is_greater_than") as m) -> (
      let a = quantity_total n value unit in
      match arg "value" with
      | V_quantity (n, value, unit) ->
          let b = quantity_total n value unit in
          V_bool (match m with "equals" -> a = b | "is_less_than" -> a < b | _ -> a > b)
      | _ -> raise Give_up)
  | V_file p, "lines" -> V_line_reader (p, 0L)
  | V_line (text, _, _), "text" -> V_string text
  | V_line (_, p, offset), "next" -> V_line_reader (p, offset)
  | V_input_line (text, _), "text" -> V_string text
  | V_input_line (_, next), "next" -> V_input_reader next
  | V_bytes a, "length" -> V_int (Int64.of_int (String.length a))
  | V_bytes a, "is_empty" -> V_bool (a = "")
  | V_bytes a, "get" ->
      let i = int "index" in
      if i >= 0L && i < Int64.of_int (String.length a) then V_some (V_int (Int64.of_int (Char.code a.[Int64.to_int i]))) else V_none
  | V_bytes a, "append" -> ( match arg "value" with V_bytes b -> V_bytes (a ^ b) | _ -> raise Give_up)
  | V_bytes a, "equals" -> ( match arg "value" with V_bytes b -> V_bool (a = b) | _ -> raise Give_up)
  | V_bytes a, "to_integers" -> V_list (List.init (String.length a) (fun i -> V_int (Int64.of_int (Char.code a.[i]))))
  | V_bytes a, "to_hex" -> V_string (String.concat "" (List.init (String.length a) (fun i -> sprintf "%02x" (Char.code a.[i]))))
  | V_bytes a, "to_string" ->
      if String.is_valid_utf_8 a && not (String.contains a '\000') then V_ok (V_string a)
      else V_error (V_builtin_error "ConversionError")
  | V_string a, "is_empty" -> V_bool (a = "")
  | V_string a, ("contains" | "starts_with" | "ends_with") -> (
      match arg "value" with
      | V_string b ->
          let la = String.length a and lb = String.length b in
          V_bool
            (match m with
             | "starts_with" -> lb <= la && String.sub a 0 lb = b
             | "ends_with" -> lb <= la && String.sub a (la - lb) lb = b
             | _ ->
                 let rec at i = i + lb <= la && (String.sub a i lb = b || at (i + 1)) in
                 at 0)
      | _ -> raise Give_up)
  | V_string a, "split" -> (
      match arg "separator" with
      | V_string "" -> V_list (List.map (fun c -> V_string c) (symbols_of a))
      | V_string sep ->
          let ls = String.length sep in
          let rec go start i acc =
            if i + ls > String.length a then List.rev (String.sub a start (String.length a - start) :: acc)
            else if String.sub a i ls = sep then go (i + ls) (i + ls) (String.sub a start (i - start) :: acc)
            else go start (i + 1) acc
          in
          V_list (List.map (fun x -> V_string x) (go 0 0 []))
      | _ -> raise Give_up)
  | V_bool a, "equals" -> V_bool (match arg "value" with V_bool b -> a = b | _ -> raise Give_up)
  | V_int a, "to_string" -> V_string (Int64.to_string a)
  | V_float a, "to_string" -> V_string (float_text a)
  | V_bool a, "to_string" -> V_string (if a then "true" else "false")
  | V_string a, "to_string" -> V_string a
  | V_int a, "to_float" -> V_float (Int64.to_float a)
  | V_string a, "to_integer" -> (
      match if number_text false a then Int64.of_string_opt a else None with
      | Some n -> V_ok (V_int n)
      | None -> V_error (V_builtin_error "ConversionError"))
  | V_string a, "to_float" -> (
      match if number_text true a then float_of_string_opt a else None with
      | Some f when Float.is_finite f -> V_ok (V_float (if f = 0.0 then 0.0 else f))
      | _ -> V_error (V_builtin_error "ConversionError"))
  | V_float a, ("round" | "floor" | "ceil") ->
      let r = match m with "round" -> Float.round a | "floor" -> floor a | _ -> ceil a in
      if r >= -9223372036854775808.0 && r < 9223372036854775808.0 then V_ok (V_int (Int64.of_float r))
      else V_error (V_builtin_error "OverflowError")
  | V_bool a, "not" -> V_bool (not a)
  | V_bool a, "and" -> V_bool (a && (match arg "value" with V_bool b -> b | _ -> raise Give_up))
  | V_bool a, "or" -> V_bool (a || (match arg "value" with V_bool b -> b | _ -> raise Give_up))
  | _ -> raise Give_up


let evaluate_constructors (_prog : program) (c : checked) : unit =
  let fuel = ref 0 in
  let lookup env n = match List.assoc_opt n env with Some v -> v | None -> raise Give_up in
  let field v f =
    match v with
    | V_record (_, fs) -> ( match List.assoc_opt f fs with Some v -> v | None -> raise Give_up)
    | V_quantity (_, value, unit) -> if f = "value" then V_int value else V_variant unit
    | _ -> raise Give_up
  in
  let text_of = function
    | V_bool b -> if b then "true" else "false"
    | V_int n -> Int64.to_string n
    | V_float f -> float_text f
    | V_decimal (d, s) -> decimal_text (d, s)
    | V_symbol s | V_string s | V_path s -> s
    | _ -> raise Give_up
  in
  let error_name = function V_record (n, _) | V_builtin_error n -> n | _ -> raise Give_up in
  let receiver_name f = match f.owner with Receiver (r, _, _) -> r | _ -> raise Give_up in
  (* Equal values: fields are compared by name, whatever order they were written in. *)
  let rec same a b =
    let fields fa fb =
      List.length fa = List.length fb
      && List.for_all (fun (k, v) -> match List.assoc_opt k fb with Some w -> same v w | None -> false) fa
    in
    match (a, b) with
    | V_variant x, V_variant y -> x = y
    | V_record (x, fa), V_record (y, fb) -> x = y && fields fa fb
    | V_list xs, V_list ys -> List.length xs = List.length ys && List.for_all2 same xs ys
    | V_some x, V_some y -> same x y
    | V_decimal (da, sa), V_decimal (db, sb) -> decimal_compare (da, sa) (db, sb) = 0
    | V_symbol x, V_symbol y -> x = y
    | V_bytes x, V_bytes y -> x = y
    | V_quantity _, V_quantity _ -> total_of a = total_of b
    | (V_int _ | V_float _ | V_string _ | V_bool _ | V_none | V_nothing), _ -> a = b
    | _ -> raise Give_up
  in
  let builtin = builtin_method in
  let integer_add a b =
    let sum = Int64.add a b in
    if a >= 0L = (b >= 0L) && sum >= 0L <> (a >= 0L) then None else Some sum
  in
  let rec eval env (e : expr) : value =
    decr fuel;
    if !fuel <= 0 then raise Give_up;
    let args_of args = List.map (fun a -> (a.arg_name, eval env a.value)) args in
    let record name args =
      let given = args_of args in
      V_record (name, List.map (fun (f, _) -> (f, lookup given f)) (Hashtbl.find c.u.fields_of name))
    in
    match e.desc with
    | Method_of _ -> raise Give_up
    | Int n -> V_int n
    | Nothing_value -> V_nothing
    | Float (f, _) -> V_float f
    | Decimal_lit (d, s) -> V_decimal (d, s)
    | Symbol_lit s -> V_symbol s
    | Bytes_lit b -> V_bytes b
    | Text parts ->
        V_string
          (String.concat ""
             (List.map
                (function
                  | Lit s -> s
                  | Interp it -> (
                      let v = List.fold_left field (lookup env it.var) it.fields in
                      (* A declared type reads as text through its own to_string(). *)
                      let own n =
                        match Hashtbl.find_opt c.methods_tbl (n, "to_string") with
                        | Some (f, _, _) -> text_of (run f [ (receiver_name f, v) ])
                        | None -> raise Give_up
                      in
                      match (it.ity, v) with
                      | Some (T_user (n, _) | T_error n | T_enum n), _ -> own n
                      | Some (T_contract _ | T_oneof _), V_record (n, _) -> own n
                      | Some (T_contract _ | T_oneof _), _ -> raise Give_up
                      | _ -> text_of v))
                parts))
    | Var n -> (
        match List.assoc_opt n env with
        | Some v -> v
        | None -> raise Give_up)
    | Call (("[map]" | "Entry" | "[entry]"), _) | Empty_set _ | Static_of _ -> raise Give_up
    | Call ("Path", [ a ]) -> ( match eval env a.value with V_string p -> V_path p | _ -> raise Give_up)
    | Call ((("Duration" | "FileSize") as n), args) ->
        make_quantity n (args_of args) ~checked:(match e.ty with Some (T_result _) -> false | _ -> true)
    | Call ("File", [ a ]) -> ( match eval env a.value with V_path p -> V_file p | _ -> raise Give_up)
    | Call ("Directory", [ a ]) -> ( match eval env a.value with V_path p -> V_directory p | _ -> raise Give_up)
    | Call (name, args) when is_upper name.[0] -> (
        match Hashtbl.find_opt c.ctors name with
        | Some (f, _, ret) -> (
            match (run f (args_of args), ret, e.ty) with
            | V_ok v, T_result _, Some t when not (is_result t) -> v
            | v, _, _ -> v)
        | None when List.mem name error_types -> V_builtin_error name
        | None -> record name args)
    | Call (name, args) when List.mem_assoc name env -> (
        let av = args_of args in
        match List.assoc name env with
        | V_lambda (l, cenv) when not l.l_async ->
            run_body l.l_body (List.map (fun (n, _, _) -> (n, lookup av n)) l.l_params @ cenv)
        | _ -> raise Give_up)
    | Call _ -> raise Give_up
    | Construct (name, args) -> record name args
    | List_lit items -> V_list (List.map (eval env) items)
    | Lambda l -> V_lambda (l, env)
    | Box (inner, _) | Widen (inner, _) -> eval env inner
    | Field (inner, f) -> field (eval env inner) f
    | Static (n, m, args) when Hashtbl.mem c.statics (n, m) ->
        let f, _, _ = Hashtbl.find c.statics (n, m) in
        if f.is_async then raise Give_up;
        run f (args_of args)
    | Static ("Symbol", "from_codes", [ a ]) -> (
        let codes =
          match eval env a.value with
          | V_list items ->
              List.map (function V_int n when n >= 0L && n <= 0x10FFFFL -> Int64.to_int n | V_int _ -> -1 | _ -> raise Give_up) items
          | _ -> raise Give_up
        in
        match symbol_of_codes codes with
        | Some r -> V_ok (V_symbol r)
        | None -> V_error (V_builtin_error "ConversionError"))
    | Static ("Bytes", "from_integers", [ a ]) -> (
        match eval env a.value with
        | V_list items -> bytes_of_integers items
        | _ -> raise Give_up)
    | Static ("Path", "from_parts", [ a ]) -> ( match eval env a.value with V_list items -> path_from_values items | _ -> raise Give_up)
    | Static _ | Await _ | Spawn _ | Again _ -> raise Give_up
    | Method (_, ("to_json" | "parse_json" | "json"), _) -> raise Give_up
    | Method (recv, m, args) -> (
        let rv = eval env recv in
        match rv with
        | (V_variant _ | V_list _) when m = "equals" -> V_bool (same rv (eval env (List.hd args).value))
        | V_list items -> list_builtin items m (List.map (fun a -> (a.arg_name, eval env a.value)) args)
        | V_builtin_error n when m = "message" -> V_string (List.assoc n builtin_messages)
        | V_record (n, _) when m = "equals" && not (Hashtbl.mem c.methods_tbl (n, "equals")) ->
            V_bool (same rv (eval env (List.hd args).value))
        | V_record (n, _) when m = "message" && Hashtbl.mem c.methods_tbl (n, "message") ->
            let f, _, _ = Hashtbl.find c.methods_tbl (n, "message") in
            run f [ (receiver_name f, rv) ]
        (* A contract's function: the one of the type the value really is. *)
        | V_record (n, _) when (match recv.ty with Some (T_contract _) -> true | _ -> false) ->
            let f, _, _ = Hashtbl.find c.methods_tbl (n, m) in
            if f.is_async then raise Give_up;
            run f ((receiver_name f, rv) :: args_of args)
        (* A variant only knows its own name: its union is the one implementing the
           contract that has it, when there is exactly one. *)
        | V_variant v when (match recv.ty with Some (T_contract _) -> true | _ -> false) -> (
            let cn = match recv.ty with Some (T_contract cn) -> cn | _ -> assert false in
            let owners =
              Hashtbl.fold
                (fun n (d : union_decl) acc ->
                  if List.mem_assoc cn d.uimplements && List.mem_assoc v d.variants then n :: acc
                  else acc)
                c.u.enums []
            in
            match owners with
            | [ n ] ->
                let f, _, _ = Hashtbl.find c.methods_tbl (n, m) in
                if f.is_async then raise Give_up;
                run f ((receiver_name f, rv) :: args_of args)
            | _ -> raise Give_up)
        (* A field holding a function: its parameters have the field's names. *)
        | V_record (_, fs) when (match List.assoc_opt m fs with Some (V_lambda _) -> true | _ -> false) -> (
            let av = args_of args in
            match List.assoc m fs with
            | V_lambda (l, cenv) when not l.l_async ->
                run_body l.l_body (List.map (fun (n, _, _) -> (n, lookup av n)) l.l_params @ cenv)
            | _ -> raise Give_up)
        | _ ->
        let av = args_of args in
        match owner_of_method c.u c.methods_tbl (match recv.ty with Some t -> t | None -> raise Give_up) m with
        | Some n ->
            let f, _, _ = Hashtbl.find c.methods_tbl (n, m) in
            if f.is_async then raise Give_up;
            run f ((receiver_name f, rv) :: av)
        | None -> builtin rv m av)
    | Variant ("Boolean", v, _) -> V_bool (v = "True")
    | Variant (n, v, None) when Hashtbl.mem c.u.enums n -> V_variant v
    | Variant ("Maybe", "Some", Some p) -> V_some (eval env p)
    | Variant ("Maybe", _, _) -> V_none
    | Variant (_, "Ok", None) -> V_ok V_nothing
    | Variant (_, "Ok", Some p) -> V_ok (eval env p)
    | Variant (_, _, Some p) -> V_error (eval env p)
    | Variant _ -> raise Give_up
    | Try inner -> (
        match eval env inner with V_ok v -> v | V_error er -> raise (Tried er) | _ -> raise Give_up)
    | Match (scrutinee, arms) -> (
        let sv = eval env scrutinee in
        let matches a =
          match (a.pattern, sv) with
          | P_variant (_, "Ok"), V_ok _ | P_variant (_, "Error"), V_error _ -> true
          | P_variant (_, "True"), V_bool true | P_variant (_, "False"), V_bool false -> true
          | P_variant (_, "Some"), V_some _ | P_variant (_, "None"), V_none -> true
          | P_variant (_, v), V_variant v' -> v = v'
          | P_type n, (V_record _ | V_builtin_error _) ->
              List.mem (error_name sv) (type_leaves c.u (resolve c.u { tname = n; targs = []; tpos = a.arm_pos; tfunc = None }))
          | _ -> false
        in
        let a = match List.find_opt matches arms with Some a -> a | None -> raise Give_up in
        let env =
          match (a.binding, sv) with
          | None, _ -> env
          | Some (b, _, _), (V_ok v | V_error v | V_some v) -> (b, v) :: env
          | Some _, _ -> raise Give_up
        in
        match a.body with Value b -> eval env b | Block (stmts, _) -> block env stmts)
  and block env = function
    | [] -> raise Give_up
    | Yield (_, e) :: _ -> eval env e
    | Return (_, { desc = Again inner; _ }) :: _ -> (
        let values args = List.map (fun a -> (a.arg_name, eval env a.value)) args in
        match (match inner.desc with Await c -> c | _ -> inner).desc with
        | Method (r, _, args) ->
            let rv = eval env r in
            raise (Again_round (Some rv, values args))
        | Static (_, _, args) | Static_of (_, _, Some args) -> raise (Again_round (None, values args))
        | _ -> raise Give_up)
    | Return (_, e) :: _ -> raise (Returned (eval env e))
    | Variable (_, n, _, _, e) :: rest -> block ((n, eval env e) :: env) rest
    | Expr_stmt e :: rest ->
        ignore (eval env e);
        block env rest
  (* return again: a loop, like when the program runs (see interpret). *)
  and run f env =
    let env = ref env and result = ref None in
    while Option.is_none !result do
      match run_body f.body !env with
      | v -> result := Some v
      | exception Again_round (rv, av) ->
          env := (match (rv, f.owner) with Some v, Receiver (r, _, _) -> (r, v) :: av | _ -> av)
    done;
    Option.get !result
  and run_body body env = try ignore (block env body); raise Give_up with Returned v -> v | Tried er -> V_error er
  and apply fn (inputs : value list) =
    match fn with
    | V_lambda (l, cenv) -> run_body l.l_body (List.map2 (fun (n, _, _) v -> (n, v)) l.l_params inputs @ cenv)
    | _ -> raise Give_up
  and list_builtin items m av =
    let arg n = lookup av n in
    match m with
    | "length" -> V_int (Int64.of_int (List.length items))
    | "is_empty" -> V_bool (items = [])
    | "get" -> (
        match arg "index" with
        | V_int i when i >= 0L && i < Int64.of_int (List.length items) -> V_some (List.nth items (Int64.to_int i))
        | V_int _ -> V_none
        | _ -> raise Give_up)
    | "first" -> ( match items with x :: _ -> V_some x | [] -> V_none)
    | "last" -> ( match List.rev items with x :: _ -> V_some x | [] -> V_none)
    | "find" -> (
        match List.find_opt (fun x -> apply (arg "with") [ x ] = V_bool true) items with
        | Some x -> V_some x
        | None -> V_none)
    | "append" -> V_list (items @ [ arg "value" ])
    | "join" -> (
        match arg "separator" with
        | V_string sep -> V_string (String.concat sep (List.map (function V_string x -> x | _ -> raise Give_up) items))
        | _ -> raise Give_up)
    | "to_path" -> path_from_values items
    | "sum" -> (
        let step total item =
          match (total, item) with
          | V_ok (V_int a), V_int b -> ( match integer_add a b with Some x -> V_ok (V_int x) | None -> V_error (V_builtin_error "OverflowError"))
          | V_ok (V_float a), V_float b ->
              let x = a +. b in
              if Float.is_finite x then V_ok (V_float (if x = 0.0 then 0.0 else x)) else V_error (V_builtin_error "OverflowError")
          | V_ok (V_decimal (da, sa)), V_decimal (db, sb) -> (
              match decimal_add checked_add (da, sa) (db, sb) with
              | Some (d, s) -> V_ok (V_decimal (d, s))
              | None -> V_error (V_builtin_error "OverflowError"))
          | (V_error _ as er), _ -> er
          | _ -> raise Give_up
        in
        match items with
        | [] -> raise Give_up
        | V_float _ :: _ -> List.fold_left step (V_ok (V_float 0.0)) items
        | V_decimal _ :: _ -> List.fold_left step (V_ok (V_decimal (0L, 0))) items
        | _ -> List.fold_left step (V_ok (V_int 0L)) items)
    | "map" -> V_list (List.map (fun x -> apply (arg "with") [ x ]) items)
    | "filter" -> V_list (List.filter (fun x -> apply (arg "with") [ x ] = V_bool true) items)
    | "aggregate" ->
        let f = arg "with" in
        let rec go total = function
          | [] -> total
          | x :: rest -> (
              match total with
              | V_error _ -> total
              | V_ok t -> go (apply f [ x; t ]) rest
              | t -> go (apply f [ x; t ]) rest)
        in
        (* A fallible total starts as Result.Ok(start). *)
        let start = arg "start" in
        (match items with
         | [] -> raise Give_up  (* the result type is not known here *)
         | x :: rest -> (
             match apply f [ x; start ] with
             | (V_ok _ | V_error _) as first -> go first rest
             | first -> go first rest))
    | _ -> raise Give_up
  in
  let attempt thunk =
    fuel := 100_000;
    try Some (thunk ()) with Give_up | Not_found | Stack_overflow -> None
  in
  errors := [];
  List.iter
    (fun ((call : expr), name, _) ->
      recover () @@ fun () ->
      match attempt (fun () -> eval [] call) with
      | Some (V_error er) ->
          let n = error_name er in
          let message =
            match Hashtbl.find_opt c.methods_tbl (n, "message") with
            | Some (f, _, _) -> (
                match attempt (fun () -> run f [ (receiver_name f, er) ]) with
                | Some (V_string m) -> Some m
                | _ -> None)
            | None -> None
          in
          fail call.pos
            (match message with
             | Some m -> sprintf "%s(...) always fails with these values, with %s:\n%s" name n m
             | None -> sprintf "%s(...) always fails with these values, with %s." name n)
      | Some _ -> ()
      | None -> (
          match Hashtbl.find c.ctors name with
          | _, _, T_result _ ->
              fail call.pos
                (sprintf
                   "%s(...) could not be checked at compile time: %s.new takes too long with these values.\n\
                    Put a value in a variable first to check it when the program runs."
                   name name)
          | _ -> ()))
    c.pending;
  stop_on_errors ()

(* ---------- JSON for vexc --run ----------

   The same reading and writing as the C runtime's (json_runtime), step by step, so both
   give the same values and the same messages. *)

type jvalue =
  | Jv_null
  | Jv_bool of bool
  | Jv_number of string  (* as written *)
  | Jv_text of string
  | Jv_list of jvalue list
  | Jv_object of (string * jvalue) list  (* in the order written, keys repeated or not *)

exception Json_problem of int * string

(* A text in quotes, with quotes, backslashes and control characters escaped. *)
let json_quote s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\b' -> Buffer.add_string b "\\b"
      | '\012' -> Buffer.add_string b "\\f"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 0x20 -> Buffer.add_string b (sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

(* The fewest digits that read back as the same Float, and a dot: 2.0, 0.1, 1e+300. *)
let json_float_text f =
  let rec pick d =
    let s = sprintf "%.*g" d f in
    if d >= 17 || float_of_string s = f then s else pick (d + 1)
  in
  let s = pick 15 in
  if String.exists (fun c -> c = '.' || c = 'e') s then s else s ^ ".0"

let json_depth = 512

(* The whole text, as one value, or the message of its JsonSyntaxError. *)
let json_parse_text (s : string) : (jvalue, string) result =
  let n = String.length s in
  let at = ref 0 in
  let ch i = if i < n then s.[i] else '\000' in
  let problem i m = raise (Json_problem (i, m)) in
  let space () = while !at < n && (match s.[!at] with ' ' | '\t' | '\n' | '\r' -> true | _ -> false) do incr at done in
  let hex i =
    let rec go k v =
      if k = 4 then Some v
      else
        match ch (i + k) with
        | '0' .. '9' as c -> go (k + 1) ((v * 16) + Char.code c - 48)
        | 'a' .. 'f' as c -> go (k + 1) ((v * 16) + Char.code c - 87)
        | 'A' .. 'F' as c -> go (k + 1) ((v * 16) + Char.code c - 55)
        | _ -> None
    in
    go 0 0
  in
  (* At the opening quote. *)
  let text () =
    let b = Buffer.create 16 in
    let i = ref (!at + 1) in
    let closed = ref false in
    while not !closed do
      if !i >= n then problem !i "a text is not closed";
      let c = s.[!i] in
      if c = '"' then closed := true
      else if Char.code c < 0x20 then problem !i "a control character in a text must be escaped"
      else if c <> '\\' then (Buffer.add_char b c; incr i)
      else begin
        let start = !i in
        let simple x = Buffer.add_char b x; i := !i + 2 in
        match ch (!i + 1) with
        | ('"' | '\\' | '/') as x -> simple x
        | 'b' -> simple '\b'
        | 'f' -> simple '\012'
        | 'n' -> simple '\n'
        | 'r' -> simple '\r'
        | 't' -> simple '\t'
        | 'u' -> (
            match hex (!i + 2) with
            | None -> problem start "\\u needs four hexadecimal digits"
            | Some u ->
                i := !i + 6;
                if u = 0 then problem start "a text cannot hold \\u0000";
                if u >= 0xDC00 && u <= 0xDFFF then problem start "a low surrogate must follow a high one";
                let u =
                  if u >= 0xD800 && u <= 0xDBFF then
                    match (ch !i, ch (!i + 1), hex (!i + 2)) with
                    | '\\', 'u', Some low when low >= 0xDC00 && low <= 0xDFFF ->
                        i := !i + 6;
                        0x10000 + ((u - 0xD800) lsl 10) + (low - 0xDC00)
                    | _ -> problem start "a high surrogate must be followed by a low one"
                  else u
                in
                Buffer.add_utf_8_uchar b (Uchar.of_int u))
        | _ -> problem start "this is not an escape: they are \\\", \\\\, \\/, \\b, \\f, \\n, \\r, \\t and \\u"
      end
    done;
    at := !i + 1;
    Buffer.contents b
  in
  let digits () =
    if not (is_digit (ch !at)) then problem !at "expected a digit";
    while is_digit (ch !at) do incr at done
  in
  let starts_with word = !at + String.length word <= n && String.sub s !at (String.length word) = word in
  let rec value depth =
    let start = !at in
    match ch start with
    | '"' -> Jv_text (text ())
    | c when c = '-' || is_digit c ->
        if c = '-' then incr at;
        if ch !at = '0' then incr at else digits ();
        if ch !at = '.' then (incr at; digits ());
        if ch !at = 'e' || ch !at = 'E' then begin
          incr at;
          if ch !at = '+' || ch !at = '-' then incr at;
          digits ()
        end;
        Jv_number (String.sub s start (!at - start))
    | _ when starts_with "true" -> at := !at + 4; Jv_bool true
    | _ when starts_with "false" -> at := !at + 5; Jv_bool false
    | _ when starts_with "null" -> at := !at + 4; Jv_null
    | ('[' | '{') as c ->
        if depth >= json_depth then problem start "the values are nested more than 512 deep";
        let obj = c = '{' in
        let close = if obj then '}' else ']' in
        incr at;
        space ();
        if ch !at = close then (incr at; if obj then Jv_object [] else Jv_list [])
        else begin
          let items = ref [] in
          let fin = ref false in
          while not !fin do
            let key =
              if obj then begin
                if ch !at <> '"' then problem !at "expected a key in quotes";
                let k = text () in
                space ();
                if ch !at <> ':' then problem !at "expected \":\"";
                incr at;
                space ();
                k
              end
              else ""
            in
            let v = value (depth + 1) in
            items := (key, v) :: !items;
            space ();
            if ch !at = close then (incr at; fin := true)
            else if ch !at <> ',' then problem !at (if obj then "expected \",\" or \"}\"" else "expected \",\" or \"]\"")
            else (incr at; space ())
          done;
          if obj then Jv_object (List.rev !items) else Jv_list (List.rev_map snd !items)
        end
    | _ -> problem start "expected a value"
  in
  try
    space ();
    let v = value 0 in
    space ();
    if !at < n then problem !at "expected the end of the text";
    Ok v
  with Json_problem (p, m) ->
    let line = ref 1 and column = ref 1 in
    for i = 0 to p - 1 do
      if s.[i] = '\n' then (incr line; column := 1) else if Char.code s.[i] land 0xC0 <> 0x80 then incr column
    done;
    Error (sprintf "The text is not JSON: %s at line %d, column %d." m !line !column)

(* Where a value is: $.books[2].title, a key like a name after a dot, any other in brackets. *)
type json_step = Json_key of string | Json_index of int

let json_where (path : json_step list) =
  let plain k =
    k <> ""
    && (is_letter k.[0])
    && String.for_all (fun c -> is_letter c || is_digit c) k
  in
  "$"
  ^ String.concat ""
      (List.rev_map
         (function
           | Json_index i -> sprintf "[%d]" i
           | Json_key k -> if plain k then "." ^ k else "[" ^ json_quote k ^ "]")
         path)

let json_found = function
  | Jv_null -> "null"
  | Jv_bool _ -> "a boolean"
  | Jv_number _ -> "a number"
  | Jv_text _ -> "a text"
  | Jv_list _ -> "a list"
  | Jv_object _ -> "an object"

exception Json_wrong of string * string  (* the kind of the error, and its message *)

let json_wrong j path expected =
  raise (Json_wrong ("JsonTypeError", sprintf "Expected %s at %s, found %s." expected (json_where path) (json_found j)))

let json_number_error t path why = raise (Json_wrong ("JsonNumberError", sprintf "The number %s at %s%s" t (json_where path) why))

(* An object's entries, with each key once. *)
let json_entries j path =
  match j with
  | Jv_object entries ->
      let seen = Hashtbl.create 8 in
      List.iter
        (fun (k, _) ->
          if Hashtbl.mem seen k then
            raise (Json_wrong ("JsonDuplicateKeyError", sprintf "The key %s is there twice at %s." (json_quote k) (json_where path)));
          Hashtbl.add seen k ())
        entries;
      entries
  | _ -> json_wrong j path "an object"

(* The digits as written, so no rounding: 2.50 is 250 with a scale of 2, 1.5e2 is 150. *)
let json_decimal t path =
  let n = String.length t in
  let negative = n > 0 && t.[0] = '-' in
  let limit = if negative then Int64.min_int else Int64.max_int in
  let gt a b = Int64.unsigned_compare a b > 0 in
  let m = ref 0L and scale = ref 0 and fraction = ref false and big = ref false in
  let i = ref (if negative then 1 else 0) in
  while !i < n && t.[!i] <> 'e' && t.[!i] <> 'E' do
    (if t.[!i] = '.' then fraction := true
     else begin
       let d = Int64.of_int (Char.code t.[!i] - 48) in
       if gt !m (Int64.unsigned_div (Int64.sub limit d) 10L) then big := true else m := Int64.add (Int64.mul !m 10L) d;
       if !fraction then incr scale
     end);
    incr i
  done;
  if !i < n then begin
    incr i;
    let down = !i < n && t.[!i] = '-' in
    if !i < n && (t.[!i] = '+' || t.[!i] = '-') then incr i;
    let e = ref 0 in
    while !i < n do
      if !e < 100000 then e := (!e * 10) + Char.code t.[!i] - 48;
      incr i
    done;
    scale := if down then !scale + !e else !scale - !e
  end;
  while !scale < 0 && (not !big) && !m <> 0L do
    if gt !m (Int64.unsigned_div limit 10L) then big := true else m := Int64.mul !m 10L;
    if not !big then incr scale
  done;
  if !scale < 0 then scale := 0;
  if !big || !scale > max_scale then json_number_error t path " does not fit in a Decimal (at most 18 digits after the dot).";
  ((if negative then Int64.neg !m else !m), !scale)

(* A value read from JSON into the type t, or Json_wrong saying where it does not fit. *)
let rec json_read (u : unions) (t : ty) (j : jvalue) (path : json_step list) : value =
  let in_order f l = List.rev (List.fold_left (fun acc x -> f x :: acc) [] l) in
  match (t, j) with
  | T_string, Jv_text s -> V_string s
  | T_string, _ -> json_wrong j path "a text"
  | T_boolean, Jv_bool b -> V_bool b
  | T_boolean, _ -> json_wrong j path "a boolean"
  | T_integer, Jv_number s ->
      if String.exists (fun c -> c = '.' || c = 'e' || c = 'E') s then
        json_number_error s path " is not an Integer: it has a fraction or an exponent."
      else (
        match Int64.of_string_opt s with
        | Some n -> V_int n
        | None -> json_number_error s path " does not fit in an Integer (from -9223372036854775808 to 9223372036854775807).")
  | T_float, Jv_number s ->
      let f = float_of_string s in
      if not (Float.is_finite f) then json_number_error s path " is too large for a Float."
      else V_float (if f = 0.0 then 0.0 else f)
  | T_decimal, Jv_number s -> let d, sc = json_decimal s path in V_decimal (d, sc)
  | (T_integer | T_float | T_decimal), _ -> json_wrong j path "a number"
  | T_enum n, Jv_text s ->
      let variants = variants_of u n in
      if List.mem s variants then V_enum (n, s)
      else
        raise
          (Json_wrong
             ( "JsonVariantError",
               sprintf "The text %s at %s is not a variant of %s: %s." (json_quote s) (json_where path) n (String.concat ", " variants) ))
  | T_enum _, _ -> json_wrong j path "a text"
  | T_maybe _, Jv_null -> V_none
  | T_maybe i, _ -> V_some (json_read u i j path)
  | T_list i, Jv_list items ->
      let k = ref (-1) in
      V_list (in_order (fun x -> incr k; json_read u i x (Json_index !k :: path)) items)
  | T_list _, _ -> json_wrong j path "a list"
  | T_map (_, v), _ ->
      V_map (in_order (fun (k, x) -> (V_string k, json_read u v x (Json_key k :: path))) (json_entries j path))
  | T_user (n, args), _ ->
      let entries = json_entries j path in
      let fs = fields_of_t u n args in
      let got = Hashtbl.create 8 in
      List.iter
        (fun (k, x) ->
          match List.find_opt (fun (f, _) -> json_key u n f = k) fs with
          | Some (f, ft) -> Hashtbl.replace got f (json_read u ft x (Json_key k :: path))
          | None -> ())
        entries;
      V_record
        ( n,
          in_order
            (fun (f, ft) ->
              match (Hashtbl.find_opt got f, ft) with
              | Some v, _ -> (f, v)
              | None, T_maybe _ -> (f, V_none)
              | None, _ ->
                  raise
                    (Json_wrong
                       ( "JsonMissingFieldError",
                         sprintf "The field %s is missing at %s." (json_quote (json_key u n f)) (json_where path) )))
            fs )
  | _ -> failwith ("no JSON form: " ^ show_ty t)

(* A value of type t written as JSON, without spaces, the fields in their declared order. *)
let rec json_write (u : unions) (b : Buffer.t) (t : ty) (v : value) =
  let add = Buffer.add_string b in
  let each f l = List.iteri (fun i x -> if i > 0 then add ","; f x) l in
  match (t, v) with
  | T_string, V_string s -> add (json_quote s)
  | T_integer, V_int n -> add (Int64.to_string n)
  | T_float, V_float f -> add (json_float_text f)
  | T_decimal, V_decimal (d, s) -> add (decimal_text (d, s))
  | T_boolean, V_bool x -> add (if x then "true" else "false")
  | T_enum _, V_enum (_, x) -> add (json_quote x)
  | T_maybe _, V_none -> add "null"
  | T_maybe i, V_some x -> json_write u b i x
  | T_list i, V_list xs ->
      add "[";
      each (json_write u b i) xs;
      add "]"
  | T_map (_, w), V_map m ->
      add "{";
      each (fun (k, x) -> (match k with V_string k -> add (json_quote k) | _ -> failwith "a JSON key"); add ":"; json_write u b w x) m;
      add "}"
  | T_user (n, args), V_record (_, fs) ->
      add "{";
      each (fun (f, ft) -> add (json_quote (json_key u n f)); add ":"; json_write u b ft (List.assoc f fs)) (fields_of_t u n args);
      add "}"
  | _ -> failwith ("no JSON form: " ^ show_ty t)


(* The C runtime of JSON, only in programs that read or write it. A text is first read
   whole into a tree on the C heap (vex_Json), then into the program's type by a function
   vexc writes for that type, which says where a value does not fit: $.books[2].title.
   vexc --run reads JSON the same way, with the same messages (json_parse_text). *)
let json_runtime () =
  {|
enum { VEX_JSON_NULL, VEX_JSON_FALSE, VEX_JSON_TRUE, VEX_JSON_NUMBER, VEX_JSON_TEXT, VEX_JSON_LIST, VEX_JSON_OBJECT };
/* A value read from a JSON text: a number keeps its digits as written. */
typedef struct vex_Json {
  int kind;
  char *text;
  int64_t length;
  struct vex_Json *items;
  char **keys;
} vex_Json;
/* Where a value is: the key or the place in its list, then where that is. */
typedef struct vex_JsonPath { const struct vex_JsonPath *up; const char *key; int64_t index; } vex_JsonPath;
/* A text being written, on the C heap, growing as needed. */
typedef struct { char *s; size_t n, cap; } vex_JsonOut;

static void vex_out_add(vex_JsonOut *o, const char *p, size_t n) {
  if (o->n + n + 1 > o->cap) {
    while (o->n + n + 1 > o->cap) o->cap = o->cap ? 2 * o->cap : 64;
    o->s = realloc(o->s, o->cap);
    if (!o->s) vex_out_of_memory();
  }
  memcpy(o->s + o->n, p, n);
  o->n += n;
  o->s[o->n] = '\0';
}
static void vex_out_str(vex_JsonOut *o, const char *s) { vex_out_add(o, s, strlen(s)); }
/* A text in quotes, with ", \ and the control characters escaped. What needs no escape is
   copied a run at a time. */
static void vex_out_quoted(vex_JsonOut *o, const char *s) {
  const unsigned char *c = (const unsigned char *)s, *run = c;
  vex_out_add(o, "\"", 1);
  for (;;) {
    while (*c >= 0x20 && *c != '"' && *c != '\\') c++;
    if (c > run) vex_out_add(o, (const char *)run, (size_t)(c - run));
    if (!*c) break;
    char e[8];
    switch (*c) {
      case '"': vex_out_add(o, "\\\"", 2); break;
      case '\\': vex_out_add(o, "\\\\", 2); break;
      case '\b': vex_out_add(o, "\\b", 2); break;
      case '\f': vex_out_add(o, "\\f", 2); break;
      case '\n': vex_out_add(o, "\\n", 2); break;
      case '\r': vex_out_add(o, "\\r", 2); break;
      case '\t': vex_out_add(o, "\\t", 2); break;
      default: snprintf(e, sizeof e, "\\u%04x", *c); vex_out_add(o, e, 6);
    }
    run = ++c;
  }
  vex_out_add(o, "\"", 1);
}
/* The text written, as a Vex text. */
static const char *vex_out_done(vex_JsonOut *o) {
  char *t = vex_alloc(o->n + 1);
  memcpy(t, o->s ? o->s : "", o->n);
  t[o->n] = '\0';
  free(o->s);
  return t;
}

static void vex_json_write_Integer(vex_JsonOut *o, int64_t a) {
  char digits[20], *end = digits + sizeof digits, *from = vex_digits(end, a);
  vex_out_add(o, from, (size_t)(end - from));
}
/* The fewest digits that read back as the same Float, and a dot: 2.0, 0.1, 1e+300. */
static void vex_json_write_Float(vex_JsonOut *o, double a) {
  char s[40];
  for (int digits = 15; digits <= 17; digits++) {
    snprintf(s, sizeof s, "%.*g", digits, a);
    if (strtod(s, 0) == a) break;
  }
  if (!strpbrk(s, ".e")) strcat(s, ".0");
  vex_out_str(o, s);
}
static void vex_json_write_Decimal(vex_JsonOut *o, vex_Decimal a) {
  const char *s = vex_Decimal_to_string(a);
  vex_out_str(o, s);
  vex_release_text(s);
}
static void vex_json_write_Boolean(vex_JsonOut *o, int a) { vex_out_str(o, a ? "true" : "false"); }
static void vex_json_write_String(vex_JsonOut *o, const char *a) { vex_out_quoted(o, a); }

static void vex_json_free(vex_Json *j) {
  for (int64_t i = 0; i < j->length; i++) {
    vex_json_free(&j->items[i]);
    if (j->keys) free(j->keys[i]);
  }
  free(j->items);
  free(j->keys);
  free(j->text);
}

/* Reading: where the text is, and the first problem met. */
typedef struct { const char *s; size_t at; const char *problem; size_t problem_at; } vex_JsonIn;
#define VEX_JSON_DEPTH 512
static int vex_json_fail(vex_JsonIn *in, size_t at, const char *problem) {
  in->problem = problem;
  in->problem_at = at;
  return 0;
}
static void vex_json_space(vex_JsonIn *in) {
  while (in->s[in->at] == ' ' || in->s[in->at] == '\t' || in->s[in->at] == '\n' || in->s[in->at] == '\r') in->at++;
}
static int vex_json_hex(const char *p, unsigned *v) {
  *v = 0;
  for (int i = 0; i < 4; i++) {
    char c = p[i];
    int d = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : c >= 'A' && c <= 'F' ? c - 'A' + 10 : -1;
    if (d < 0) return 0;
    *v = *v * 16 + (unsigned)d;
  }
  return 1;
}
/* A text in quotes, at its opening quote: its characters, unescaped, on the C heap. */
static int vex_json_text(vex_JsonIn *in, char **out) {
  const char *s = in->s;
  size_t i = in->at + 1, n = 0, end = i;
  /* Unescaped, a text is never longer than as written. */
  while (s[end] && s[end] != '"') end += s[end] == '\\' && s[end + 1] ? 2 : 1;
  char *t = malloc(end - i + 1);
  if (!t) vex_out_of_memory();
  for (;;) {
    unsigned char c = (unsigned char)s[i];
    if (c == '\0') { free(t); return vex_json_fail(in, i, "a text is not closed"); }
    if (c == '"') break;
    if (c < 0x20) { free(t); return vex_json_fail(in, i, "a control character in a text must be escaped"); }
    if (c != '\\') { t[n++] = (char)c; i++; continue; }
    size_t at = i;
    char e = s[i + 1];
    const char *simple = strchr("\"\\/bfnrt", e);
    if (e && simple) {
      t[n++] = "\"\\/\b\f\n\r\t"[simple - "\"\\/bfnrt"];
      i += 2;
      continue;
    }
    if (e != 'u') { free(t); return vex_json_fail(in, at, "this is not an escape: they are \\\", \\\\, \\/, \\b, \\f, \\n, \\r, \\t and \\u"); }
    unsigned u, low;
    if (!vex_json_hex(s + i + 2, &u)) { free(t); return vex_json_fail(in, at, "\\u needs four hexadecimal digits"); }
    i += 6;
    if (u == 0) { free(t); return vex_json_fail(in, at, "a text cannot hold \\u0000"); }
    if (u >= 0xDC00 && u <= 0xDFFF) { free(t); return vex_json_fail(in, at, "a low surrogate must follow a high one"); }
    if (u >= 0xD800 && u <= 0xDBFF) {
      if (s[i] != '\\' || s[i + 1] != 'u' || !vex_json_hex(s + i + 2, &low) || low < 0xDC00 || low > 0xDFFF) {
        free(t);
        return vex_json_fail(in, at, "a high surrogate must be followed by a low one");
      }
      u = 0x10000 + ((u - 0xD800) << 10) + (low - 0xDC00);
      i += 6;
    }
    if (u < 0x80) t[n++] = (char)u;
    else if (u < 0x800) { t[n++] = (char)(0xC0 | (u >> 6)); t[n++] = (char)(0x80 | (u & 0x3F)); }
    else if (u < 0x10000) {
      t[n++] = (char)(0xE0 | (u >> 12)); t[n++] = (char)(0x80 | ((u >> 6) & 0x3F)); t[n++] = (char)(0x80 | (u & 0x3F));
    } else {
      t[n++] = (char)(0xF0 | (u >> 18)); t[n++] = (char)(0x80 | ((u >> 12) & 0x3F));
      t[n++] = (char)(0x80 | ((u >> 6) & 0x3F)); t[n++] = (char)(0x80 | (u & 0x3F));
    }
  }
  t[n] = '\0';
  in->at = i + 1;
  *out = t;
  return 1;
}
static int vex_json_digits(vex_JsonIn *in) {
  if (in->s[in->at] < '0' || in->s[in->at] > '9') return vex_json_fail(in, in->at, "expected a digit");
  while (in->s[in->at] >= '0' && in->s[in->at] <= '9') in->at++;
  return 1;
}
static int vex_json_value(vex_JsonIn *in, vex_Json *out, int depth) {
  const char *s = in->s;
  size_t start = in->at;
  char c = s[start];
  memset(out, 0, sizeof *out);
  if (c == '"') {
    out->kind = VEX_JSON_TEXT;
    return vex_json_text(in, &out->text);
  }
  if (c == '-' || (c >= '0' && c <= '9')) {
    if (c == '-') in->at++;
    if (s[in->at] == '0') in->at++;
    else if (!vex_json_digits(in)) return 0;
    if (s[in->at] == '.') { in->at++; if (!vex_json_digits(in)) return 0; }
    if (s[in->at] == 'e' || s[in->at] == 'E') {
      in->at++;
      if (s[in->at] == '+' || s[in->at] == '-') in->at++;
      if (!vex_json_digits(in)) return 0;
    }
    out->kind = VEX_JSON_NUMBER;
    out->text = malloc(in->at - start + 1);
    if (!out->text) vex_out_of_memory();
    memcpy(out->text, s + start, in->at - start);
    out->text[in->at - start] = '\0';
    return 1;
  }
  if (strncmp(s + start, "true", 4) == 0) { out->kind = VEX_JSON_TRUE; in->at += 4; return 1; }
  if (strncmp(s + start, "false", 5) == 0) { out->kind = VEX_JSON_FALSE; in->at += 5; return 1; }
  if (strncmp(s + start, "null", 4) == 0) { out->kind = VEX_JSON_NULL; in->at += 4; return 1; }
  if (c != '[' && c != '{') return vex_json_fail(in, start, "expected a value");
  if (depth >= VEX_JSON_DEPTH) return vex_json_fail(in, start, "the values are nested more than 512 deep");
  int object = c == '{';
  char close = object ? '}' : ']';
  out->kind = object ? VEX_JSON_OBJECT : VEX_JSON_LIST;
  in->at++;
  vex_json_space(in);
  if (s[in->at] == close) { in->at++; return 1; }
  int64_t room = 0;
  for (;;) {
    if (out->length == room) {
      room = room ? 2 * room : 4;
      out->items = realloc(out->items, room * sizeof(vex_Json));
      if (!out->items) vex_out_of_memory();
      if (object) {
        out->keys = realloc(out->keys, room * sizeof(char *));
        if (!out->keys) vex_out_of_memory();
      }
    }
    /* Counted before it is read, so a value read in part is freed with the rest. */
    int64_t k = out->length++;
    memset(&out->items[k], 0, sizeof(vex_Json));
    if (object) {
      out->keys[k] = 0;
      if (s[in->at] != '"') return vex_json_fail(in, in->at, "expected a key in quotes");
      if (!vex_json_text(in, &out->keys[k])) return 0;
      vex_json_space(in);
      if (s[in->at] != ':') return vex_json_fail(in, in->at, "expected \":\"");
      in->at++;
      vex_json_space(in);
    }
    if (!vex_json_value(in, &out->items[k], depth + 1)) return 0;
    vex_json_space(in);
    if (s[in->at] == close) { in->at++; return 1; }
    if (s[in->at] != ',') return vex_json_fail(in, in->at, object ? "expected \",\" or \"}\"" : "expected \",\" or \"]\"");
    in->at++;
    vex_json_space(in);
  }
}
static VexError vex_json_error(int kind, const char *message) { return (VexError){ kind, 0, (void *)message }; }
/* The whole text, as one value: a JsonSyntaxError says where it stops being JSON. */
static int vex_json_parse(const char *text, vex_Json *out, VexError *err) {
  vex_JsonIn in = { text, 0, 0, 0 };
  vex_json_space(&in);
  int ok = vex_json_value(&in, out, 0);
  if (ok) {
    vex_json_space(&in);
    if (text[in.at]) ok = vex_json_fail(&in, in.at, "expected the end of the text");
  }
  if (ok) return 1;
  vex_json_free(out);
  int64_t line = 1, column = 1;
  for (size_t i = 0; i < in.problem_at; i++) {
    if (text[i] == '\n') { line++; column = 1; }
    else if (((unsigned char)text[i] & 0xC0) != 0x80) column++;
  }
  char where[64];
  snprintf(where, sizeof where, " at line %lld, column %lld.", (long long)line, (long long)column);
  *err = vex_json_error(VEX_KIND_JsonSyntaxError, vex_concat(3, "The text is not JSON: ", in.problem, where));
  return 0;
}

/* $.books[2].title: a key like a name after a dot, any other in brackets and quotes. */
static void vex_json_where_add(vex_JsonOut *o, const vex_JsonPath *p) {
  if (!p->up) { vex_out_add(o, "$", 1); return; }
  vex_json_where_add(o, p->up);
  if (!p->key) {
    char s[32];
    snprintf(s, sizeof s, "[%lld]", (long long)p->index);
    vex_out_str(o, s);
    return;
  }
  const char *k = p->key;
  int plain = (*k >= 'a' && *k <= 'z') || (*k >= 'A' && *k <= 'Z') || *k == '_';
  for (const char *c = k; *c && plain; c++)
    plain = (*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9') || *c == '_';
  if (plain) { vex_out_add(o, ".", 1); vex_out_str(o, k); }
  else { vex_out_add(o, "[", 1); vex_out_quoted(o, k); vex_out_add(o, "]", 1); }
}
/* An error whose message is made of parts, with where in the text after "at ". */
static VexError vex_json_fault(int kind, const vex_JsonPath *p, const char *before, const char *quoted, const char *middle, const char *after) {
  vex_JsonOut o = { 0, 0, 0 };
  vex_out_str(&o, before);
  if (quoted) vex_out_quoted(&o, quoted);
  vex_out_str(&o, middle);
  vex_json_where_add(&o, p);
  vex_out_str(&o, after);
  return vex_json_error(kind, vex_out_done(&o));
}
static const char *vex_json_found(const vex_Json *j) {
  switch (j->kind) {
    case VEX_JSON_NULL: return ", found null.";
    case VEX_JSON_FALSE: case VEX_JSON_TRUE: return ", found a boolean.";
    case VEX_JSON_NUMBER: return ", found a number.";
    case VEX_JSON_TEXT: return ", found a text.";
    case VEX_JSON_LIST: return ", found a list.";
    default: return ", found an object.";
  }
}
static int vex_json_wrong(const vex_Json *j, const vex_JsonPath *p, const char *expected, VexError *err) {
  const char *before = vex_concat(3, "Expected ", expected, " at ");
  *err = vex_json_fault(VEX_KIND_JsonTypeError, p, before, 0, "", vex_json_found(j));
  vex_release_text(before);
  return 0;
}
static int vex_json_number_error(const vex_Json *j, const vex_JsonPath *p, const char *why, VexError *err) {
  const char *before = vex_concat(3, "The number ", j->text, " at ");
  *err = vex_json_fault(VEX_KIND_JsonNumberError, p, before, 0, "", why);
  vex_release_text(before);
  return 0;
}
static int vex_json_missing(const vex_JsonPath *p, const char *key, VexError *err) {
  *err = vex_json_fault(VEX_KIND_JsonMissingFieldError, p, "The field ", key, " is missing at ", ".");
  return 0;
}
static int vex_json_not_variant(const vex_Json *j, const vex_JsonPath *p, const char *variants, VexError *err) {
  *err = vex_json_fault(VEX_KIND_JsonVariantError, p, "The text ", j->text, " at ", variants);
  return 0;
}
/* The first key of an object that comes again, or 0. */
static const char *vex_json_repeated(const vex_Json *j) {
  if (j->length < 2) return 0;
  vex_Map m = vex_map_build(j->length, j->keys, j->keys, sizeof(char *), 0, vex_hash_String, vex_key_equals_String);
  const char *repeated = 0;
  for (int64_t i = 0; i < j->length && !repeated; i++) {
    int64_t at = vex_map_find(m, &j->keys[i], sizeof(char *), vex_hash_String, vex_key_equals_String);
    if (((char **)m.keys)[at] != j->keys[i]) repeated = j->keys[i];
  }
  vex_free(m.keys);
  vex_free(m.values);
  vex_free(m.slots);
  return repeated;
}
/* An object, with each key once. */
static int vex_json_object(const vex_Json *j, const vex_JsonPath *p, VexError *err) {
  if (j->kind != VEX_JSON_OBJECT) return vex_json_wrong(j, p, "an object", err);
  const char *repeated = vex_json_repeated(j);
  if (repeated) {
    *err = vex_json_fault(VEX_KIND_JsonDuplicateKeyError, p, "The key ", repeated, " is there twice at ", ".");
    return 0;
  }
  return 1;
}

static int vex_json_read_String(const vex_Json *j, const vex_JsonPath *p, const char **out, VexError *err) {
  if (j->kind != VEX_JSON_TEXT) return vex_json_wrong(j, p, "a text", err);
  size_t n = strlen(j->text);
  char *t = vex_alloc(n + 1);
  memcpy(t, j->text, n + 1);
  *out = t;
  return 1;
}
static int vex_json_read_Boolean(const vex_Json *j, const vex_JsonPath *p, int *out, VexError *err) {
  if (j->kind != VEX_JSON_TRUE && j->kind != VEX_JSON_FALSE) return vex_json_wrong(j, p, "a boolean", err);
  *out = j->kind == VEX_JSON_TRUE;
  return 1;
}
/* Only digits, as written: 2 is an Integer, 2.0 and 2e3 are not. */
static int vex_json_read_Integer(const vex_Json *j, const vex_JsonPath *p, int64_t *out, VexError *err) {
  if (j->kind != VEX_JSON_NUMBER) return vex_json_wrong(j, p, "a number", err);
  if (strpbrk(j->text, ".eE")) return vex_json_number_error(j, p, " is not an Integer: it has a fraction or an exponent.", err);
  errno = 0;
  long long n = strtoll(j->text, 0, 10);
  if (errno == ERANGE)
    return vex_json_number_error(j, p, " does not fit in an Integer (from -9223372036854775808 to 9223372036854775807).", err);
  *out = n;
  return 1;
}
static int vex_json_read_Float(const vex_Json *j, const vex_JsonPath *p, double *out, VexError *err) {
  if (j->kind != VEX_JSON_NUMBER) return vex_json_wrong(j, p, "a number", err);
  double f = strtod(j->text, 0);
  if (!isfinite(f)) return vex_json_number_error(j, p, " is too large for a Float.", err);
  *out = f == 0.0 ? 0.0 : f;
  return 1;
}
/* The digits as written, so no rounding: 2.50 is 250 with a scale of 2, 1.5e2 is 150. */
static int vex_json_read_Decimal(const vex_Json *j, const vex_JsonPath *p, vex_Decimal *out, VexError *err) {
  if (j->kind != VEX_JSON_NUMBER) return vex_json_wrong(j, p, "a number", err);
  const char *c = j->text;
  int negative = *c == '-';
  if (negative) c++;
  uint64_t limit = negative ? (uint64_t)INT64_MAX + 1 : (uint64_t)INT64_MAX, m = 0;
  int64_t scale = 0, fraction = 0;
  int big = 0;
  for (; *c && *c != 'e' && *c != 'E'; c++) {
    if (*c == '.') { fraction = 1; continue; }
    if (m > (limit - (uint64_t)(*c - '0')) / 10) big = 1;
    else m = m * 10 + (uint64_t)(*c - '0');
    if (fraction) scale++;
  }
  if (*c) {
    c++;
    int down = *c == '-';
    if (*c == '+' || *c == '-') c++;
    int64_t e = 0;
    for (; *c; c++) if (e < 100000) e = e * 10 + (*c - '0');
    scale += down ? e : -e;
  }
  for (; scale < 0 && !big && m; scale++) {
    if (m > limit / 10) big = 1;
    else m *= 10;
  }
  if (scale < 0) scale = 0;
  if (big || scale > 18) return vex_json_number_error(j, p, " does not fit in a Decimal (at most 18 digits after the dot).", err);
  out->digits = negative ? (int64_t)(0 - m) : (int64_t)m;
  out->scale = (int)scale;
  return 1;
}
|}

(* ---------- Code generator (C) ----------

   Values: Integer -> int64_t, Float -> double, Decimal -> vex_Decimal { digits, scale },
   String and Symbol -> const char *, Boolean and
   Nothing -> int. A declared type -> a struct vex_T_<Name>, fields prefixed f_.
   Every error type, built-in, declared or union, is one VexError { kind, code, payload }:
   kind names the error, code carries a built-in detail (errno), and payload points to a
   declared error's fields (struct vex_P_<Name>). Widening an error into a union
   therefore changes nothing at runtime.
   Result<T, E> -> a struct { ok, value, error }, one per value type.
   try and match become GNU statement expressions "({ ... })", supported by gcc and clang.
   Functions that are not async are plain C functions, on the program's one stack.

   An async function is a state machine, so many tasks can wait at once on one thread.
   Before writing C, every await is made the whole value of its statement (see lowered),
   so each such statement is one point where the function pauses and resumes, and only
   variables are alive across it. The function becomes:
     - its frame's type, vex_F_<name>: a vex_Frame (the step function, the state it
       resumes at, its caller and callee), its result, then every variable it declares,
       parameters included, as fields. The frame comes from vex_alloc and is freed by
       its caller once the result is taken, so it counts like any other value;
     - vex_<name>(parameters), which allocates the frame, fills in the parameters and
       gives it, without running anything: calling an async function starts it;
     - vex_<name>_step(frame), its body inside "switch (F->base.frame.state) { case 0: ... }",
       where a variable x is F->v_x. A statement awaiting a call starts with
       VEX_AWAIT(n, vex_<callee>(...)), which gives the call's frame back to the task and
       is also "case n:", where the step resumes once the call ended; the statement then
       takes its result with VEX_TAKE. A return stores the result and gives VEX_DONE.
       Output.log, Input.line and InputReader.next resume at VEX_WAIT_FD or VEX_WAIT_INPUT,
       which gives VEX_WAIT until the output or the input is ready. return again sets the
       parameters and jumps back to vex_again, in the same frame: a loop of any length.
   C cannot resume inside "({ ... })", so a match whose arms await is written as a C block
   storing its value in a field instead (see pause_point), and an awaited map, filter,
   find or aggregate given an async function has its loop written in the frame
   (gen_list_loop). An async function given as a value, or through a contract, gives the
   frame it started. The top level is vex_main, the first task; vex_loop, in the runtime,
   runs every task's frames one after the other, not on the C stack, and when none is
   ready waits with epoll(7) on Linux, kqueue(2) on macOS and the BSDs, poll(2) elsewhere
   (see Waiting in the runtime). spawn gives the call's frame to vex_spawn, which puts it in
   a new vex_Task on the ready queue; a spawned built-in, which pauses in its caller's
   frame, first gets a small async function of its own (spawn_builtin). await of a task
   resumes once it ended (VEX_AWAIT_TASK, VEX_AWAIT_TASKS for all()), the waiting task
   being woken by the one it waits for, then VEX_TASK_TAKE frees the frame and the task.
   sender.send and channel.receive start a frame of the runtime (vex_chan_send,
   vex_chan_receive), awaited like a call; a task waiting on a channel is parked on it.
   Stopping (vex_stop, set by a signal): vex_task_run stops a task at its next await, and
   return again at its next round (VEX_STOP); vex_loop then runs nothing more, and
   vex_cancel_task goes through the top level's frames, each one cancelling the tasks it
   spawned and has not awaited, then calling vex_<name>_cancel, which releases what the
   frame holds at the state it stopped in: its parameters at 0, its result once it ended
   (-1), and at each resume point what the function would release leaving there
   (resume_point records it, from the variables alive in its blocks).
   Memory: every value on the heap (a text, a list's items, a map's arrays, a declared
   error's fields) comes from vex_alloc, behind a vex_Head holding its counter. A text
   written in the code is a static VEX_TEXT, whose counter says it is never freed. A
   variable holding a list, a map or a set hands it over at its last use rather than
   sharing it (see Last uses), so append and with can change in place a value that nothing
   else uses.

   C code that starts every program: the header in front of every value on the heap, and
   the texts written in the code, which carry a header too. *)
let vex_head_decls =
  {|typedef struct { int64_t refs; uint32_t check, room; } vex_Head;
#define VEX_CHECK UINT32_C(0x56657820)
#define VEX_TEXT(s) ({ static struct { vex_Head head; char text[sizeof s]; } vex_text = { { -1, VEX_CHECK, 0 }, s }; (const char *)vex_text.text; })
|}

(* Async functions as state machines, before any struct: see the header. *)
let frame_decls =
  {|
/* An async function's frame: the C function running it from where it paused (step), that
   place (state, 0 at the start, -1 once it ended), the frame awaiting it (caller), the
   frame it awaits (callee), and the C function releasing what it holds at that place when
   the program is stopped (cancel). Each async function's frame type starts with it, then
   its result. */
typedef struct vex_Frame vex_Frame;
struct vex_Frame { int (*step)(vex_Frame *); int state; vex_Frame *caller; vex_Frame *callee; void (*cancel)(vex_Frame *); };
typedef struct { vex_Frame frame; int result; } vex_A_ExitCode;
/* What a step gives back: the function ended, it awaits its callee, it waits for the
   event loop (an input or output to be ready, a time), or for a task it spawned to end;
   VEX_STOP: the program was stopped where it is (see vex_stop). */
enum { VEX_DONE, VEX_CALL, VEX_WAIT, VEX_JOIN, VEX_STOP };
/* The signal stopping the program (SIGINT, SIGTERM or SIGHUP), 0 until one came. */
static volatile sig_atomic_t vex_stop = 0;
/* While servers stopped by a signal (Stop.on_signal()) serve, vex_draining counts them, and
   a signal goes to vex_signal instead: they stop accepting and finish what they answer,
   then vex_stop is set, and the program stops as usual (see vex_signal_take). */
static volatile sig_atomic_t vex_signal = 0, vex_draining = 0;
static int vex_signal_taken = 0;
static void (*vex_signal_drain)(void) = 0;
/* Inside a step, F is the frame. VEX_AWAIT(n, call) starts call, gives its frame to the
   task to run, and resumes at n once it ended; VEX_TAKE(A) then takes its result out and
   frees its frame. VEX_WAIT_FD and VEX_WAIT_INPUT resume at n once ready. */
#define VEX_AWAIT(n, call) do { F->base.frame.state = n; F->base.frame.callee = (call); return VEX_CALL; case n:; } while (0)
#define VEX_TAKE(A) ({ A *vex_done = (A *)F->base.frame.callee; __typeof__(vex_done->result) vex_r = vex_done->result; F->base.frame.callee = 0; vex_free(vex_done); vex_r; })
#define VEX_WAIT_FD(n, fd, events) do { F->base.frame.state = n; case n: if (!vex_fd_ready(fd, events)) return vex_wait_fd(fd, events); } while (0)
/* VEX_WAIT_FD_UNTIL: the same, or until a time on vex_now(), whichever comes first; late
   is then 1 when the time came first, and fd is no longer waited on. */
#define VEX_WAIT_FD_UNTIL(n, fd, events, until, late) do { F->base.frame.state = n; (late) = 0; case n: if (vex_took_too_long()) (late) = 1; else if (!vex_fd_ready(fd, events)) return vex_wait_fd_until(fd, events, until); } while (0)
#define VEX_WAIT_INPUT(n) do { F->base.frame.state = n; case n: if (!vex_input_ready()) return vex_wait_fd(STDIN_FILENO, POLLIN); } while (0)
/* Clock.sleep: the task waits until a time, on vex_now(), and resumes at n. It always goes
   through the loop, so even a sleep of 0 gives the other tasks a turn. */
#define VEX_SLEEP(n, until) do { F->base.frame.state = n; return vex_wait_until(until); case n:; } while (0)
/* await of a task the function spawned: resumes at n once the task ended, and
   VEX_TASK_TAKE(A, task) takes its result out, freeing its frame and the task. A list of
   tasks resumes once each one ended. */
#define VEX_AWAIT_TASK(n, task) do { F->base.frame.state = n; case n: if (!vex_task_ended(task)) return VEX_JOIN; } while (0)
/* The same with a limit, a time on vex_now(): late is then 1 when the time came first,
   and the task no longer wakes this one. */
#define VEX_AWAIT_TASK_WITHIN(n, task, until, late) do { F->base.frame.state = n; (late) = 0; case n: if (vex_task_ended(task)) vex_running->joining = 0; else if (vex_running->joining && vex_now() >= (until)) { (late) = 1; vex_running->joining = 0; (task)->joiner = 0; } else { vex_running->joining = 1; return vex_wait_until(until); } } while (0)
#define VEX_AWAIT_TASKS(n, list) do { F->base.frame.state = n; case n: for (int64_t vex_i = 0; vex_i < (list).length; vex_i++) if (!vex_task_ended(((vex_Task **)(list).items)[vex_i])) return VEX_JOIN; } while (0)
#define VEX_TASK_TAKE(A, task) ({ vex_Task *vex_t = (task); A *vex_done = (A *)vex_t->frame; __typeof__(vex_done->result) vex_r = vex_done->result; vex_free(vex_done); vex_task_free(vex_t); vex_r; })
typedef struct vex_Task vex_Task;
/* A channel, and its receiving end: see Channels in the runtime. */
typedef struct vex_Chan vex_Chan;
typedef struct vex_ChanEnd vex_ChanEnd;
static vex_Task *vex_spawn(vex_Frame *frame);
static int vex_task_ended(vex_Task *t);
static void vex_task_free(vex_Task *t);
static void *vex_frame_new(size_t size, int (*step)(vex_Frame *), void (*cancel)(vex_Frame *));
static int vex_fd_ready(int fd, short events);
static int vex_wait_fd(int fd, short events);
static int vex_wait_fd_until(int fd, short events, int64_t time);
static int vex_took_too_long(void);
static int vex_input_ready(void);
static int vex_wait_until(int64_t time);
static int64_t vex_sleep_until(int64_t milliseconds);
|}

(* A C string literal. *)
let c_literal (s : string) : string =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter
    (function
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\t' -> Buffer.add_string b "\\t"
      | '?' -> Buffer.add_string b "\\?"
      | c when Char.code c < 32 -> Buffer.add_string b (sprintf "\\%03o" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

(* The C runtime of the HTTP server and client, only in programs that use them: the names
   of the methods and the codes of the statuses, by tag, then the rest. *)
let http_runtime () =
  sprintf "\nstatic const char *const vex_http_method_names[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, m) -> c_literal m) http_methods))
  ^ sprintf "__attribute__((unused)) static const char *const vex_http_header_names[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, n) -> c_literal n) http_headers))
  ^ sprintf "__attribute__((unused)) static const char vex_json_type_missing[] = %s, vex_json_type_wrong[] = %s;\n" (c_literal json_type_missing) (c_literal json_type_wrong)
  ^ sprintf "static const int vex_http_codes[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, c, _) -> string_of_int c) http_statuses))
  ^ sprintf "static const char *const vex_http_reasons[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, _, r) -> c_literal r) http_statuses))
  ^ {|
/* HTTP: a server and a plain client, on the event loop, only in programs that use them.
   A request (vex_HttpRequest), a response (vex_HttpResponse) and a Stop are counted blocks,
   shared and released like texts; an HttpServer is only its settings, by value.
   server.serve(until =, handler =) is a frame of the runtime (vex_Serve): it listens, then
   accepts each connection and spawns a task for it, owned by its frame, running another
   frame of the runtime (vex_Conn). That task reads a request, its head within
   header_timeout and its body within header_timeout again, then starts the handler's frame
   and awaits it, writes the response, and reads the next request on the same connection,
   until the client closes it or asks to. It ends by freeing itself (on_end), since no Vex
   code awaits it. Answers the server gives without the handler: 400 to a request it cannot
   read, 408 to one too slow, 413 to a body over max_body_size, 431 to a head over 16 KB, 501
   to a method or a transfer coding it does not know, 505 to another version than HTTP/1.x.
   stop.now() wakes each server serving until it: it stops accepting, closes the
   connections waiting for a request, lets the others finish the one they are answering,
   then gives Result.Ok once the last one ended. Ctrl-C cancels its frame, and with it every
   connection's task, like any other.
   request.send(within =) is a frame too (vex_Fetch): it connects, writes the request, and
   reads the response until the server closes the connection, or until the body it said. */
#define vex_http_share(p) ({ __typeof__(p) vex_hp = (p); vex_retain(vex_hp); vex_hp; })
typedef struct vex_Serve vex_Serve;
typedef struct vex_Conn vex_Conn;
struct vex_HttpReq { int method; const char *url; const char *path; vex_Map query, headers; vex_Bytes body; };
/* broken: a content type that is not a header's value, answered with a 500. */
struct vex_WsOpen;
struct vex_WsCell;
struct vex_HttpRes { int status; int broken; vex_Map headers; vex_Bytes body; struct vex_WsOpen *open; };
/* What a response taking the connection over for a WebSocket needs (see WebSockets), set by
   the first one made: programs without one have none of its code. */
static struct {
  void (*release)(struct vex_WsOpen *);
  void (*upgrade)(vex_Conn *, vex_HttpResponse);
  void (*take)(vex_Conn *);
  int (*run)(struct vex_WsCell *);
  void (*stopping)(struct vex_WsCell *);
  void (*end)(struct vex_WsCell *);
} vex_ws_hooks;
struct vex_StopCell { int fired; int on_signal; vex_Serve *servers; };
/* The handler's frame, once it ended: its result is the response. */
typedef struct { vex_Frame frame; vex_HttpResponse result; } vex_http_A;
#define VEX_HTTP_HEAD_MAX 16384

static const char *vex_http_text(const char *s, size_t n) {
  char *t = vex_alloc(n + 1);
  memcpy(t, s, n);
  t[n] = '\0';
  return t;
}
static vex_Bytes vex_http_bytes(const char *s, size_t n) {
  vex_Bytes b = { (int64_t)n, vex_alloc(n ? n : 1) };
  if (n) memcpy(b.items, s, n);
  return b;
}
static void vex_http_bytes_release(vex_Bytes b) {
  if (vex_drop(b.items)) vex_free(b.items);
}
/* Names and values on their way into a map of texts, each text owned. */
typedef struct { const char **names, **values; int64_t length; size_t size; } vex_HttpPairs;
static int64_t vex_http_pairs_find(vex_HttpPairs *p, const char *name) {
  for (int64_t i = 0; i < p->length; i++)
    if (strcmp(p->names[i], name) == 0) return i;
  return -1;
}
static void vex_http_pairs_add(vex_HttpPairs *p, const char *name, const char *value) {
  size_t size = p->size;
  p->names = vex_grow(p->names, &size, (size_t)p->length + 1, sizeof *p->names);
  p->values = vex_grow(p->values, &p->size, (size_t)p->length + 1, sizeof *p->values);
  p->names[p->length] = name;
  p->values[p->length++] = value;
}
static void vex_http_pairs_drop(vex_HttpPairs *p) {
  for (int64_t i = 0; i < p->length; i++) {
    vex_release_text(p->names[i]);
    vex_release_text(p->values[i]);
  }
  free(p->names);
  free(p->values);
  memset(p, 0, sizeof *p);
}
/* The map, in the order they came; the pairs are then empty. Each name is there once. */
static vex_Map vex_http_pairs_map(vex_HttpPairs *p) {
  vex_Map m = vex_map_build(p->length, p->names ? (void *)p->names : (void *)"", p->values ? (void *)p->values : (void *)"", sizeof(char *), sizeof(char *), vex_hash_String, vex_key_equals_String);
  free(p->names);
  free(p->values);
  memset(p, 0, sizeof *p);
  return m;
}
static void vex_http_map_release(vex_Map m) {
  if (m.keys && vex_drop(m.keys)) {
    for (int64_t i = 0; i < m.length; i++) {
      vex_release_text(((const char **)m.keys)[i]);
      vex_release_text(((const char **)m.values)[i]);
    }
    vex_free(m.keys);
    vex_free(m.values);
    vex_free(m.slots);
  }
}
static vex_Map vex_http_map_share(vex_Map m) {
  if (m.keys) vex_retain(m.keys);
  return m;
}
/* A header given again: its values joined with ", ", as HTTP reads them. */
static void vex_http_header_add(vex_HttpPairs *p, const char *name, const char *value) {
  int64_t i = vex_http_pairs_find(p, name);
  if (i < 0) {
    vex_http_pairs_add(p, name, value);
    return;
  }
  const char *joined = vex_concat(3, p->values[i], ", ", value);
  vex_release_text(p->values[i]);
  vex_release_text(value);
  vex_release_text(name);
  p->values[i] = joined;
}
/* The same map with name holding value, in its place when it was there: name and value
   are owned. */
static vex_Map vex_http_map_set(vex_Map m, const char *name, const char *value) {
  vex_HttpPairs p = { 0 };
  int replaced = 0;
  for (int64_t i = 0; i < m.length; i++) {
    const char *k = ((const char **)m.keys)[i], *v = ((const char **)m.values)[i];
    if (strcmp(k, name) == 0) {
      vex_http_pairs_add(&p, vex_share(k), value);
      replaced = 1;
    } else vex_http_pairs_add(&p, vex_share(k), vex_share(v));
  }
  if (replaced) vex_release_text(name);
  else vex_http_pairs_add(&p, name, value);
  return vex_http_pairs_map(&p);
}
static int vex_http_token_char(unsigned char c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || (c && strchr("!#$%&'*+-.^_`|~", c));
}
static int vex_http_value_ok(const char *v, size_t n) {
  for (size_t i = 0; i < n; i++) {
    unsigned char c = (unsigned char)v[i];
    if (c != '\t' && (c < 32 || c == 127)) return 0;
  }
  return 1;
}
/* A content type: type/subtype in token characters, then parameters after a ";". */
static int vex_http_type_ok(const char *t) {
  size_t i = 0, a = 0, b = 0;
  while (vex_http_token_char((unsigned char)t[i])) i++, a++;
  if (t[i] != '/') return 0;
  i++;
  while (vex_http_token_char((unsigned char)t[i])) i++, b++;
  while (t[i] == ' ' || t[i] == '\t') i++;
  if (!a || !b || (t[i] && t[i] != ';')) return 0;
  return vex_http_value_ok(t + i, strlen(t + i));
}
static const char *vex_http_lower(const char *s, size_t n) {
  char *t = vex_alloc(n + 1);
  for (size_t i = 0; i < n; i++) t[i] = (s[i] >= 'A' && s[i] <= 'Z') ? (char)(s[i] + 32) : s[i];
  t[n] = '\0';
  return t;
}
/* with_header(name =, value =): the header's name, or 0 when the value cannot be sent. */
static const char *vex_http_header_name(vex_E_HttpHeader name, const char *value) {
  if (!vex_http_value_ok(value, strlen(value))) return 0;
  return vex_http_text(vex_http_header_names[name.tag], strlen(vex_http_header_names[name.tag]));
}
/* A text of n bytes, when they are UTF-8 without a 0, as every Vex text is; or 0. */
static const char *vex_http_utf8(const char *s, size_t n) {
  Result_String_Error r = vex_Bytes_to_string((vex_Bytes){ (int64_t)n, (unsigned char *)s });
  return r.ok ? r.value : 0;
}
static int vex_http_hex(int c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}
/* A part of a URL decoded: %XX, and + as a space in a query; 0 when it is not valid, or
   not UTF-8. */
static const char *vex_http_decode(const char *s, size_t n, int plus) {
  char *t = malloc(n + 1);
  size_t k = 0;
  if (!t) vex_out_of_memory();
  for (size_t i = 0; i < n; i++) {
    if (s[i] == '%') {
      if (i + 2 >= n) { free(t); return 0; }
      int h = vex_http_hex((unsigned char)s[i + 1]), l = vex_http_hex((unsigned char)s[i + 2]);
      if (h < 0 || l < 0) { free(t); return 0; }
      t[k++] = (char)(h * 16 + l);
      i += 2;
    } else t[k++] = plus && s[i] == '+' ? ' ' : s[i];
  }
  const char *r = vex_http_utf8(t, k);
  free(t);
  return r;
}
/* The path and the query of a request's target: 0 when one does not decode, or a key of
   the query comes twice. */
static int vex_http_target(const char *t, size_t n, const char **path, vex_Map *query) {
  size_t q = 0;
  while (q < n && t[q] != '?' && t[q] != '#') q++;
  const char *p = vex_http_decode(t, q, 0);
  if (!p) return 0;
  vex_HttpPairs pairs = { 0 };
  size_t end = q;
  while (end < n && t[end] != '#') end++;
  size_t i = q < n && t[q] == '?' ? q + 1 : end;
  while (i < end) {
    size_t j = i;
    while (j < end && t[j] != '&') j++;
    if (j > i) {
      size_t eq = i;
      while (eq < j && t[eq] != '=') eq++;
      const char *k = vex_http_decode(t + i, eq - i, 1);
      const char *v = k ? vex_http_decode(t + eq + (eq < j), j - eq - (eq < j), 1) : 0;
      if (!k || !v || vex_http_pairs_find(&pairs, k) >= 0) {
        if (k) vex_release_text(k);
        if (v) vex_release_text(v);
        vex_http_pairs_drop(&pairs);
        vex_release_text(p);
        return 0;
      }
      vex_http_pairs_add(&pairs, k, v);
    }
    i = j + 1;
  }
  *path = p;
  *query = vex_http_pairs_map(&pairs);
  return 1;
}
/* A plain HTTP URL: http://host[:port][/target], host a name, an IPv4 address or [an IPv6
   one]. Gives its host (without brackets), its port and its target ("/" when it has none),
   all owned; 0 when it is not one. */
static int vex_http_url(const char *url, const char **host, const char **authority, int *port, const char **target) {
  if (strncasecmp(url, "http://", 7) != 0) return 0;
  const char *a = url + 7, *e = a;
  for (const char *c = url; *c; c++)
    if ((unsigned char)*c <= 32 || (unsigned char)*c >= 127) return 0;
  while (*e && *e != '/' && *e != '?' && *e != '#') e++;
  if (e == a || memchr(a, '@', (size_t)(e - a))) return 0;
  const char *h = a, *he, *colon;
  if (*a == '[') {
    he = memchr(a, ']', (size_t)(e - a));
    if (!he) return 0;
    h = a + 1;
    colon = he + 1 < e ? he + 1 : 0;
    if (colon && *colon != ':') return 0;
  } else {
    colon = memchr(a, ':', (size_t)(e - a));
    he = colon ? colon : e;
  }
  if (he == h) return 0;
  long p = 80;
  if (colon) {
    if (colon + 1 == e) return 0;
    p = 0;
    for (const char *c = colon + 1; c < e; c++) {
      if (*c < '0' || *c > '9' || p > 65535) return 0;
      p = p * 10 + (*c - '0');
    }
    if (p < 1 || p > 65535) return 0;
  }
  const char *t = e;
  size_t tn = strlen(t);
  const char *hash = strchr(t, '#');
  if (hash) tn = (size_t)(hash - t);
  *host = vex_http_text(h, (size_t)(he - h));
  *authority = vex_http_text(a, (size_t)(e - a));
  *port = (int)p;
  if (tn == 0) *target = vex_http_text("/", 1);
  else if (*t == '?') {
    const char *rest = vex_http_text(t, tn);
    *target = vex_concat(2, "/", rest);
    vex_release_text(rest);
  } else *target = vex_http_text(t, tn);
  return 1;
}

/* Requests. */
static void vex_http_request_release(vex_HttpRequest r) {
  if (!vex_drop(r)) return;
  if (r->url) vex_release_text(r->url);
  vex_release_text(r->path);
  vex_http_map_release(r->query);
  vex_http_map_release(r->headers);
  vex_http_bytes_release(r->body);
  vex_free(r);
}
static vex_Map vex_http_empty_map(void) {
  vex_HttpPairs p = { 0 };
  return vex_http_pairs_map(&p);
}
/* HttpRequest(method =, url =, body =): its path and query read from its URL when it is
   one; its URL is checked when it is sent. */
static vex_HttpRequest vex_http_request_new(vex_E_HttpMethod method, const char *url, vex_Bytes body) {
  struct vex_HttpReq *r = vex_alloc(sizeof *r);
  r->method = method.tag;
  r->url = url;
  r->body = body;
  r->headers = vex_http_empty_map();
  const char *host, *authority, *target;
  int port;
  if (vex_http_url(url, &host, &authority, &port, &target)) {
    if (!vex_http_target(target, strlen(target), &r->path, &r->query)) {
      r->path = vex_http_text("", 0);
      r->query = vex_http_empty_map();
    }
    vex_release_text(host);
    vex_release_text(authority);
    vex_release_text(target);
  } else {
    r->path = vex_http_text("", 0);
    r->query = vex_http_empty_map();
  }
  return r;
}
__attribute__((unused)) static vex_E_HttpMethod vex_HttpRequest_method(vex_HttpRequest r) { return (vex_E_HttpMethod){ r->method }; }
__attribute__((unused)) static const char *vex_HttpRequest_path(vex_HttpRequest r) { return vex_share(r->path); }
__attribute__((unused)) static vex_Map vex_HttpRequest_query(vex_HttpRequest r) { return vex_http_map_share(r->query); }
__attribute__((unused)) static vex_Map vex_HttpRequest_headers(vex_HttpRequest r) { return vex_http_map_share(r->headers); }
__attribute__((unused)) static vex_Bytes vex_HttpRequest_body(vex_HttpRequest r) {
  vex_retain(r->body.items);
  return r->body;
}
static Result_String_Error vex_http_body_text(vex_Bytes b) {
  Result_String_Error r = vex_Bytes_to_string(b);
  if (!r.ok) r.error = (VexError){ VEX_KIND_NotUtf8TextError, 0, 0 };
  return r;
}
/* Whether a content type says JSON: application/json, text/json or .../...+json. */
static int vex_http_json_type(const char *t) {
  size_t n = strcspn(t, ";");
  while (n && (t[n - 1] == ' ' || t[n - 1] == '\t')) n--;
  while (n && (*t == ' ' || *t == '\t')) t++, n--;
  const char *main = vex_http_lower(t, n);
  int json = vex_http_type_ok(main) && (strcmp(main, "application/json") == 0 || strcmp(main, "text/json") == 0 || (n > 5 && strcmp(main + n - 5, "+json") == 0 && main[n - 6] != '/'));
  vex_release_text(main);
  return json;
}
/* The body of request.json<Book>() as a text to parse, or 0 and the error. A byte 0 is
   given as a 1, another control character JSON refuses, so the syntax error says where. */
__attribute__((unused)) static const char *vex_http_json_text(vex_Map headers, vex_Bytes body, VexError *err) {
  const char *type = 0;
  for (int64_t i = 0; i < headers.length; i++)
    if (strcmp(((const char **)headers.keys)[i], "content-type") == 0) type = ((const char **)headers.values)[i];
  if (!type || !vex_http_json_type(type)) {
    const char *why = type ? vex_concat(4, vex_json_type_wrong, "\"", type, "\".") : vex_concat(1, vex_json_type_missing);
    *err = (VexError){ VEX_KIND_JsonContentTypeError, 0, (void *)why };
    return 0;
  }
  Result_String_Error r;
  if (body.length && memchr(body.items, 0, (size_t)body.length)) {
    unsigned char *copy = malloc((size_t)body.length);
    if (!copy) vex_out_of_memory();
    for (int64_t i = 0; i < body.length; i++) copy[i] = body.items[i] ? body.items[i] : 1;
    r = vex_Bytes_to_string((vex_Bytes){ body.length, copy });
    free(copy);
  } else r = vex_Bytes_to_string(body);
  if (r.ok) return r.value;
  *err = (VexError){ VEX_KIND_JsonNotUtf8Error, 0, 0 };
  return 0;
}
__attribute__((unused)) static Result_String_Error vex_HttpRequest_text(vex_HttpRequest r) { return vex_http_body_text(r->body); }
__attribute__((unused)) static Result_HttpRequest_Error vex_HttpRequest_with_header(vex_HttpRequest r, vex_E_HttpHeader name, const char *value) {
  const char *lower = vex_http_header_name(name, value);
  if (!lower) return (Result_HttpRequest_Error){ 0, 0, (VexError){ VEX_KIND_InvalidHeaderError, 0, 0 } };
  struct vex_HttpReq *n = vex_alloc(sizeof *n);
  n->method = r->method;
  n->url = r->url ? vex_share(r->url) : 0;
  n->path = vex_share(r->path);
  n->query = vex_http_map_share(r->query);
  n->headers = vex_http_map_set(r->headers, lower, vex_share(value));
  vex_retain(r->body.items);
  n->body = r->body;
  return (Result_HttpRequest_Error){ 1, n, (VexError){ 0, 0, 0 } };
}

/* Responses. */
static void vex_http_response_release(vex_HttpResponse r) {
  if (!vex_drop(r)) return;
  vex_http_map_release(r->headers);
  vex_http_bytes_release(r->body);
  if (r->open) vex_ws_hooks.release(r->open);
  vex_free(r);
}
static vex_HttpResponse vex_http_response_new(int status, const char *type, vex_Bytes body) {
  struct vex_HttpRes *r = vex_alloc(sizeof *r);
  r->status = status;
  r->broken = 0;
  r->open = 0;
  vex_HttpPairs p = { 0 };
  if (type) vex_http_pairs_add(&p, vex_http_text("content-type", 12), type);
  r->headers = vex_http_pairs_map(&p);
  r->body = body;
  return r;
}
static vex_HttpResponse vex_http_response_text(vex_E_HttpStatus status, const char *text) {
  vex_HttpResponse r = vex_http_response_new(status.tag, vex_http_text("text/plain; charset=utf-8", 25), vex_http_bytes(text, strlen(text)));
  vex_release_text(text);
  return r;
}
__attribute__((unused)) static vex_HttpResponse vex_http_response_html(vex_E_HttpStatus status, const char *html) {
  vex_HttpResponse r = vex_http_response_new(status.tag, vex_http_text("text/html; charset=utf-8", 24), vex_http_bytes(html, strlen(html)));
  vex_release_text(html);
  return r;
}
__attribute__((unused)) static vex_HttpResponse vex_http_response_json(vex_E_HttpStatus status, const char *json) {
  vex_HttpResponse r = vex_http_response_new(status.tag, vex_http_text("application/json", 16), vex_http_bytes(json, strlen(json)));
  vex_release_text(json);
  return r;
}
__attribute__((unused)) static vex_HttpResponse vex_http_response_bytes(vex_E_HttpStatus status, vex_Bytes bytes, const char *type) {
  int broken = !vex_http_type_ok(type);
  vex_HttpResponse r = vex_http_response_new(status.tag, type, bytes);
  r->broken = broken;
  return r;
}
__attribute__((unused)) static vex_E_HttpStatus vex_HttpResponse_status(vex_HttpResponse r) { return (vex_E_HttpStatus){ r->status }; }
__attribute__((unused)) static vex_Map vex_HttpResponse_headers(vex_HttpResponse r) { return vex_http_map_share(r->headers); }
__attribute__((unused)) static vex_Bytes vex_HttpResponse_body(vex_HttpResponse r) {
  vex_retain(r->body.items);
  return r->body;
}
__attribute__((unused)) static Result_String_Error vex_HttpResponse_text(vex_HttpResponse r) { return vex_http_body_text(r->body); }
__attribute__((unused)) static Result_HttpResponse_Error vex_HttpResponse_with_header(vex_HttpResponse r, vex_E_HttpHeader name, const char *value) {
  const char *lower = vex_http_header_name(name, value);
  if (!lower) return (Result_HttpResponse_Error){ 0, 0, (VexError){ VEX_KIND_InvalidHeaderError, 0, 0 } };
  struct vex_HttpRes *n = vex_alloc(sizeof *n);
  n->status = r->status;
  n->broken = r->broken && strcmp(lower, "content-type") != 0;
  n->open = r->open;
  if (n->open) vex_retain(n->open);
  n->headers = vex_http_map_set(r->headers, lower, vex_share(value));
  vex_retain(r->body.items);
  n->body = r->body;
  return (Result_HttpResponse_Error){ 1, n, (VexError){ 0, 0, 0 } };
}
__attribute__((unused)) static int64_t vex_HttpStatus_code(vex_E_HttpStatus s) { return vex_http_codes[s.tag]; }
static int vex_http_status_of(int code) {
  for (int i = 1; i < (int)(sizeof vex_http_codes / sizeof *vex_http_codes); i++)
    if (vex_http_codes[i] == code) return i;
  return 0;
}

/* Settings and stops. */
__attribute__((unused)) static vex_HttpServer vex_http_server(int64_t port, vex_FileSize max_body, vex_Duration header, vex_Duration stop) {
  return (vex_HttpServer){ port, vex_FileSize_total(max_body), vex_Duration_total(header), vex_Duration_total(stop) };
}
__attribute__((unused)) static vex_Stop vex_http_stop_new(int on_signal) {
  struct vex_StopCell *s = vex_alloc(sizeof *s);
  s->fired = 0;
  s->on_signal = on_signal;
  s->servers = 0;
  return s;
}
static void vex_http_stop_release(vex_Stop s) {
  if (vex_drop(s)) vex_free(s);
}
/* A task waiting on a descriptor or a time goes on now, as if it came. */
static void vex_wait_cut(vex_Task *t) {
  if (t->fd < 0 && !t->timer_at) return;
  if (t->fd >= 0) {
    int fd = t->fd;
    vex_fd_remove(t);
    vex_fd_update(fd);
  }
  vex_timer_remove(t);
  t->fd = -1;
  t->until = -1;
  vex_ready_push(t);
}

/* The server. */
struct vex_Serve {
  vex_Frame frame;
  Result_Nothing_Error result;
  vex_HttpServer settings;
  vex_Stop stop;
  vex_AsyncFn_HttpRequest_to_HttpResponse handler;
  int fd, stopping, on_signal;
  int64_t deadline; /* once stopping: when the requests still answered are cancelled */
  VexError failed;  /* why it could not listen */
  vex_Task *task;
  vex_Conn *conns;
  int64_t count;
  vex_Serve *stop_next;
  vex_Serve *signal_next; /* among the servers stopped by a signal */
};
static vex_Serve *vex_signal_serves = 0;
static void vex_http_signal_drain(void);
struct vex_Conn {
  vex_Frame frame;
  int result;
  vex_Serve *server;
  vex_Conn *before, *after;
  vex_Task *task;
  int fd, idle, closing, linger, chunked, trailers, keep, is_head;
  char *in;  /* what was read and not used yet: malloc(3), the loop's own */
  size_t len, cap, used;
  int64_t until, length;
  int method;
  const char *path;
  vex_Map query;
  vex_HttpPairs headers;
  char *body;
  size_t body_len, body_cap;
  char *out;
  size_t out_len, out_at, out_cap;
  int minor;
  vex_HttpRequest asked;  /* the request, when it asks to upgrade the connection */
  struct vex_WsCell *ws;  /* what the connection became */
};
static VexError vex_http_error(int kind) { return (VexError){ kind, 0, 0 }; }
static void vex_http_nonblocking(int fd) {
  fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
  fcntl(fd, F_SETFD, FD_CLOEXEC);
}
/* Listens on every address of the machine, IPv6 and IPv4 when it can. */
static VexError vex_http_listen(int64_t port, int *out) {
  if (port < 1 || port > 65535) return vex_http_error(VEX_KIND_AddressError);
  int one = 1, zero = 0, fd = socket(AF_INET6, SOCK_STREAM, 0), code = 0;
  if (fd >= 0) {
    struct sockaddr_in6 a;
    memset(&a, 0, sizeof a);
    a.sin6_family = AF_INET6;
    a.sin6_port = htons((uint16_t)port);
    a.sin6_addr = in6addr_any;
    setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &zero, sizeof zero);
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    if (bind(fd, (struct sockaddr *)&a, sizeof a) != 0) {
      code = errno;
      close(fd);
      fd = -1;
    }
  }
  if (fd < 0 && code != EADDRINUSE && code != EACCES && code != EPERM) {
    fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return vex_http_error(VEX_KIND_AddressError);
    struct sockaddr_in a;
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET;
    a.sin_port = htons((uint16_t)port);
    a.sin_addr.s_addr = htonl(INADDR_ANY);
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    if (bind(fd, (struct sockaddr *)&a, sizeof a) != 0) {
      code = errno;
      close(fd);
      fd = -1;
    }
  }
  if (fd < 0)
    return vex_http_error(code == EADDRINUSE ? VEX_KIND_PortInUseError : code == EACCES || code == EPERM ? VEX_KIND_PortPermissionError : VEX_KIND_AddressError);
  if (listen(fd, 4096) != 0) {
    code = errno;
    close(fd);
    return vex_http_error(code == EADDRINUSE ? VEX_KIND_PortInUseError : VEX_KIND_AddressError);
  }
  vex_http_nonblocking(fd);
  *out = fd;
  return vex_http_error(0);
}
static void vex_serve_unlist(vex_Serve *S) {
  for (vex_Serve **p = &S->stop->servers; *p; p = &(*p)->stop_next)
    if (*p == S) {
      *p = S->stop_next;
      break;
    }
}
static void vex_serve_end(vex_Serve *S) {
  if (S->fd >= 0) {
    vex_serve_unlist(S);
    close(S->fd);
    S->fd = -1;
  }
  if (S->on_signal) {
    S->on_signal = 0;
    for (vex_Serve **p = &vex_signal_serves; *p; p = &(*p)->signal_next)
      if (*p == S) {
        *p = S->signal_next;
        break;
      }
    vex_drained();
  }
  if (S->stop) vex_http_stop_release(S->stop);
  S->stop = 0;
  vex_release_env(S->handler.env);
  S->handler.env = 0;
}
static void vex_conn_ended(vex_Task *t);
static int vex_conn_step(vex_Frame *f);
static void vex_conn_cancel(vex_Frame *f);
static void vex_conn_start(vex_Serve *S, int fd) {
  int one = 1;
  vex_http_nonblocking(fd);
  setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
#ifdef SO_NOSIGPIPE
  setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
#endif
  vex_Conn *c = vex_frame_new(sizeof *c, vex_conn_step, vex_conn_cancel);
  c->server = S;
  c->fd = fd;
  c->after = S->conns;
  if (S->conns) S->conns->before = c;
  S->conns = c;
  S->count++;
  c->task = vex_spawn(&c->frame);
  c->task->on_end = vex_conn_ended;
}
/* It listens as soon as serve is called, so a test can spawn it then send it requests at
   once. Each connection's task is owned by this frame: a stopped program cancels them with it. */
static int vex_serve_step(vex_Frame *f) {
  vex_Serve *S = (vex_Serve *)f;
  switch (S->frame.state) {
  case 0:
    S->task = vex_running;
    if (S->fd < 0) {
      S->result = (Result_Nothing_Error){ 0, 0, S->failed };
      vex_serve_end(S);
      return VEX_DONE;
    }
    S->frame.state = 1;
  /* fallthrough */
  case 1:
    for (int n = 0; !S->stop->fired; n++) {
      if (n == 64) return vex_wait_fd(S->fd, POLLIN);
      int fd = accept(S->fd, 0, 0);
      if (fd >= 0) {
        vex_conn_start(S, fd);
        continue;
      }
      if (errno == EINTR || errno == ECONNABORTED) continue;
      if (errno == EAGAIN || errno == EWOULDBLOCK) return vex_wait_fd(S->fd, POLLIN);
      /* Out of descriptors, or another failure: it tries again a little later, rather
         than at once. */
      return vex_wait_until(vex_sleep_until(100));
    }
    vex_serve_unlist(S);
    close(S->fd);
    S->fd = -1;
    S->stopping = 1;
    S->deadline = vex_sleep_until(S->settings.stop_ms);
    for (vex_Conn *c = S->conns; c; c = c->after)
      if (c->idle) vex_wait_cut(c->task);
      else if (c->ws) vex_ws_hooks.stopping(c->ws);
    S->frame.state = 2;
  /* fallthrough */
  case 2:
    /* The requests being answered have until stop_timeout; each connection ending wakes it. */
    if (S->count && vex_now() < S->deadline) return vex_wait_until(S->deadline);
    /* Then those left are cancelled, like a stopped program cancels its tasks. */
    while (S->conns) {
      vex_Task *t = S->conns->task;
      vex_cancel_task(t);
      vex_task_free(t);
    }
    S->result = (Result_Nothing_Error){ 1, 0, (VexError){ 0, 0, 0 } };
    vex_serve_end(S);
    return VEX_DONE;
  }
  return VEX_DONE;
}
static void vex_serve_cancel(vex_Frame *f) { vex_serve_end((vex_Serve *)f); }
__attribute__((unused)) static vex_Frame *vex_HttpServer_serve(vex_HttpServer settings, vex_Stop stop, vex_AsyncFn_HttpRequest_to_HttpResponse handler) {
  vex_Serve *S = vex_frame_new(sizeof *S, vex_serve_step, vex_serve_cancel);
  S->settings = settings;
  S->stop = vex_http_share(stop);
  S->handler = handler;
  S->handler.env = vex_share_env(handler.env);
  S->fd = -1;
  S->failed = vex_http_listen(settings.port, &S->fd);
  if (S->fd >= 0) {
    S->stop_next = stop->servers;
    stop->servers = S;
    if (stop->on_signal) {
      S->on_signal = 1;
      S->signal_next = vex_signal_serves;
      vex_signal_serves = S;
      vex_draining++;
      vex_signal_drain = vex_http_signal_drain;
    }
  }
  return &S->frame;
}
/* stop.now(): each server serving until it stops; once is enough. */
static void vex_http_stop_fire(vex_Stop s) {
  if (s->fired) return;
  s->fired = 1;
  for (vex_Serve *S = s->servers; S; S = S->stop_next)
    if (S->task) vex_wait_cut(S->task);
}
__attribute__((unused)) static int vex_Stop_now(vex_Stop s) {
  vex_http_stop_fire(s);
  return 0;
}
/* A signal: each server stopped by one stops. */
static void vex_http_signal_drain(void) {
  for (vex_Serve *S = vex_signal_serves; S; S = S->signal_next)
    if (S->stop) vex_http_stop_fire(S->stop);
}

/* A connection. */
static void vex_conn_request_drop(vex_Conn *c) {
  if (c->path) vex_release_text(c->path);
  c->path = 0;
  if (c->query.keys) vex_http_map_release(c->query);
  memset(&c->query, 0, sizeof c->query);
  vex_http_pairs_drop(&c->headers);
  free(c->body);
  c->body = 0;
  c->body_len = c->body_cap = 0;
}
static void vex_conn_free(vex_Conn *c) {
  if (c->ws) vex_ws_hooks.end(c->ws);
  c->ws = 0;
  if (c->asked) vex_http_request_release(c->asked);
  c->asked = 0;
  if (c->fd >= 0) close(c->fd);
  c->fd = -1;
  vex_conn_request_drop(c);
  free(c->in);
  free(c->out);
  c->in = c->out = 0;
  vex_Serve *S = c->server;
  if (c->before) c->before->after = c->after;
  else S->conns = c->after;
  if (c->after) c->after->before = c->before;
  S->count--;
}
/* Its frame and task are freed once it ended; the server waits for its last one. */
static void vex_conn_ended(vex_Task *t) {
  vex_Conn *c = (vex_Conn *)t->frame;
  vex_Serve *S = c->server;
  vex_free(c);
  vex_task_free(t);
  if (S->stopping && S->count == 0) vex_wait_cut(S->task);
}
static void vex_conn_cancel(vex_Frame *f) { vex_conn_free((vex_Conn *)f); }
/* Reads what is there, keeping up to max bytes: >0 read, 0 the client closed, -1 nothing
   yet, -2 failed, -3 full. */
static int vex_conn_read(vex_Conn *c, size_t max) {
  if (c->len >= max) return -3;
  if (c->len == c->cap) {
    size_t cap = c->cap ? c->cap * 2 : 4096;
    if (cap > max) cap = max;
    char *in = realloc(c->in, cap);
    if (!in) vex_out_of_memory();
    c->in = in;
    c->cap = cap;
  }
  ssize_t n = read(c->fd, c->in + c->len, c->cap - c->len);
  if (n > 0) {
    c->len += (size_t)n;
    return 1;
  }
  if (n == 0) return 0;
  return errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR ? -1 : -2;
}
static void vex_conn_drop_front(vex_Conn *c, size_t n) {
  memmove(c->in, c->in + n, c->len - n);
  c->len -= n;
}
static void vex_conn_out_add(vex_Conn *c, const char *s, size_t n) {
  if (c->out_len + n > c->out_cap) {
    size_t cap = c->out_cap ? c->out_cap : 512;
    while (cap < c->out_len + n) cap *= 2;
    char *o = realloc(c->out, cap);
    if (!o) vex_out_of_memory();
    c->out = o;
    c->out_cap = cap;
  }
  memcpy(c->out + c->out_len, s, n);
  c->out_len += n;
}
static void vex_conn_out_text(vex_Conn *c, const char *s) { vex_conn_out_add(c, s, strlen(s)); }
/* The response, written to c->out. */
static void vex_conn_write(vex_Conn *c, int status, vex_Map headers, const char *body, size_t n) {
  char line[96];
  time_t now = time(0);
  struct tm g;
  gmtime_r(&now, &g);
  c->out_len = 0;
  snprintf(line, sizeof line, "HTTP/1.1 %d %s\r\n", vex_http_codes[status], vex_http_reasons[status]);
  vex_conn_out_text(c, line);
  for (int64_t i = 0; i < headers.length; i++) {
    vex_conn_out_text(c, ((const char **)headers.keys)[i]);
    vex_conn_out_add(c, ": ", 2);
    vex_conn_out_text(c, ((const char **)headers.values)[i]);
    vex_conn_out_add(c, "\r\n", 2);
  }
  int code = vex_http_codes[status], empty = code == 204 || code == 304;
  if (!empty) {
    snprintf(line, sizeof line, "content-length: %zu\r\n", n);
    vex_conn_out_text(c, line);
  }
  strftime(line, sizeof line, "date: %a, %d %b %Y %H:%M:%S GMT\r\n", &g);
  vex_conn_out_text(c, line);
  if (c->closing) vex_conn_out_text(c, "connection: close\r\n");
  vex_conn_out_add(c, "\r\n", 2);
  if (!empty && !c->is_head) vex_conn_out_add(c, body, n);
}
/* An answer of the server itself, after which it closes the connection. */
static void vex_conn_refuse(vex_Conn *c, int code) {
  vex_conn_request_drop(c);
  c->closing = 1;
  c->linger = 1;
  c->is_head = 0;
  int status = vex_http_status_of(code);
  vex_HttpPairs p = { 0 };
  vex_http_pairs_add(&p, vex_http_text("content-type", 12), vex_http_text("text/plain; charset=utf-8", 25));
  vex_Map h = vex_http_pairs_map(&p);
  vex_conn_write(c, status, h, vex_http_reasons[status], strlen(vex_http_reasons[status]));
  vex_http_map_release(h);
}
/* Where the head of the request at the front ends, after its empty line: 0 when it is
   not all there yet. Empty lines before it are dropped. */
static size_t vex_http_head_end(vex_Conn *c) {
  size_t skip = 0;
  while (skip < c->len && (c->in[skip] == '\r' || c->in[skip] == '\n')) skip++;
  if (skip) vex_conn_drop_front(c, skip);
  for (size_t i = 3; i < c->len; i++)
    if (c->in[i] == '\n' && c->in[i - 1] == '\r' && c->in[i - 2] == '\n' && c->in[i - 3] == '\r') return i + 1;
  return 0;
}
/* Header lines from p to e, each ending with CRLF, into pairs: 0, or 400. */
static int vex_http_header_lines(const char *p, const char *e, vex_HttpPairs *out) {
  while (p < e) {
    const char *eol = p;
    while (eol + 1 < e && !(eol[0] == '\r' && eol[1] == '\n')) eol++;
    if (eol + 1 >= e) return 400;
    const char *colon = p;
    while (colon < eol && *colon != ':') colon++;
    if (colon == p || colon == eol) return 400;
    for (const char *k = p; k < colon; k++)
      if (!vex_http_token_char((unsigned char)*k)) return 400;
    const char *v = colon + 1, *ve = eol;
    while (v < ve && (*v == ' ' || *v == '\t')) v++;
    while (ve > v && (ve[-1] == ' ' || ve[-1] == '\t')) ve--;
    if (!vex_http_value_ok(v, (size_t)(ve - v))) return 400;
    const char *value = vex_http_utf8(v, (size_t)(ve - v));
    if (!value) return 400;
    vex_http_header_add(out, vex_http_lower(p, (size_t)(colon - p)), value);
    p = eol + 2;
  }
  return 0;
}
static const char *vex_http_header_of(vex_HttpPairs *p, const char *name) {
  int64_t i = vex_http_pairs_find(p, name);
  return i < 0 ? 0 : p->values[i];
}
/* Whether a list of tokens, like a Connection header, holds this one, in any case. */
static int vex_http_has_token(const char *list, const char *token) {
  size_t n = strlen(token);
  for (const char *p = list; *p;) {
    while (*p == ' ' || *p == '\t' || *p == ',') p++;
    const char *e = p;
    while (*e && *e != ',') e++;
    const char *t = e;
    while (t > p && (t[-1] == ' ' || t[-1] == '\t')) t--;
    if ((size_t)(t - p) == n && strncasecmp(p, token, n) == 0) return 1;
    p = e;
  }
  return 0;
}
/* The request's head, which ends at end: 0 once read, or the status to answer. */
static int vex_conn_head(vex_Conn *c, size_t end) {
  const char *p = c->in, *e = c->in + end - 2;
  const char *eol = p;
  while (!(eol[0] == '\r' && eol[1] == '\n')) eol++;
  const char *sp1 = memchr(p, ' ', (size_t)(eol - p));
  if (!sp1 || sp1 == p) return 400;
  const char *sp2 = memchr(sp1 + 1, ' ', (size_t)(eol - sp1 - 1));
  if (!sp2 || sp2 == sp1 + 1 || memchr(sp2 + 1, ' ', (size_t)(eol - sp2 - 1))) return 400;
  for (const char *k = p; k < sp1; k++)
    if (!vex_http_token_char((unsigned char)*k)) return 400;
  size_t vn = (size_t)(eol - sp2 - 1);
  const char *v = sp2 + 1;
  if (vn != 8 || strncmp(v, "HTTP/", 5) != 0 || v[5] < '0' || v[5] > '9' || v[6] != '.' || v[7] < '0' || v[7] > '9') return 400;
  if (v[5] != '1') return 505;
  int minor = v[7] - '0';
  c->method = 0;
  for (int i = 1; i < (int)(sizeof vex_http_method_names / sizeof *vex_http_method_names); i++)
    if (strlen(vex_http_method_names[i]) == (size_t)(sp1 - p) && strncmp(p, vex_http_method_names[i], (size_t)(sp1 - p)) == 0) c->method = i;
  if (!c->method) return 501;
  c->is_head = strcmp(vex_http_method_names[c->method], "HEAD") == 0;
  const char *t = sp1 + 1;
  size_t tn = (size_t)(sp2 - t);
  if (*t != '/') return 400;
  for (size_t i = 0; i < tn; i++)
    if ((unsigned char)t[i] < 33 || (unsigned char)t[i] > 126) return 400;
  if (!vex_http_target(t, tn, &c->path, &c->query)) return 400;
  if (vex_http_header_lines(eol + 2, e, &c->headers)) return 400;
  const char *host = vex_http_header_of(&c->headers, "host");
  if (minor >= 1 && (!host || strchr(host, ','))) return 400;
  const char *te = vex_http_header_of(&c->headers, "transfer-encoding"), *cl = vex_http_header_of(&c->headers, "content-length");
  c->chunked = 0;
  c->length = 0;
  if (te) {
    if (cl || minor == 0) return 400;
    if (strcasecmp(te, "chunked") != 0) return 501;
    c->chunked = 1;
  } else if (cl) {
    if (!*cl) return 400;
    int64_t n = 0;
    for (const char *k = cl; *k; k++) {
      if (*k < '0' || *k > '9') return 400;
      if (n > (INT64_MAX - 9) / 10) return 413;
      n = n * 10 + (*k - '0');
    }
    if (n > c->server->settings.max_body) return 413;
    c->length = n;
  }
  const char *connection = vex_http_header_of(&c->headers, "connection");
  c->minor = minor;
  c->keep = minor >= 1 && !(connection && vex_http_has_token(connection, "close"));
  /* A client asking before it sends its body is told to go on. */
  const char *expect = vex_http_header_of(&c->headers, "expect");
  if (expect && strcasecmp(expect, "100-continue") == 0 && minor >= 1 && (c->chunked || c->length > 0)) {
    static const char go_on[] = "HTTP/1.1 100 Continue\r\n\r\n";
    ssize_t w = send(c->fd, go_on, sizeof go_on - 1, 0);
    (void)w;
  }
  return 0;
}
static void vex_body_add(vex_Conn *c, const char *s, size_t n) {
  if (c->body_len + n > c->body_cap) {
    size_t cap = c->body_cap ? c->body_cap : 1024;
    while (cap < c->body_len + n) cap *= 2;
    char *b = realloc(c->body, cap);
    if (!b) vex_out_of_memory();
    c->body = b;
    c->body_cap = cap;
  }
  memcpy(c->body + c->body_len, s, n);
  c->body_len += n;
}
/* The body at the front, once its head was read: 1 when it is all there (used then says
   how many bytes it took), 0 for more, or the status to answer. A chunked body is decoded
   chunk by chunk, each one dropped from the front once copied. */
static int vex_conn_body(vex_Conn *c) {
  if (!c->chunked) {
    if (c->len < (size_t)c->length) return 0;
    vex_body_add(c, c->in, (size_t)c->length);
    c->used = (size_t)c->length;
    return 1;
  }
  for (;;) {
    const char *p = c->in;
    size_t eol = 0;
    while (eol + 1 < c->len && !(p[eol] == '\r' && p[eol + 1] == '\n')) eol++;
    if (eol + 1 >= c->len) return c->len > 4096 ? 400 : 0;
    if (c->trailers) {
      vex_conn_drop_front(c, eol + 2);
      if (eol == 0) {
        c->used = 0;
        return 1;
      }
      continue;
    }
    size_t i = 0;
    uint64_t size = 0;
    while (i < eol && vex_http_hex((unsigned char)p[i]) >= 0) {
      if (size > ((uint64_t)1 << 59)) return 413;
      size = size * 16 + (uint64_t)vex_http_hex((unsigned char)p[i]);
      i++;
    }
    if (i == 0 || (i < eol && p[i] != ';' && p[i] != ' ' && p[i] != '\t')) return 400;
    if (size == 0) {
      vex_conn_drop_front(c, eol + 2);
      c->trailers = 1;
      continue;
    }
    if (c->body_len + size > (uint64_t)c->server->settings.max_body) return 413;
    size_t need = eol + 2 + (size_t)size + 2;
    if (c->len < need) return 0;
    if (p[need - 2] != '\r' || p[need - 1] != '\n') return 400;
    vex_body_add(c, p + eol + 2, (size_t)size);
    vex_conn_drop_front(c, need);
  }
}
/* The request read, given to the handler; the connection keeps nothing of it. */
static vex_HttpRequest vex_conn_request(vex_Conn *c) {
  struct vex_HttpReq *r = vex_alloc(sizeof *r);
  r->method = c->method;
  r->url = 0;
  r->path = c->path;
  r->query = c->query;
  r->headers = vex_http_pairs_map(&c->headers);
  r->body = vex_http_bytes(c->body ? c->body : "", c->body_len);
  c->path = 0;
  memset(&c->query, 0, sizeof c->query);
  free(c->body);
  c->body = 0;
  c->body_len = c->body_cap = 0;
  return r;
}
/* States: 1 reading a head, 2 a body, 3 the handler answering, 4 writing, 5 reading what
   is left before closing, after an answer of the server itself, 6 a WebSocket. */
static int vex_conn_step(vex_Frame *f) {
  vex_Conn *c = (vex_Conn *)f;
  vex_Serve *S = c->server;
  int late, r;
  size_t end = 0;
  switch (c->frame.state) {
  case 1: goto reading_head;
  case 2: goto reading_body;
  case 3: goto handled;
  case 4: goto writing;
  case 5: goto lingering;
  case 6: goto socket;
  default: break;
  }
next_request:
  if (c->used) vex_conn_drop_front(c, c->used);
  c->used = 0;
  c->trailers = 0;
  c->until = vex_sleep_until(S->settings.header_ms);
  c->frame.state = 1;
reading_head:
  for (;;) {
    late = vex_took_too_long();
    end = vex_http_head_end(c);
    if (end) break;
    if (c->len > VEX_HTTP_HEAD_MAX) {
      vex_conn_refuse(c, 431);
      goto write;
    }
    if (late || (S->stopping && c->len == 0)) {
      if (c->len == 0) goto close;
      vex_conn_refuse(c, 408);
      goto write;
    }
    r = vex_conn_read(c, VEX_HTTP_HEAD_MAX + 1024);
    if (r == 0 || r == -2) goto close;
    if (r == -1) {
      c->idle = c->len == 0;
      return vex_wait_fd_until(c->fd, POLLIN, c->until);
    }
  }
  c->idle = 0;
  if (end > VEX_HTTP_HEAD_MAX + 2) {
    vex_conn_refuse(c, 431);
    goto write;
  }
  r = vex_conn_head(c, end);
  if (r) {
    vex_conn_refuse(c, r);
    goto write;
  }
  vex_conn_drop_front(c, end);
  c->until = vex_sleep_until(S->settings.header_ms);
  c->frame.state = 2;
reading_body:
  for (;;) {
    late = vex_took_too_long();
    r = vex_conn_body(c);
    if (r == 1) break;
    if (r > 1) {
      vex_conn_refuse(c, r);
      goto write;
    }
    if (late) {
      vex_conn_refuse(c, 408);
      goto write;
    }
    r = vex_conn_read(c, (c->chunked ? (size_t)S->settings.max_body + 4096 : (size_t)c->length) + VEX_HTTP_HEAD_MAX);
    if (r == 0 || r == -2) goto close;
    if (r == -3) {
      vex_conn_refuse(c, 413);
      goto write;
    }
    if (r == -1) return vex_wait_fd_until(c->fd, POLLIN, c->until);
  }
  c->frame.state = 3;
  {
    int upgrades = vex_http_header_of(&c->headers, "upgrade") != 0;
    vex_HttpRequest request = vex_conn_request(c);
    if (upgrades) c->asked = vex_http_share(request);
    c->frame.callee = S->handler.fn(S->handler.env, request);
    vex_http_request_release(request);
  }
  return VEX_CALL;
handled: {
  vex_HttpResponse response = ((vex_http_A *)c->frame.callee)->result;
  vex_free(c->frame.callee);
  c->frame.callee = 0;
  vex_http_pairs_drop(&c->headers);
  c->closing = !c->keep || S->stopping;
  if (response->open) vex_ws_hooks.upgrade(c, response);
  else if (response->broken) {
    vex_HttpPairs p = { 0 };
    vex_Map h = vex_http_pairs_map(&p);
    vex_conn_write(c, vex_http_status_of(500), h, "", 0);
    vex_http_map_release(h);
  } else vex_conn_write(c, response->status, response->headers, (const char *)response->body.items, (size_t)response->body.length);
  vex_http_response_release(response);
  if (c->asked) vex_http_request_release(c->asked);
  c->asked = 0;
}
write:
  c->out_at = 0;
  c->frame.state = 4;
  c->until = vex_sleep_until(S->settings.header_ms);
writing:
  if (vex_took_too_long()) goto close;
  while (c->out_at < c->out_len) {
#ifdef MSG_NOSIGNAL
    ssize_t n = send(c->fd, c->out + c->out_at, c->out_len - c->out_at, MSG_NOSIGNAL);
#else
    ssize_t n = send(c->fd, c->out + c->out_at, c->out_len - c->out_at, 0);
#endif
    if (n > 0) {
      c->out_at += (size_t)n;
      c->until = vex_sleep_until(S->settings.header_ms);
      continue;
    }
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) return vex_wait_fd_until(c->fd, POLLOUT, c->until);
    goto close;
  }
  c->out_len = c->out_at = 0;
  if (c->ws) {
    vex_ws_hooks.take(c);
    c->frame.state = 6;
    goto socket;
  }
  if (!c->closing) goto next_request;
  if (!c->linger) goto close;
  /* What the client still sends is read and dropped for a moment, so closing does not
     reset the connection before it read the answer. */
  shutdown(c->fd, SHUT_WR);
  c->until = vex_sleep_until(1000);
  c->frame.state = 5;
lingering:
  for (;;) {
    char junk[4096];
    if (vex_took_too_long()) goto close;
    ssize_t n = read(c->fd, junk, sizeof junk);
    if (n > 0) continue;
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) return vex_wait_fd_until(c->fd, POLLIN, c->until);
    goto close;
  }
socket:
  r = vex_ws_hooks.run(c->ws);
  if (r != VEX_DONE) return r;
close:
  vex_conn_free(c);
  return VEX_DONE;
}

/* The client. */
typedef struct {
  vex_Frame frame;
  Result_HttpResponse_Error result;
  vex_HttpRequest request;
  int fd, is_head;
  int64_t limit, until;
  char *out, *in;
  size_t out_len, out_at, len, cap;
} vex_Fetch;
static void vex_fetch_end(vex_Fetch *F) {
  if (F->fd >= 0) close(F->fd);
  F->fd = -1;
  if (F->request) vex_http_request_release(F->request);
  F->request = 0;
  free(F->out);
  free(F->in);
  F->out = F->in = 0;
}
static int vex_fetch_failed(vex_Fetch *F, VexError e) {
  F->result = (Result_HttpResponse_Error){ 0, 0, e };
  vex_fetch_end(F);
  return VEX_DONE;
}
static int vex_fetch_late(vex_Fetch *F) {
  char text[96];
  snprintf(text, sizeof text, "No response came within %lld millisecond%s.", (long long)F->limit, F->limit == 1 ? "" : "s");
  return vex_fetch_failed(F, (VexError){ VEX_KIND_TimeoutError, 0, (void *)vex_concat(1, text) });
}
/* The response read until here: 1 with it in result, 0 when more is needed (and the
   connection is still open), or -1 when it is not valid HTTP. */
static int vex_fetch_parse(vex_Fetch *F, int ended) {
  size_t head = 0;
  for (size_t i = 3; i < F->len; i++)
    if (F->in[i] == '\n' && F->in[i - 1] == '\r' && F->in[i - 2] == '\n' && F->in[i - 3] == '\r') {
      head = i + 1;
      break;
    }
  if (!head) return ended ? -1 : 0;
  const char *p = F->in, *eol = p;
  while (!(eol[0] == '\r' && eol[1] == '\n')) eol++;
  if (eol - p < 12 || strncmp(p, "HTTP/1.", 7) != 0 || p[8] != ' ' || p[9] < '1' || p[9] > '5' || p[10] < '0' || p[10] > '9' || p[11] < '0' || p[11] > '9' ||
      (eol - p > 12 && p[12] != ' '))
    return -1;
  int code = (p[9] - '0') * 100 + (p[10] - '0') * 10 + (p[11] - '0');
  int status = vex_http_status_of(code);
  if (!status) return -1;
  vex_HttpPairs headers = { 0 };
  if (vex_http_header_lines(eol + 2, F->in + head - 2, &headers)) {
    vex_http_pairs_drop(&headers);
    return -1;
  }
  const char *te = vex_http_header_of(&headers, "transfer-encoding"), *cl = vex_http_header_of(&headers, "content-length");
  char *body = 0;
  size_t body_len = 0, at = head;
  int result = 1;
  if (F->is_head || code == 204 || code == 304) {
  } else if (te && strcasecmp(te, "chunked") == 0) {
    for (;;) {
      size_t eol2 = at;
      while (eol2 + 1 < F->len && !(F->in[eol2] == '\r' && F->in[eol2 + 1] == '\n')) eol2++;
      if (eol2 + 1 >= F->len) { result = ended ? -1 : 0; break; }
      size_t i = at;
      uint64_t size = 0;
      while (i < eol2 && vex_http_hex((unsigned char)F->in[i]) >= 0 && size < ((uint64_t)1 << 59)) size = size * 16 + (uint64_t)vex_http_hex((unsigned char)F->in[i++]);
      if (i == at) { result = -1; break; }
      if (size == 0) break;
      if (F->len < eol2 + 2 + size + 2) { result = ended ? -1 : 0; break; }
      char *b = realloc(body, body_len + size + 1);
      if (!b) vex_out_of_memory();
      body = b;
      memcpy(body + body_len, F->in + eol2 + 2, (size_t)size);
      body_len += (size_t)size;
      at = eol2 + 2 + (size_t)size + 2;
    }
  } else if (cl) {
    char *e;
    long long n = strtoll(cl, &e, 10);
    if (*e || n < 0) result = -1;
    else if (F->len - head < (size_t)n) result = ended ? -1 : 0;
    else {
      body = malloc((size_t)n + 1);
      if (!body) vex_out_of_memory();
      memcpy(body, F->in + head, (size_t)n);
      body_len = (size_t)n;
    }
  } else if (!ended) result = 0;
  else {
    body_len = F->len - head;
    body = malloc(body_len + 1);
    if (!body) vex_out_of_memory();
    memcpy(body, F->in + head, body_len);
  }
  if (result != 1) {
    free(body);
    vex_http_pairs_drop(&headers);
    return result;
  }
  struct vex_HttpRes *r = vex_alloc(sizeof *r);
  r->open = 0;
  r->status = status;
  r->broken = 0;
  r->headers = vex_http_pairs_map(&headers);
  r->body = vex_http_bytes(body ? body : "", body_len);
  free(body);
  F->result = (Result_HttpResponse_Error){ 1, r, (VexError){ 0, 0, 0 } };
  return 1;
}
/* Starts connecting: the descriptor, writable once connected or refused, or -1 and the
   kind of the error. */
static int vex_http_dial(const char *host, int port, int *kind) {
  struct addrinfo hints, *found = 0;
  memset(&hints, 0, sizeof hints);
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  char service[8];
  snprintf(service, sizeof service, "%d", port);
  if (getaddrinfo(host, service, &hints, &found) || !found) {
    *kind = VEX_KIND_HostNotFoundError;
    return -1;
  }
  int fd = socket(found->ai_family, SOCK_STREAM, 0), failed = fd < 0;
  if (fd >= 0) {
    int one = 1;
    vex_http_nonblocking(fd);
    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);
#ifdef SO_NOSIGPIPE
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
#endif
    failed = connect(fd, found->ai_addr, found->ai_addrlen) != 0 && errno != EINPROGRESS;
  }
  freeaddrinfo(found);
  if (!failed) return fd;
  if (fd >= 0) close(fd);
  *kind = VEX_KIND_ConnectionRefusedError;
  return -1;
}
/* Whether the connection started was refused, once its descriptor is writable. */
static int vex_http_dial_failed(int fd) {
  int code = 0;
  socklen_t size = sizeof code;
  return getsockopt(fd, SOL_SOCKET, SO_ERROR, &code, &size) != 0 || code != 0;
}
static int vex_fetch_step(vex_Frame *f) {
  vex_Fetch *F = (vex_Fetch *)f;
  switch (F->frame.state) {
  case 0: {
    const char *host, *authority, *target;
    int port;
    if (!vex_http_url(F->request->url, &host, &authority, &port, &target)) return vex_fetch_failed(F, vex_http_error(VEX_KIND_InvalidUrlError));
    int kind = 0;
    F->fd = vex_http_dial(host, port, &kind);
    vex_release_text(host);
    if (kind) {
      vex_release_text(authority);
      vex_release_text(target);
      return vex_fetch_failed(F, vex_http_error(kind));
    }
    /* The request, which asks the server to close the connection once it answered. */
    struct vex_HttpReq *r = F->request;
    F->is_head = strcmp(vex_http_method_names[r->method], "HEAD") == 0;
    char *out;
    size_t n;
    FILE *w = open_memstream(&out, &n);
    if (!w) vex_out_of_memory();
    fprintf(w, "%s %s HTTP/1.1\r\n", vex_http_method_names[r->method], target);
    if (vex_map_find(r->headers, &(const char *){ "host" }, sizeof(char *), vex_hash_String, vex_key_equals_String) < 0) fprintf(w, "host: %s\r\n", authority);
    for (int64_t i = 0; i < r->headers.length; i++) fprintf(w, "%s: %s\r\n", ((const char **)r->headers.keys)[i], ((const char **)r->headers.values)[i]);
    if (r->body.length || (strcmp(vex_http_method_names[r->method], "GET") != 0 && !F->is_head)) fprintf(w, "content-length: %lld\r\n", (long long)r->body.length);
    fprintf(w, "connection: close\r\n\r\n");
    if (r->body.length) fwrite(r->body.items, 1, (size_t)r->body.length, w);
    fclose(w);
    F->out = out;
    F->out_len = n;
    vex_release_text(authority);
    vex_release_text(target);
    F->frame.state = 1;
    return vex_wait_fd_until(F->fd, POLLOUT, F->until);
  }
  case 1: {
    if (vex_took_too_long()) return vex_fetch_late(F);
    if (vex_http_dial_failed(F->fd)) return vex_fetch_failed(F, vex_http_error(VEX_KIND_ConnectionRefusedError));
    F->frame.state = 2;
  }
  /* fallthrough */
  case 2:
    if (vex_took_too_long()) return vex_fetch_late(F);
    while (F->out_at < F->out_len) {
#ifdef MSG_NOSIGNAL
      ssize_t n = send(F->fd, F->out + F->out_at, F->out_len - F->out_at, MSG_NOSIGNAL);
#else
      ssize_t n = send(F->fd, F->out + F->out_at, F->out_len - F->out_at, 0);
#endif
      if (n > 0) {
        F->out_at += (size_t)n;
        continue;
      }
      if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) return vex_wait_fd_until(F->fd, POLLOUT, F->until);
      /* The server closed the connection: what it answered, if anything, is read. */
      break;
    }
    F->frame.state = 3;
  /* fallthrough */
  case 3:
    for (;;) {
      int late = vex_took_too_long();
      if (F->len == F->cap) {
        size_t cap = F->cap ? F->cap * 2 : 4096;
        char *in = realloc(F->in, cap);
        if (!in) vex_out_of_memory();
        F->in = in;
        F->cap = cap;
      }
      ssize_t n = read(F->fd, F->in + F->len, F->cap - F->len);
      if (n > 0) {
        F->len += (size_t)n;
        int r = vex_fetch_parse(F, 0);
        if (r == 1) {
          vex_fetch_end(F);
          return VEX_DONE;
        }
        if (r < 0) return vex_fetch_failed(F, vex_http_error(VEX_KIND_InvalidResponseError));
        continue;
      }
      if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) {
        if (late) return vex_fetch_late(F);
        return vex_wait_fd_until(F->fd, POLLIN, F->until);
      }
      if (n < 0 && F->len == 0) return vex_fetch_failed(F, vex_http_error(VEX_KIND_ConnectionResetError));
      int r = vex_fetch_parse(F, 1);
      if (r == 1) {
        vex_fetch_end(F);
        return VEX_DONE;
      }
      return vex_fetch_failed(F, vex_http_error(F->len ? VEX_KIND_InvalidResponseError : VEX_KIND_ConnectionResetError));
    }
  }
  return VEX_DONE;
}
static void vex_fetch_http_cancel(vex_Frame *f) {
  vex_Fetch *F = (vex_Fetch *)f;
  vex_fetch_end(F);
  if (F->frame.state == -1) {
    if (F->result.ok) vex_http_response_release(F->result.value);
    else if (F->result.error.payload && vex_drop(F->result.error.payload)) vex_free(F->result.error.payload);
  }
}
/* The limit starts when the send is awaited. */
__attribute__((unused)) static vex_Frame *vex_HttpRequest_send(vex_HttpRequest r, vex_Duration limit) {
  int64_t within = vex_Duration_total(limit);
  vex_Fetch *F = vex_frame_new(sizeof *F, vex_fetch_step, vex_fetch_http_cancel);
  F->request = vex_http_share(r);
  F->fd = -1;
  F->limit = within;
  F->until = vex_sleep_until(within);
  return &F->frame;
}
|}

(* The C runtime of WebSockets, only in programs that import them: the numbers of the two
   types of a WebSocketMessage, then the rest. *)
let websocket_runtime ~text ~bytes =
  sprintf "\n#define VEX_WS_TEXT %d\n#define VEX_WS_BYTES %d\n" text bytes
  ^ {|
/* WebSockets (RFC 6455), on a connection of the HTTP server, or on one of its own for a
   client (see vex_ws_open). HttpResponse.websocket(...) is
   a response holding a vex_WsOpen: its settings and its handler. When the handler of the
   server gives one, the connection's task answers the handshake (vex_ws_upgrade), then runs
   vex_ws_run instead of reading requests, until the socket is closed and its handler ended.
   A WebSocket is a counted block (vex_WsCell), shared by the tasks that use it. Only the
   connection's task, its pump, reads and closes the descriptor; it runs the handler in a
   task of its own, which it owns, so a cancelled connection cancels its handler. The pump
   reads frames until a whole message waits (ready), then reads no more until receive took
   it, so a fast client fills the kernel's buffers, not the memory. It answers pings and
   closes, and pings a side silent for ping_every, which is lost once silent for as long again.
   A send puts its whole frame in out, once out is empty and its turn came (senders wait in
   gate, in order), writes what the kernel takes, and waits in flush until the pump wrote
   the rest. Frames are whole in out, so a ping or a close goes after them, never inside; a
   pong waits for out to be empty, the last ping's only, so a client sending pings without
   reading does not make it grow.
   why is set once, with its message: after it, receive gives a message that still waits,
   then this error, and send gives it at once.
   compression (permessage-deflate) and every other extension are never accepted. */
struct vex_WsOpen { vex_List_String origins; int64_t max, ping; vex_AsyncFn_WebSocket_to_WebSocketClose handler; };
typedef struct { vex_Frame frame; vex_T_WebSocketClose result; } vex_ws_A;
struct vex_WsCell {
  vex_Chan gate;   /* receivers: the tasks in receive; senders: those whose turn to send is to come */
  vex_Chan flush;  /* senders: the tasks whose message is being written */
  int fd, client;
  vex_Task *pump;
  int parked;      /* whether the pump waits for vex_ws_poke only */
  int started;
  vex_Task *running, *turn, *taker;  /* its handler's task; the tasks woken to send and to take the message */
  vex_AsyncFn_WebSocket_to_WebSocketClose handler;
  int64_t max, ping;
  /* reading: a frame's head, then its payload, unmasked as it comes */
  unsigned char head[14];
  int head_len, in_payload, message;
  uint64_t left;
  unsigned mask_at;
  char *msg;
  size_t msg_len, msg_cap;
  unsigned char control[125];
  int control_len;
  char *rest;      /* read, and not looked at yet */
  size_t rest_len;
  int ready;       /* the message waiting: VEX_WS_TEXT, VEX_WS_BYTES or 0 */
  const char *text;
  vex_Bytes bytes;
  /* writing */
  char *out;
  size_t out_len, out_at, out_cap;
  int64_t queued, written;
  int pong, pong_len, pinged;
  unsigned char pong_data[125];
  int64_t heard;   /* when something last came from the other side */
  /* closing */
  int close_sent, close_got, failing, shut, broken, going_away;
  int64_t close_by;
  int why;
  const char *why_text;
  /* messages of rooms (see Rooms): where each one not written yet ends, in all that was
     queued, in a ring of marks_size from marks_first; and the last broadcast that reached
     the socket, or left it out */
  int64_t *marks;
  int64_t marks_first, marks_length, marks_size, told;
};
/* How long the other side has to answer a close, in milliseconds. */
#define VEX_WS_CLOSE_LIMIT 5000

/* The handshake: SHA-1 of the key and a fixed text, in base64. */
static void vex_ws_sha1(const unsigned char *data, size_t n, unsigned char out[20]) {
  uint32_t h[5] = { 0x67452301u, 0xEFCDAB89u, 0x98BADCFEu, 0x10325476u, 0xC3D2E1F0u };
  size_t total = ((n + 8) / 64 + 1) * 64;
  for (size_t at = 0; at < total; at += 64) {
    uint32_t w[80];
    for (int i = 0; i < 16; i++) {
      w[i] = 0;
      for (int k = 0; k < 4; k++) {
        size_t p = at + (size_t)i * 4 + (size_t)k;
        uint32_t b = p < n ? data[p] : p == n ? 0x80 : p >= total - 8 ? (uint32_t)(((uint64_t)n * 8) >> (8 * (total - 1 - p))) & 0xFF : 0;
        w[i] = w[i] << 8 | b;
      }
    }
#define VEX_ROL(x, k) ((x) << (k) | (x) >> (32 - (k)))
    for (int i = 16; i < 80; i++) w[i] = VEX_ROL(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
    for (int i = 0; i < 80; i++) {
      uint32_t f = i < 20 ? (b & c) | (~b & d) : i < 40 ? b ^ c ^ d : i < 60 ? (b & c) | (b & d) | (c & d) : b ^ c ^ d;
      uint32_t k = i < 20 ? 0x5A827999u : i < 40 ? 0x6ED9EBA1u : i < 60 ? 0x8F1BBCDCu : 0xCA62C1D6u;
      uint32_t t = VEX_ROL(a, 5) + f + e + k + w[i];
      e = d;
      d = c;
      c = VEX_ROL(b, 30);
      b = a;
      a = t;
    }
#undef VEX_ROL
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e;
  }
  for (int i = 0; i < 20; i++) out[i] = (unsigned char)(h[i / 4] >> (24 - 8 * (i % 4)));
}
static const char vex_ws_digits[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
static void vex_ws_base64(const unsigned char *p, size_t n, char *out) {
  size_t k = 0;
  for (size_t i = 0; i < n; i += 3) {
    uint32_t v = (uint32_t)p[i] << 16 | (i + 1 < n ? (uint32_t)p[i + 1] << 8 : 0) | (i + 2 < n ? p[i + 2] : 0);
    out[k++] = vex_ws_digits[v >> 18];
    out[k++] = vex_ws_digits[v >> 12 & 63];
    out[k++] = i + 1 < n ? vex_ws_digits[v >> 6 & 63] : '=';
    out[k++] = i + 2 < n ? vex_ws_digits[v & 63] : '=';
  }
  out[k] = 0;
}
/* What answers this key. */
static void vex_ws_accept(const char *key, char out[29]) {
  char joined[64];
  unsigned char hash[20];
  snprintf(joined, sizeof joined, "%.24s258EAFA5-E914-47DA-95CA-C5AB0DC85B11", key);
  vex_ws_sha1((const unsigned char *)joined, strlen(joined), hash);
  vex_ws_base64(hash, 20, out);
}
/* A key is 16 bytes in base64: 22 digits, the last one with its 4 low bits at 0, then "==". */
static int vex_ws_key_ok(const char *key) {
  if (strlen(key) != 24 || key[22] != '=' || key[23] != '=') return 0;
  for (int i = 0; i < 22; i++)
    if (!strchr(vex_ws_digits, key[i])) return 0;
  return ((strchr(vex_ws_digits, key[21]) - vex_ws_digits) & 15) == 0;
}

static void vex_ws_release(vex_WebSocket ws) {
  if (!vex_drop(ws)) return;
  if (ws->fd >= 0) close(ws->fd);
  if (ws->text) vex_release_text(ws->text);
  if (ws->bytes.items) vex_http_bytes_release(ws->bytes);
  if (ws->why_text) vex_release_text(ws->why_text);
  vex_release_env(ws->handler.env);
  free(ws->msg);
  free(ws->rest);
  free(ws->out);
  free(ws->marks);
  vex_free(ws);
}
static vex_WebSocket vex_ws_new(int64_t max, int64_t ping, vex_AsyncFn_WebSocket_to_WebSocketClose handler) {
  struct vex_WsCell *ws = vex_alloc(sizeof *ws);
  memset(ws, 0, sizeof *ws);
  ws->fd = -1;
  ws->max = max < 1 ? 1 : max;
  ws->ping = ping < 1 ? 1 : ping;
  ws->handler = handler;
  ws->handler.env = vex_share_env(handler.env);
  return ws;
}
static void vex_ws_drop_ready(vex_WebSocket ws) {
  if (ws->text) vex_release_text(ws->text);
  if (ws->bytes.items) vex_http_bytes_release(ws->bytes);
  ws->text = 0;
  memset(&ws->bytes, 0, sizeof ws->bytes);
  ws->ready = 0;
}
/* A time on vex_now(), that many milliseconds after another. */
static int64_t vex_ws_after(int64_t time, int64_t milliseconds) {
  int64_t t;
  if (__builtin_mul_overflow(milliseconds, (int64_t)1000, &t) || __builtin_add_overflow(t, time, &t)) return INT64_MAX;
  return t;
}
/* The pump goes on, if it waits. */
static void vex_ws_poke(vex_WebSocket ws) {
  if (ws->parked) {
    ws->parked = 0;
    vex_ready_push(ws->pump);
  } else if (ws->pump && ws->pump != vex_running) vex_wait_cut(ws->pump);
}
static void vex_ws_wake(vex_Chan *c, vex_Task *t) {
  vex_chan_wake(c, t);
  vex_ready_push(t);
}
/* The first task waiting to send gets its turn, once out is empty. */
static void vex_ws_next_sender(vex_WebSocket ws) {
  if (ws->turn || ws->out_len || !ws->gate.senders) return;
  ws->turn = ws->gate.senders;
  vex_ws_wake(&ws->gate, ws->turn);
}
/* The first task waiting to receive takes the message that waits. */
static void vex_ws_next_receiver(vex_WebSocket ws) {
  if (ws->taker || !ws->ready || !ws->gate.receivers) return;
  ws->taker = ws->gate.receivers;
  vex_ws_wake(&ws->gate, ws->taker);
}
/* The socket gives and takes nothing more; the first reason wins. Owns text. */
static void vex_ws_finish(vex_WebSocket ws, int kind, const char *text) {
  if (ws->why) {
    vex_release_text(text);
    return;
  }
  ws->why = kind;
  ws->why_text = text;
  while (ws->gate.receivers) vex_ws_wake(&ws->gate, ws->gate.receivers);
  while (ws->gate.senders) vex_ws_wake(&ws->gate, ws->gate.senders);
}
static VexError vex_ws_error(vex_WebSocket ws) { return (VexError){ ws->why, 0, (void *)vex_share(ws->why_text) }; }
static void vex_ws_lost(vex_WebSocket ws, const char *how) {
  vex_ws_finish(ws, VEX_KIND_ConnectionLostError, vex_concat(3, "The connection was lost: ", how, "."));
  ws->broken = 1;
}

/* Writing. A frame goes whole at the end of out; a client's is masked. */
static void vex_ws_frame(vex_WebSocket ws, int opcode, const void *data, size_t n) {
  unsigned char head[14];
  int k = 0;
  head[k++] = (unsigned char)(0x80 | opcode);
  unsigned char masked = ws->client ? 0x80 : 0;
  if (n < 126) head[k++] = (unsigned char)(masked | n);
  else if (n < 65536) {
    head[k++] = masked | 126;
    head[k++] = (unsigned char)(n >> 8);
    head[k++] = (unsigned char)n;
  } else {
    head[k++] = masked | 127;
    for (int i = 7; i >= 0; i--) head[k++] = (unsigned char)((uint64_t)n >> (8 * i));
  }
  unsigned char *mask = head + k;
  if (ws->client) {
    vex_random_fill(mask, 4);
    k += 4;
  }
  size_t need = ws->out_len + (size_t)k + n;
  if (need > ws->out_cap) {
    size_t cap = ws->out_cap ? ws->out_cap : 128;
    while (cap < need) cap *= 2;
    char *o = realloc(ws->out, cap);
    if (!o) vex_out_of_memory();
    ws->out = o;
    ws->out_cap = cap;
  }
  memcpy(ws->out + ws->out_len, head, (size_t)k);
  char *to = ws->out + ws->out_len + k;
  if (n) memcpy(to, data, n);
  if (ws->client)
    for (size_t i = 0; i < n; i++) to[i] = (char)((unsigned char)to[i] ^ mask[i & 3]);
  ws->out_len = need;
  ws->queued += (int64_t)((size_t)k + n);
}
/* Writes what the kernel takes: 1 once out is empty, 0 when the kernel is full, -1 when
   the connection is over. */
static int vex_ws_flush(vex_WebSocket ws) {
  if (ws->fd < 0 || ws->broken) return -1;
  for (;;) {
    while (ws->out_at < ws->out_len) {
#ifdef MSG_NOSIGNAL
      ssize_t n = send(ws->fd, ws->out + ws->out_at, ws->out_len - ws->out_at, MSG_NOSIGNAL);
#else
      ssize_t n = send(ws->fd, ws->out + ws->out_at, ws->out_len - ws->out_at, 0);
#endif
      if (n > 0) {
        ws->out_at += (size_t)n;
        ws->written += n;
        while (ws->marks_length && ws->marks[ws->marks_first] <= ws->written) {
          ws->marks_first = (ws->marks_first + 1) % ws->marks_size;
          ws->marks_length--;
        }
      } else if (n < 0 && errno == EINTR) continue;
      else if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
        /* With a room's messages after it, a send looks at whether its own was written: out
           may not be empty for long. */
        if (ws->marks_length)
          while (ws->flush.senders) vex_ws_wake(&ws->flush, ws->flush.senders);
        return 0;
      } else {
        vex_ws_lost(ws, "the other side hung up without closing the WebSocket");
        return -1;
      }
    }
    ws->out_len = ws->out_at = 0;
    if (ws->out_cap > 1024) {
      free(ws->out);
      ws->out = 0;
      ws->out_cap = 0;
    }
    if (ws->marks) {
      free(ws->marks);
      ws->marks = 0;
      ws->marks_first = ws->marks_length = ws->marks_size = 0;
    }
    while (ws->flush.senders) vex_ws_wake(&ws->flush, ws->flush.senders);
    if (!ws->pong || ws->close_sent) break;
    ws->pong = 0;
    vex_ws_frame(ws, 10, ws->pong_data, (size_t)ws->pong_len);
  }
  vex_ws_next_sender(ws);
  return 1;
}
/* A close frame, once: its code, or none (0), and a reason of at most 123 bytes, cut between two
   symbols when it is longer. */
static void vex_ws_send_close(vex_WebSocket ws, int64_t code, const char *reason) {
  if (ws->close_sent) return;
  unsigned char data[125];
  size_t n = strlen(reason);
  if (n > 123) {
    n = 123;
    while (n && ((unsigned char)reason[n] & 0xC0) == 0x80) n--;
  }
  data[0] = (unsigned char)(code >> 8);
  data[1] = (unsigned char)code;
  memcpy(data + 2, reason, n);
  ws->close_sent = 1;
  ws->close_by = vex_sleep_until(VEX_WS_CLOSE_LIMIT);
  vex_ws_frame(ws, 8, data, code ? n + 2 : 0);
}
static const char *vex_ws_close_text(const char *who, int64_t code, const char *reason) {
  char number[48];
  if (!code) return vex_concat(2, who, " closed the WebSocket without a code.");
  snprintf(number, sizeof number, "%lld", (long long)code);
  if (!*reason) return vex_concat(4, who, " closed the WebSocket with the code ", number, ".");
  return vex_concat(6, who, " closed the WebSocket with the code ", number, " and the reason \"", reason, "\".");
}
/* This side closes it: a message not received yet is dropped. */
static void vex_ws_shut(vex_WebSocket ws, const char *who, int64_t code, const char *reason) {
  if (ws->why) return;
  vex_ws_finish(ws, VEX_KIND_WebSocketClosedError, vex_ws_close_text(who, code, reason));
  vex_ws_drop_ready(ws);
  if (ws->fd >= 0) vex_ws_send_close(ws, code, reason);
  vex_ws_poke(ws);
}

/* Reading. The other side broke the protocol: it is told so with this code, then what it
   still sends is not looked at. */
static void vex_ws_fail(vex_WebSocket ws, int code, const char *what) {
  vex_ws_finish(ws, VEX_KIND_WebSocketProtocolError, vex_concat(3, "The other side ", what, "."));
  vex_ws_send_close(ws, code, "");
  ws->failing = 1;
}
static int vex_ws_code_ok(int code) { return (code >= 1000 && code <= 1003) || (code >= 1007 && code <= 1014) || (code >= 3000 && code <= 4999); }
/* A frame ended. */
static void vex_ws_framed(vex_WebSocket ws) {
  int fin = ws->head[0] & 0x80, opcode = ws->head[0] & 15;
  ws->head_len = 0;
  ws->in_payload = 0;
  if (opcode == 9) {
    ws->pong = 1;
    ws->pong_len = ws->control_len;
    memcpy(ws->pong_data, ws->control, (size_t)ws->control_len);
  } else if (opcode == 8) {
    int code = 0;
    const char *reason = 0;
    if (ws->control_len == 1) return vex_ws_fail(ws, 1002, "sent a close whose code is cut");
    if (ws->control_len >= 2) {
      code = ws->control[0] << 8 | ws->control[1];
      if (!vex_ws_code_ok(code)) return vex_ws_fail(ws, 1002, "sent a close with a code that is not one");
      reason = vex_http_utf8((const char *)ws->control + 2, (size_t)ws->control_len - 2);
      if (!reason) return vex_ws_fail(ws, 1007, "sent a close whose reason is not a text");
    }
    ws->close_got = 1;
    vex_ws_finish(ws, VEX_KIND_WebSocketClosedError, vex_ws_close_text("The other side", code, reason ? reason : ""));
    vex_ws_send_close(ws, code, "");
    if (reason) vex_release_text(reason);
  } else if (opcode < 8 && fin) {
    int text = ws->message == 1;
    ws->message = 0;
    if (ws->why) {
      /* This side closed it: what still comes is dropped. */
    } else if (text) {
      ws->text = vex_http_utf8(ws->msg ? ws->msg : "", ws->msg_len);
      if (!ws->text)
        return vex_ws_fail(ws, 1007, ws->msg_len && memchr(ws->msg, 0, ws->msg_len) ? "sent a text holding the byte 0, which no String holds" : "sent a text that is not valid UTF-8");
      ws->ready = VEX_WS_TEXT;
    } else {
      ws->bytes = vex_http_bytes(ws->msg ? ws->msg : "", ws->msg_len);
      ws->ready = VEX_WS_BYTES;
    }
    free(ws->msg);
    ws->msg = 0;
    ws->msg_len = ws->msg_cap = 0;
    vex_ws_next_receiver(ws);
  }
}
/* Looks at n bytes that came, until a message is ready: how many were used. */
static size_t vex_ws_feed(vex_WebSocket ws, const char *p, size_t n) {
  size_t used = 0;
  while (used < n && !ws->ready && !ws->close_got && !ws->failing) {
    if (!ws->in_payload) {
      ws->head[ws->head_len++] = (unsigned char)p[used++];
      if (ws->head_len < 2) continue;
      int fin = ws->head[0] & 0x80, opcode = ws->head[0] & 15, masked = ws->head[1] & 0x80, len = ws->head[1] & 127;
      if (ws->head_len == 2) {
        const char *bad = ws->head[0] & 0x70 ? "sent a frame using an extension, and none was agreed on"
          : (opcode > 2 && opcode < 8) || opcode > 10 ? "sent a frame of an unknown kind"
          : !masked && !ws->client ? "sent a frame that is not masked"
          : masked && ws->client ? "sent a masked frame, which only a client does"
          : opcode >= 8 && (!fin || len > 125) ? "sent a ping, a pong or a close that is cut or too long"
          : opcode == 0 && !ws->message ? "sent the rest of a message that did not start"
          : (opcode == 1 || opcode == 2) && ws->message ? "started a message before the end of another" : 0;
        if (bad) {
          vex_ws_fail(ws, 1002, bad);
          break;
        }
      }
      int extra = len == 126 ? 2 : len == 127 ? 8 : 0, need = 2 + extra + (masked ? 4 : 0);
      if (ws->head_len < need) continue;
      uint64_t length = (uint64_t)len;
      if (extra) {
        length = 0;
        for (int i = 0; i < extra; i++) length = length << 8 | ws->head[2 + i];
        if (length >> 63 || length < (extra == 2 ? 126u : 65536u)) {
          vex_ws_fail(ws, 1002, "sent a frame whose length is not written as it must be");
          break;
        }
      }
      if (opcode < 8) {
        /* Seen before anything of it is kept. */
        if (length > (uint64_t)ws->max - ws->msg_len) {
          char what[96];
          snprintf(what, sizeof what, "sent a message larger than %lld byte%s", (long long)ws->max, ws->max == 1 ? "" : "s");
          vex_ws_fail(ws, 1009, what);
          break;
        }
        if (opcode) ws->message = opcode;
      } else ws->control_len = 0;
      ws->in_payload = 1;
      ws->left = length;
      ws->mask_at = 0;
    } else {
      size_t k = n - used < ws->left ? n - used : (size_t)ws->left;
      const unsigned char *mask = ws->head + ws->head_len - 4;
      int masked = ws->head[1] & 0x80;
      char *to;
      if ((ws->head[0] & 15) >= 8) {
        to = (char *)ws->control + ws->control_len;
        ws->control_len += (int)k;
      } else {
        if (ws->msg_len + k > ws->msg_cap) {
          size_t cap = ws->msg_cap ? ws->msg_cap : 256;
          while (cap < ws->msg_len + k) cap *= 2;
          char *m = realloc(ws->msg, cap);
          if (!m) vex_out_of_memory();
          ws->msg = m;
          ws->msg_cap = cap;
        }
        to = ws->msg + ws->msg_len;
        ws->msg_len += k;
      }
      for (size_t i = 0; i < k; i++) to[i] = masked ? (char)((unsigned char)p[used + i] ^ mask[ws->mask_at++ & 3]) : p[used + i];
      used += k;
      ws->left -= k;
    }
    if (ws->in_payload && !ws->left) vex_ws_framed(ws);
  }
  return used;
}
static void vex_ws_keep_rest(vex_WebSocket ws, const char *p, size_t n) {
  char *rest = n ? malloc(n) : 0;
  if (n && !rest) vex_out_of_memory();
  if (n) memcpy(rest, p, n);
  free(ws->rest);
  ws->rest = rest;
  ws->rest_len = n;
}
/* The descriptor is closed by the pump alone, at once when abort says so: what the kernel
   still holds for a side that does not read is dropped. */
static void vex_ws_hang_up(vex_WebSocket ws, int abort) {
  if (abort) {
    struct linger none = { 1, 0 };
    setsockopt(ws->fd, SOL_SOCKET, SO_LINGER, &none, sizeof none);
  }
  close(ws->fd);
  ws->fd = -1;
  while (ws->flush.senders) vex_ws_wake(&ws->flush, ws->flush.senders);
}
/* The handler ended: it says how to close. */
static void vex_ws_handled(vex_Task *t) {
  vex_WebSocket ws = t->of;
  vex_T_WebSocketClose how = ((vex_ws_A *)t->frame)->result;
  vex_free(t->frame);
  vex_task_free(t);
  ws->running = 0;
  vex_ws_shut(ws, "The program", how.f_code, how.f_reason);
  vex_release_text(how.f_reason);
  vex_ws_poke(ws);
}
static void vex_ws_start(vex_WebSocket ws, vex_Frame *handler) {
  ws->started = 1;
  ws->heard = vex_now();
  ws->running = vex_spawn(handler);
}
/* The pump's step, from the connection's own: what it waits for, or VEX_DONE once the
   descriptor is closed and the handler ended. */
static int vex_ws_run(vex_WebSocket ws) {
  char chunk[16384];
  vex_took_too_long();
  ws->parked = 0;
  ws->pump = vex_running;
  if (!ws->started) {
    vex_ws_start(ws, ws->handler.fn(ws->handler.env, ws));
    ws->running->on_end = vex_ws_handled;
    ws->running->of = ws;
  }
  if (ws->going_away) vex_ws_shut(ws, "The server is stopping, so it", 1001, "");
  for (int reads = 0; ws->fd >= 0;) {
    int empty = vex_ws_flush(ws);
    if (empty < 0) {
      vex_ws_hang_up(ws, 1);
      break;
    }
    if (empty && ws->close_got) {
      vex_ws_hang_up(ws, 0);
      break;
    }
    if (empty && ws->failing && !ws->shut) {
      ws->shut = 1;
      shutdown(ws->fd, SHUT_WR);
    }
    int64_t now = vex_now(), silent = vex_ws_after(ws->heard, ws->ping), until;
    int reading = !ws->ready && !ws->close_got;
    if (ws->close_sent) {
      until = ws->close_by;
      if (now >= until) {
        vex_ws_hang_up(ws, 1);
        break;
      }
    } else if (ws->ready) until = -1;
    else {
      until = ws->pinged ? vex_ws_after(silent, ws->ping) : silent;
    }
    if (reading) {
      if (ws->rest_len) {
        size_t used = vex_ws_feed(ws, ws->rest, ws->rest_len);
        if (ws->failing) used = ws->rest_len;
        vex_ws_keep_rest(ws, ws->rest + used, ws->rest_len - used);
        continue;
      }
      ssize_t n = reads++ < 16 ? read(ws->fd, chunk, sizeof chunk) : -1;
      if (n > 0) {
        ws->heard = now;
        ws->pinged = 0;
        if (ws->failing) continue;
        size_t used = vex_ws_feed(ws, chunk, (size_t)n);
        if (!ws->failing && used < (size_t)n) vex_ws_keep_rest(ws, chunk + used, (size_t)n - used);
        continue;
      }
      if (n == 0 || (reads <= 16 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)) {
        vex_ws_lost(ws, "the other side hung up without closing the WebSocket");
        vex_ws_hang_up(ws, 0);
        break;
      }
      if (!ws->close_sent && now >= until) {
        if (ws->pinged) {
          char how[96];
          snprintf(how, sizeof how, "the other side did not answer a ping within %lld millisecond%s", (long long)ws->ping, ws->ping == 1 ? "" : "s");
          vex_ws_lost(ws, how);
          vex_ws_hang_up(ws, 1);
          break;
        }
        ws->pinged = 1;
        vex_ws_frame(ws, 9, 0, 0);
        continue;
      }
    }
    short events = (short)((reading ? POLLIN : 0) | (empty ? 0 : POLLOUT));
    if (events) return vex_wait_fd_until(ws->fd, events, until);
    ws->parked = 1;
    vex_running->fd = -1;
    vex_running->until = -1;
    return VEX_JOIN;
  }
  if (!ws->running) return VEX_DONE;
  ws->parked = 1;
  vex_running->fd = -1;
  vex_running->until = -1;
  return VEX_JOIN;
}

/* socket.receive(within =). */
typedef struct { vex_Frame frame; Result_WebSocketMessage_Error result; vex_WebSocket ws; vex_Task *task; int64_t limit, until; } vex_F_ws_receive;
static int vex_ws_receive_step(vex_Frame *f) {
  vex_F_ws_receive *F = (vex_F_ws_receive *)f;
  vex_WebSocket ws = F->ws;
  int late = vex_took_too_long(), mine = ws->taker == vex_running;
  if (mine) ws->taker = 0;
  if (ws->ready && (mine || !ws->taker)) {
    vex_U_WebSocketMessage m = { ws->ready, 0 };
    if (ws->ready == VEX_WS_TEXT) {
      vex_T_WebSocketText *t = vex_alloc(sizeof *t);
      t->f_text = ws->text;
      m.value = t;
    } else {
      vex_T_WebSocketBytes *b = vex_alloc(sizeof *b);
      b->f_bytes = ws->bytes;
      m.value = b;
    }
    ws->text = 0;
    memset(&ws->bytes, 0, sizeof ws->bytes);
    ws->ready = 0;
    ws->heard = vex_now();
    ws->pinged = 0;
    vex_ws_poke(ws);
    F->result = (Result_WebSocketMessage_Error){ .ok = 1, .value = m };
  } else if (ws->why) F->result = (Result_WebSocketMessage_Error){ .ok = 0, .error = vex_ws_error(ws) };
  else if (late) F->result = (Result_WebSocketMessage_Error){ .ok = 0, .error = vex_timeout_error(1, F->limit) };
  else {
    F->task = vex_running;
    return vex_chan_park(&ws->gate, 1, F->until);
  }
  F->ws = 0;
  vex_ws_release(ws);
  return VEX_DONE;
}
static void vex_ws_receive_cancel(vex_Frame *f) {
  vex_F_ws_receive *F = (vex_F_ws_receive *)f;
  vex_WebSocket ws = F->ws;
  if (ws) {
    if (F->task && F->task->parked == &ws->gate) vex_chan_wake(&ws->gate, F->task);
    if (F->task && ws->taker == F->task) {
      ws->taker = 0;
      vex_ws_next_receiver(ws);
    }
    vex_ws_release(ws);
  } else if (!F->result.ok) vex_release_text(F->result.error.payload);
  else {
    if (F->result.value.type == VEX_WS_TEXT) vex_release_text(((vex_T_WebSocketText *)F->result.value.value)->f_text);
    else vex_http_bytes_release(((vex_T_WebSocketBytes *)F->result.value.value)->f_bytes);
    vex_free(F->result.value.value);
  }
}
__attribute__((unused)) static vex_Frame *vex_WebSocket_receive(vex_WebSocket ws, vex_Duration limit) {
  int64_t within = vex_Duration_total(limit);
  vex_F_ws_receive *F = vex_frame_new(sizeof *F, vex_ws_receive_step, vex_ws_receive_cancel);
  F->ws = vex_http_share(ws);
  F->limit = within;
  F->until = vex_sleep_until(within);
  return &F->frame;
}
/* socket.send(text =, within =) and send_bytes(bytes =, within =): one frame holding the
   message until it goes in out, then where in all that was written its end is. */
typedef struct { vex_Frame frame; Result_Nothing_Error result; vex_WebSocket ws; vex_Task *task; const char *text; vex_Bytes bytes; int64_t mark, limit, until; } vex_F_ws_send;
static void vex_ws_send_drop(vex_F_ws_send *F) {
  if (F->text) vex_release_text(F->text);
  if (F->bytes.items) vex_http_bytes_release(F->bytes);
  F->text = 0;
  memset(&F->bytes, 0, sizeof F->bytes);
}
static int vex_ws_send_step(vex_Frame *f) {
  vex_F_ws_send *F = (vex_F_ws_send *)f;
  vex_WebSocket ws = F->ws;
  int late = vex_took_too_long(), mine = ws->turn == vex_running;
  if (mine) ws->turn = 0;
  if (!F->mark && !ws->why && (mine || (!ws->out_len && !ws->turn && !ws->gate.senders))) {
    if (F->text) vex_ws_frame(ws, 1, F->text, strlen(F->text));
    else vex_ws_frame(ws, 2, F->bytes.items, (size_t)F->bytes.length);
    F->mark = ws->queued;
    vex_ws_send_drop(F);
    if (vex_ws_flush(ws) != 1) vex_ws_poke(ws);
  }
  if (F->mark && ws->written >= F->mark) F->result = (Result_Nothing_Error){ 1, 0, { 0, 0, 0 } };
  else if (F->mark ? ws->fd < 0 || ws->broken : ws->why) F->result = (Result_Nothing_Error){ 0, 0, vex_ws_error(ws) };
  else if (late) {
    char text[160];
    const char *s = F->limit == 1 ? "" : "s";
    snprintf(text, sizeof text, "a message was not sent within %lld millisecond%s", (long long)F->limit, s);
    vex_ws_lost(ws, text);
    vex_ws_poke(ws);
    snprintf(text, sizeof text, "The message was not sent within %lld millisecond%s, so the connection was cut.", (long long)F->limit, s);
    F->result = (Result_Nothing_Error){ 0, 0, { VEX_KIND_TimeoutError, 0, (void *)vex_concat(1, text) } };
  } else {
    F->task = vex_running;
    return vex_chan_park(F->mark ? &ws->flush : &ws->gate, 0, F->until);
  }
  vex_ws_send_drop(F);
  F->ws = 0;
  vex_ws_release(ws);
  return VEX_DONE;
}
/* Cancelled before its turn, the message is not sent; after, it still goes whole. */
static void vex_ws_send_cancel(vex_Frame *f) {
  vex_F_ws_send *F = (vex_F_ws_send *)f;
  vex_WebSocket ws = F->ws;
  vex_ws_send_drop(F);
  if (!ws) {
    if (!F->result.ok) vex_release_text(F->result.error.payload);
    return;
  }
  if (F->task && F->task->parked) vex_chan_wake(F->task->parked, F->task);
  if (F->task && ws->turn == F->task) {
    ws->turn = 0;
    vex_ws_next_sender(ws);
  }
  vex_ws_release(ws);
}
static vex_F_ws_send *vex_ws_sending(vex_WebSocket ws, int64_t within) {
  vex_F_ws_send *F = vex_frame_new(sizeof *F, vex_ws_send_step, vex_ws_send_cancel);
  F->ws = vex_http_share(ws);
  F->limit = within;
  F->until = vex_sleep_until(within);
  return F;
}
__attribute__((unused)) static vex_Frame *vex_WebSocket_send(vex_WebSocket ws, const char *text, vex_Duration within) {
  vex_F_ws_send *F = vex_ws_sending(ws, vex_Duration_total(within));
  F->text = vex_share(text);
  return &F->frame;
}
__attribute__((unused)) static vex_Frame *vex_WebSocket_send_bytes(vex_WebSocket ws, vex_Bytes bytes, vex_Duration within) {
  vex_F_ws_send *F = vex_ws_sending(ws, vex_Duration_total(within));
  vex_retain(bytes.items);
  F->bytes = bytes;
  return &F->frame;
}
/* socket.close(code =, reason =): the first close wins. It waits for nothing: the pump
   does the rest. */
__attribute__((unused)) static int vex_WebSocket_close(vex_WebSocket ws, int64_t code, const char *reason) {
  vex_ws_shut(ws, "The program", code, reason);
  return 0;
}

/* Rooms. WebSocketRoom(capacity =) is a counted block, with the frame of each room.join: a
   join holds the room and its socket until it ends, so the room's list holds nothing. join
   receives for its socket, with no limit, and gives each text to on_message, until it says
   how to close, or the socket closes. A broadcast waits for nobody: it puts a frame at the
   end of each socket's out and writes what the kernel takes, and the pump writes the rest.
   A socket with capacity messages of rooms not written yet reads too slowly: it is cut. */
struct vex_WsRoomCell { int64_t capacity; struct vex_F_ws_join *first, *last; };
typedef struct vex_F_ws_join {
  vex_Frame frame;
  Result_WebSocketClose_Error result;
  vex_WebSocketRoom room;  /* 0 once it ended */
  vex_WebSocket ws;
  vex_AsyncFn_String_to_Maybe_WebSocketClose on_message;
  int in;
  struct vex_F_ws_join *before, *after;
} vex_F_ws_join;
typedef struct { vex_Frame frame; vex_Maybe_WebSocketClose result; } vex_ws_message_A;
static int64_t vex_ws_told = 0;
__attribute__((unused)) static vex_WebSocketRoom vex_ws_room_new(int64_t capacity) {
  struct vex_WsRoomCell *room = vex_alloc(sizeof *room);
  memset(room, 0, sizeof *room);
  room->capacity = capacity;
  return room;
}
__attribute__((unused)) static void vex_ws_room_release(vex_WebSocketRoom room) {
  if (vex_drop(room)) vex_free(room);
}
/* A room's message, just put in out, is not written yet: it ends where all that was queued does. */
static void vex_ws_mark(vex_WebSocket ws, int64_t end) {
  if (ws->marks_length == ws->marks_size) {
    int64_t size = ws->marks_size ? ws->marks_size * 2 : 4;
    int64_t *marks = malloc((size_t)size * sizeof *marks);
    if (!marks) vex_out_of_memory();
    for (int64_t i = 0; i < ws->marks_length; i++) marks[i] = ws->marks[(ws->marks_first + i) % ws->marks_size];
    free(ws->marks);
    ws->marks = marks;
    ws->marks_first = 0;
    ws->marks_size = size;
  }
  ws->marks[(ws->marks_first + ws->marks_length) % ws->marks_size] = end;
  ws->marks_length++;
}
/* A socket in the room twice, or left out, is told apart by the number of its last broadcast. */
__attribute__((unused)) static int vex_WebSocketRoom_broadcast(vex_WebSocketRoom room, const char *text, vex_List_WebSocket except) {
  int64_t told = ++vex_ws_told;
  size_t n = strlen(text);
  for (int64_t i = 0; i < except.length; i++) ((vex_WebSocket *)except.items)[i]->told = told;
  for (vex_F_ws_join *J = room->first; J; J = J->after) {
    vex_WebSocket ws = J->ws;
    if (ws->told == told || ws->why || ws->fd < 0) continue;
    ws->told = told;
    if (ws->marks_length >= room->capacity) vex_ws_flush(ws);
    if (!ws->broken && ws->marks_length >= room->capacity) {
      char how[128];
      snprintf(how, sizeof how, "the other side reads too slowly, and %lld message%s waiting for it", (long long)ws->marks_length, ws->marks_length == 1 ? " was" : "s were");
      vex_ws_lost(ws, how);
    }
    if (ws->broken) {
      vex_ws_poke(ws);
      continue;
    }
    int writing = ws->out_len > 0;
    vex_ws_frame(ws, 1, text, n);
    int64_t end = ws->queued;
    if (!writing && vex_ws_flush(ws) != 1) vex_ws_poke(ws);
    if (!ws->broken && ws->written < end) vex_ws_mark(ws, end);
  }
  return 0;
}
/* The socket is no longer in the room, and the frame holds nothing but its result. */
static void vex_ws_leave(vex_F_ws_join *J) {
  if (J->in) {
    if (J->before) J->before->after = J->after;
    else J->room->first = J->after;
    if (J->after) J->after->before = J->before;
    else J->room->last = J->before;
    J->in = 0;
  }
  vex_WebSocketRoom room = J->room;
  J->room = 0;
  vex_ws_release(J->ws);
  J->ws = 0;
  vex_release_env(J->on_message.env);
  J->on_message.env = 0;
  vex_ws_room_release(room);
}
static int vex_ws_join_step(vex_Frame *f) {
  vex_F_ws_join *J = (vex_F_ws_join *)f;
  switch (J->frame.state) {
  case 0:
    J->before = J->room->last;
    if (J->before) J->before->after = J;
    else J->room->first = J;
    J->room->last = J;
    J->in = 1;
    break;
  /* The next message, or why there is none. */
  case 1: {
    Result_WebSocketMessage_Error got = ((vex_F_ws_receive *)J->frame.callee)->result;
    vex_free(J->frame.callee);
    J->frame.callee = 0;
    if (!got.ok) {
      J->result = (Result_WebSocketClose_Error){ .ok = 0, .error = got.error };
      vex_ws_leave(J);
      return VEX_DONE;
    }
    if (got.value.type != VEX_WS_TEXT) {
      vex_http_bytes_release(((vex_T_WebSocketBytes *)got.value.value)->f_bytes);
      vex_free(got.value.value);
      vex_ws_fail(J->ws, 1003, "sent bytes, and a room takes only texts");
      vex_ws_poke(J->ws);
      J->result = (Result_WebSocketClose_Error){ .ok = 0, .error = vex_ws_error(J->ws) };
      vex_ws_leave(J);
      return VEX_DONE;
    }
    const char *text = ((vex_T_WebSocketText *)got.value.value)->f_text;
    vex_free(got.value.value);
    J->frame.state = 2;
    J->frame.callee = J->on_message.fn(J->on_message.env, text);
    vex_release_text(text);
    return VEX_CALL;
  }
  /* What on_message said: how to close, or to go on. */
  case 2: {
    vex_T_WebSocketClose *how = ((vex_ws_message_A *)J->frame.callee)->result.value;
    vex_free(J->frame.callee);
    J->frame.callee = 0;
    if (how) {
      J->result = (Result_WebSocketClose_Error){ .ok = 1, .value = *how };
      if (vex_drop(how)) vex_free(how);
      else vex_share(J->result.value.f_reason);
      vex_ws_leave(J);
      return VEX_DONE;
    }
    break;
  }
  }
  vex_F_ws_receive *R = vex_frame_new(sizeof *R, vex_ws_receive_step, vex_ws_receive_cancel);
  R->ws = vex_http_share(J->ws);
  R->until = INT64_MAX;
  J->frame.state = 1;
  J->frame.callee = &R->frame;
  return VEX_CALL;
}
static void vex_ws_join_cancel(vex_Frame *f) {
  vex_F_ws_join *J = (vex_F_ws_join *)f;
  if (J->room) vex_ws_leave(J);
  else if (J->result.ok) vex_release_text(J->result.value.f_reason);
  else vex_release_text(J->result.error.payload);
}
__attribute__((unused)) static vex_Frame *vex_WebSocketRoom_join(vex_WebSocketRoom room, vex_WebSocket ws, vex_AsyncFn_String_to_Maybe_WebSocketClose on_message) {
  vex_F_ws_join *J = vex_frame_new(sizeof *J, vex_ws_join_step, vex_ws_join_cancel);
  J->room = vex_http_share(room);
  J->ws = vex_http_share(ws);
  J->on_message = on_message;
  J->on_message.env = vex_share_env(on_message.env);
  return &J->frame;
}

/* The server's side. */
static void vex_ws_open_release(struct vex_WsOpen *o) {
  if (!vex_drop(o)) return;
  if (o->origins.items && vex_drop(o->origins.items)) {
    for (int64_t i = 0; i < o->origins.length; i++) vex_release_text(((const char **)o->origins.items)[i]);
    vex_free(o->origins.items);
  }
  vex_release_env(o->handler.env);
  vex_free(o);
}
/* An answer to a request that cannot become a WebSocket: the connection goes on. */
static void vex_ws_refuse(vex_Conn *c, int code, const char *text) {
  vex_HttpPairs p = { 0 };
  vex_http_pairs_add(&p, vex_http_text("content-type", 12), vex_http_text("text/plain; charset=utf-8", 25));
  if (code == 426) {
    vex_http_pairs_add(&p, vex_http_text("upgrade", 7), vex_http_text("websocket", 9));
    vex_http_pairs_add(&p, vex_http_text("connection", 10), vex_http_text("upgrade", 7));
    vex_http_pairs_add(&p, vex_http_text("sec-websocket-version", 21), vex_http_text("13", 2));
  }
  vex_Map h = vex_http_pairs_map(&p);
  vex_conn_write(c, vex_http_status_of(code), h, text, strlen(text));
  vex_http_map_release(h);
}
static const char *vex_ws_header(vex_Map h, const char *name) {
  for (int64_t i = 0; i < h.length; i++)
    if (strcmp(((const char **)h.keys)[i], name) == 0) return ((const char **)h.values)[i];
  return "";
}
/* The handshake's answer, in c->out: a 101 and its socket, or why not. */
static void vex_ws_upgrade(vex_Conn *c, vex_HttpResponse response) {
  struct vex_WsOpen *o = response->open;
  vex_HttpRequest r = c->asked;
  if (!r || c->minor < 1 || strcmp(vex_http_method_names[r->method], "GET") != 0
      || !vex_http_has_token(vex_ws_header(r->headers, "upgrade"), "websocket") || !vex_http_has_token(vex_ws_header(r->headers, "connection"), "upgrade"))
    return vex_ws_refuse(c, 426, "Only a WebSocket answers here.");
  if (strcmp(vex_ws_header(r->headers, "sec-websocket-version"), "13") != 0) return vex_ws_refuse(c, 426, "Only version 13 of WebSocket is known.");
  const char *key = vex_ws_header(r->headers, "sec-websocket-key"), *origin = vex_ws_header(r->headers, "origin");
  if (!vex_ws_key_ok(key)) return vex_ws_refuse(c, 400, "The sec-websocket-key header must be 16 bytes in base64.");
  /* Only browsers send it, and any site can make them. */
  int allowed = !*origin;
  for (int64_t i = 0; i < o->origins.length && !allowed; i++) allowed = strcmp(((const char **)o->origins.items)[i], origin) == 0;
  if (!allowed) return vex_ws_refuse(c, 403, "This origin is not one of those the WebSocket allows.");
  char accept[29];
  vex_ws_accept(key, accept);
  c->out_len = 0;
  vex_conn_out_text(c, "HTTP/1.1 101 Switching Protocols\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-accept: ");
  vex_conn_out_text(c, accept);
  vex_conn_out_text(c, "\r\n");
  for (int64_t i = 0; i < response->headers.length; i++) {
    vex_conn_out_text(c, ((const char **)response->headers.keys)[i]);
    vex_conn_out_text(c, ": ");
    vex_conn_out_text(c, ((const char **)response->headers.values)[i]);
    vex_conn_out_text(c, "\r\n");
  }
  vex_conn_out_text(c, "\r\n");
  c->closing = 0;
  c->ws = vex_ws_new(o->max, o->ping, o->handler);
}
/* The answer was written: the descriptor, and what was read after the request, are the socket's. */
static void vex_ws_take(vex_Conn *c) {
  c->ws->fd = c->fd;
  c->fd = -1;
  if (c->len > c->used) vex_ws_keep_rest(c->ws, c->in + c->used, c->len - c->used);
  free(c->in);
  free(c->out);
  c->in = c->out = 0;
  c->len = c->cap = c->used = c->out_len = c->out_cap = 0;
}
/* The server stops: 1001, and its handler has until stop_timeout to end. */
static void vex_ws_stopping(vex_WebSocket ws) {
  ws->going_away = 1;
  if (ws->started) vex_ws_shut(ws, "The server is stopping, so it", 1001, "");
}
/* The connection ends, or is cancelled, its handler with it: the socket's other users see
   it lost. */
static void vex_ws_end(vex_WebSocket ws) {
  ws->running = 0;
  ws->pump = 0;
  ws->parked = 0;
  if (ws->fd >= 0) {
    vex_ws_lost(ws, "the server stopped");
    vex_ws_hang_up(ws, 0);
  }
  vex_ws_release(ws);
}
static vex_HttpResponse vex_http_response_websocket(vex_List_String origins, vex_FileSize max, vex_Duration ping, vex_AsyncFn_WebSocket_to_WebSocketClose handler) {
  vex_ws_hooks.release = vex_ws_open_release;
  vex_ws_hooks.upgrade = vex_ws_upgrade;
  vex_ws_hooks.take = vex_ws_take;
  vex_ws_hooks.run = vex_ws_run;
  vex_ws_hooks.stopping = vex_ws_stopping;
  vex_ws_hooks.end = vex_ws_end;
  vex_HttpResponse r = vex_http_response_new(vex_http_status_of(426), 0, vex_http_bytes("", 0));
  struct vex_WsOpen *o = vex_alloc(sizeof *o);
  o->origins = origins;
  o->max = vex_FileSize_total(max);
  o->ping = vex_Duration_total(ping);
  o->handler = handler;
  r->open = o;
  return r;
}

/* The client's side: request.open(within =, handler =). It connects, asks for a WebSocket,
   then is itself the socket's pump, inside the task awaiting it, with the handler in a task
   it owns. The handler ends with a value of any type: it goes in a block (result), taken
   from the handler's frame at an offset, like a value received from a channel. */
typedef struct {
  vex_Frame frame;
  void *result;
  VexError error;
  void (*drop)(void *);
  const char *url;
  int64_t max, ping, limit, until;
  vex_Frame *(*handler)(void *, vex_WebSocket);
  void *env;
  size_t at, size;     /* where the handler's frame holds its value */
  int fd;
  char accept[29];
  char *out, *in;
  size_t out_len, out_at, len, cap;
  vex_WebSocket ws;
} vex_F_ws_open;
/* Gives back all but the result. */
static void vex_ws_open_drop(vex_F_ws_open *F) {
  if (F->ws) vex_ws_end(F->ws);
  F->ws = 0;
  if (F->fd >= 0) close(F->fd);
  F->fd = -1;
  if (F->url) vex_release_text(F->url);
  F->url = 0;
  vex_release_env(F->env);
  F->env = 0;
  free(F->out);
  free(F->in);
  F->out = F->in = 0;
}
static int vex_ws_open_failed(vex_F_ws_open *F, VexError e) {
  F->error = e;
  vex_ws_open_drop(F);
  return VEX_DONE;
}
static int vex_ws_open_late(vex_F_ws_open *F) {
  char text[96];
  snprintf(text, sizeof text, "The WebSocket was not open within %lld millisecond%s.", (long long)F->limit, F->limit == 1 ? "" : "s");
  return vex_ws_open_failed(F, (VexError){ VEX_KIND_TimeoutError, 0, (void *)vex_concat(1, text) });
}
/* The handler ended: its value, then a normal close, unless the socket is closed already. */
static void vex_ws_open_handled(vex_Task *t) {
  vex_F_ws_open *F = t->of;
  F->result = vex_alloc(F->size);
  memcpy(F->result, (char *)t->frame + F->at, F->size);
  vex_free(t->frame);
  vex_task_free(t);
  F->ws->running = 0;
  vex_ws_shut(F->ws, "The program", 1000, "");
  vex_ws_poke(F->ws);
}
/* The server's answer, up to its empty line at head: 1 when it opens the socket asked for. */
static int vex_ws_open_answer(vex_F_ws_open *F, size_t head) {
  const char *p = F->in, *eol = p;
  while (!(eol[0] == '\r' && eol[1] == '\n')) eol++;
  if (eol - p < 12 || strncmp(p, "HTTP/1.", 7) != 0 || p[8] != ' ' || p[9] < '1' || p[9] > '5' || p[10] < '0' || p[10] > '9' || p[11] < '0' || p[11] > '9' ||
      (eol - p > 12 && p[12] != ' '))
    return vex_ws_open_failed(F, vex_http_error(VEX_KIND_InvalidResponseError)), 0;
  if (strncmp(p + 9, "101", 3) != 0) {
    char text[80];
    snprintf(text, sizeof text, "The server did not open a WebSocket: it answered with the status %.3s.", p + 9);
    return vex_ws_open_failed(F, (VexError){ VEX_KIND_WebSocketRefusedError, 0, (void *)vex_concat(1, text) }), 0;
  }
  vex_HttpPairs h = { 0 };
  int ok = !vex_http_header_lines(eol + 2, p + head - 2, &h);
  if (ok) {
    const char *upgrade = vex_http_header_of(&h, "upgrade"), *connection = vex_http_header_of(&h, "connection"), *accept = vex_http_header_of(&h, "sec-websocket-accept");
    /* Nothing was asked for that an extension or a subprotocol could answer. */
    ok = upgrade && strcasecmp(upgrade, "websocket") == 0 && connection && vex_http_has_token(connection, "upgrade") && accept && strcmp(accept, F->accept) == 0
      && !vex_http_header_of(&h, "sec-websocket-extensions") && !vex_http_header_of(&h, "sec-websocket-protocol");
  }
  vex_http_pairs_drop(&h);
  if (!ok) vex_ws_open_failed(F, (VexError){ VEX_KIND_WebSocketRefusedError, 0, (void *)vex_concat(1, "The server did not open a WebSocket: its answer does not fit what was asked.") });
  return ok;
}
static int vex_ws_open_step(vex_Frame *f) {
  vex_F_ws_open *F = (vex_F_ws_open *)f;
  switch (F->frame.state) {
  case 0: {
    const char *host, *authority, *target;
    int port, kind = 0, ok = 0;
    if (strncasecmp(F->url, "ws://", 5) == 0) {
      const char *url = vex_concat(2, "http://", F->url + 5);
      ok = vex_http_url(url, &host, &authority, &port, &target);
      vex_release_text(url);
    }
    if (!ok) return vex_ws_open_failed(F, vex_http_error(VEX_KIND_InvalidWebSocketUrlError));
    unsigned char random[16];
    char key[29];
    vex_random_fill(random, 16);
    vex_ws_base64(random, 16, key);
    vex_ws_accept(key, F->accept);
    F->fd = vex_http_dial(host, port, &kind);
    if (!kind) {
      const char *out = vex_concat(7, "GET ", target, " HTTP/1.1\r\nhost: ", authority, "\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-version: 13\r\nsec-websocket-key: ", key, "\r\n\r\n");
      F->out_len = strlen(out);
      F->out = malloc(F->out_len);
      if (!F->out) vex_out_of_memory();
      memcpy(F->out, out, F->out_len);
      vex_release_text(out);
    }
    vex_release_text(host);
    vex_release_text(authority);
    vex_release_text(target);
    if (kind) return vex_ws_open_failed(F, vex_http_error(kind));
    F->frame.state = 1;
    return vex_wait_fd_until(F->fd, POLLOUT, F->until);
  }
  case 1:
    if (vex_took_too_long()) return vex_ws_open_late(F);
    if (vex_http_dial_failed(F->fd)) return vex_ws_open_failed(F, vex_http_error(VEX_KIND_ConnectionRefusedError));
    F->frame.state = 2;
  /* fallthrough */
  case 2:
    if (vex_took_too_long()) return vex_ws_open_late(F);
    while (F->out_at < F->out_len) {
#ifdef MSG_NOSIGNAL
      ssize_t n = send(F->fd, F->out + F->out_at, F->out_len - F->out_at, MSG_NOSIGNAL);
#else
      ssize_t n = send(F->fd, F->out + F->out_at, F->out_len - F->out_at, 0);
#endif
      if (n > 0) F->out_at += (size_t)n;
      else if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) return vex_wait_fd_until(F->fd, POLLOUT, F->until);
      else break;
    }
    F->frame.state = 3;
  /* fallthrough */
  case 3: {
    int late = vex_took_too_long();
    size_t head = 0;
    while (!head) {
      if (F->len == F->cap) {
        /* As much as a server reads of a request's headers. */
        if (F->cap >= 16384) return vex_ws_open_failed(F, vex_http_error(VEX_KIND_InvalidResponseError));
        F->cap = F->cap ? F->cap * 2 : 1024;
        F->in = realloc(F->in, F->cap);
        if (!F->in) vex_out_of_memory();
      }
      ssize_t n = read(F->fd, F->in + F->len, F->cap - F->len);
      if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) {
        if (late) return vex_ws_open_late(F);
        return vex_wait_fd_until(F->fd, POLLIN, F->until);
      }
      if (n <= 0) return vex_ws_open_failed(F, vex_http_error(F->len ? VEX_KIND_InvalidResponseError : VEX_KIND_ConnectionResetError));
      size_t from = F->len < 3 ? 3 : F->len;
      F->len += (size_t)n;
      for (size_t i = from; i < F->len && !head; i++)
        if (F->in[i] == '\n' && F->in[i - 1] == '\r' && F->in[i - 2] == '\n' && F->in[i - 3] == '\r') head = i + 1;
    }
    if (!vex_ws_open_answer(F, head)) return VEX_DONE;
    vex_AsyncFn_WebSocket_to_WebSocketClose none;
    memset(&none, 0, sizeof none);
    F->ws = vex_ws_new(F->max, F->ping, none);
    F->ws->client = 1;
    F->ws->fd = F->fd;
    F->fd = -1;
    vex_ws_keep_rest(F->ws, F->in + head, F->len - head);
    free(F->out);
    free(F->in);
    F->out = F->in = 0;
    vex_ws_start(F->ws, F->handler(F->env, F->ws));
    F->ws->running->on_end = vex_ws_open_handled;
    F->ws->running->of = F;
    F->frame.state = 4;
  }
  /* fallthrough */
  case 4: {
    int step = vex_ws_run(F->ws);
    if (step == VEX_DONE) vex_ws_open_drop(F);
    return step;
  }
  }
  return VEX_DONE;
}
static void vex_ws_open_cancel(vex_Frame *f) {
  vex_F_ws_open *F = (vex_F_ws_open *)f;
  vex_ws_open_drop(F);
  if (F->result) F->drop(F->result);
  if (F->error.payload && vex_drop(F->error.payload)) vex_free(F->error.payload);
}
/* Borrows the URL and the handler. The limit covers connecting and the handshake. */
__attribute__((unused)) static vex_Frame *vex_ws_open(const char *url, int64_t max, int64_t ping, int64_t within, vex_Frame *(*handler)(void *, vex_WebSocket), void *env, size_t at, size_t size, void (*drop)(void *)) {
  vex_F_ws_open *F = vex_frame_new(sizeof *F, vex_ws_open_step, vex_ws_open_cancel);
  F->url = vex_share(url);
  F->max = max;
  F->ping = ping;
  F->limit = within;
  F->until = vex_sleep_until(within);
  F->handler = handler;
  F->env = vex_share_env(env);
  F->at = at;
  F->size = size;
  F->drop = drop;
  F->fd = -1;
  return &F->frame;
}
/* The awaiting frame takes the handler's value, or 0 and why no socket was open. */
__attribute__((unused)) static void *vex_ws_opened(vex_Frame *f, VexError *error) {
  vex_F_ws_open *F = (vex_F_ws_open *)f;
  void *b = F->result;
  *error = F->error;
  vex_free(F);
  return b;
}
|}

(* A text written in the code, as a C expression: a never-freed VEX_TEXT. *)
let c_string (s : string) : string = "VEX_TEXT(" ^ c_literal s ^ ")"

(* A generic type's name with its arguments, for C: Page<Book> is Page_GBook_E. *)
let rec instance n args = if args = [] then n else n ^ "_G" ^ String.concat "_" (List.map mangle args) ^ "_E"

and mangle = function
  | T_integer -> "Integer"
  | T_float -> "Float"
  | T_decimal -> "Decimal"
  | T_symbol -> "Symbol"
  | T_bytes -> "Bytes"
  | T_path -> "Path"
  | T_file -> "File"
  | T_directory -> "Directory"
  | T_file_size -> "FileSize"
  | T_duration -> "Duration"
  | T_line_reader -> "LineReader"
  | T_line -> "Line"
  | T_file_writer -> "FileWriter"
  | T_input_reader -> "InputReader"
  | T_input_line -> "InputLine"
  | T_http_server -> "HttpServer"
  | T_http_request -> "HttpRequest"
  | T_http_response -> "HttpResponse"
  | T_stop -> "Stop"
  | T_web_socket -> "WebSocket"
  | T_web_socket_room -> "WebSocketRoom"
  | T_string -> "String"
  | T_boolean -> "Boolean"
  | T_nothing -> "Nothing"
  | T_exit_code -> "ExitCode"
  | T_user (n, args) -> instance n args
  | T_param p -> failwith ("type parameter left in generated code: " ^ p)
  | T_error _ | T_union _ -> "Error"
  | T_result (v, e) -> sprintf "Result_%s_%s" (mangle v) (mangle e)
  | T_async t -> mangle t
  | T_task t -> "Task_" ^ mangle t
  | T_channel t -> "Channel_" ^ mangle t
  | T_sender t -> "Sender_" ^ mangle t
  | T_list t -> "List_" ^ mangle t
  | T_test -> "Test"
  | T_enum n -> n
  | T_maybe t -> "Maybe_" ^ mangle t
  | T_contract n | T_oneof n -> n
  | T_func (a, params, ret) -> sprintf "%sFn_%s_to_%s" (if a then "Async" else "") (String.concat "_" (List.map (fun (_, t) -> mangle t) params)) (mangle ret)
  | T_map (k, v) -> sprintf "Map_%s_%s" (mangle k) (mangle v)
  | T_entry (k, v) -> sprintf "Entry_%s_%s" (mangle k) (mangle v)
  | T_set t -> "Set_" ^ mangle t

let rec c_type = function
  | T_integer -> "int64_t"
  | T_float -> "double"
  | T_decimal -> "vex_Decimal"
  | T_bytes -> "vex_Bytes"
  | T_user (n, args) -> "vex_T_" ^ instance n args
  | T_param p -> failwith ("type parameter left in generated code: " ^ p)
  | T_string | T_symbol | T_path | T_file | T_directory -> "const char *"
  | T_file_size -> "vex_FileSize"
  | T_duration -> "vex_Duration"
  | T_line_reader -> "vex_LineReader"
  | T_line -> "vex_Line"
  | T_file_writer -> "vex_FileWriter"
  | T_input_reader -> "vex_InputReader"
  | T_input_line -> "vex_InputLine"
  | T_http_server -> "vex_HttpServer"
  | T_http_request -> "vex_HttpRequest"
  | T_http_response -> "vex_HttpResponse"
  | T_stop -> "vex_Stop"
  | T_web_socket -> "vex_WebSocket"
  | T_web_socket_room -> "vex_WebSocketRoom"
  | T_boolean | T_nothing | T_exit_code -> "int"
  | T_error _ | T_union _ -> "VexError"
  | T_result _ as t -> mangle t
  | T_async t -> c_type t
  | T_task _ -> "vex_Task *"
  | T_channel _ -> "vex_ChanEnd *"
  | T_sender _ -> "vex_Chan *"
  | T_list _ as t -> "vex_" ^ mangle t
  | T_test -> "vex_Test"
  | T_enum n -> "vex_E_" ^ n
  | T_maybe _ as t -> "vex_" ^ mangle t
  | T_contract n -> "vex_C_" ^ n
  | T_oneof n -> "vex_U_" ^ n
  | T_func _ as t -> "vex_" ^ mangle t
  (* Every map has the same C layout: its keys and values are untyped, like a list's items. *)
  | T_map _ -> "vex_Map"
  (* A set is a map whose values take no room. *)
  | T_set _ -> "vex_Map"
  | T_entry _ as t -> "vex_" ^ mangle t

(* The C functions that hash and compare a Map's keys of type t. *)
let map_key_fns t =
  let n =
    match t with
    | T_integer -> "Integer"
    | T_boolean -> "Boolean"
    | T_string | T_symbol -> "String"
    | T_decimal -> "Decimal"
    | T_enum _ -> "tag"
    | _ -> assert false
  in
  (sprintf "vex_hash_%s" n, sprintf "vex_key_equals_%s" n)

(* C function from errno to the kind of the matching output error. Each errno is
   guarded, since not every system defines all of them. *)
let output_error_kind () =
  let cases =
    List.concat_map
      (fun (name, codes) ->
        List.map
          (fun c -> sprintf "#ifdef %s\n  if (code == %s) return VEX_KIND_%s;\n#endif\n" c c name)
          codes)
      output_errors
  in
  sprintf "\nstatic int vex_output_error_kind(int code) {\n%s  return VEX_KIND_UnknownOutputError;\n}\n"
    (String.concat "" cases)

(* The C runtime for symbols, added only to programs that cut texts: the table, then the
   same steps as symbol_end. String.length and split live here, since they count symbols. *)
let symbol_runtime () =
  let table = Lazy.force grapheme_ranges in
  let rows = Buffer.create (Array.length table * 24) in
  Array.iteri
    (fun i (a, b, v) -> bprintf rows "{0x%x,0x%x,%d},%s" a b v (if i mod 6 = 5 then "\n  " else " "))
    table;
  sprintf
    {|
/* Symbols: one character as people see it, by Unicode's extended grapheme clusters.
   Each range of code points: first, last, then its Grapheme_Cluster_Break (low 4 bits),
   Extended_Pictographic (16) and Indic_Conjunct_Break (32 Linker, 64 Consonant, 96 Extend). */
static const uint32_t vex_grapheme_ranges[%d][3] = {
  %s
};
static int vex_grapheme_value(uint32_t c) {
  int lo = 0, hi = %d;
  while (lo <= hi) {
    int mid = (lo + hi) / 2;
    if (c < vex_grapheme_ranges[mid][0]) hi = mid - 1;
    else if (c > vex_grapheme_ranges[mid][1]) lo = mid + 1;
    else return (int)vex_grapheme_ranges[mid][2];
  }
  return 0;
}
/* The code point at s[*i], moving *i past it. A byte that does not start a valid UTF-8
   sequence counts as one code point. */
static uint32_t vex_utf8_decode(const char *text, size_t *i) {
  const unsigned char *s = (const unsigned char *)text + *i;
  uint32_t b = s[0];
#define VEX_CONT(k) ((s[k] & 0xC0) == 0x80)
  if (b < 0x80) { *i += 1; return b; }
  if ((b & 0xE0) == 0xC0 && VEX_CONT(1)) { *i += 2; return ((b & 0x1F) << 6) | (s[1] & 0x3F); }
  if ((b & 0xF0) == 0xE0 && VEX_CONT(1) && VEX_CONT(2)) {
    *i += 3;
    return ((b & 0x0F) << 12) | ((uint32_t)(s[1] & 0x3F) << 6) | (s[2] & 0x3F);
  }
  if ((b & 0xF8) == 0xF0 && VEX_CONT(1) && VEX_CONT(2) && VEX_CONT(3)) {
    *i += 4;
    return ((b & 0x07) << 18) | ((uint32_t)(s[1] & 0x3F) << 12) | ((uint32_t)(s[2] & 0x3F) << 6) | (s[3] & 0x3F);
  }
#undef VEX_CONT
  *i += 1;
  return 0xFFFD;
}
enum { VEX_GB_CR = 1, VEX_GB_LF, VEX_GB_CONTROL, VEX_GB_EXTEND, VEX_GB_ZWJ, VEX_GB_RI, VEX_GB_PREPEND,
       VEX_GB_SPACING, VEX_GB_L, VEX_GB_V, VEX_GB_T, VEX_GB_LV, VEX_GB_LVT };
/* Regional indicators so far, and the sequences rules GB11 and GB9c look for. */
typedef struct { int ri, pictographic, after_zwj, consonant, linker; } vex_symbol_state;
static void vex_symbol_update(vex_symbol_state *st, int v) {
  int gb = v & 15, incb = v & 96;
  st->ri = gb == VEX_GB_RI ? st->ri + 1 : 0;
  if (v & 16) { st->pictographic = 1; st->after_zwj = 0; }
  else if (st->pictographic && gb == VEX_GB_EXTEND) {}
  else if (st->pictographic && gb == VEX_GB_ZWJ) { st->pictographic = 0; st->after_zwj = 1; }
  else { st->pictographic = 0; st->after_zwj = 0; }
  if (incb == 64) { st->consonant = 1; st->linker = 0; }
  else if (st->consonant && incb == 32) st->linker = 1;
  else if (st->consonant && incb == 96) {}
  else { st->consonant = 0; st->linker = 0; }
}
static int vex_symbol_breaks(const vex_symbol_state *st, int p, int v) {
  int a = p & 15, b = v & 15;
  if (a == VEX_GB_CR && b == VEX_GB_LF) return 0;
  if (a == VEX_GB_CONTROL || a == VEX_GB_CR || a == VEX_GB_LF) return 1;
  if (b == VEX_GB_CONTROL || b == VEX_GB_CR || b == VEX_GB_LF) return 1;
  if (a == VEX_GB_L && (b == VEX_GB_L || b == VEX_GB_V || b == VEX_GB_LV || b == VEX_GB_LVT)) return 0;
  if ((a == VEX_GB_LV || a == VEX_GB_V) && (b == VEX_GB_V || b == VEX_GB_T)) return 0;
  if ((a == VEX_GB_LVT || a == VEX_GB_T) && b == VEX_GB_T) return 0;
  if (b == VEX_GB_EXTEND || b == VEX_GB_ZWJ || b == VEX_GB_SPACING || a == VEX_GB_PREPEND) return 0;
  if ((v & 96) == 64 && st->consonant && st->linker) return 0;
  if (a == VEX_GB_ZWJ && st->after_zwj && (v & 16)) return 0;
  if (a == VEX_GB_RI && b == VEX_GB_RI && st->ri %% 2 == 1) return 0;
  return 1;
}
/* Where the symbol starting at s[i] ends: what came before never changes it. */
static size_t vex_symbol_end(const char *s, size_t i) {
  vex_symbol_state st = { 0, 0, 0, 0, 0 };
  int prev = vex_grapheme_value(vex_utf8_decode(s, &i));
  vex_symbol_update(&st, prev);
  while (s[i]) {
    size_t j = i;
    int v = vex_grapheme_value(vex_utf8_decode(s, &j));
    if (vex_symbol_breaks(&st, prev, v)) break;
    vex_symbol_update(&st, v);
    prev = v;
    i = j;
  }
  return i;
}
/* Symbols, not bytes: "été🇫🇷" has a length of 4. */
static int64_t vex_String_length(const char *a) {
  int64_t n = 0;
  for (size_t i = 0; a[i]; i = vex_symbol_end(a, i)) n++;
  return n;
}
static vex_List_String vex_String_split(const char *a, const char *separator) {
  size_t ls = strlen(separator), count = 1;
  if (ls == 0) count = (size_t)vex_String_length(a);
  else for (const char *p = strstr(a, separator); p; p = strstr(p + ls, separator)) count++;
  const char **items = vex_alloc(count * sizeof *items);
  size_t i = 0;
  if (ls == 0) {
    for (size_t p = 0; a[p];) {
      size_t q = vex_symbol_end(a, p);
      items[i++] = vex_string_part(a + p, q - p);
      p = q;
    }
  } else {
    const char *start = a;
    for (const char *p = strstr(a, separator); p; p = strstr(start, separator)) {
      items[i++] = vex_string_part(start, p - start);
      start = p + ls;
    }
    items[i++] = vex_string_part(start, strlen(start));
  }
  return (vex_List_String){ (int64_t)count, items };
}
static vex_List_Symbol vex_String_to_symbols(const char *a) {
  vex_List_String parts = vex_String_split(a, "");
  return (vex_List_Symbol){ parts.length, parts.items };
}
static vex_List_Integer vex_Symbol_codes(const char *a) {
  size_t count = 0;
  for (size_t i = 0; a[i]; count++) vex_utf8_decode(a, &i);
  int64_t *items = vex_alloc(count * sizeof *items);
  size_t k = 0;
  for (size_t i = 0; a[i];) items[k++] = vex_utf8_decode(a, &i);
  return (vex_List_Integer){ (int64_t)count, items };
}
/* The symbol made of these code points: each is a character, never 0, and together they
   make exactly one symbol. */
static Result_Symbol_Error vex_Symbol_from_codes(vex_List_Integer codes) {
  Result_Symbol_Error failed = { 0, 0, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  int64_t *c = codes.items;
  if (codes.length == 0) return failed;
  char *s = vex_alloc((size_t)codes.length * 4 + 1), *p = s;
  for (int64_t k = 0; k < codes.length; k++) {
    int64_t x = c[k];
    if (x <= 0 || x > 0x10FFFF || (x >= 0xD800 && x <= 0xDFFF)) { vex_free(s); return failed; }
    if (x < 0x80) *p++ = (char)x;
    else if (x < 0x800) { *p++ = (char)(0xC0 | (x >> 6)); *p++ = (char)(0x80 | (x & 0x3F)); }
    else if (x < 0x10000) {
      *p++ = (char)(0xE0 | (x >> 12)); *p++ = (char)(0x80 | ((x >> 6) & 0x3F)); *p++ = (char)(0x80 | (x & 0x3F));
    } else {
      *p++ = (char)(0xF0 | (x >> 18)); *p++ = (char)(0x80 | ((x >> 12) & 0x3F));
      *p++ = (char)(0x80 | ((x >> 6) & 0x3F)); *p++ = (char)(0x80 | (x & 0x3F));
    }
  }
  *p = '\0';
  if (vex_symbol_end(s, 0) != (size_t)(p - s)) { vex_free(s); return failed; }
  return (Result_Symbol_Error){ 1, s, { 0, 0, 0 } };
}
|}
    (Array.length table) (Buffer.contents rows) (Array.length table - 1)

let c_float f =
  let s = sprintf "%.17g" f in
  if String.exists (fun c -> c = '.' || c = 'e') s then s else s ^ ".0"

(* ---------- Naming every try and await, before writing C ----------

   A try can leave a function in the middle of a statement, like an argument in
   Book(title = title, price = try text.to_float()). To free what is alive when it leaves,
   vexc must know exactly what that is. So before writing C, each body is rewritten until
   every try is the whole value of its own statement: `variable 3 = try ...`,
   `return try ...`, `yield try ...` or `try ...` alone. When it leaves, the only values
   alive are then variables.

   An await is rewritten the same way, since an async function can pause there: it is the
   whole value of its statement (`variable 3 = await ...`, `return await ...`,
   `try await ...`, `await ...` alone, `return again await ...`), and the arguments of the
   call it awaits never wait. Each such statement is then one point where the function
   resumes, and only variables are alive across it, never half of a statement.

   A value that runs code and comes before the try in the same statement, like an earlier
   argument calling a function, gets a name too, so it still runs first. A match whose arms
   hold a try gets a name as a whole; its arms are rewritten the same way, each on its own.
   Anonymous functions are their own functions: their bodies are rewritten apart.

   The new variables are named with numbers, which no Vex name can be. *)

let lowered_count = ref 0

(* Whether e holds a try or an await outside any anonymous function. *)
let rec has_try e =
  match e.desc with
  | Try _ | Await _ -> true
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Text _ | Var _ | Empty_set _ | Lambda _ -> false
  | Call (_, args) | Construct (_, args) | Static (_, _, args) | Static_of (_, _, Some args) ->
      List.exists (fun a -> has_try a.value) args
  | Static_of (_, _, None) | Variant (_, _, None) -> false
  | Method (r, _, args) | Method_of (r, _, _, args) -> has_try r || List.exists (fun a -> has_try a.value) args
  | Field (x, _) | Again x | Spawn x | Box (x, _) | Widen (x, _) | Variant (_, _, Some x) -> has_try x
  | List_lit xs -> List.exists has_try xs
  | Match (s, arms) -> has_try s || List.exists arm_has_try arms

and arm_has_try (a : arm) = match a.body with Value b -> has_try b | Block (ss, _) -> List.exists stmt_has_try ss

and stmt_has_try = function Variable (_, _, _, _, e) | Return (_, e) | Yield (_, e) | Expr_stmt e -> has_try e

(* Whether e holds an await outside any anonymous function. *)
let rec has_await e =
  match e.desc with
  | Await _ -> true
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Text _ | Var _ | Empty_set _ | Lambda _ -> false
  | Call (_, args) | Construct (_, args) | Static (_, _, args) | Static_of (_, _, Some args) ->
      List.exists (fun a -> has_await a.value) args
  | Static_of (_, _, None) | Variant (_, _, None) -> false
  | Method (r, _, args) | Method_of (r, _, _, args) -> has_await r || List.exists (fun a -> has_await a.value) args
  | Field (x, _) | Try x | Again x | Spawn x | Box (x, _) | Widen (x, _) | Variant (_, _, Some x) -> has_await x
  | List_lit xs -> List.exists has_await xs
  | Match (s, arms) ->
      has_await s
      || List.exists
           (fun (a : arm) ->
             match a.body with
             | Value b -> has_await b
             | Block (ss, _) -> List.exists (function Variable (_, _, _, _, e) | Return (_, e) | Yield (_, e) | Expr_stmt e -> has_await e) ss)
           arms

(* Whether evaluating e may run code: a call of any kind, or a match. *)
let rec runs_code e =
  match e.desc with
  | Call _ | Construct _ | Static _ | Static_of _ | Method _ | Method_of _ | Await _ | Spawn _ | Again _ | Try _ | Match _ -> true
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Text _ | Var _ | Empty_set _ | Lambda _ -> false
  | Variant (_, _, None) -> false
  | Field (x, _) | Box (x, _) | Widen (x, _) | Variant (_, _, Some x) -> runs_code x
  | List_lit xs -> List.exists runs_code xs

(* A variable holding e, and the statement that declares it. *)
let name_value e =
  incr lowered_count;
  let n = string_of_int !lowered_count in
  let te = { tname = "_"; targs = []; tpos = e.pos; tfunc = None } in
  ([ Variable (e.pos, n, e.pos, te, e) ], { desc = Var n; pos = e.pos; range = e.range; ty = e.ty })

let rec lower_stmts ss = List.concat_map lower_stmt ss

and lower_stmt = function
  | Variable (p, n, np, t, e) ->
      let pre, e = lower_top e in
      pre @ [ Variable (p, n, np, t, e) ]
  | Return (p, e) ->
      let pre, e = lower_top e in
      pre @ [ Return (p, e) ]
  | Yield (p, e) ->
      let pre, e = lower_top e in
      pre @ [ Yield (p, e) ]
  | Expr_stmt e ->
      let pre, e = lower_top e in
      pre @ [ Expr_stmt e ]

(* The whole value of a statement, where a try or an await may stay. *)
and lower_top e =
  match e.desc with
  | Try inner ->
      let pre, inner = lower_await inner in
      (* try match { ... try ... }: the match is named first. try await stays. *)
      let pre, inner =
        if (match inner.desc with Await _ -> false | _ -> has_try inner) then
          let pre2, v = name_value inner in
          (pre @ pre2, v)
        else (pre, inner)
      in
      (pre, { e with desc = Try inner })
  | Await _ -> lower_await e
  | Again inner ->
      let pre, inner = lower_await inner in
      (pre, { e with desc = Again inner })
  | _ -> lower e

(* An await kept at the top of its statement: the call's operands are named when they wait. *)
and lower_await e =
  match e.desc with
  | Await x ->
      let pre, x = lower x in
      (pre, { e with desc = Await x })
  | _ -> lower e

(* A value inside a statement: the statements to run first, and what is left of it, which
   holds no try outside the arms of a match. *)
and lower e =
  if not (has_try e) then begin
    lower_lambdas e;
    ([], e)
  end
  else
    let args_with args values = List.map2 (fun a v -> { a with value = v }) args values in
    let values args = List.map (fun a -> a.value) args in
    match e.desc with
    | Try _ ->
        let pre, e = lower_top e in
        let pre2, v = name_value e in
        (pre @ pre2, v)
    | Call (f, args) ->
        let pre, vs = lower_operands (values args) in
        (pre, { e with desc = Call (f, args_with args vs) })
    | Construct (f, args) ->
        let pre, vs = lower_operands (values args) in
        (pre, { e with desc = Construct (f, args_with args vs) })
    | Static (m, f, args) ->
        let pre, vs = lower_operands (values args) in
        (pre, { e with desc = Static (m, f, args_with args vs) })
    | Static_of (t, f, Some args) ->
        let pre, vs = lower_operands (values args) in
        (pre, { e with desc = Static_of (t, f, Some (args_with args vs)) })
    | Method (r, f, args) -> (
        let pre, vs = lower_operands (r :: values args) in
        match vs with r :: vs -> (pre, { e with desc = Method (r, f, args_with args vs) }) | [] -> assert false)
    | Await x ->
        let pre, x = lower x in
        (pre, { e with desc = Await x })
    | Again x ->
        let pre, x = lower x in
        (pre, { e with desc = Again x })
    | Spawn x ->
        (* The call's operands run before the task starts; the call itself is not awaited. *)
        let pre, x = lower x in
        (pre, { e with desc = Spawn x })
    | Field (x, f) -> (
        match lower_operands [ x ] with pre, [ x ] -> (pre, { e with desc = Field (x, f) }) | _ -> assert false)
    | Box (x, n) -> (
        match lower_operands [ x ] with pre, [ x ] -> (pre, { e with desc = Box (x, n) }) | _ -> assert false)
    | Widen (x, n) -> (
        match lower_operands [ x ] with pre, [ x ] -> (pre, { e with desc = Widen (x, n) }) | _ -> assert false)
    | Variant (t, v, Some x) -> (
        match lower_operands [ x ] with pre, [ x ] -> (pre, { e with desc = Variant (t, v, Some x) }) | _ -> assert false)
    | List_lit xs ->
        let pre, xs = lower_operands xs in
        (pre, { e with desc = List_lit xs })
    | Match (s, arms) -> (
        match lower_operands [ s ] with
        | pre, [ s ] -> (pre, { e with desc = Match (s, List.map lower_arm arms) })
        | _ -> assert false)
    | _ -> ([], e)

(* Values evaluated in written order, like the arguments of a call. Those before the last
   one holding a try are named when they run code, so they still run first; the one
   holding the try is named when a try is left in it, inside the arms of a match. *)
and lower_operands es =
  let last = List.fold_left max (-1) (List.mapi (fun i e -> if has_try e then i else -1) es) in
  let parts =
    List.mapi
      (fun i e ->
        if i < last && runs_code e then
          let pre, e = lower e in
          if runs_code e then
            let pre2, v = name_value e in
            (pre @ pre2, v)
          else (pre, e)
        else if i = last then
          let pre, e = lower e in
          if has_try e then
            let pre2, v = name_value e in
            (pre @ pre2, v)
          else (pre, e)
        else begin
          lower_lambdas e;
          ([], e)
        end)
      es
  in
  (List.concat_map fst parts, List.map snd parts)

and lower_arm (a : arm) : arm =
  let body =
    match a.body with
    | Value b when has_try b -> Block (lower_stmt (Yield (b.pos, b)), b.pos)
    | Value b ->
        lower_lambdas b;
        Value b
    | Block (ss, p) -> Block (lower_stmts ss, p)
  in
  { a with body }

(* The anonymous functions inside e, rewritten in place: each is a function of its own. *)
and lower_lambdas e =
  let arg a = lower_lambdas a.value in
  match e.desc with
  | Lambda l -> e.desc <- Lambda { l with l_body = lower_stmts l.l_body }
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Text _ | Var _ | Empty_set _ | Static_of (_, _, None) | Variant (_, _, None) -> ()
  | Call (_, args) | Construct (_, args) | Static (_, _, args) | Static_of (_, _, Some args) -> List.iter arg args
  | Method (r, _, args) | Method_of (r, _, _, args) ->
      lower_lambdas r;
      List.iter arg args
  | Field (x, _) | Await x | Spawn x | Again x | Try x | Box (x, _) | Widen (x, _) | Variant (_, _, Some x) -> lower_lambdas x
  | List_lit xs -> List.iter lower_lambdas xs
  | Match (s, arms) ->
      lower_lambdas s;
      List.iter
        (fun (a : arm) ->
          match a.body with
          | Value b -> lower_lambdas b
          | Block (ss, _) ->
              List.iter (function Variable (_, _, _, _, x) | Return (_, x) | Yield (_, x) | Expr_stmt x -> lower_lambdas x) ss)
        arms

(* A body is rewritten once, however many times it is written: generic code is written
   once per instance. *)
let lowered_bodies : (stmt list * stmt list) list ref = ref []

(* Whether every try and await of a rewritten body is the whole value of its statement. *)
let rec tries_on_top stmts =
  List.for_all
    (function
      | Variable (_, _, _, _, e) | Return (_, e) | Yield (_, e) | Expr_stmt e -> (
          let awaited x = match x.desc with Await c -> not (has_try c) | _ -> not (has_try x) in
          match e.desc with
          | Try inner -> awaited inner
          | Await _ -> awaited e
          | Again inner -> awaited inner
          | Match (s, arms) ->
              (not (has_try s))
              && List.for_all
                   (fun (a : arm) -> match a.body with Value b -> not (has_try b) | Block (ss, _) -> tries_on_top ss)
                   arms
          | _ -> not (has_try e)))
    stmts

let lowered body =
  match List.assq_opt body !lowered_bodies with
  | Some b -> b
  | None ->
      let b = lower_stmts body in
      if not (tries_on_top b) then failwith "vexc: a try or an await was left inside a statement";
      lowered_bodies := (body, b) :: !lowered_bodies;
      b

(* ---------- Last uses, before writing C ----------

   Reading a variable shares its value: the variable and the reader both use it. When
   nothing reads the variable afterwards, it can hand its value over instead, so a list
   given to append is used by nothing else, and grows in place rather than being copied.

   A use is a path: a variable, or a field of one, like state.items, which can be handed
   over while the other fields of state are still read later. A path is used last when no
   path that is the same, holds it, or is inside it, is read afterwards, on any way the
   function can take from there. The parts of an expression count as read after each other,
   whatever their order: in items.append(value = items.length()), items is read twice, so
   none is the last. The arms of a match exclude each other. What an anonymous function
   reads is read as a whole, by the expression that holds the function.

   This only finds the places. Whether a value is handed over there is decided when writing
   C, from its type, and from whether the variable owns it (see handed_over). *)
module Paths = Set.Make (struct
  type t = string list

  let compare = compare
end)

let last_uses : (pos, expr) Hashtbl.t = Hashtbl.create 64

(* The path an expression reads in place, when it is one. *)
let rec path_of (e : expr) =
  match e.desc with
  | Var n -> Some [ n ]
  | Field (x, f) -> Option.map (fun p -> p @ [ f ]) (path_of x)
  | _ -> None

let rec paths_of (e : expr) : Paths.t =
  match path_of e with
  | Some p -> Paths.singleton p
  | None -> (
      match e.desc with
      | Lambda l -> Paths.of_list (List.map (fun n -> [ n ]) (names_in_stmts [] l.l_body))
      | Match (s, arms) -> List.fold_left (fun acc (a : arm) -> Paths.union acc (paths_of_arm a)) (paths_of s) arms
      | Text parts ->
          Paths.of_list (List.filter_map (function Interp it -> Some (it.var :: it.fields) | Lit _ -> None) parts)
      | Call (n, _) -> Paths.add [ n ] (paths_of_all (parts_of e))
      | _ -> paths_of_all (parts_of e))

and paths_of_all es = List.fold_left (fun acc e -> Paths.union acc (paths_of e)) Paths.empty es
and paths_of_arm (a : arm) = match a.body with Value b -> paths_of b | Block (ss, _) -> paths_of_stmts ss

and paths_of_stmts ss =
  paths_of_all (List.map (function Variable (_, _, _, _, e) | Return (_, e) | Yield (_, e) | Expr_stmt e -> e) ss)

(* The expressions an expression is made of, a match and an anonymous function aside. *)
and parts_of (e : expr) : expr list =
  let values = List.map (fun a -> a.value) in
  match e.desc with
  | Call (_, args) | Construct (_, args) | Static (_, _, args) | Static_of (_, _, Some args) -> values args
  | Method (r, _, args) | Method_of (r, _, _, args) -> r :: values args
  | Field (x, _) | Await x | Spawn x | Again x | Try x | Box (x, _) | Widen (x, _) | Variant (_, _, Some x) -> [ x ]
  | List_lit xs -> xs
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Text _ | Var _ | Empty_set _ | Lambda _ | Match _
  | Static_of (_, _, None) | Variant (_, _, None) -> []

(* Marks the last uses inside e, [after] being the paths read after it. *)
let rec mark_expr (after : Paths.t) (e : expr) =
  let rec starts p q = match (p, q) with [], _ -> true | x :: p, y :: q -> x = y && starts p q | _ -> false in
  (* The paths inside p come right after it in the set, which is sorted; those holding p are
     p without its last fields. *)
  let read_after p =
    let rec held = function [] -> false | _ :: up as q -> Paths.mem (List.rev q) after || held up in
    held (List.rev p) || match Paths.find_first_opt (fun q -> compare q p >= 0) after with Some q -> starts p q | None -> false
  in
  match path_of e with
  | Some p -> if not (read_after p) then Hashtbl.add last_uses e.pos e
  | None -> (
      match e.desc with
      | Match (s, arms) ->
          mark_expr (List.fold_left (fun acc a -> Paths.union acc (paths_of_arm a)) after arms) s;
          List.iter
            (fun (a : arm) -> match a.body with Value b -> mark_expr after b | Block (ss, _) -> mark_stmts after ss)
            arms
      | _ ->
          (* For each part, what the ones on its left and on its right read, added up along
             the way: a list written in the code may have thousands of items. *)
          let rec mark left parts =
            match parts with
            | [] -> ()
            | (x, right) :: rest ->
                mark_expr (Paths.union left right) x;
                if rest <> [] then mark (Paths.union left (paths_of x)) rest
          in
          let _, parts =
            List.fold_right
              (fun x (right, parts) -> ((if parts = [] then paths_of x else Paths.union right (paths_of x)), (x, right) :: parts))
              (parts_of e) (Paths.empty, [])
          in
          mark after parts)

(* The statements of a block. A return leaves the function: nothing is read after it. *)
and mark_stmts after ss =
  ignore
    (List.fold_right
       (fun s after ->
         match s with
         | Return (_, e) ->
             mark_expr Paths.empty e;
             paths_of e
         | Variable (_, _, _, _, e) | Yield (_, e) | Expr_stmt e ->
             mark_expr after e;
             Paths.union after (paths_of e))
       ss after)

let used_last (e : expr) = List.memq e (Hashtbl.find_all last_uses e.pos)

let generate (prog : program) (c : checked) : string =
  let unions = c.u in
  (* Generic code is written once per instance: while one is written, cur says what each
     type parameter stands for, and every type below goes through it. *)
  let cur : (string * ty) list ref = ref [] in
  let sub t = subst !cur t in
  let c_type t = c_type (sub t) in
  let mangle t = mangle (sub t) in
  let resolve u te = sub (with_type_params (List.map fst !cur) (fun () -> resolve u te)) in
  (* Runtime tag of each error that holds no other: built-in ones, then declared ones. *)
  let all_kinds =
    error_types @ List.filter_map (fun d -> if is_error_decl d then Some d.tdname else None) prog.types
  in
  (* A contract's value knows the type it really is by this number: its place among the
     declared types, then the unions of variants, from 1. *)
  let keepers =
    List.map (fun (d : type_decl) -> (d.tdname, d.implements)) prog.types
    @ List.filter_map (fun (d : union_decl) -> if d.variants <> [] then Some (d.uname, d.uimplements) else None) prog.unions
  in
  let type_id n =
    let rec go i = function [] -> assert false | (k, _) :: rest -> if k = n then i else go (i + 1) rest in
    go 1 keepers
  in
  let structs = Buffer.create 256 in
  let defined = ref [ "vex_A_ExitCode" ] in
  let rec need t =
    let t = sub t in
    match t with
    | (T_user (n, []) | T_error n) when Hashtbl.mem unions.types n && params_of unions n <> [] -> ()
    | (T_user (n, _) | T_error n)
      when Hashtbl.mem unions.types n && not (List.mem ("type " ^ (match t with T_user _ -> mangle t | _ -> n)) !defined) ->
        defined := ("type " ^ (match t with T_user _ -> mangle t | _ -> n)) :: !defined;
        let fields = match t with T_user (_, args) -> fields_of_t unions n args | _ -> Hashtbl.find unions.fields_of n in
        List.iter (fun (_, ft) -> need ft) fields;
        let members =
          if fields = [] then "char vex_empty; "
          else String.concat "" (List.map (fun (f, ft) -> sprintf "%s f_%s; " (c_type ft) f) fields)
        in
        bprintf structs "typedef struct { %s} %s;\n" members
          (match t with T_user _ -> c_type t | _ -> "vex_P_" ^ n)
    | T_result (v, e) when not (List.mem (mangle t) !defined) ->
        need v;
        need e;
        defined := mangle t :: !defined;
        bprintf structs "typedef struct { int ok; %s value; %s error; } %s;\n" (c_type v) (c_type e)
          (mangle t)
    | T_async t -> need t
    | T_task t -> need t
    | T_channel t | T_sender t -> need t; need (T_maybe t)
    (* A number and its unit, and its total in the smallest unit: a tag is the unit's place
       from 1. *)
    | (T_duration | T_file_size) when not (List.mem (mangle t) !defined) ->
        let n = mangle t in
        defined := n :: !defined;
        need (T_enum (n ^ "Unit"));
        bprintf structs "typedef struct { int64_t f_value; vex_E_%sUnit f_unit; } %s;\n" n (c_type t);
        bprintf structs "__attribute__((unused)) static const int64_t vex_%s_units[] = { 0%s };\n" n
          (String.concat "" (List.map (fun (_, u) -> sprintf ", %LdLL" u) (List.assoc n quantities)));
        bprintf structs "__attribute__((unused)) static int64_t vex_%s_total(%s a) { return a.f_value * vex_%s_units[a.f_unit.tag]; }\n" n (c_type t) n
    (* An enumerable: the variant's tag, its place from 1. *)
    | T_enum _ when not (List.mem ("enum " ^ mangle t) !defined) ->
        defined := ("enum " ^ mangle t) :: !defined;
        bprintf structs "typedef struct { int tag; } %s;\n" (c_type t)
    (* A union of types: the number of the type the value is, and the value behind a pointer. *)
    | T_oneof n when not (List.mem ("oneof " ^ n) !defined) ->
        defined := ("oneof " ^ n) :: !defined;
        bprintf structs "typedef struct { int type; void *value; } vex_U_%s;\n" n
    (* A contract's value: the number of its type, and the value itself behind a pointer. *)
    | T_contract n when not (List.mem ("contract " ^ n) !defined) ->
        defined := ("contract " ^ n) :: !defined;
        bprintf structs "typedef struct { int type; void *value; } vex_C_%s;\n" n
    (* items is untyped, so a type can hold a list of itself: type Node { children: List<Node> } *)
    (* A Maybe points to its value, or is NULL: a type can hold a Maybe of itself. *)
    | T_maybe item when not (List.mem (mangle t) !defined) ->
        defined := mangle t :: !defined;
        bprintf structs "typedef struct { void *value; } %s;\n" (c_type t);
        need item
    (* A field's function: a C function, and the values it was created among. *)
    | T_func (is_async, params, ret) when not (List.mem (mangle t) !defined) ->
        defined := mangle t :: !defined;
        need ret;
        List.iter (fun (_, p) -> need p) params;
        bprintf structs "typedef struct { %s (*fn)(void *%s); void *env; } %s;\n"
          (if is_async then "vex_Frame *" else c_type ret)
          (String.concat "" (List.map (fun (_, p) -> ", " ^ c_type p) params))
          (c_type t)
    | T_list item when not (List.mem (mangle t) !defined) ->
        defined := mangle t :: !defined;
        bprintf structs "typedef struct { int64_t length; void *items; } %s;\n" (c_type t);
        need item
    | T_map (k, v) when not (List.mem (mangle t) !defined) ->
        defined := mangle t :: !defined;
        need k;
        need v
    | T_set item when not (List.mem (mangle t) !defined) ->
        defined := mangle t :: !defined;
        need item
    | T_entry (k, v) when not (List.mem (mangle t) !defined) ->
        defined := mangle t :: !defined;
        need k;
        need v;
        bprintf structs "typedef struct { %s f_key; %s f_value; } %s;\n" (c_type k) (c_type v) (c_type t)
    | _ -> ()
  in
  let output_result = T_result (T_nothing, T_union "OutputError") in
  let add_result = T_result (T_integer, T_error "OverflowError") in
  need output_result;
  need add_result;
  need (T_enum "Rounding");
  need (T_list T_string);
  need (T_result (T_symbol, T_error "ConversionError"));
  need (T_result (T_bytes, T_error "ConversionError"));
  need (T_list T_test);
  need (T_result (T_maybe T_string, T_union "InputError"));
  need (T_result (T_duration, T_union "DurationError"));
  need (T_result (T_file_size, T_union "FileSizeError"));
  (* What the HTTP runtime uses, in every program: it is only there when it is used. *)
  need (T_enum "HttpMethod");
  need (T_enum "HttpStatus");
  need (T_enum "HttpHeader");
  need (T_func (true, [ ("request", T_http_request) ], T_http_response));
  need (T_result (T_http_response, T_union "HttpError"));
  need (T_result (T_http_request, T_error "InvalidHeaderError"));
  need (T_result (T_string, T_error "NotUtf8TextError"));
  let sockets = Hashtbl.mem unions.types "WebSocketClose" in
  List.iter (fun (t, _, _, r) -> if (t <> T_web_socket && t <> T_web_socket_room) || sockets then need r) methods;
  if sockets then List.iter need [ websocket_handler; room_on_message; T_list T_web_socket ];
  List.iter
    (fun d -> if d.tparams_decl = [] then need (resolve unions { tname = d.tdname; targs = []; tpos = d.tdpos; tfunc = None }))
    prog.types;
  let counter = ref 0 in
  let fresh () = incr counter; sprintf "vex_t%d" !counter in
  let prototypes = Buffer.create 256 and bodies = Buffer.create 1024 in
  let ty_of (e : expr) = match e.ty with Some t -> let t = sub t in need t; t | None -> assert false in
  (* Generic functions are written once for each list of types they are called with. *)
  let pending_instances = Queue.create () and requested = Hashtbl.create 8 in
  let instance_name (f : func) (s : (string * ty) list) =
    let args ps = List.map (fun p -> List.assoc p s) ps in
    let own = if f.tparams = [] then "" else "_G" ^ String.concat "_" (List.map mangle (args (List.map fst f.tparams))) ^ "_E" in
    match f.owner with
    | Receiver (_, _, rty) ->
        let tpart = if params_of unions rty.tname <> [] then instance rty.tname (args (List.map (fun (a : type_expr) -> a.tname) rty.targs)) else rty.tname in
        sprintf "vex_m_%s_%s%s" tpart f.fname own
    | Constructor (n, _) ->
        let tpart = instance n (args (List.map fst f.owner_params)) in
        if f.fname = "new" then sprintf "vex_new_%s%s" tpart own else sprintf "vex_s_%s_%s%s" tpart f.fname own
    | Free -> assert false
  in
  (* The C name of a function for this call: its own, or that of the instance it needs. *)
  let call_subst (f : func) (call : expr) =
    match func_type_params unions f with
    | [] -> []
    | ps ->
        let s = List.assq call !call_targs in
        List.map (fun p -> (p, sub (List.assoc p s))) ps
  in
  let callee (f : func) plain (call : expr) =
    match call_subst f call with
    | [] -> plain
    | s ->
        let name = instance_name f s in
        if not (Hashtbl.mem requested name) then begin
          Hashtbl.add requested name ();
          Queue.push (f, s, name) pending_instances
        end;
        name
  in
  (* The parameters of a function as this call sees them: List<T> is List<Book>. *)
  let params_for (f : func) param_tys (call : expr) =
    let s = call_subst f call in
    List.map2 (fun (pn, _, _) t -> (pn, subst s t)) f.params param_tys
  in
  (* The function of a generic value's type, for its instance: to_string, called by ${}. *)
  let method_for rt m =
    let n = Option.get (declared unions rt) in
    let f, _, _ = Hashtbl.find c.methods_tbl (n, m) in
    match (f.owner, rt) with
    | Receiver (_, _, rty), T_user (_, args) when args <> [] && f.tparams = [] ->
        let s = List.combine (List.map (fun (a : type_expr) -> a.tname) rty.targs) args in
        let name = instance_name f s in
        if not (Hashtbl.mem requested name) then begin
          Hashtbl.add requested name ();
          Queue.push (f, s, name) pending_instances
        end;
        name
    | _ -> sprintf "vex_m_%s_%s" n m
  in
  (* A field of a value: directly in a struct, or behind a declared error's payload. *)
  let field_c base t f =
    match t with
    | T_error n -> sprintf "((vex_P_%s *)(%s).payload)->f_%s" n base f
    | _ -> sprintf "(%s).f_%s" base f
  in
  let made = Hashtbl.create 8 in
  (* An expression comparing two C values of type t. *)
  let rec eq t a b =
    let t = sub t in
    match t with
    | T_integer | T_float -> sprintf "(%s == %s)" a b
    | T_duration -> sprintf "vex_Duration_equals(%s, %s)" a b
    | T_decimal -> sprintf "(vex_decimal_compare(%s, %s) == 0)" a b
    | T_string | T_symbol -> sprintf "(strcmp(%s, %s) == 0)" a b
    | T_bytes -> sprintf "vex_Bytes_equals(%s, %s)" a b
    | T_boolean | T_nothing -> sprintf "((!%s) == (!%s))" a b
    | t -> sprintf "%s(%s, %s)" (helper "eq" t) a b
  (* An expression giving a C value of type t as Vex would write it. *)
  and show t x =
    let t = sub t in
    match t with
    | T_integer -> sprintf "vex_integer_to_text(%s)" x
    | T_float -> sprintf "vex_float_to_text(%s)" x
    | T_decimal -> sprintf "vex_Decimal_to_string(%s)" x
    | T_string -> sprintf "vex_quoted(%s)" x
    | T_symbol -> sprintf "vex_symbol_text(%s)" x
    | T_bytes -> sprintf "vex_bytes_text(%s)" x
    | T_boolean -> sprintf "vex_boolean_text(%s)" x
    | T_nothing -> "VEX_TEXT(\"Nothing\")"
    | t -> sprintf "%s(%s)" (helper "show" t) x
  and helper kind t =
    let t = sub t in
    let name = sprintf "vex_%s_%s" kind (mangle t) in
    if not (Hashtbl.mem made name) then begin
      Hashtbl.add made name ();
      need t;
      let ct = c_type t in
      let sig_ =
        if kind = "eq" then sprintf "static int %s(%s a, %s b)" name ct ct
        else sprintf "static const char *%s(%s a)" name ct
      in
      bprintf prototypes "%s;\n" sig_;
      (* Every part shown is a new text (or a literal): released once joined. *)
      let concat parts =
        let named = List.mapi (fun i p -> (sprintf "p%d" i, p)) parts in
        sprintf "({ %sconst char *joined = vex_concat(%d, %s); %sjoined; })"
          (String.concat "" (List.map (fun (n, p) -> sprintf "const char *%s = %s; " n p) named))
          (List.length parts) (String.concat ", " (List.map fst named))
          (String.concat "" (List.map (fun (n, _) -> sprintf "vex_release_text(%s); " n) named))
      in
      (* A loop adding the shown item x after s: the item and the old s are released. *)
      let add sep x =
        sprintf "{ const char *x = %s; const char *next = vex_concat(3, s, i ? %s : \"\", x); vex_release_text(x); vex_release_text(s); s = next; }"
          x sep
      in
      let close tail = sprintf "  const char *r = vex_concat(2, s, %s);\n  vex_release_text(s);\n  return r;\n" tail in
      let named fields side =
        List.concat
          (List.mapi
             (fun i (f, ft, x) -> [ c_string (sprintf "%s%s = " (if i = 0 then "" else ", ") f); show ft (side x) ])
             fields)
      in
      let body =
        match (kind, t) with
        | "eq", T_enum _ -> "  return a.tag == b.tag;\n"
        | "eq", T_oneof n ->
            let cases =
              List.map
                (fun l ->
                  let lt = resolve unions { tname = l; targs = []; tpos = no_pos; tfunc = None } in
                  sprintf "  case %d: return %s;\n" (type_id l)
                    (eq lt (sprintf "*(%s *)a.value" (c_type lt)) (sprintf "*(%s *)b.value" (c_type lt))))
                (leaves unions (T_oneof n))
            in
            sprintf "  if (a.type != b.type) return 0;\n  switch (a.type) {\n%s  }\n  return 0;\n" (String.concat "" cases)
        | "show", T_oneof n ->
            let cases =
              List.map
                (fun l ->
                  let lt = resolve unions { tname = l; targs = []; tpos = no_pos; tfunc = None } in
                  sprintf "  case %d: return %s;\n" (type_id l) (show lt (sprintf "*(%s *)a.value" (c_type lt))))
                (leaves unions (T_oneof n))
            in
            sprintf "  switch (a.type) {\n%s  }\n  return VEX_TEXT(\"\");\n" (String.concat "" cases)
        | "show", (T_duration | T_file_size) ->
            let n = mangle t in
            sprintf "  return %s;\n"
              (concat
                 [ c_string (n ^ "(value = "); show T_integer "a.f_value"; c_string ", unit = "; show (T_enum (n ^ "Unit")) "a.f_unit"; "VEX_TEXT(\")\")" ])
        | "show", T_enum n ->
            let cases =
              List.map
                (fun v -> sprintf "  case %d: return %s;\n" (variant_tag unions n v) (c_string (n ^ "." ^ v)))
                (variants_of unions n)
            in
            sprintf "  switch (a.tag) {\n%s  }\n  return VEX_TEXT(\"\");\n" (String.concat "" cases)
        | "eq", T_user (n, args) ->
            let fs = fields_of_t unions n args in
            sprintf "  (void)a; (void)b;\n  return %s;\n"
              (String.concat " && " ("1" :: List.map (fun (f, ft) -> eq ft ("a.f_" ^ f) ("b.f_" ^ f)) fs))
        | "show", T_user (n, args) ->
            let fs = List.map (fun (f, ft) -> (f, ft, "a.f_" ^ f)) (fields_of_t unions n args) in
            if fs = [] then sprintf "  (void)a;\n  return %s;\n" (c_string (n ^ " {}"))
            else
              sprintf "  (void)a;\n  return %s;\n" (concat ((c_string (n ^ " { ") :: named fs (fun x -> x)) @ [ "VEX_TEXT(\" }\")" ]))
        | "eq", T_list i ->
            sprintf
              "  if (a.length != b.length) return 0;\n  for (int64_t i = 0; i < a.length; i++)\n    if (!%s) return 0;\n  return 1;\n"
              (eq i (sprintf "((%s *)a.items)[i]" (c_type i)) (sprintf "((%s *)b.items)[i]" (c_type i)))
        (* Written as it is made: [1, 2], or List<Integer>() *)
        | "show", T_list i ->
            sprintf "  if (a.length == 0) return %s;\n  const char *s = VEX_TEXT(\"[\");\n  for (int64_t i = 0; i < a.length; i++)\n    %s\n%s"
              (c_string (show_ty t ^ "()"))
              (add "\", \"" (show i (sprintf "((%s *)a.items)[i]" (c_type i))))
              (close "\"]\"")
        | "eq", T_map (k, v) ->
            let hash, equals = map_key_fns k in
            sprintf
              "  if (a.length != b.length) return 0;\n  for (int64_t i = 0; i < a.length; i++) {\n    int64_t j = vex_map_find(b, (%s *)a.keys + i, sizeof(%s), %s, %s);\n    if (j < 0 || !%s) return 0;\n  }\n  return 1;\n"
              (c_type k) (c_type k) hash equals
              (eq v (sprintf "((%s *)a.values)[i]" (c_type v)) (sprintf "((%s *)b.values)[j]" (c_type v)))
        | "show", T_map (k, v) ->
            sprintf "  if (a.length == 0) return %s;\n  const char *s = VEX_TEXT(\"[\");\n  for (int64_t i = 0; i < a.length; i++)\n    %s\n%s"
              (c_string (show_ty t ^ "()"))
              (add "\", \""
                 (concat [ show k (sprintf "((%s *)a.keys)[i]" (c_type k)); "VEX_TEXT(\": \")"; show v (sprintf "((%s *)a.values)[i]" (c_type v)) ]))
              (close "\"]\"")
        | "eq", T_set t ->
            let hash, equals = map_key_fns t in
            sprintf
              "  if (a.length != b.length) return 0;\n  for (int64_t i = 0; i < a.length; i++)\n    if (vex_map_find(b, (%s *)a.keys + i, sizeof(%s), %s, %s) < 0) return 0;\n  return 1;\n"
              (c_type t) (c_type t) hash equals
        (* Written as it is made: ["new", "sale"].to_set(), or Set<String>() *)
        | "show", T_set t ->
            sprintf "  if (a.length == 0) return %s;\n  const char *s = VEX_TEXT(\"[\");\n  for (int64_t i = 0; i < a.length; i++)\n    %s\n%s"
              (c_string (sprintf "Set<%s>()" (show_ty t)))
              (add "\", \"" (show t (sprintf "((%s *)a.keys)[i]" (c_type t))))
              (close "\"].to_set()\"")
        | "eq", T_entry (k, v) -> sprintf "  return %s && %s;\n" (eq k "a.f_key" "b.f_key") (eq v "a.f_value" "b.f_value")
        | "show", T_entry (k, v) ->
            sprintf "  return %s;\n"
              (concat [ "VEX_TEXT(\"Entry(key = \")"; show k "a.f_key"; "VEX_TEXT(\", value = \")"; show v "a.f_value"; "VEX_TEXT(\")\")" ])
        | "eq", T_maybe i ->
            sprintf "  if (!a.value || !b.value) return !a.value && !b.value;\n  return %s;\n"
              (eq i (sprintf "*(%s *)a.value" (c_type i)) (sprintf "*(%s *)b.value" (c_type i)))
        | "show", T_maybe i ->
            sprintf "  if (!a.value) return VEX_TEXT(\"Maybe.None\");\n  return %s;\n"
              (concat [ "VEX_TEXT(\"Maybe.Some(value = \")"; show i (sprintf "*(%s *)a.value" (c_type i)); "VEX_TEXT(\")\")" ])
        | _ -> assert false
      in
      bprintf bodies "\n%s {\n%s}\n" sig_ body
    end;
    name
  in
  (* Values are counted. Every expression gives a value its writer owns: a variable read is
     shared, a field read is shared, a call gives a new one. A function owns its
     parameters; a built-in or an anonymous function only borrows them, and the caller
     releases its temporaries after the call. Each variable holding a counted value is
     released after the last statement of its block that uses it, and at every way out of
     the function before that.

     A counted value is a text (vex_share, vex_release_text), or holds one: a record or an
     entry shares and releases its fields, through vex_share_<T> and vex_release_<T>. A
     value put in a type not counted yet (a list, a map, a union) keeps its count there:
     it stays alive. *)
  let rec counted t =
    match sub t with
    | T_string | T_symbol | T_path | T_file | T_directory -> true
    (* They hold texts, or an open file. *)
    | T_line_reader | T_line | T_file_writer -> true
    (* A line read from the console, kept until no reader or line uses it. *)
    | T_input_reader | T_input_line -> true
    (* Requests, responses and stops are blocks of the runtime (see HTTP in the runtime). *)
    | T_http_request | T_http_response | T_stop | T_web_socket | T_web_socket_room -> true
    (* Bytes are in a block of their own, counted even when empty. *)
    | T_bytes -> true
    | T_async t -> counted t
    (* A task is freed by its await, with its result taken out: never released. *)
    | T_task _ -> false
    (* A channel's receiving end and its senders: see Channels in the runtime. *)
    | T_channel _ | T_sender _ -> true
    | T_user (n, args) -> List.exists (fun (_, ft) -> counted ft) (fields_of_t unions n args)
    | T_entry (k, v) -> counted k || counted v
    (* A Maybe's value is in a block of its own, counted even for a number. *)
    | T_maybe _ -> true
    (* A list's items are in a block of their own, counted even when empty. *)
    | T_list _ -> true
    (* A map's or a set's keys, values and slots are blocks: the count is on the keys. *)
    | T_map _ | T_set _ -> true
    (* A stored function's values are in a block of its own; a test has a name and one. *)
    | T_func _ | T_test -> true
    (* A union's or a contract's value is in a block of its own; an error may have a payload. *)
    | T_oneof _ | T_contract _ | T_error _ | T_union _ -> true
    | T_result (v, e) -> counted v || counted e
    | _ -> false
  in
  (* The types a union's or a contract's value can be of, each with its name. *)
  let members t =
    let names =
      match t with
      | T_oneof n -> leaves unions (T_oneof n)
      | T_contract n -> List.filter_map (fun (k, implements) -> if List.mem_assoc n implements then Some k else None) keepers
      | _ -> []
    in
    List.map (fun l -> (l, resolve unions { tname = l; targs = []; tpos = no_pos; tfunc = None })) names
  in
  (* The declared errors, each with its fields. *)
  let error_fields () =
    List.filter_map
      (fun (d : type_decl) -> if is_error_decl d then Some (d.tdname, Hashtbl.find unions.fields_of d.tdname) else None)
      prog.types
  in
  (* Whether a value of this type can hold another one of its type, at any depth, like a
     tree in a list of a tree: a program can then nest them without end. A stored function
     can too, whatever its type: see vex_release_env. *)
  let nests t =
    let parts t =
      match t with
      | T_maybe i | T_list i | T_set i | T_async i -> [ i ]
      | T_map (a, b) | T_entry (a, b) | T_result (a, b) -> [ a; b ]
      | T_user (n, args) -> List.map snd (fields_of_t unions n args)
      | T_oneof _ | T_contract _ -> List.map snd (members t)
      | T_error _ | T_union _ -> List.concat_map (fun (_, fs) -> List.map snd fs) (error_fields ())
      | _ -> []
    in
    let start = mangle (sub t) and seen = Hashtbl.create 16 in
    let rec reaches t =
      let t = sub t in
      let name = mangle t in
      if name = start then true
      else if Hashtbl.mem seen name then false
      else begin
        Hashtbl.add seen name ();
        List.exists reaches (parts t)
      end
    in
    List.exists reaches (parts (sub t))
  in
  (* x, a C expression, given to one more owner. *)
  let rec share t x =
    match sub t with
    | T_string | T_symbol | T_path | T_file | T_directory -> sprintf "vex_share(%s)" x
    | T_async t -> share t x
    | T_task _ -> x
    | T_channel _ -> sprintf "vex_chan_end_share(%s)" x
    | T_sender _ -> sprintf "vex_chan_share(%s)" x
    | T_http_request | T_http_response | T_stop | T_web_socket | T_web_socket_room -> sprintf "vex_http_share(%s)" x
    | T_func _ ->
        let f = fresh () in
        sprintf "({ __auto_type %s = %s; %s.env = vex_share_env(%s.env); %s; })" f x f f f
    | t when counted t -> sprintf "%s(%s)" (memory_fn "share" t) x
    | _ -> x
  (* A statement: one owner of x, a C expression, is done with it. *)
  and release t x =
    match sub t with
    | T_string | T_symbol | T_path | T_file | T_directory -> sprintf "vex_release_text(%s); " x
    | T_async t -> release t x
    | T_task _ -> ""
    | T_channel _ -> sprintf "vex_chan_end_release(%s); " x
    | T_sender _ -> sprintf "vex_chan_release(%s); " x
    | T_http_request -> sprintf "vex_http_request_release(%s); " x
    | T_http_response -> sprintf "vex_http_response_release(%s); " x
    | T_stop -> sprintf "vex_http_stop_release(%s); " x
    | T_web_socket -> sprintf "vex_ws_release(%s); " x
    | T_web_socket_room -> sprintf "vex_ws_room_release(%s); " x
    | T_func _ -> sprintf "vex_release_env((%s).env); " x
    | t when counted t -> sprintf "%s(%s); " (memory_fn "release" t) x
    | _ -> ""
  and memory_fn kind t =
    let name = sprintf "vex_%s_%s" kind (mangle t) in
    if not (Hashtbl.mem made name) then begin
      Hashtbl.add made name ();
      need t;
      let ct = c_type t in
      let sig_ =
        if kind = "share" then sprintf "static %s %s(%s a)" ct name ct else sprintf "static void %s(%s a)" name ct
      in
      bprintf prototypes "%s;\n" sig_;
      let fields () =
        let fields =
          match t with
          | T_user (n, args) -> List.map (fun (f, ft) -> ("f_" ^ f, ft)) (fields_of_t unions n args)
          | T_entry (k, v) -> [ ("f_key", k); ("f_value", v) ]
          | _ -> assert false
        in
        List.filter (fun (_, ft) -> counted ft) fields
      in
      (* Releasing a value's block, once its last user is gone, with what it holds. Values
         that nest must not go deeper on the stack: see Nested values in the runtime. *)
      let release_block block contents =
        if not (nests t) then sprintf "  if (!a.%s || !vex_drop(a.%s)) return;\n%s" block block contents
        else begin
          let later = "vex_later_" ^ mangle t in
          bprintf prototypes "static void %s(const void *a);\n" later;
          bprintf bodies "\nstatic void %s(const void *a) { %s(*(const %s *)a); }\n" later name ct;
          sprintf "  if (!a.%s || !vex_drop(a.%s) || vex_nested_later(a.%s, %s, &a, sizeof a)) return;\n%s  vex_nested_end();\n"
            block block block later contents
        end
      in
      let body =
        match (kind, t) with
        (* Sharing a Maybe shares its block: the value inside has one more owner through it. *)
        | "share", T_maybe _ -> "  if (a.value) vex_retain(a.value);\n  return a;\n"
        | _, T_maybe i ->
            release_block "value"
              ((if counted i then sprintf "  %s\n" (release i (sprintf "(*(%s *)a.value)" (c_type i))) else "") ^ "  vex_free(a.value);\n")
        | "share", T_bytes -> "  vex_retain(a.items);\n  return a;\n"
        | "share", T_line_reader -> "  vex_retain(a.source);\n  return a;\n"
        | _, T_line_reader -> "  vex_release_lines(a.source);\n"
        | "share", T_line -> "  a.text = vex_share(a.text);\n  vex_retain(a.source);\n  return a;\n"
        | _, T_line -> "  vex_release_text(a.text);\n  vex_release_lines(a.source);\n"
        (* The file is closed once its writer is no longer used. *)
        | "share", T_file_writer -> "  vex_retain(a.handle);\n  return a;\n"
        | _, T_file_writer -> "  if (vex_drop(a.handle)) {\n    close(*a.handle);\n    vex_free(a.handle);\n  }\n"
        | "share", (T_input_reader | T_input_line) -> "  vex_retain(a.node);\n  return a;\n"
        | _, (T_input_reader | T_input_line) -> "  vex_release_input(a.node);\n"
        | _, T_bytes -> "  if (vex_drop(a.items)) vex_free(a.items);\n"
        | "share", T_test -> "  a.name = vex_share(a.name);\n  a.env = vex_share_env(a.env);\n  return a;\n"
        | _, T_test -> "  vex_release_text(a.name);\n  vex_release_env(a.env);\n"
        | "share", (T_map _ | T_set _) -> "  if (a.keys) vex_retain(a.keys);\n  return a;\n"
        | _, (T_map _ | T_set _) ->
            let k, v = match t with T_map (k, v) -> (k, Some v) | T_set k -> (k, None) | _ -> assert false in
            let part t field =
              if counted t then release t (sprintf "((%s *)a.%s)[i]" (c_type t) field) else ""
            in
            let each = part k "keys" ^ (match v with Some v -> part v "values" | None -> "") in
            release_block "keys"
              ((if each = "" then "" else sprintf "  for (int64_t i = 0; i < a.length; i++) { %s}\n" each)
              ^ "  vex_free(a.keys);\n  vex_free(a.values);\n  vex_free(a.slots);\n")
        | "share", T_list _ -> "  if (a.items) vex_retain(a.items);\n  return a;\n"
        | _, T_list i ->
            release_block "items"
              ((if counted i then sprintf "  for (int64_t i = 0; i < a.length; i++) { %s}\n" (release i (sprintf "((%s *)a.items)[i]" (c_type i))) else "")
              ^ "  vex_free(a.items);\n")
        | "share", T_result (v, e) -> sprintf "  if (a.ok) a.value = %s;\n  else a.error = %s;\n  return a;\n" (share v "a.value") (share e "a.error")
        | _, T_result (v, e) -> sprintf "  if (a.ok) { %s}\n  else { %s}\n" (release v "a.value") (release e "a.error")
        | "share", (T_oneof _ | T_contract _) -> "  if (a.value) vex_retain(a.value);\n  return a;\n"
        | _, (T_oneof _ | T_contract _) ->
            let cases =
              List.filter_map
                (fun (l, lt) ->
                  if counted lt then Some (sprintf "  case %d: %sbreak;\n" (type_id l) (release lt (sprintf "(*(%s *)a.value)" (c_type lt)))) else None)
                (members t)
            in
            release_block "value" ((if cases = [] then "" else sprintf "  switch (a.type) {\n%s  }\n" (String.concat "" cases)) ^ "  vex_free(a.value);\n")
        (* An error's payload: a declared error's fields, or an assertion's message. *)
        | "share", (T_error _ | T_union _) -> "  if (a.payload) vex_retain(a.payload);\n  return a;\n"
        | _, (T_error _ | T_union _) ->
            let cases =
              List.filter_map
                (fun (n, fields) ->
                  match List.filter (fun (_, ft) -> counted ft) fields with
                  | [] -> None
                  | fs ->
                      Some
                        (sprintf "  case VEX_KIND_%s: { vex_P_%s *p = a.payload; %sbreak; }\n" n n
                           (String.concat "" (List.map (fun (f, ft) -> release ft ("p->f_" ^ f)) fs))))
                (error_fields ())
            in
            release_block "payload" ((if cases = [] then "" else sprintf "  switch (a.kind) {\n%s  }\n" (String.concat "" cases)) ^ "  vex_free(a.payload);\n")
        | "share", _ ->
            String.concat "" (List.map (fun (f, ft) -> sprintf "  a.%s = %s;\n" f (share ft ("a." ^ f))) (fields ())) ^ "  return a;\n"
        | _ -> String.concat "" (List.map (fun (f, ft) -> "  " ^ release ft ("a." ^ f) ^ "\n") (fields ()))
      in
      bprintf bodies "\n%s {\n%s}\n" sig_ body
    end;
    name
  in
  (* Whether a value of this type can be handed over by the variable holding it: a list, a
     map or a set, or what holds one. The others are shared, which costs as little. *)
  let handed_over t =
    let rec holds seen t =
      let t = sub t in
      let name = mangle t in
      (not (List.mem name seen))
      &&
      let holds = holds (name :: seen) in
      match t with
      | T_list _ | T_map _ | T_set _ -> true
      | T_maybe i -> holds i
      | T_result (v, _) -> holds v
      | T_entry (k, v) -> holds k || holds v
      | T_user (n, args) -> List.exists (fun (_, ft) -> holds ft) (fields_of_t unions n args)
      | _ -> false
    in
    holds [] t
  in
  (* The value of a variable, or of a field of one, given by its C place: the reader owns it.
     A list, a map, a set or a Maybe leaves its place empty, which releasing does nothing
     to, so the variable can still be released on every way out of the function. A record
     hands over each of its fields, and shares the others. *)
  let rec hand_over t place = if handed_over t then sprintf "%s(&%s)" (hand_over_fn (sub t)) place else share t place
  and hand_over_fn t =
    let name = "vex_take_" ^ mangle t in
    if not (Hashtbl.mem made name) then begin
      Hashtbl.add made name ();
      need t;
      let ct = c_type t in
      bprintf prototypes "static %s %s(%s *a);\n" ct name ct;
      let field f ft = if counted ft then sprintf "  r.%s = %s;\n" f (hand_over ft ("a->" ^ f)) else "" in
      let body =
        match t with
        | T_list _ -> "  a->items = 0;\n"
        | T_map _ | T_set _ -> "  a->keys = 0;\n"
        | T_maybe _ -> "  a->value = 0;\n"
        | T_result (v, e) -> sprintf "  if (r.ok) r.value = %s;\n  else r.error = %s;\n" (hand_over v "a->value") (share e "a->error")
        | T_entry (k, v) -> field "f_key" k ^ field "f_value" v
        | T_user (n, args) -> String.concat "" (List.map (fun (f, ft) -> field ("f_" ^ f) ft) (fields_of_t unions n args))
        | _ -> assert false
      in
      bprintf bodies "\nstatic %s %s(%s *a) {\n  %s r = *a;\n%s  return r;\n}\n" ct name ct ct body
    end;
    name
  in
  (* JSON: for each type, a C function reading it from a vex_Json, giving 1, or 0 with the
     error, after releasing what it had read; and one writing it. *)
  let rec json_reader t =
    let t = sub t in
    match t with
    | T_string | T_integer | T_float | T_decimal | T_boolean -> "vex_json_read_" ^ mangle t
    | _ ->
        let name = "vex_json_read_" ^ mangle t in
        if not (Hashtbl.mem made name) then begin
          Hashtbl.add made name ();
          need t;
          let ct = c_type t in
          let sig_ = sprintf "static int %s(const vex_Json *j, const vex_JsonPath *p, %s *out, VexError *err)" name ct in
          bprintf prototypes "%s;\n" sig_;
          let body =
            match t with
            | T_enum n ->
                let variants = variants_of unions n in
                sprintf "  if (j->kind != VEX_JSON_TEXT) return vex_json_wrong(j, p, \"a text\", err);\n%s  return vex_json_not_variant(j, p, %s, err);\n"
                  (String.concat ""
                     (List.map
                        (fun v -> sprintf "  if (strcmp(j->text, %s) == 0) { *out = (%s){ %d }; return 1; }\n" (c_literal v) ct (variant_tag unions n v))
                        variants))
                  (c_literal (sprintf " is not a variant of %s: %s." n (String.concat ", " variants)))
            | T_maybe i ->
                let it = c_type i in
                sprintf
                  "  if (j->kind == VEX_JSON_NULL) { out->value = 0; return 1; }\n  %s v;\n  if (!%s(j, p, &v, err)) return 0;\n  %s *b = vex_alloc(sizeof(%s));\n  *b = v;\n  out->value = b;\n  return 1;\n"
                  it (json_reader i) it it
            | T_list i ->
                let it = c_type i in
                sprintf
                  "  if (j->kind != VEX_JSON_LIST) return vex_json_wrong(j, p, \"a list\", err);\n  %s *items = vex_alloc(j->length * sizeof(%s));\n  for (int64_t i = 0; i < j->length; i++) {\n    vex_JsonPath at = { p, 0, i };\n    if (!%s(&j->items[i], &at, &items[i], err)) {\n      for (int64_t k = 0; k < i; k++) { %s}\n      vex_free(items);\n      return 0;\n    }\n  }\n  *out = (%s){ j->length, items };\n  return 1;\n"
                  it it (json_reader i) (release i "items[k]") ct
            | T_map (_, v) ->
                let vt = c_type v in
                (* Each key is once in the object, so the map keeps every key and value read. *)
                sprintf
                  "  if (!vex_json_object(j, p, err)) return 0;\n  const char **keys = vex_alloc(j->length * sizeof(char *));\n  %s *values = vex_alloc(j->length * sizeof(%s));\n  for (int64_t i = 0; i < j->length; i++) {\n    vex_JsonPath at = { p, j->keys[i], -1 };\n    if (!%s(&j->items[i], &at, &values[i], err)) {\n      for (int64_t k = 0; k < i; k++) { vex_release_text(keys[k]); %s}\n      vex_free(keys);\n      vex_free(values);\n      return 0;\n    }\n    size_t n = strlen(j->keys[i]);\n    char *key = vex_alloc(n + 1);\n    memcpy(key, j->keys[i], n + 1);\n    keys[i] = key;\n  }\n  *out = vex_map_build(j->length, keys, values, sizeof(char *), sizeof(%s), vex_hash_String, vex_key_equals_String);\n  vex_free(keys);\n  vex_free(values);\n  return 1;\n"
                  vt vt (json_reader v) (release v "values[k]") vt
            | T_user (n, args) ->
                let fs = List.mapi (fun i (f, ft) -> (i, f, ft, json_key unions n f)) (fields_of_t unions n args) in
                if fs = [] then sprintf "  if (!vex_json_object(j, p, err)) return 0;\n  memset(out, 0, sizeof *out);\n  return 1;\n"
                else
                  let reads =
                    String.concat ""
                      (List.map
                         (fun (i, f, ft, key) ->
                           sprintf "    %sif (strcmp(j->keys[i], %s) == 0) { if (!%s(&j->items[i], &at, &r.f_%s, err)) goto fail; has[%d] = 1; }\n"
                             (if i = 0 then "" else "else ") (c_literal key) (json_reader ft) f i)
                         fs)
                  in
                  let missing =
                    String.concat ""
                      (List.filter_map
                         (fun (i, _, ft, key) ->
                           match ft with
                           | T_maybe _ -> None
                           | _ -> Some (sprintf "  if (!has[%d]) { vex_json_missing(p, %s, err); goto fail; }\n" i (c_literal key)))
                         fs)
                  in
                  let undo =
                    String.concat ""
                      (List.filter_map
                         (fun (i, f, ft, _) -> if counted ft then Some (sprintf "  if (has[%d]) { %s}\n" i (release ft ("r.f_" ^ f))) else None)
                         fs)
                  in
                  sprintf
                    "  if (!vex_json_object(j, p, err)) return 0;\n  %s r;\n  memset(&r, 0, sizeof r);\n  int has[%d] = { 0 };\n  for (int64_t i = 0; i < j->length; i++) {\n    vex_JsonPath at = { p, j->keys[i], -1 };\n%s  }\n%s  *out = r;\n  return 1;\nfail:\n%s  return 0;\n"
                    ct (List.length fs) reads missing undo
            | _ -> assert false
          in
          bprintf bodies "\n%s {\n%s}\n" sig_ body
        end;
        name
  and json_writer t =
    let t = sub t in
    match t with
    | T_string | T_integer | T_float | T_decimal | T_boolean -> "vex_json_write_" ^ mangle t
    | _ ->
        let name = "vex_json_write_" ^ mangle t in
        if not (Hashtbl.mem made name) then begin
          Hashtbl.add made name ();
          need t;
          let ct = c_type t in
          let sig_ = sprintf "static void %s(vex_JsonOut *o, %s a)" name ct in
          bprintf prototypes "%s;\n" sig_;
          let body =
            match t with
            | T_enum n ->
                sprintf "  switch (a.tag) {\n%s  }\n"
                  (String.concat ""
                     (List.map
                        (fun v -> sprintf "    case %d: vex_out_str(o, %s); break;\n" (variant_tag unions n v) (c_literal (json_quote v)))
                        (variants_of unions n)))
            | T_maybe i -> sprintf "  if (!a.value) vex_out_str(o, \"null\");\n  else %s(o, *(%s *)a.value);\n" (json_writer i) (c_type i)
            | T_list i ->
                sprintf "  vex_out_str(o, \"[\");\n  for (int64_t i = 0; i < a.length; i++) {\n    if (i) vex_out_str(o, \",\");\n    %s(o, ((%s *)a.items)[i]);\n  }\n  vex_out_str(o, \"]\");\n"
                  (json_writer i) (c_type i)
            | T_map (_, v) ->
                sprintf "  vex_out_str(o, \"{\");\n  for (int64_t i = 0; i < a.length; i++) {\n    if (i) vex_out_str(o, \",\");\n    vex_out_quoted(o, ((const char **)a.keys)[i]);\n    vex_out_str(o, \":\");\n    %s(o, ((%s *)a.values)[i]);\n  }\n  vex_out_str(o, \"}\");\n"
                  (json_writer v) (c_type v)
            | T_user (n, args) ->
                let fs = fields_of_t unions n args in
                sprintf "  (void)a;\n  vex_out_str(o, \"{\");\n%s  vex_out_str(o, \"}\");\n"
                  (String.concat ""
                     (List.mapi
                        (fun i (f, ft) ->
                          sprintf "  vex_out_str(o, %s);\n  %s(o, a.f_%s);\n"
                            (c_literal ((if i = 0 then "" else ",") ^ json_quote (json_key unions n f) ^ ":"))
                            (json_writer ft) f)
                        fs))
            | _ -> assert false
          in
          bprintf bodies "\n%s {\n%s}\n" sig_ body
        end;
        name
  in
  (* The values owned by each block being written, innermost first. *)
  (* A block of its own for a Maybe's value: a share of x, a C expression. *)
  let boxed t x =
    let b = fresh () in
    sprintf "({ %s *%s = vex_alloc(sizeof(%s)); *%s = %s; (void *)%s; })" (c_type t) b (c_type t) b (share t x) b
  in
  (* A new block of n items of type t, each a share of the item at from, a C pointer. *)
  let copied t n from =
    let b = fresh () and i = fresh () in
    sprintf "({ %s *%s = vex_alloc(%s * sizeof(%s)); for (int64_t %s = 0; %s < %s; %s++) %s[%s] = %s; %s; })" (c_type t) b n
      (c_type t) i i n i b i (share t (sprintf "((%s *)%s)[%s]" (c_type t) from i)) b
  in
  (* Statements giving a map, a C value just built from copies, its own share of each key
     and value. *)
  let own_map m k v =
    let i = fresh () in
    let part t field =
      if counted t then sprintf "((%s *)%s.%s)[%s] = %s; " (c_type t) m field i (share t (sprintf "((%s *)%s.%s)[%s]" (c_type t) m field i))
      else ""
    in
    let body = part k "keys" ^ (match v with Some v -> part v "values" | None -> "") in
    if body = "" then "" else sprintf "for (int64_t %s = 0; %s < %s.length; %s++) { %s} " i i m i body
  in
  let scopes : (string * ty) list ref list ref = ref [] in
  (* The function being written: its receiver's and parameters' names and C types, which
     return again gives new values before going back to vex_again, at its top. *)
  let again_receiver : (string * string) option ref = ref None in
  let again_params : (string * string) list ref = ref [] in
  let again_used = ref false in
  (* Every program has them: the test runner and message() use them. *)
  ignore (memory_fn "share" (T_union "Error"));
  ignore (memory_fn "release" (T_union "Error"));
  (* A variable's C name when released: its own, unless an arm hides it (see gen_oneof_match). *)
  let c_names : (string * string) list ref = ref [] in
  (* While an async function is written, [frame] holds its frame's fields, a C type and a
     name each, and [var_names] the field of each of its variables: they live there, not on
     the C stack, so they outlive a pause. [points] counts its resume points, and
     [replaced] gives the C value of an await (or a match) already written before its
     statement, by pause_point. *)
  let frame : (string * string) list ref option ref = ref None in
  let var_names : (string * string) list ref = ref [] in
  let points = ref 0 in
  (* What the frame holds at each of its resume points, as the C code releasing it when the
     program is stopped there (see vex_cancel_frame); [cancel_start], what it holds at its
     start, its parameters, which is also what a round of return again holds. *)
  let cancels : (int * string) list ref = ref [] in
  let cancel_start = ref "" in
  (* Each spawn of a built-in call gets a small async function of its own: vex_spawned_<n>. *)
  let spawned = ref 0 in
  let replaced : (expr * string) list ref = ref [] in
  let var_c x = match List.assoc_opt x !var_names with Some c -> c | None -> "v_" ^ x in
  let frame_field ctype base =
    let fields = Option.get !frame in
    let rec pick k =
      let n = if k = 1 then base else sprintf "%s_%d" base k in
      if List.exists (fun (_, m) -> m = n) !fields then pick (k + 1) else n
    in
    let n = pick 1 in
    fields := !fields @ [ (ctype, n) ];
    "F->" ^ n
  in
  (* A variable declared with its value: a C variable, or in an async function, a field. *)
  let declare ctype x value =
    match !frame with
    | None -> sprintf "%s v_%s = %s; (void)v_%s; " ctype x value x
    | Some _ ->
        let c = frame_field ctype ("v_" ^ x) in
        var_names := (x, c) :: !var_names;
        sprintf "%s = %s; " c value
  in
  (* An arm's variables are its own. *)
  let arm_scope f =
    let saved = !var_names in
    let code = f () in
    var_names := saved;
    code
  in
  (* Leaving the function with v: a C return, or in an async function, its result, before
     going back to the task. *)
  let leave v = match !frame with None -> sprintf "return %s; " v | Some _ -> sprintf "F->base.result = %s; return VEX_DONE; " v in
  let release_var (x, t) = release t (match List.assoc_opt x !c_names with Some c -> c | None -> var_c x) in
  let exit_releases () = String.concat "" (List.concat_map (fun s -> List.rev_map release_var !s) !scopes) in
  (* A new resume point, where the frame holds what the function would release leaving
     now, and [extra]. *)
  let resume_point ?(extra = "") () =
    incr points;
    cancels := (!points, exit_releases () ^ extra) :: !cancels;
    !points
  in
  (* What frees the block of a value of a channel carrying t, the block a Maybe points to. *)
  let opens_socket receiver m = m = "open" && ty_of receiver = websocket_request && not (Hashtbl.mem c.methods_tbl ("WebSocketRequest", m)) in
  let chan_drop t =
    let name = sprintf "vex_chan_drop_%s" (mangle t) in
    if not (Hashtbl.mem made name) then begin
      Hashtbl.add made name ();
      let rel = release (T_maybe t) (sprintf "((%s){ b })" (c_type (T_maybe t))) in
      bprintf prototypes "static void %s(void *b);\n" name;
      bprintf bodies "\nstatic void %s(void *b) {\n  %s\n}\n" name rel
    end;
    name
  in
  (* Whether e, a variable or a field of one, hands its value over: this is its last use, and
     the variable owns it. What an anonymous function is lent, and a variable that an arm
     narrows to one type of its union, are not owned. *)
  let hands_over (e : expr) =
    let rec owned (x : expr) =
      match x.desc with
      | Var n -> List.exists (fun s -> List.mem_assoc n !s) !scopes && not (List.mem_assoc n !c_names)
      | Field (i, _) -> (match ty_of i with T_user _ | T_entry _ -> owned i | _ -> false)
      | _ -> false
    in
    used_last e && owned e
  in
  (* A value just returned by a call: what it holds is its own, and can be taken out. *)
  let rec gen (ret : ty) (e : expr) : string =
    match List.assq_opt e !replaced with
    | Some code -> code
    | None ->
    match e.desc with
    | Method_of _ -> assert false
    | Nothing_value -> "0"
    | Int n ->
        if ty_of e = T_exit_code then Int64.to_string n
        else if n = Int64.min_int then "INT64_MIN"
        else sprintf "INT64_C(%Ld)" n
    | Float (f, _) -> c_float f
    | Decimal_lit (d, s) ->
        sprintf "((vex_Decimal){ %s, %d })" (if d = Int64.min_int then "INT64_MIN" else sprintf "INT64_C(%Ld)" d) s
    | Symbol_lit r -> c_string r
    | Bytes_lit b -> sprintf "vex_bytes_of(%d, %s)" (String.length b) (c_literal b)
    | Text parts -> (
        let c_part = function
          | Lit s -> c_string s
          | Interp it -> (
              let value =
                List.fold_left2 (fun base t f -> field_c base t f) (var_c it.var) it.ipath it.fields
              in
              match it.ity with
              | Some T_integer -> sprintf "vex_integer_to_text(%s)" value
              | Some T_float -> sprintf "vex_float_to_text(%s)" value
              | Some T_decimal -> sprintf "vex_Decimal_to_string(%s)" value
              | Some T_boolean -> sprintf "vex_Boolean_to_string(%s)" value
              | Some (T_contract c) -> sprintf "vex_c_%s_to_string(%s)" c (share (T_contract c) value)
              | Some (T_oneof n) ->
                  let c, _ =
                    List.find
                      (fun (c, _) -> List.mem_assoc "to_string" (Hashtbl.find unions.sigs_of c))
                      (Hashtbl.find unions.decls n).uimplements
                  in
                  let x = fresh () in
                  sprintf "({ vex_U_%s %s = %s; vex_c_%s_to_string((vex_C_%s){ %s.type, %s.value }); })" n x
                    (share (T_oneof n) value) c c x x
              | Some t when declared unions (sub t) <> None ->
                  sprintf "%s(%s)" (method_for (sub t) "to_string") (share (sub t) value)
              | _ -> value)
        in
        (* A part converted to text is new: released once joined. *)
        let converted = function
          | Interp it -> (
              match it.ity with
              | Some (T_integer | T_float | T_decimal | T_boolean | T_contract _ | T_oneof _) -> true
              | Some t -> declared unions (sub t) <> None
              | None -> false)
          | Lit _ -> false
        in
        match parts with
        | [] -> "VEX_TEXT(\"\")"
        | [ Lit s ] -> c_string s
        | _ when List.exists converted parts ->
            let temps = List.map (fun p -> if converted p then Some (fresh ()) else None) parts in
            let decls =
              List.concat
                (List.map2 (fun p t -> match t with Some t -> [ sprintf "const char *%s = %s; " t (c_part p) ] | None -> []) parts temps)
            in
            let args = List.map2 (fun p t -> match t with Some t -> t | None -> c_part p) parts temps in
            let r = fresh () in
            sprintf "({ %sconst char *%s = vex_concat(%d, %s); %s%s; })" (String.concat "" decls) r (List.length parts)
              (String.concat ", " args)
              (String.concat "" (List.filter_map (Option.map (sprintf "vex_release_text(%s); ")) temps))
              r
        | _ ->
            sprintf "vex_concat(%d, %s)" (List.length parts)
              (String.concat ", " (List.map c_part parts)))
    (* A function given to a field or a parameter: the C function, and its values on the
       heap. A function parameter given along is already one. *)
    | Lambda _ when (match e.ty with Some (T_func _) -> true | _ -> false) ->
        let t = ty_of e in
        let setup, call = gen_callback ~heap:true e in
        sprintf "({ %s(%s){ %s }; })" setup (c_type t) (call [])
    | Var name when counted (ty_of e) -> (if hands_over e then hand_over else share) (ty_of e) (var_c name)
    | Var name -> var_c name
    | Widen (inner, n) -> (
        match ty_of inner with
        | T_oneof m ->
            let x = fresh () in
            sprintf "({ vex_U_%s %s = %s; (vex_U_%s){ %s.type, %s.value }; })" m x (gen ret inner) n x x
        | t ->
            need t;
            let b = fresh () in
            sprintf "({ %s *%s = vex_alloc(sizeof *%s); *%s = %s; (vex_U_%s){ %d, %s }; })" (c_type t) b b b (gen ret inner) n
              (type_id (List.hd (type_leaves unions t))) b)
    | Box (inner, cn) when (match ty_of inner with T_oneof _ -> true | _ -> false) ->
        (* A union's value already knows its type, by the same number as a contract's. *)
        let m = match ty_of inner with T_oneof m -> m | _ -> assert false in
        let x = fresh () in
        sprintf "({ vex_U_%s %s = %s; (vex_C_%s){ %s.type, %s.value }; })" m x (gen ret inner) cn x x
    | Box (inner, cn) ->
        let t = ty_of inner in
        let n = match t with T_user (n, _) | T_error n | T_enum n -> n | _ -> assert false in
        let b = fresh () in
        sprintf "({ %s *%s = vex_alloc(sizeof *%s); *%s = %s; (vex_C_%s){ %d, %s }; })" (c_type t) b b b (gen ret inner) cn
          (type_id n) b
    | Field (inner, f) ->
        (* The record is only looked at: a variable or a field of one is read in place, and a
           record made for this read is released once the field is taken out. *)
        let rec place (x : expr) =
          match x.desc with
          | Var name -> Some (var_c name)
          | Field (i, g) -> Option.map (fun b -> field_c b (ty_of i) g) (place i)
          | _ -> None
        in
        let t = ty_of e and it = ty_of inner in
        (match place inner with
         | Some b -> (if hands_over e then hand_over else share) t (field_c b it f)
         | None when counted it ->
             let x = fresh () and r = fresh () in
             sprintf "({ %s %s = %s; %s %s = %s; %s%s; })" (c_type it) x (gen ret inner) (c_type t) r
               (share t (field_c x it f)) (release it x) r
         | None -> share t (field_c (gen ret inner) it f))
    | Construct (name, args) -> gen_record ret e name args
    | Call ("Test", args) ->
        let value n = (List.find (fun a -> a.arg_name = n) args).value in
        let name = fresh () in
        let setup, call = gen_callback ~heap:true (value "run") in
        let fields =
          match (value "run").desc with
          | Lambda { l_async = true; _ } ->
              (* call gives "function, values": an async test is started, not run. *)
              let c = call [] in
              let k = String.index c ',' in
              sprintf ".name = %s, .start = %s, .env =%s" name (String.sub c 0 k) (String.sub c (k + 1) (String.length c - k - 1))
          | _ -> sprintf "%s, %s" name (call [])
        in
        sprintf "({ const char *%s = %s; %s(vex_Test){ %s }; })" name (gen ret (value "name")) setup fields
    | Call (("Entry" | "[entry]"), args) ->
        let t = ty_of e in
        let k, v = match t with T_entry (k, v) -> (k, v) | _ -> assert false in
        (* Arguments in written order, then the entry. *)
        let temps = List.map (fun a -> (a.arg_name, fresh (), a.value)) args in
        let decls =
          List.map (fun (n, tmp, value) -> sprintf "%s %s = %s; " (c_type (if n = "key" then k else v)) tmp (gen ret value)) temps
        in
        let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
        sprintf "({ %s(%s){ %s, %s }; })" (String.concat "" decls) (c_type t) (tmp "key") (tmp "value")
    | Empty_set _ -> (
        match sub (ty_of e) with
        | T_set t ->
            let hash, equals = map_key_fns t in
            sprintf "vex_map_build(0, NULL, NULL, sizeof(%s), 0, %s, %s)" (c_type t) hash equals
        | T_map (k, v) ->
            let hash, equals = map_key_fns k in
            sprintf "vex_map_build(0, NULL, NULL, sizeof(%s), sizeof(%s), %s, %s)" (c_type k) (c_type v) hash equals
        | T_list _ as t -> sprintf "((%s){ 0, vex_alloc(0) })" (c_type t)
        | _ -> assert false)
    | Call ("[map]", [ a ]) ->
        let k, v = match ty_of e with T_map (k, v) -> (k, v) | _ -> assert false in
        let l = fresh () in
        need (T_list (T_entry (k, v)));
        let lt = T_list (T_entry (k, v)) and m = fresh () in
        sprintf "({ %s %s = %s; vex_Map %s = ({ %s; }); %s%s%s; })" (c_type lt) l (gen ret a.value) m (map_of_entries l k v)
          (own_map m k (Some v)) (release lt l) m
    (* A path, a file and a folder are each the path's text. *)
    | Call ("Path", [ a ]) -> gen ret a.value
    | Call (("File" | "Directory"), [ a ]) -> gen ret a.value
    (* A quantity written in the code was checked while compiling: the value itself. *)
    | Call ((("Duration" | "FileSize") as n), args) ->
        let arg f = (List.find (fun a -> a.arg_name = f) args).value in
        if is_result (ty_of e) then gen_call ret (sprintf "vex_%s_of" n) [] [ ("value", T_integer); ("unit", T_enum (n ^ "Unit")) ] args
        else sprintf "((vex_%s){ %s, %s })" n (gen ret (arg "value")) (gen ret (arg "unit"))
    (* HTTP values: their arguments in written order, given to the runtime, which keeps them. *)
    | Call ("HttpServer", args) ->
        gen_call ret "vex_http_server" [] [ ("port", T_integer); ("max_body_size", T_file_size); ("header_timeout", T_duration); ("stop_timeout", T_duration) ] args
    | Call ("HttpRequest", args) ->
        gen_call ret "vex_http_request_new" [] [ ("method", T_enum "HttpMethod"); ("url", T_string); ("body", T_bytes) ] args
    | Call ("Stop", []) -> "vex_http_stop_new(0)"
    | Call ("WebSocketRoom", [ { value = { desc = Int n; _ }; _ } ]) -> sprintf "vex_ws_room_new(%LdLL)" n
    | Call (name, args) when is_upper name.[0] -> (
        match Hashtbl.find_opt c.ctors name with
        | Some (f, param_tys, cret) ->
            let call =
              gen_call ret (callee f ("vex_new_" ^ name) e) [] (params_for f param_tys e) args
            in
            (* Proved valid at compile time: take the value out of the Result. *)
            if is_result cret && not (is_result (ty_of e)) then sprintf "(%s).value" call else call
        | None -> gen_record ret e name args)
    (* A function parameter: called with the values it was created among. *)
    | Call (name, args) ->
        gen_call ~borrow:true ret (var_c name ^ ".fn") [ ("", var_c name ^ ".env") ] (Hashtbl.find parameter_calls e.pos) args
    | Static (n, m, args) when Hashtbl.mem c.statics (n, m) ->
        let f, param_tys, _ = Hashtbl.find c.statics (n, m) in
        gen_call ret (callee f (sprintf "vex_s_%s_%s" n m) e) [] (params_for f param_tys e) args
    (* A new channel: its receiving end. *)
    | Static_of (_, "", Some [ { value = { desc = Int n; _ }; _ } ]) ->
        let t = match sub (ty_of e) with T_channel t -> t | _ -> assert false in
        sprintf "vex_chan_new(%LdLL, %s)" n (chan_drop t)
    | Static_of (_, m, args) ->
        let n = match e.desc with Static_of (te, _, _) -> te.tname | _ -> assert false in
        let f, param_tys, _ = Hashtbl.find c.statics (n, m) in
        gen_call ret (callee f "" e) [] (params_for f param_tys e) (Option.get args)
    | Static ("Output", "log", [ a ]) -> gen_call ~borrow:true ret "vex_output_log" [] [ (a.arg_name, T_string) ] [ a ]
    | Static ("Random", (("integer" | "decimal") as m), args) ->
        (* The arguments in written order, then passed as minimum, maximum (and scale). *)
        let temps = List.map (fun a -> (a.arg_name, fresh (), a.value)) args in
        let decls = List.map (fun (_, tmp, v) -> sprintf "%s %s = %s; " (c_type (ty_of v)) tmp (gen ret v)) temps in
        let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
        let passed = List.map tmp (if m = "decimal" then [ "minimum"; "maximum"; "scale" ] else [ "minimum"; "maximum" ]) in
        sprintf "({ %svex_random_%s(%s); })" (String.concat "" decls) m (String.concat ", " passed)
    | Static ("Random", "boolean", []) -> "((int)(vex_random_u64() & 1))"
    | Static ("Input", "line", []) -> "vex_input_line()"
    (* Clock.sleep waited at its statement's pause point (see pause_point). *)
    | Static ("Clock", "sleep", [ _ ]) -> "0"
    | Static ("Input", "lines", []) -> "vex_input_lines()"
    | Static ("Random", "bytes", [ a ]) -> sprintf "vex_random_bytes(%s)" (gen ret a.value)
    | Static ("Random", "pick", [ a ]) ->
        let lt = ty_of a.value in
        let item = match lt with T_list t -> t | _ -> assert false in
        let l = fresh () and r = fresh () in
        sprintf "({ %s %s = %s; %s %s = { 0 }; if (%s.length) %s.value = %s; %s%s; })"
          (c_type lt) l (gen ret a.value) (c_type (ty_of e)) r l r
          (boxed item (sprintf "((%s *)%s.items)[vex_random_below((uint64_t)%s.length)]" (c_type item) l l))
          (release lt l) r
    | Static ("Random", "shuffle", [ a ]) ->
        (* Fisher-Yates on a copy: every order is as likely. *)
        let lt = ty_of a.value in
        let item = match lt with T_list t -> t | _ -> assert false in
        let it = c_type item in
        let l = fresh () and b = fresh () and i = fresh () and j = fresh () and x = fresh () and r = fresh () in
        sprintf
          "({ %s %s = %s; %s *%s = %s; \
           for (int64_t %s = %s.length - 1; %s > 0; %s--) { int64_t %s = (int64_t)vex_random_below((uint64_t)%s + 1); %s %s = %s[%s]; %s[%s] = %s[%s]; %s[%s] = %s; } \
           %s %s = { %s.length, %s }; %s%s; })"
          (c_type lt) l (gen ret a.value) it b (copied item (l ^ ".length") (l ^ ".items"))
          i l i i j i it x b i b i b j b j x
          (c_type lt) r l b (release lt l) r
    | Static ("Symbol", "from_codes", [ a ]) ->
        let l = fresh () and r = fresh () in
        sprintf "({ vex_List_Integer %s = %s; __auto_type %s = vex_Symbol_from_codes(%s); %s%s; })" l (gen ret a.value) r l
          (release (T_list T_integer) l) r
    | Static ("Path", "from_parts", [ a ]) ->
        let l = fresh () and r = fresh () in
        sprintf "({ vex_List_String %s = %s; __auto_type %s = vex_path_from_parts(%s.length, (const char **)%s.items); %s%s; })" l
          (gen ret a.value) r l l (release (T_list T_string) l) r
    | Static ("Bytes", "from_integers", [ a ]) ->
        let l = fresh () and r = fresh () in
        sprintf "({ vex_List_Integer %s = %s; __auto_type %s = vex_Bytes_from_integers(%s); %s%s; })" l (gen ret a.value) r l
          (release (T_list T_integer) l) r
    | Static ("Test", "run", [ a ]) ->
        test_runner ();
        sprintf "vex_test_run(%s)" (gen ret a.value)
    | Static ("Assert", "equal", args) when (match ty_of (List.hd args).value with T_duration | T_enum _ | T_user _ | T_oneof _ | T_list _ | T_maybe _ | T_map _ | T_entry _ | T_set _ -> true | _ -> false) ->
        let t = ty_of (List.hd args).value in
        (* The arguments in written order; the message shows the expected value first. *)
        let temps = List.map (fun a -> (a.arg_name, fresh ())) args in
        let decls = List.map (fun a -> sprintf "%s %s = %s; " (c_type t) (List.assoc a.arg_name temps) (gen ret a.value)) args in
        let actual = List.assoc "actual" temps and expected = List.assoc "expected" temps in
        let r = fresh () and se = fresh () and sa = fresh () and msg = fresh () in
        sprintf "({ %sResult_Nothing_Error %s; if (%s) %s = vex_assertion(1, 0); else { const char *%s = %s, *%s = %s; const char *%s = vex_concat(5, \"Expected \", %s, \", but got \", %s, \".\"); vex_release_text(%s); vex_release_text(%s); %s = vex_assertion(0, %s); } %s%s%s; })"
          (String.concat "" decls) r (eq t actual expected) r se (show t expected) sa (show t actual) msg se sa se sa r msg
          (release t actual) (release t expected) r
    | Static ("Assert", m, args) ->
        (* The arguments, in written order, then passed in parameter order. *)
        let params = match m with "equal" -> [ "actual"; "expected" ] | "fail" -> [ "message" ] | _ -> [ "value" ] in
        let temps = List.map (fun a -> (a.arg_name, fresh (), a.value)) args in
        let decls = List.map (fun (_, tmp, v) -> sprintf "%s %s = %s; " (c_type (ty_of v)) tmp (gen ret v)) temps in
        let passed = List.map (fun pn -> let _, tmp, _ = List.find (fun (n, _, _) -> n = pn) temps in tmp) params in
        let fn =
          match m with
          | "equal" ->
              let _, _, v = List.hd temps in
              "vex_assert_equal_" ^ mangle (ty_of v)
          | _ -> "vex_assert_" ^ m
        in
        let releases =
          if m = "fail" then ""
          else String.concat "" (List.map (fun (_, tmp, v) -> release (ty_of v) tmp) temps)
        in
        if releases = "" then sprintf "({ %s%s(%s); })" (String.concat "" decls) fn (String.concat ", " passed)
        else
          let r = fresh () in
          sprintf "({ %s__auto_type %s = %s(%s); %s%s; })" (String.concat "" decls) r fn (String.concat ", " passed) releases r
    | Static ("Stop", "on_signal", []) -> "vex_http_stop_new(1)"
    | Static ("HttpResponse", "text", args) ->
        gen_call ret "vex_http_response_text" [] [ ("status", T_enum "HttpStatus"); ("content", T_string) ] args
    | Static ("HttpResponse", "html", args) ->
        gen_call ret "vex_http_response_html" [] [ ("status", T_enum "HttpStatus"); ("content", T_string) ] args
    | Static ("HttpResponse", "bytes", args) ->
        gen_call ret "vex_http_response_bytes" [] [ ("status", T_enum "HttpStatus"); ("content", T_bytes); ("content_type", T_string) ] args
    | Static ("HttpResponse", "websocket", args) ->
        gen_call ret "vex_http_response_websocket" [] [ ("origins", T_list T_string); ("max_message_size", T_file_size); ("ping_every", T_duration); ("handler", websocket_handler) ] args
    | Static ("HttpResponse", "json", args) ->
        (* The status, then the value, written as JSON like to_json(). *)
        let status = List.find (fun a -> a.arg_name = "status") args and value = List.find (fun a -> a.arg_name = "content") args in
        let t = ty_of value.value in
        let st = fresh () and x = fresh () and o = fresh () in
        let first, second =
          let s = sprintf "vex_E_HttpStatus %s = %s; " st (gen ret status.value) and v = sprintf "%s %s = %s; " (c_type t) x (gen ret value.value) in
          if (List.hd args).arg_name = "status" then (s, v) else (v, s)
        in
        sprintf "({ %s%svex_JsonOut %s = { 0, 0, 0 }; %s(&%s, %s); %svex_http_response_json(%s, vex_out_done(&%s)); })" first second o
          (json_writer t) o x (release t x) st o
    | Static _ -> assert false
    | Method (receiver, "to_json", []) ->
        let t = ty_of receiver and x = fresh () and o = fresh () in
        sprintf "({ %s %s = %s; vex_JsonOut %s = { 0, 0, 0 }; %s(&%s, %s); %svex_out_done(&%s); })" (c_type t) x (gen ret receiver) o
          (json_writer t) o x (release t x) o
    | Method (receiver, "parse_json", []) when sub (ty_of receiver) = T_string ->
        let rt = sub (ty_of e) in
        let t = match rt with T_result (t, _) -> t | _ -> assert false in
        let x = fresh () and r = fresh () and j = fresh () and er = fresh () and root = fresh () and v = fresh () in
        sprintf
          "({ const char *%s = %s; %s %s; vex_Json %s; VexError %s; if (!vex_json_parse(%s, &%s, &%s)) %s = (%s){ .ok = 0, .error = %s }; else { vex_JsonPath %s = { 0, 0, -1 }; %s %s; if (%s(&%s, &%s, &%s, &%s)) %s = (%s){ .ok = 1, .value = %s }; else %s = (%s){ .ok = 0, .error = %s }; vex_json_free(&%s); } vex_release_text(%s); %s; })"
          x (gen ret receiver) (c_type rt) r j er x j er r (c_type rt) er root (c_type t) v (json_reader t) j root v er r (c_type rt) v r
          (c_type rt) er j x r
    (* request.json<Book>(): the body as a text, then read like parse_json. *)
    | Method (receiver, "json", []) when (match sub (ty_of receiver) with T_http_request | T_http_response -> true | _ -> false) ->
        let ht = sub (ty_of receiver) and rt = sub (ty_of e) in
        let t = match rt with T_result (t, _) -> t | _ -> assert false in
        let q = fresh () and x = fresh () and r = fresh () and j = fresh () and er = fresh () and root = fresh () and v = fresh () in
        sprintf
          "({ %s %s = %s; %s %s; vex_Json %s; VexError %s; const char *%s = vex_http_json_text(%s->headers, %s->body, &%s); %sif (!%s) %s = (%s){ .ok = 0, .error = %s }; else { if (!vex_json_parse(%s, &%s, &%s)) %s = (%s){ .ok = 0, .error = %s }; else { vex_JsonPath %s = { 0, 0, -1 }; %s %s; if (%s(&%s, &%s, &%s, &%s)) %s = (%s){ .ok = 1, .value = %s }; else %s = (%s){ .ok = 0, .error = %s }; vex_json_free(&%s); } vex_release_text(%s); } %s; })"
          (c_type ht) q (gen ret receiver) (c_type rt) r j er x q q er (release ht q) x r (c_type rt) er x j er r (c_type rt) er root (c_type t) v
          (json_reader t) j root v er r (c_type rt) v r (c_type rt) er j x r
    | Method (receiver, "equals", [ a ]) when (match ty_of receiver with T_enum _ | T_user _ | T_oneof _ | T_list _ | T_map _ | T_entry _ | T_set _ -> true | _ -> false) ->
        let t = ty_of receiver and x = fresh () and y = fresh () and r = fresh () in
        sprintf "({ %s %s = %s; %s %s = %s; int %s = %s; %s%s%s; })" (c_type t) x (gen ret receiver) (c_type t) y (gen ret a.value) r
          (eq t x y) (release t x) (release t y) r
    (* Channels: sender() borrows the receiving end; send and receive start a frame of the
       runtime, owning the channel and the value (see Channels in the runtime). *)
    | Method (receiver, "sender", []) when (match sub (ty_of receiver) with T_channel _ -> true | _ -> false) ->
        let x = fresh () and r = fresh () in
        sprintf "({ vex_ChanEnd *%s = %s; vex_Chan *%s = vex_chan_sender(%s); vex_chan_end_release(%s); %s; })" x (gen ret receiver) r x x r
    | Method (receiver, "receive", [ w ]) when (match sub (ty_of receiver) with T_channel _ -> true | _ -> false) ->
        let t = match sub (ty_of receiver) with T_channel t -> t | _ -> assert false in
        let x = fresh () in
        sprintf "({ vex_ChanEnd *%s = %s; vex_chan_receive(%s, %s, vex_Duration_total(%s)); })" x (gen ret receiver) x (chan_drop t) (gen ret w.value)
    | Method (receiver, "send", args) when (match sub (ty_of receiver) with T_sender _ -> true | _ -> false) ->
        let t = match sub (ty_of receiver) with T_sender t -> t | _ -> assert false in
        let x = fresh () and b = fresh () and w = fresh () in
        (* The arguments in written order, then the value goes in its block. *)
        let temps = List.map (fun a -> (a.arg_name, fresh (), a.value)) args in
        let decls = List.map (fun (_, tmp, v) -> sprintf "%s %s = %s; " (c_type (ty_of v)) tmp (gen ret v)) temps in
        let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
        sprintf "({ vex_Chan *%s = %s; %s%s *%s = vex_alloc(sizeof(%s)); *%s = %s; int64_t %s = vex_Duration_total(%s); vex_chan_send(%s, %s, %s); })" x (gen ret receiver)
          (String.concat "" decls) (c_type t) b (c_type t) b (tmp "value") w (tmp "within") x b w
    | Method (receiver, m, args) when (match ty_of receiver with T_list _ -> true | _ -> false) ->
        gen_list_method ret e receiver m args
    | Method (receiver, m, args) when (match ty_of receiver with T_map _ -> true | _ -> false) ->
        gen_map_method ret receiver m args
    | Method (receiver, m, args) when (match ty_of receiver with T_set _ -> true | _ -> false) ->
        gen_set_method ret receiver m args
    (* A field holding a function: called with the values it was created among. *)
    | Method (receiver, m, args)
      when (match ty_of receiver with
            | (T_user (n, _) | T_error n) when not (Hashtbl.mem c.methods_tbl (n, m)) -> (
                match List.assoc_opt m (Option.value ~default:[] (Hashtbl.find_opt unions.fields_of n)) with
                | Some (T_func _) -> true
                | _ -> false)
            | _ -> false) ->
        let rt = ty_of receiver in
        let ft =
          match rt with
          | T_user (n, args) -> List.assoc m (fields_of_t unions n args)
          | T_error n -> List.assoc m (Hashtbl.find unions.fields_of n)
          | _ -> assert false
        in
        let params = match ft with T_func (_, params, _) -> params | _ -> assert false in
        let r = fresh () and f = fresh () in
        let first =
          ( sprintf "%s %s = %s; %s %s = %s; " (c_type rt) r (gen ret receiver) (c_type ft) f (field_c r rt m),
            f ^ ".env" )
        in
        gen_call ~borrow:true ~after:(release rt r) ret (f ^ ".fn") [ first ] params args
    | Method (receiver, "code", []) when ty_of receiver = T_enum "HttpStatus" -> sprintf "vex_HttpStatus_code(%s)" (gen ret receiver)
    | Method (receiver, "message", []) when is_error (ty_of receiver) && declared unions (ty_of receiver) = None ->
        let x = fresh () and r = fresh () in
        sprintf "({ VexError %s = %s; const char *%s = vex_error_message(%s); %s%s; })" x (gen ret receiver) r x
          (release (ty_of receiver) x) r
    (* A WebSocket's client: what the handler gives has any type, so the runtime is told
       where the handler's frame holds it, and how to release it. *)
    | Method (receiver, "open", args) when opens_socket receiver "open" ->
        let t = match ty_of e with T_async (T_result (t, _)) | T_result (t, _) -> sub t | _ -> assert false in
        let handler = T_func (true, [ ("socket", T_web_socket) ], t) in
        need handler;
        let name = "vex_ws_open_" ^ mangle t in
        if not (Hashtbl.mem made name) then begin
          Hashtbl.add made name ();
          let view = async_view t and drop = chan_drop t in
          bprintf bodies
            "\nstatic vex_Frame *%s(%s r, vex_Duration within, %s h) {\n  return vex_ws_open(r.f_url, vex_FileSize_total(r.f_max_message_size), vex_Duration_total(r.f_ping_every), vex_Duration_total(within), h.fn, h.env, __builtin_offsetof(%s, result), sizeof(%s), %s);\n}\n"
            name (c_type websocket_request) (c_type handler) view (c_type t) drop;
          bprintf prototypes "static vex_Frame *%s(%s r, vex_Duration within, %s h);\n" name (c_type websocket_request) (c_type handler)
        end;
        let r = fresh () in
        gen_call ~borrow:true ~after:(release websocket_request r) ret name
          [ (sprintf "%s %s = %s; " (c_type websocket_request) r (gen ret receiver), r) ]
          [ ("within", T_duration); ("handler", handler) ] args
    | Method (receiver, m, args) ->
        (* The receiver, then the arguments, are evaluated in written order. *)
        let rt = ty_of receiver in
        let rtmp = fresh () in
        let first = (sprintf "%s %s = %s; " (c_type rt) rtmp (gen ret receiver), rtmp) in
        (match owner_of_method unions c.methods_tbl rt m with
         | None when (match rt with T_contract _ -> true | _ -> false) ->
             let n = match rt with T_contract n -> n | _ -> assert false in
             let _, params, _ = List.assoc m (Hashtbl.find unions.sigs_of n) in
             gen_call ret (sprintf "vex_c_%s_%s" n m) [ first ] params args
         | Some n ->
             let f, param_tys, _ = Hashtbl.find c.methods_tbl (n, m) in
             gen_call ret (callee f (sprintf "vex_m_%s_%s" n m) e) [ first ] (params_for f param_tys e) args
         | None ->
             let _, _, params, _ = List.find (fun (r, name, _, _) -> r = rt && name = m) methods in
             let first, after =
               match receiver.desc with
               | Var x when counted rt -> (("", var_c x), "")
               | _ when counted rt -> (first, release rt rtmp)
               | _ -> (first, "")
             in
             gen_call ~borrow:true ~after ret (sprintf "vex_%s_%s" (mangle rt) m) [ first ] params args)
    | Variant ("Boolean", v, _) -> if v = "True" then "1" else "0"
    | Variant (n, v, None) when Hashtbl.mem unions.enums n -> sprintf "((%s){ %d })" (c_type (ty_of e)) (variant_tag unions n v)
    | Variant ("Maybe", "Some", Some p) ->
        let t = match ty_of e with T_maybe t -> t | _ -> assert false in
        let b = fresh () in
        sprintf "({ %s *%s = vex_alloc(sizeof(%s)); *%s = %s; (%s){ %s }; })" (c_type t) b (c_type t) b (gen ret p)
          (c_type (ty_of e)) b
    | Variant ("Maybe", _, _) -> sprintf "((%s){ 0 })" (c_type (ty_of e))
    | Variant (_, "Ok", payload) ->
        let value = match payload with Some p -> gen ret p | None -> "0" in
        sprintf "((%s){ .ok = 1, .value = %s })" (c_type (ty_of e)) value
    | Variant (_, _, Some p) ->
        sprintf "((%s){ .ok = 0, .error = %s })" (c_type (ty_of e)) (gen ret p)
    | Variant _ -> assert false
    | List_lit items ->
        let item = match ty_of e with T_list t -> t | _ -> assert false in
        let it = c_type item in
        let a = fresh () in
        sprintf "({ %s *%s = vex_alloc(%d * sizeof(%s)); %s(%s){ %d, %s }; })" it a (List.length items) it
          (String.concat "" (List.mapi (fun i x -> sprintf "%s[%d] = %s; " a i (gen ret x)) items))
          (c_type (ty_of e)) (List.length items) a
    | Lambda _ -> assert false
    | Await inner -> gen ret inner
    (* A channel's frame gives its result in its own layout: it is spawned like a built-in. *)
    | Spawn ({ desc = Method (r, ("receive" | "send"), _); _ } as call)
      when (match sub (ty_of r) with T_channel _ | T_sender _ -> true | _ -> false) ->
        spawn_builtin ret call
    | Spawn ({ desc = Method (r, "open", _); _ } as call) when opens_socket r "open" -> spawn_builtin ret call
    | Spawn call when frame_call call -> sprintf "vex_spawn(%s)" (gen ret call)
    | Spawn call -> spawn_builtin ret call
    (* Only the value of a return, written by gen_stmt. *)
    | Again _ -> assert false
    | Try inner ->
        let it = ty_of inner in
        need ret;
        let tmp = fresh () in
        (* The Result is owned: its value moves out. *)
        let value = tmp ^ ".value" in
        sprintf "({ %s %s = %s; if (!%s.ok) { %s%s} %s; })"
          (c_type it) tmp (gen ret inner) tmp (exit_releases ()) (leave (sprintf "(%s){ .ok = 0, .error = %s.error }" (c_type ret) tmp)) value
    | Match _ -> gen_match ret e
  (* A match is a value, "({ ... })"; with [into], a C block storing its value there
     instead, since an async function cannot resume inside a value (see pause_point). *)
  and gen_match ?into ret e =
    match e.desc with
    | Match (scrutinee, arms) ->
        let st = ty_of scrutinee and rt = ty_of e in
        if is_error st then gen_error_match ?into ret scrutinee arms st rt
        else if (match st with T_oneof _ -> true | _ -> false) then gen_oneof_match ?into ret scrutinee arms st rt
        else if st = T_boolean then begin
          let s = fresh () and r = result_var into in
          let branch v = arm_scope @@ fun () ->
            let a = List.find (fun a -> a.pattern = P_variant ("Boolean", v)) arms in
            gen_arm ret r a.body
          in
          let pre = sprintf "int %s = %s; " s (gen ret scrutinee) in
          let yes = branch "True" in
          let no = branch "False" in
          finish_match into pre rt r (sprintf "if (%s) { %s } else { %s }" s yes no)
        end
        else if (match st with T_enum _ -> true | _ -> false) then begin
          let n = match st with T_enum n -> n | _ -> assert false in
          let s = fresh () and r = result_var into in
          let count = List.length arms in
          let branches =
            List.mapi
              (fun i a -> arm_scope @@ fun () ->
                let v = match a.pattern with P_variant (_, v) -> v | P_type _ -> assert false in
                let body = sprintf "{ %s }" (gen_arm ret r a.body) in
                if i = count - 1 then (if i = 0 then body else " else " ^ body)
                else sprintf "%sif (%s.tag == %d) %s" (if i = 0 then "" else " else ") s (variant_tag unions n v) body)
              arms
          in
          finish_match into (sprintf "%s %s = %s; " (c_type st) s (gen ret scrutinee)) rt r (String.concat "" branches)
        end
        else if (match st with T_maybe _ -> true | _ -> false) then begin
          let t = match st with T_maybe t -> t | _ -> assert false in
          let s = fresh () and r = result_var into in
          let value, done_ = scrutinee_of ret scrutinee in
          let branch variant = arm_scope @@ fun () ->
            let a = List.find (fun a -> a.pattern = P_variant ("Maybe", variant)) arms in
            let bind, owned =
              match a.binding with
              | Some (b, _, _) when counted t ->
                  (declare (c_type t) b (share t (sprintf "*(%s *)%s.value" (c_type t) s)), [ (b, t) ])
              | Some (b, _, _) -> (declare (c_type t) b (sprintf "*(%s *)%s.value" (c_type t) s), [])
              | None -> ("", [])
            in
            bind ^ done_ s ^ gen_arm ~owned ret r a.body
          in
          let some = branch "Some" in
          let none = branch "None" in
          finish_match into (sprintf "%s %s = %s; " (c_type st) s value) rt r
            (sprintf "if (%s.value) { %s } else { %s }" s some none)
        end
        else
        let ok_ty, err_ty = match st with T_result (v, er) -> (v, er) | _ -> assert false in
        let s = fresh () and r = result_var into in
        let value, done_ = scrutinee_of ret scrutinee in
        let branch variant = arm_scope @@ fun () ->
          let a = List.find (fun a -> a.pattern = P_variant ("Result", variant)) arms in
          let bind, owned =
            match a.binding with
            | None -> ("", [])
            | Some (b, _, _) ->
                let field, t = if variant = "Ok" then ("value", ok_ty) else ("error", err_ty) in
                let v = sprintf "%s.%s" s field in
                if counted t then (declare (c_type t) b (share t v), [ (b, t) ])
                else (declare (c_type t) b v, [])
          in
          bind ^ done_ s ^ gen_arm ~owned ret r a.body
        in
        let ok = branch "Ok" in
        let error = branch "Error" in
        finish_match into (sprintf "%s %s = %s; " (c_type st) s value) rt r
          (sprintf "if (%s.ok) { %s } else { %s }" s ok error)
    | _ -> assert false
  and result_var into = match into with Some lv -> lv | None -> fresh ()
  and finish_match into pre rt r branches =
    match into with
    | None -> sprintf "({ %s%s %s; %s %s; })" pre (c_type rt) r branches r
    | Some _ -> sprintf "{ %s%s } " pre branches
  (* The value a match looks at: a variable, or a field of one, in place; any other value is
     owned, and released once its arm has taken its own share out of it. *)
  and scrutinee_of ret (x : expr) =
    let rec place (x : expr) =
      match x.desc with
      | Var name -> Some (var_c name)
      | Field (i, g) -> Option.map (fun b -> field_c b (ty_of i) g) (place i)
      | _ -> None
    in
    match place x with
    | Some p -> (p, fun _ -> "")
    | None -> (gen ret x, fun s -> release (ty_of x) s)
  (* An anonymous function, ready to call: the code that prepares it, and how to call it
     on C expressions. It becomes a C function of its own, given the values it uses
     through a struct. With [heap], for a Test, a field or a parameter, those values go
     on the heap, since the function outlives this code. *)
  and gen_callback ?(heap = false) ?(gives_last = false) (f : expr) : string * (string list -> string) =
    match f.desc with
    | Lambda l ->
        let id = fresh () in
        let ret = resolve unions l.l_ret in
        need ret;
        List.iter (fun (_, t) -> need t) l.l_captures;
        let param_tys = List.map (fun (_, _, te) -> resolve unions te) l.l_params in
        List.iter need param_tys;
        (* With [gives_last], the last parameter is given, not lent: the function owns it. *)
        let given =
          if not gives_last then []
          else
            let n, _, _ = List.nth l.l_params (List.length l.l_params - 1) and t = List.nth param_tys (List.length param_tys - 1) in
            if counted t then [ (n, t) ] else []
        in
        let env_t = id ^ "_env" in
        (* First, how to release the values it holds: any stored function is released alike. *)
        bprintf structs "typedef struct { void (*vex_drop)(void *); %s} %s;\n"
          (String.concat "" (List.map (fun (n, t) -> sprintf "%s c_%s; " (c_type t) n) l.l_captures))
          env_t;
        let params =
          "void *vex_envp" ^ String.concat "" (List.map2 (fun (n, _, _) t -> sprintf ", %s v_%s" (c_type t) n) l.l_params param_tys)
        in
        let prelude = sprintf "  %s *vex_env = vex_envp;\n  (void)vex_env;\n" env_t in
        if l.l_async then begin
          (* Its frame keeps its own share of what it is given, since the caller only lends
             it, and may be done with it before the function ends. *)
          let inputs =
            List.map2 (fun (n, _, _) t -> (n, t, if List.mem_assoc n given then "v_" ^ n else share t ("v_" ^ n))) l.l_params param_tys
            @ List.map (fun (n, t) -> (n, t, share t ("vex_env->c_" ^ n))) l.l_captures
          in
          let owned = List.filter_map (fun (n, t, _) -> if counted t then Some (n, t) else None) inputs in
          async_function ~prelude id params ret (List.map (fun (n, t, v) -> (n, t, v)) inputs) owned l.l_body
        end
        else begin
          let sig_ = sprintf "static %s %s(%s)" (c_type ret) id params in
          bprintf prototypes "%s;\n" sig_;
          let unpack =
            String.concat ""
              (List.map (fun (n, t) -> sprintf "  %s v_%s = vex_env->c_%s; (void)v_%s;\n" (c_type t) n n n) l.l_captures)
          in
          (* Its own function: the blocks being written around it are not its own, nor is the
             frame of an async function around it. *)
          let outer = (!scopes, !frame, !var_names, !c_names, !replaced) in
          scopes := [];
          frame := None;
          var_names := [];
          c_names := [];
          replaced := [];
          let body = gen_stmts ~owned:given ret l.l_body in
          let sc, fr, vn, cn, rp = outer in
          scopes := sc;
          frame := fr;
          var_names := vn;
          c_names := cn;
          replaced := rp;
          bprintf bodies "\n%s {\n%s%s%s}\n" sig_ prelude unpack body
        end;
        let env_v = fresh () in
        let init =
          if l.l_captures = [] then "0"
          else if heap then
            sprintf ".vex_drop = %s_drop, %s" id
              (String.concat ", " (List.map (fun (n, t) -> sprintf ".c_%s = %s" n (share t (var_c n))) l.l_captures))
          else
            String.concat ", "
              (List.map
                 (fun (n, t) -> if heap then sprintf ".c_%s = %s" n (share t (var_c n)) else sprintf ".c_%s = %s" n (var_c n))
                 l.l_captures)
        in
        (* A stored function outlives this code, so its values go on the heap. *)
        if heap then begin
          bprintf prototypes "static void %s_drop(void *vex_p);\n" id;
          bprintf bodies "\nstatic void %s_drop(void *vex_p) {\n  %s *vex_e = vex_p;\n  (void)vex_e;\n%s}\n" id env_t
            (String.concat "" (List.map (fun (n, t) -> "  " ^ release t ("vex_e->c_" ^ n) ^ "\n") l.l_captures));
          let init = if l.l_captures = [] then sprintf ".vex_drop = %s_drop" id else init in
          ( sprintf "%s *%s = vex_alloc(sizeof *%s); *%s = (%s){ %s }; " env_t env_v env_v env_v env_t init,
            fun _ -> sprintf "%s, %s" id env_v )
        end
        else
        ( sprintf "%s %s = { %s }; " env_t env_v init,
          fun xs -> sprintf "%s(&%s%s)" id env_v (String.concat "" (List.map (fun x -> ", " ^ x) xs)) )
    | _ -> assert false
  (* The functions of a List. The receiver, then the arguments, are evaluated in written order. *)
  (* A map from the C list of entries l: their keys and values side by side, then the map. *)
  and map_of_entries l k v =
    let et = T_entry (k, v) in
    need et;
    let ks = fresh () and vs = fresh () and i = fresh () and m = fresh () in
    let hash, equals = map_key_fns k in
    sprintf
      "%s *%s = vex_alloc(%s.length * sizeof(%s)); %s *%s = vex_alloc(%s.length * sizeof(%s)); for (int64_t %s = 0; %s < %s.length; %s++) { %s[%s] = ((%s *)%s.items)[%s].f_key; %s[%s] = ((%s *)%s.items)[%s].f_value; } vex_Map %s = vex_map_build(%s.length, %s, %s, sizeof(%s), sizeof(%s), %s, %s); vex_free(%s); vex_free(%s); %s"
      (c_type k) ks l (c_type k) (c_type v) vs l (c_type v) i i l i ks i (c_type et) l i vs i (c_type et) l i m l ks vs
      (c_type k) (c_type v) hash equals ks vs m
  (* Statements putting key, and value for a map, in the map m, C variables that are all used
     up. A map nothing else uses is changed in place, and any other is copied first: either
     way, m is then the new map. A key that is there keeps its place, with the new value. *)
  and map_put m k v key value =
    let kt = c_type k and hash, equals = map_key_fns k in
    let vs = match v with Some v -> sprintf "sizeof(%s)" (c_type v) | None -> "0" in
    let c = fresh () and j = fresh () in
    let mt = match v with Some v -> T_map (k, v) | None -> T_set k in
    let replace =
      match (v, value) with
      | Some v, Some value ->
          let at = sprintf "((%s *)%s.values)[%s]" (c_type v) m j in
          sprintf "%s%s = %s; " (release v at) at value
      | _ -> ""
    in
    sprintf
      "if (!vex_only_user(%s.keys)) { vex_Map %s = vex_map_copy(%s, sizeof(%s), %s); %s%s%s = %s; } int64_t %s = vex_map_find(%s, &%s, sizeof(%s), %s, %s); if (%s >= 0) { %s%s} else vex_map_add(&%s, &%s, &%s, sizeof(%s), %s, %s); "
      m c m kt vs (own_map c k v) (release mt m) m c j m key kt hash equals j replace (release k key) m key
      (Option.value ~default:key value) kt vs hash
  (* The functions of a Set. The receiver, then the argument, are evaluated in written order. *)
  and gen_set_method ret receiver m args =
    let t = match ty_of receiver with T_set t -> t | _ -> assert false in
    let ct = c_type t in
    let hash, equals = map_key_fns t in
    let sv = fresh () and arg = fresh () in
    let outer =
      sprintf "vex_Map %s = %s; %s" sv (gen ret receiver)
        (match args with
         | [ a ] -> sprintf "%s %s = %s; " (c_type (ty_of a.value)) arg (gen ret a.value)
         | _ -> "")
    in
    let fns = sprintf "sizeof(%s), %s, %s" ct hash equals in
    (* The set and its argument are evaluated first, outside, and released once the value is
       made: a new set holds copies, and takes its own share of each. *)
    let pre = "" in
    let finish code =
      let r = fresh () in
      sprintf "({ %s__auto_type %s = %s; %s%s%s; })" outer r code (release (ty_of receiver) sv)
        (match args with [ a ] -> release (ty_of a.value) arg | _ -> "")
        r
    in
    let built code =
      let mp = fresh () in
      sprintf "({ vex_Map %s = %s; %s%s; })" mp code (own_map mp t None) mp
    in
    match m with
    | "with" -> sprintf "({ %s%s%s; })" outer (map_put sv t None arg None) sv
    | _ ->
    finish @@
    match m with
    | "length" -> sprintf "({ %s%s.length; })" pre sv
    | "is_empty" -> sprintf "({ %s%s.length == 0; })" pre sv
    | "has" -> sprintf "({ %svex_map_find(%s, &%s, %s) >= 0; })" pre sv arg fns
    | "without" -> built (sprintf "vex_map_without(%s, &%s, sizeof(%s), 0, %s, %s)" sv arg ct hash equals)
    | "union" -> built (sprintf "vex_set_union(%s, %s, %s)" sv arg fns)
    | "intersection" -> built (sprintf "vex_set_keep(%s, %s, 1, %s)" sv arg fns)
    | "difference" -> built (sprintf "vex_set_keep(%s, %s, 0, %s)" sv arg fns)
    | "values" ->
        need (T_list t);
        sprintf "({ %s(%s){ %s.length, %s }; })" pre (c_type (T_list t)) sv (copied t (sv ^ ".length") (sv ^ ".keys"))
    | _ -> assert false
  (* The functions of a Map. The receiver, then the arguments, are evaluated in written order. *)
  and gen_map_method ret receiver m args =
    let k, v = match ty_of receiver with T_map (k, v) -> (k, v) | _ -> assert false in
    let kt = c_type k and vt = c_type v in
    let hash, equals = map_key_fns k in
    let mv = fresh () in
    let temps = List.map (fun a -> (a.arg_name, fresh (), a.value)) args in
    let decls =
      String.concat ""
        (List.map (fun (n, tmp, value) -> sprintf "%s %s = %s; " (if n = "key" then kt else vt) tmp (gen ret value)) temps)
    in
    let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
    (* The map and the arguments are evaluated first, outside, and released once the value
       is made: a new map holds copies, and takes its own share of each. *)
    let outer = sprintf "vex_Map %s = %s; %s" mv (gen ret receiver) decls in
    let pre = "" in
    let finish code =
      let r = fresh () in
      sprintf "({ %s__auto_type %s = %s; %s%s%s; })" outer r code (release (ty_of receiver) mv)
        (String.concat "" (List.map (fun (n, tmp, _) -> release (if n = "key" then k else v) tmp) temps))
        r
    in
    let built code =
      let mp = fresh () in
      sprintf "({ vex_Map %s = %s; %s%s; })" mp code (own_map mp k (Some v)) mp
    in
    let find () = sprintf "vex_map_find(%s, &%s, sizeof(%s), %s, %s)" mv (tmp "key") kt hash equals in
    let list_of t items = need (T_list t); sprintf "(%s){ %s.length, %s }" (c_type (T_list t)) mv (copied t (mv ^ ".length") items) in
    match m with
    | "with" -> sprintf "({ %s%s%s; })" outer (map_put mv k (Some v) (tmp "key") (Some (tmp "value"))) mv
    | _ ->
    finish @@
    match m with
    | "length" -> sprintf "({ %s%s.length; })" pre mv
    | "is_empty" -> sprintf "({ %s%s.length == 0; })" pre mv
    (* A Maybe of a value has a share of it, in a block of its own. *)
    | "get" ->
        let r = fresh () and j = fresh () in
        need (T_maybe v);
        sprintf "({ %s%s %s = { 0 }; int64_t %s = %s; if (%s >= 0) %s.value = %s; %s; })" pre
          (c_type (T_maybe v)) r j (find ()) j r (boxed v (sprintf "((%s *)%s.values)[%s]" vt mv j)) r
    | "has" -> sprintf "({ %s%s >= 0; })" pre (find ())
    | "without" -> built (sprintf "vex_map_without(%s, &%s, sizeof(%s), sizeof(%s), %s, %s)" mv (tmp "key") kt vt hash equals)
    | "keys" -> sprintf "({ %s%s; })" pre (list_of k (mv ^ ".keys"))
    | "values" -> sprintf "({ %s%s; })" pre (list_of v (mv ^ ".values"))
    | "entries" ->
        let et = T_entry (k, v) in
        need et;
        let items = fresh () and i = fresh () in
        sprintf
          "({ %s%s *%s = vex_alloc(%s.length * sizeof(%s)); for (int64_t %s = 0; %s < %s.length; %s++) %s[%s] = (%s){ %s, %s }; %s; })"
          pre (c_type et) items mv (c_type et) i i mv i items i (c_type et)
          (share k (sprintf "((%s *)%s.keys)[%s]" kt mv i)) (share v (sprintf "((%s *)%s.values)[%s]" vt mv i))
          (sprintf "(%s){ %s.length, %s }" (c_type (T_list et)) mv items)
        |> fun code -> need (T_list et); code
    | _ -> assert false
  and gen_list_method ret e receiver m args =
    let lt = ty_of receiver in
    let item = match lt with T_list t -> t | _ -> assert false in
    let it = c_type item in
    let l = fresh () in
    let at i = sprintf "((%s *)%s.items)[%s]" it l i in
    let rt = match ty_of e with T_async t -> t | t -> t in
    let value n = (List.find (fun a -> a.arg_name = n) args).value in
    (* Plain arguments in written order; a function argument has nothing to evaluate. *)
    let temps =
      List.filter_map
        (fun a ->
          match a.value.desc with
          | Lambda _ -> None
          | _ ->
              let tmp = fresh () in
              Some (a.arg_name, tmp, sprintf "%s %s = %s; " (c_type (ty_of a.value)) tmp (gen ret a.value)))
        args
    in
    let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
    (* The list and the arguments are evaluated first, outside; the list is released once the
       value is made. *)
    let outer = sprintf "%s %s = %s; %s" (c_type lt) l (gen ret receiver) (String.concat "" (List.map (fun (_, _, d) -> d) temps)) in
    let pre = "" in
    let finish code =
      let r = fresh () in
      sprintf "({ %s__auto_type %s = %s; %s%s; })" outer r code (release lt l) r
    in
    let i = fresh () in
    let loop body = sprintf "for (int64_t %s = 0; %s < %s.length; %s++) { %s }" i i l i body in
    match m with
    (* A list nothing else uses grows in place, and any other is copied first: either way, it
       is then the new list. *)
    | "append" ->
        let a = fresh () in
        let own = loop (sprintf "%s[%s] = %s;" a i (share item (sprintf "%s[%s]" a i))) in
        sprintf
          "({ %sif (!vex_only_user(%s.items)) { %s *%s = vex_copy(%s.items, %s.length, sizeof(%s)); %s%s%s.items = %s; } %s.items = vex_room(%s.items, %s.length, sizeof(%s)); ((%s *)%s.items)[%s.length++] = %s; %s; })"
          outer l it a l l it (if counted item then own ^ " " else "") (release lt l) l a l l l it it l l (tmp "value") l
    | _ ->
    finish @@
    match m with
    | "length" -> sprintf "({ %s%s.length; })" pre l
    | "is_empty" -> sprintf "({ %s%s.length == 0; })" pre l
    (* A Maybe of an item has a share of it, in a block of its own. *)
    | "get" ->
        let r = fresh () and ix = tmp "index" in
        sprintf "({ %s%s %s = { 0 }; if (%s >= 0 && %s < %s.length) %s.value = %s; %s; })" pre (c_type rt) r ix ix l r
          (boxed item (at ix)) r
    | "first" ->
        let r = fresh () in
        sprintf "({ %s%s %s = { 0 }; if (%s.length) %s.value = %s; %s; })" pre (c_type rt) r l r (boxed item (at "0")) r
    | "last" ->
        let r = fresh () in
        sprintf "({ %s%s %s = { 0 }; if (%s.length) %s.value = %s; %s; })" pre (c_type rt) r l r
          (boxed item (at (l ^ ".length - 1"))) r
    | "find" ->
        let setup, call = gen_callback (value "with") in
        let r = fresh () in
        sprintf "({ %s%s%s %s = { 0 }; %s %s; })" pre setup (c_type rt) r
          (loop (sprintf "if (%s) { %s.value = %s; break; }" (call [ at i ]) r (boxed item (at i))))
          r
    | "to_path" -> sprintf "%svex_path_from_parts(%s.length, (const char **)%s.items)" pre l l
    | "join" ->
        let r = fresh () in
        sprintf "({ %sconst char *%s = vex_join(%s.length, (const char **)%s.items, %s); vex_release_text(%s); %s; })" pre r l l
          (tmp "separator") (tmp "separator") r
    (* Fewer values in the set or map than items in the list: one was there twice. *)
    | "to_set" | "to_map" ->
        let hash, equals = map_key_fns (match item with T_entry (k, _) -> k | t -> t) in
        let built =
          match item with
          | T_entry (k, v) ->
              let mp = fresh () in
              sprintf "({ vex_Map %s = ({ %s; }); %s%s; })" mp (map_of_entries l k v) (own_map mp k (Some v)) mp
          | _ ->
              let mp = fresh () in
              sprintf "({ vex_Map %s = vex_map_build(%s.length, %s.items, %s.items, sizeof(%s), 0, %s, %s); %s%s; })" mp l l l
                (c_type item) hash equals (own_map mp item None) mp
        in
        let r = fresh () in
        sprintf "({ %s%s %s = { .ok = 1, .value = %s }; if (%s.value.length < %s.length) { %s%s = (%s){ .ok = 0, .error = (VexError){ VEX_KIND_%s, 0, 0 } }; } %s; })"
          pre (c_type rt) r built r l (release (match rt with T_result (v, _) -> v | _ -> assert false) (r ^ ".value")) r (c_type rt)
          (if m = "to_set" then "DuplicateValueError" else "DuplicateKeyError")
          r
    | "unique" ->
        let hash, equals = map_key_fns item and s = fresh () in
        (* The map's keys become the list's block: the rest of the map is freed. *)
        sprintf "({ %svex_Map %s = vex_map_build(%s.length, %s.items, %s.items, sizeof(%s), 0, %s, %s); %svex_free(%s.values); vex_free(%s.slots); (%s){ %s.length, (%s *)%s.keys }; })"
          pre s l l l it hash equals (own_map s item None) s s (c_type lt) s it s
    | "sum" ->
        let r = fresh () in
        sprintf "({ %s%s %s = { .ok = 1 }; %s %s; })" pre (c_type rt) r
          (loop (sprintf "%s = vex_%s_plus(%s.value, %s); if (!%s.ok) break;" r (mangle item) r (at i) r))
          r
    | "map" ->
        let setup, call = gen_callback (value "with") in
        let out_t = match rt with T_list t -> c_type t | _ -> assert false in
        let a = fresh () in
        sprintf "({ %s%s%s *%s = vex_alloc(%s.length * sizeof(%s)); %s (%s){ %s.length, %s }; })" pre setup out_t a l out_t
          (loop (sprintf "%s[%s] = %s;" a i (call [ at i ])))
          (c_type rt) l a
    | "filter" ->
        let setup, call = gen_callback (value "with") in
        let a = fresh () and k = fresh () in
        sprintf "({ %s%s%s *%s = vex_alloc(%s.length * sizeof(%s)); int64_t %s = 0; %s (%s){ %s, %s }; })" pre setup it a l it k
          (loop (sprintf "if (%s) %s[%s++] = %s;" (call [ at i ]) a k (share item (at i))))
          (c_type lt) k a
    (* The function is given what was made so far, so it can change it in place. *)
    | "aggregate" ->
        let setup, call = gen_callback ~gives_last:true (value "with") in
        let r = fresh () in
        (match rt with
         | T_result (v, _) ->
             let next = fresh () in
             let drop = release v (r ^ ".value") in
             sprintf "({ %s%s%s %s = { .ok = 1, .value = %s }; %s %s; })" pre setup (c_type rt) r (tmp "start")
               (loop (sprintf "%s %s = %s; %s%s = %s; if (!%s.ok) break;" (c_type rt) next (call [ at i; hand_over v (r ^ ".value") ]) drop r next r))
               r
         | _ ->
             let next = fresh () in
             let drop = release rt r in
             sprintf "({ %s%s%s %s = %s; %s %s; })" pre setup (c_type rt) r (tmp "start")
               (loop (sprintf "%s %s = %s; %s%s = %s;" (c_type rt) next (call [ at i; hand_over rt r ]) drop r next))
               r)
    | _ -> assert false
  (* A call: the arguments are evaluated in the order they are written, into temporaries,
     then passed in parameter order. [first] holds what comes before them (a receiver). *)
  (* With [borrow], the function only borrows its texts: a variable is passed as it is, and
     any other text is released after the call, with [after]. *)
  and gen_call ?(borrow = false) ?(after = "") ret cname first (params : (string * ty) list) args =
    let temps =
      List.map
        (fun a ->
          let t = List.assoc a.arg_name params in
          match a.value.desc with
          | Var x when borrow && counted t -> (a.arg_name, var_c x, "", "")
          | _ ->
              let tmp = fresh () in
              ( a.arg_name,
                tmp,
                sprintf "%s %s = %s; " (c_type t) tmp (gen ret a.value),
                if borrow then release t tmp else "" ))
        args
    in
    let passed =
      List.map
        (fun (pn, _) ->
          let _, tmp, _, _ = List.find (fun (n, _, _, _) -> n = pn) temps in
          tmp)
        params
    in
    let decls = String.concat "" (List.map (fun (_, _, d, _) -> d) temps) in
    let releases = after ^ String.concat "" (List.map (fun (_, _, _, r) -> r) temps) in
    let call = sprintf "%s(%s)" cname (String.concat ", " (List.map snd first @ passed)) in
    if releases = "" then sprintf "({ %s%s%s; })" (String.concat "" (List.map fst first)) decls call
    else
      let r = fresh () in
      sprintf "({ %s%s__auto_type %s = %s; %s%s; })" (String.concat "" (List.map fst first)) decls r call releases r
  (* A value built from its fields. A declared error's fields go behind its payload. *)
  and gen_record ret e name args =
    (* A value goes where a wider type is expected, like an error into a union: its own
       type comes from its name, and its type arguments from the expression. *)
    let rt =
      match ty_of e with
      | T_user (n, _) as t when n = name -> t
      | _ -> resolve unions { tname = name; targs = []; tpos = no_pos; tfunc = None }
    in
    let fields = match rt with T_user (n, a) -> fields_of_t unions n a | _ -> Hashtbl.find unions.fields_of name in
    let temps = List.map (fun a -> (a.arg_name, fresh (), a.value)) args in
    let decls =
      List.map (fun (n, tmp, v) -> sprintf "%s %s = %s; " (c_type (List.assoc n fields)) tmp (gen ret v)) temps
    in
    let init =
      match temps with
      | [] -> "0"
      | _ -> String.concat ", " (List.map (fun (n, tmp, _) -> sprintf ".f_%s = %s" n tmp) temps)
    in
    match rt with
    | T_error _ ->
        let p = fresh () in
        sprintf
          "({ %svex_P_%s *%s = vex_alloc(sizeof *%s); *%s = (vex_P_%s){ %s }; (VexError){ VEX_KIND_%s, 0, %s }; })"
          (String.concat "" decls) name p p p name init name p
    | _ -> sprintf "({ %s(%s){ %s }; })" (String.concat "" decls) (c_type rt) init
  (* An error is matched on its kind; the checker guarantees the arms cover every kind,
     so the last arm needs no test. *)
  and gen_error_match ?into ret scrutinee arms st rt =
    ignore st;
    let s = fresh () and r = result_var into in
    let value, done_ = scrutinee_of ret scrutinee in
    let n = List.length arms in
    let branches =
      List.mapi
        (fun i a -> arm_scope @@ fun () ->
          let n_ty = match a.pattern with P_type n -> n | P_variant _ -> assert false in
          let t = resolve unions { tname = n_ty; targs = []; tpos = a.arm_pos; tfunc = None } in
          let test =
            String.concat " || "
              (List.map (fun l -> sprintf "%s.kind == VEX_KIND_%s" s l) (leaves unions t))
          in
          let body = sprintf "{ %s%s }" (done_ s) (gen_arm ret r a.body) in
          if i = 0 && n = 1 then body
          else if i = 0 then sprintf "if (%s) %s" test body
          else if i = n - 1 then sprintf " else %s" body
          else sprintf " else if (%s) %s" test body)
        arms
    in
    finish_match into (sprintf "VexError %s = %s; " s value) rt r (String.concat "" branches)
  (* A union of types is matched on the number of its type. Inside an arm naming one
     type, the variable matched is that type: a C variable of the same name, declared in
     the arm, hides the union's. *)
  and gen_oneof_match ?into ret scrutinee arms st rt =
    let s = fresh () and r = result_var into in
    let value, done_ = scrutinee_of ret scrutinee in
    let n = List.length arms in
    let as_type t =
      match t with
      | T_oneof m -> sprintf "(vex_U_%s){ %s.type, %s.value }" m s s
      | _ -> sprintf "*(%s *)%s.value" (c_type t) s
    in
    let branches =
      List.mapi
        (fun i a -> arm_scope @@ fun () ->
          let n_ty = match a.pattern with P_type n -> n | P_variant _ -> assert false in
          let t = resolve unions { tname = n_ty; targs = []; tpos = a.arm_pos; tfunc = None } in
          need t;
          let l = type_leaves unions t in
          let test = String.concat " || " (List.map (fun l -> sprintf "%s.type == %d" s (type_id l)) l) in
          (* The narrowed variable hides the union's: the union is still released under the
             name of a copy. In an arm narrowing it again, the copy is already there. *)
          let narrow, renamed =
            match scrutinee.desc with
            | Var x when t <> st && List.mem_assoc x !c_names -> (declare (c_type t) x (as_type t), [])
            | Var x when t <> st -> (
                let union = var_c x in
                match !frame with
                | None ->
                    let keep = fresh () in
                    ( sprintf "%s %s = %s; (void)%s; %s" (c_type st) keep union keep (declare (c_type t) x (as_type t)),
                      [ (x, keep) ] )
                | Some _ ->
                    let keep = frame_field (c_type st) (fresh ()) in
                    (sprintf "%s = %s; %s" keep union (declare (c_type t) x (as_type t)), [ (x, keep) ]))
            | _ -> ("", [])
          in
          let outer = !c_names in
          c_names := renamed @ outer;
          let arm = gen_arm ret r a.body in
          c_names := outer;
          let body = sprintf "{ %s%s%s }" narrow (done_ s) arm in
          if i = 0 && n = 1 then body
          else if i = 0 then sprintf "if (%s) %s" test body
          else if i = n - 1 then sprintf " else %s" body
          else sprintf " else if (%s) %s" test body)
        arms
    in
    finish_match into (sprintf "%s %s = %s; " (c_type st) s value) rt r (String.concat "" branches)
  (* An arm stores its value in [r]: directly, or through the yield ending its block.
     A return inside the block leaves the C function, as it leaves the Vex one. *)
  (* [owned]: the texts the arm's binding owns. *)
  and gen_arm ?(owned = []) ret r = function
    | Value b -> sprintf "%s = %s; %s" r (gen ret b) (String.concat "" (List.map release_var owned))
    | Block (stmts, _) -> sprintf "{ %s}" (gen_block ret r owned stmts)
  (* A block: after each statement, the texts it owns that no later statement uses are
     released. A return or a yield releases them itself. *)
  and gen_block ?(indent = false) ret r owned stmts =
    let cur = ref owned in
    scopes := cur :: !scopes;
    let names = Array.of_list (List.map (fun s -> names_in_stmts [] [ s ]) stmts) in
    let n = Array.length names in
    let used_after i (x, _) =
      let rec go j = j < n && (List.mem x names.(j) || go (j + 1)) in
      go (i + 1)
    in
    let line code = if indent then "  " ^ code ^ "\n" else code in
    let dead_now i =
      let dead, keep = List.partition (fun x -> not (used_after i x)) !cur in
      cur := keep;
      String.concat "" (List.map release_var dead)
    in
    let first = dead_now (-1) in
    let codes =
      List.mapi
        (fun i s ->
          let code = gen_stmt ret r s in
          match s with
          | Return _ | Yield _ ->
              cur := [];
              line code
          | _ -> line (code ^ dead_now i))
        stmts
    in
    scopes := List.tl !scopes;
    (if first = "" then "" else line first) ^ String.concat "" codes
  (* In an async function, a statement awaiting a call, or holding a match that does, is
     written after its pause point. *)
  and gen_stmt ret r s =
    match !frame with
    | None -> gen_plain_stmt ret r s
    | Some _ ->
        let saved = !replaced in
        let pause = pause_point ret s in
        let code = gen_plain_stmt ret r s in
        replaced := saved;
        pause ^ code
  and gen_plain_stmt ret r = function
    | Variable (_, name, _, _, e) ->
        let value = gen ret e in
        let code =
          match !frame with
          | None -> sprintf "%s v_%s = %s; " (c_type (ty_of e)) name value
          | Some _ ->
              let c = frame_field (c_type (ty_of e)) ("v_" ^ name) in
              var_names := (name, c) :: !var_names;
              sprintf "%s = %s; " c value
        in
        if counted (ty_of e) then (let cur = List.hd !scopes in cur := (name, ty_of e) :: !cur);
        code
    | Return (_, { desc = Again inner; _ }) ->
        (* The next round's values are computed first, from this round's; then what this
           round still holds is released, and the parameters take the new values. *)
        let call = match inner.desc with Await c -> c | _ -> inner in
        let receiver, args =
          match call.desc with
          | Method (r, _, args) -> (Some r, args)
          | Static (_, _, args) | Static_of (_, _, Some args) -> (None, args)
          | _ -> assert false
        in
        let next =
          (match (receiver, !again_receiver) with Some r, Some (n, t) -> [ (n, t, r) ] | _ -> [])
          @ List.map (fun a -> let t = List.assoc a.arg_name !again_params in (a.arg_name, t, a.value)) args
        in
        let temps = List.map (fun (n, t, v) -> (n, fresh (), t, v)) next in
        let decls = String.concat "" (List.map (fun (_, tmp, t, v) -> sprintf "%s %s = %s; " t tmp (gen ret v)) temps) in
        let releases = exit_releases () in
        let assigns = String.concat "" (List.map (fun (n, tmp, _, _) -> sprintf "%s = %s; " (var_c n) tmp) temps) in
        again_used := true;
        (* In an async function, each round is a place where a stopped program stops,
           holding only the next round's parameters. *)
        let stop =
          match !frame with
          | None -> ""
          | Some _ ->
              incr points;
              cancels := (!points, !cancel_start) :: !cancels;
              sprintf "if (vex_stop) { F->base.frame.state = %d; return VEX_STOP; } " !points
        in
        sprintf "{ %s%s%s%sgoto vex_again; } " decls releases assigns stop
    | Return (_, e) when !frame <> None ->
        let v = gen ret e in
        sprintf "{ F->base.result = %s; %sreturn VEX_DONE; } " v (exit_releases ())
    | Return (_, e) ->
        let v = gen ret e in
        let releases = exit_releases () in
        if releases = "" then sprintf "return %s; " v
        else
          let t = fresh () in
          sprintf "{ __auto_type %s = %s; %sreturn %s; } " t v releases t
    | Yield (_, e) -> sprintf "%s = %s; %s" r (gen ret e) (String.concat "" (List.rev_map release_var !(List.hd !scopes)))
    | Expr_stmt e when counted (ty_of e) -> release (ty_of e) (gen ret e)
    | Expr_stmt e -> sprintf "(void)(%s); " (gen ret e)
  and gen_stmts ?(owned = []) ret stmts =
    mark_stmts Paths.empty stmts;
    gen_block ~indent:true ret "" owned stmts
  (* Whether an awaited call runs as a frame of its own: a function written in Vex, a
     contract's, or a function value. A built-in runs at once (see pause_point). *)
  and frame_call (call : expr) =
    match call.desc with
    | Static ("Test", "run", _) -> true
    | Static (n, m, _) -> Hashtbl.mem c.statics (n, m)
    | Static_of _ -> true
    | Call (name, _) -> not (is_upper name.[0])
    | Method (receiver, m, _) -> (
        let rt = ty_of receiver in
        match sub rt with
        | T_channel _ when m = "receive" -> true
        | T_sender _ when m = "send" -> true
        | T_http_server when m = "serve" -> true
        | T_http_request when m = "send" -> true
        | T_web_socket -> m <> "close"
        | T_web_socket_room -> m = "join"
        | _ when opens_socket receiver m -> true
        | T_contract _ -> true
        | (T_user (n, _) | T_error n)
          when (not (Hashtbl.mem c.methods_tbl (n, m)))
               && (match List.assoc_opt m (Option.value ~default:[] (Hashtbl.find_opt unions.fields_of n)) with
                  | Some (T_func _) -> true
                  | _ -> false) ->
            true
        | _ -> owner_of_method unions c.methods_tbl rt m <> None)
    | _ -> false
  (* What an async function writes before a statement awaiting a call, which is the whole
     value of its statement (see lowered), so only variables, in the frame, live across it:
     - a call running as a frame: VEX_AWAIT starts it and resumes once it ended, then the
       statement takes its result with VEX_TAKE;
     - Output.log, Input.line and InputReader.next: VEX_WAIT_FD or VEX_WAIT_INPUT resumes
       once the output or the input is ready, then the statement calls them; the other
       built-ins, like those of files, never wait for the loop;
     - Clock.sleep: VEX_SLEEP waits for the time its duration ends, kept in the frame;
     - map, filter, find and aggregate given an async function: their loop (gen_list_loop).
     A statement holding a match whose arms await is written as a C block storing the
     match's value in the frame, since C cannot resume inside a value "({ ... })". *)
  and pause_point ret s =
    let value = match s with Variable (_, _, _, _, e) | Return (_, e) | Yield (_, e) | Expr_stmt e -> e in
    let point () = resume_point () in
    let awaited =
      match value.desc with
      | Await call -> Some (value, call)
      | Try ({ desc = Await call; _ } as a) -> Some (a, call)
      | _ -> None
    in
    match awaited with
    | Some (_, { desc = Static ("Output", "log", _); _ }) -> sprintf "VEX_WAIT_FD(%d, STDOUT_FILENO, POLLOUT);\n  " (point ())
    | Some (_, { desc = Static ("Input", "line", _); _ }) -> sprintf "VEX_WAIT_INPUT(%d);\n  " (point ())
    | Some (_, { desc = Static ("Clock", "sleep", [ a ]); _ }) ->
        let until = frame_field "int64_t" (fresh ()) in
        let d = gen ret a.value in
        sprintf "%s = vex_sleep_until(vex_Duration_total(%s));\n  VEX_SLEEP(%d, %s);\n  " until d (point ()) until
    | Some (_, { desc = Method (r, "next", _); _ }) when sub (ty_of r) = T_input_reader ->
        sprintf "VEX_WAIT_INPUT(%d);\n  " (point ())
    | Some (a, ({ desc = Method (receiver, (("map" | "filter" | "find" | "aggregate") as m), args); _ } as call))
      when (match ty_of receiver with T_list _ -> true | _ -> false) ->
        let code, v = gen_list_loop ret call receiver m args in
        replaced := (a, v) :: !replaced;
        code
    (* A task with a limit: once it is over, the task is cancelled and freed, and the
       await gives a TimeoutError; a task ending at the same time wins. *)
    | Some (a, { desc = Method (({ desc = Var _; ty = Some (T_task t); _ } as v), "within", [ w ]); _ }) ->
        let n = point () in
        let task = gen ret v in
        let ms = frame_field "int64_t" (fresh ()) and until = frame_field "int64_t" (fresh ()) and late = frame_field "int" (fresh ()) in
        let d = gen ret w.value in
        let rt = sub (T_result (t, T_error "TimeoutError")) in
        need rt;
        let rc = c_type rt in
        replaced :=
          ( a,
            sprintf
              "({ %s vex_r; if (%s) { vex_cancel_task(%s); vex_task_free(%s); vex_r = (%s){ .ok = 0, .error = vex_task_timeout(%s) }; } else vex_r = (%s){ .ok = 1, .value = VEX_TASK_TAKE(%s, %s) }; vex_r; })"
              rc late task task rc ms rc (async_view t) task )
          :: !replaced;
        sprintf "%s = vex_Duration_total(%s);
  %s = vex_sleep_until(%s);
  VEX_AWAIT_TASK_WITHIN(%d, %s, %s, %s);
  " ms d until ms n task until late
    | Some (a, ({ desc = Var _; ty = Some (T_task t); _ } as v)) ->
        let n = point () in
        let task = gen ret v in
        replaced := (a, sprintf "VEX_TASK_TAKE(%s, %s)" (async_view t) task) :: !replaced;
        sprintf "VEX_AWAIT_TASK(%d, %s);\n  " n task
    | Some (a, { desc = Method ({ desc = Var x; ty = Some (T_list (T_task t)); _ }, "all", []); _ }) ->
        (* Each task's result, in the list's order; the list itself is released like any. *)
        let n = point () in
        let l = var_c x in
        let rt = sub t in
        need (T_list rt);
        replaced :=
          ( a,
            sprintf
              "({ %s *vex_a = vex_alloc(%s.length * sizeof(%s)); for (int64_t vex_i = 0; vex_i < %s.length; vex_i++) vex_a[vex_i] = VEX_TASK_TAKE(%s, ((vex_Task **)%s.items)[vex_i]); (%s){ %s.length, vex_a }; })"
              (c_type rt) l (c_type rt) l (async_view rt) l (c_type (T_list rt)) l )
          :: !replaced;
        sprintf "VEX_AWAIT_TASKS(%d, %s);\n  " n l
    (* A channel's frames give a value's block, or a TimeoutError, made into the Result. *)
    | Some (a, ({ desc = Method (r, (("receive" | "send" | "open") as m), _); _ } as call))
      when opens_socket r m || (match sub (ty_of r) with T_channel _ | T_sender _ -> true | _ -> false) ->
        let n = point () in
        let start = gen ret call in
        let rt = match sub (ty_of call) with T_async t -> sub t | t -> sub t in
        need rt;
        let rc = c_type rt in
        let take =
          if m = "send" then
            sprintf "({ VexError vex_e; int vex_ok = vex_chan_sent(F->base.frame.callee, &vex_e); F->base.frame.callee = 0; (%s){ .ok = vex_ok, .value = 0, .error = vex_e }; })" rc
          else
            let t = match rt with T_result (t, _) -> t | _ -> assert false in
            sprintf
              "({ VexError vex_e; void *vex_b = %s(F->base.frame.callee, &vex_e); F->base.frame.callee = 0; %s vex_r; if (vex_b) { vex_r = (%s){ .ok = 1, .value = *(%s *)vex_b }; vex_free(vex_b); } else vex_r = (%s){ .ok = 0, .error = vex_e }; vex_r; })"
              (if m = "open" then "vex_ws_opened" else "vex_chan_received") rc rc (c_type t) rc
        in
        replaced := (a, take) :: !replaced;
        sprintf "VEX_AWAIT(%d, %s);\n  " n start
    | Some (a, call) when frame_call call ->
        let n = point () in
        let start = gen ret call in
        replaced := (a, sprintf "VEX_TAKE(%s)" (async_view (ty_of a))) :: !replaced;
        sprintf "VEX_AWAIT(%d, %s);\n  " n start
    | Some _ -> ""
    | None -> (
        match value.desc with
        | Match _ when has_await value ->
            let into = frame_field (c_type (ty_of value)) (fresh ()) in
            let code = gen_match ~into ret value in
            replaced := (value, into) :: !replaced;
            code ^ "\n  "
        | _ -> "")
  (* spawn of a built-in call, like Clock.sleep or file.content(), which pauses inside its
     caller's frame rather than in one of its own: it gets a small async function,
     vex_spawned_<n>, whose parameters are the call's operands, plus the values the
     functions given to it use, and which returns the call awaited. *)
  and spawn_builtin ret call =
    incr spawned;
    let k = !spawned in
    let name = sprintf "vex_spawned_%d" k in
    let operands = ref [] and captured = ref [] in
    let operand (x : expr) =
      match x.desc with
      | Lambda l ->
          List.iter (fun (n, t) -> if not (List.mem_assoc n !captured) then captured := (n, t) :: !captured) l.l_captures;
          x
      | _ ->
          let n = sprintf "%d_%d" k (List.length !operands) in
          operands := (n, x) :: !operands;
          { x with desc = Var n }
    in
    let args = List.map (fun a -> { a with value = operand a.value }) in
    let inner =
      match call.desc with
      | Static (m, f, a) -> { call with desc = Static (m, f, args a) }
      | Method (r, f, a) ->
          let r = operand r in
          { call with desc = Method (r, f, args a) }
      | _ -> assert false
    in
    let inputs = List.rev_map (fun (n, (x : expr)) -> (n, sub (ty_of x))) !operands in
    let operand_values = List.rev_map snd !operands in
    let captures = List.rev_map (fun (n, t) -> (n, sub t)) !captured in
    let all = inputs @ captures in
    let rt = match ty_of call with T_async t -> sub t | t -> sub t in
    need rt;
    let params = if all = [] then "void" else String.concat ", " (List.map (fun (n, t) -> sprintf "%s v_%s" (c_type t) n) all) in
    let body = [ Return (call.pos, { desc = Await inner; pos = call.pos; range = call.range; ty = Some rt }) ] in
    async_function name params rt
      (List.map (fun (n, t) -> (n, t, "v_" ^ n)) all)
      (List.filter (fun (_, t) -> counted t) all)
      body;
    (* The operands run in order, before the task starts. *)
    let temps =
      List.map (fun (x : expr) -> let tmp = fresh () in (tmp, sprintf "%s %s = %s; " (c_type (ty_of x)) tmp (gen ret x))) operand_values
      @ List.map
          (fun (n, t) ->
            let tmp = fresh () in
            (tmp, sprintf "%s %s = %s; " (c_type t) tmp (gen ret { desc = Var n; pos = call.pos; range = call.range; ty = Some t })))
          captures
    in
    sprintf "({ %svex_spawn(%s(%s)); })" (String.concat "" (List.map snd temps)) name (String.concat ", " (List.map fst temps))
  (* An awaited map, filter, find or aggregate given an async function: its loop is written
     in the frame, around a resume point, since each call of the function can pause. *)
  and gen_list_loop ret call receiver m args =
    let lt = ty_of receiver in
    let item = match lt with T_list t -> t | _ -> assert false in
    let it = c_type item in
    let rt = match ty_of call with T_async t -> sub t | t -> t in
    let field t = frame_field t (fresh ()) in
    let l = field (c_type lt) and i = field "int64_t" and r = field (c_type rt) in
    let value n = (List.find (fun a -> a.arg_name = n) args).value in
    let at = sprintf "((%s *)%s.items)[%s]" it l i in
    let list = sprintf "%s = %s; " l (gen ret receiver) in
    let start =
      if m <> "aggregate" then ""
      else
        match rt with
        | T_result _ -> sprintf "%s = (%s){ .ok = 1, .value = %s }; " r (c_type rt) (gen ret (value "start"))
        | _ -> sprintf "%s = %s; " r (gen ret (value "start"))
    in
    let f = value "with" in
    let cb_ret = match f.desc with Lambda l -> resolve unions l.l_ret | _ -> assert false in
    let setup, call_with = gen_callback ~gives_last:(m = "aggregate") f in
    (* The items made so far, by map and filter, and how many filter kept. *)
    let made = match m with "map" | "filter" -> Some (field ((match rt with T_list t -> c_type t | _ -> it) ^ " *")) | _ -> None in
    let kept = if m = "filter" then Some (field "int64_t") else None in
    (* Stopped while an item's call is awaited: the list, what was made so far, or what
       aggregate holds. *)
    let extra =
      release lt l
      ^
      match (m, made, rt) with
      | "map", Some a, T_list t ->
          let each = release t (sprintf "%s[vex_j]" a) in
          (if each = "" then "" else sprintf "for (int64_t vex_j = 0; vex_j < %s; vex_j++) %s" i each) ^ sprintf "vex_free(%s); " a
      | "filter", Some a, _ ->
          let k = Option.get kept in
          let each = release item (sprintf "%s[vex_j]" a) in
          (if each = "" then "" else sprintf "for (int64_t vex_j = 0; vex_j < %s; vex_j++) %s" k each) ^ sprintf "vex_free(%s); " a
      | "aggregate", _, T_result (v, _) -> release v (r ^ ".value")
      | "aggregate", _, _ -> release rt r
      | _ -> ""
    in
    let n = resume_point ~extra () in
    let await_with xs = sprintf "VEX_AWAIT(%d, ({ %s%s; }));" n setup (call_with xs) in
    let take = sprintf "VEX_TAKE(%s)" (async_view cb_ret) in
    let loop body = sprintf "for (%s = 0; %s < %s.length; %s++) {\n    %s\n  }\n  " i i l i body in
    let code =
      match m with
      | "map" ->
          let out = match rt with T_list t -> c_type t | _ -> assert false in
          let a = Option.get made in
          sprintf "%s = vex_alloc(%s.length * sizeof(%s));\n  %s%s = (%s){ %s.length, %s }; " a l out
            (loop (sprintf "%s\n    %s[%s] = %s;" (await_with [ at ]) a i take))
            r (c_type rt) l a
      | "filter" ->
          let a = Option.get made and k = Option.get kept in
          sprintf "%s = vex_alloc(%s.length * sizeof(%s)); %s = 0;\n  %s%s = (%s){ %s, %s }; " a l it k
            (loop (sprintf "%s\n    if (%s) %s[%s++] = %s;" (await_with [ at ]) take a k (share item at)))
            r (c_type rt) k a
      | "find" ->
          sprintf "%s = (%s){ 0 };\n  %s" r (c_type rt)
            (loop (sprintf "%s\n    if (%s) { %s.value = %s; break; }" (await_with [ at ]) take r (boxed item at)))
      | "aggregate" -> (
          match rt with
          | T_result (v, _) ->
              loop
                (sprintf "%s\n    { %s vex_next = %s; %s%s = vex_next; if (!%s.ok) break; }" (await_with [ at; hand_over v (r ^ ".value") ])
                   (c_type rt) take (release v (r ^ ".value")) r r)
          | _ ->
              loop (sprintf "%s\n    { %s vex_next = %s; %s%s = vex_next; }" (await_with [ at; hand_over rt r ]) (c_type rt) take (release rt r) r))
      | _ -> assert false
    in
    (list ^ start ^ code ^ release lt l ^ "\n  ", r)
  (* Test.run, an async function running each test in turn, an async one awaited, and
     writing a line for each, then the count. Its exit code is 1 when one failed or the
     output did. Written once, by the first program asking for it. *)
  and test_runner () =
    if not (List.mem "test runner" !defined) then begin
      defined := "test runner" :: !defined;
      need (T_list T_test);
      ignore (async_view output_result);
      let release_tests = release (T_list T_test) "F->tests" in
      bprintf structs
        "typedef struct { vex_A_ExitCode base; vex_List_Test tests; int64_t i, passed, failed; int output_ok; Result_Nothing_Error r; const char *line; } vex_F_test_run;\n";
      bprintf prototypes "static vex_Frame *vex_test_run(vex_List_Test tests);\nstatic int vex_test_run_step(vex_Frame *vex_frame);\n";
      Buffer.add_string bodies
        ({|
/* Stopped: the tests, and the line being written. */
static void vex_test_run_cancel(vex_Frame *vex_frame) {
  vex_F_test_run *F = (vex_F_test_run *)vex_frame;
  if (F->base.frame.state == -1) return;
  if (F->base.frame.state == 2) vex_release_text(F->line);
  |} ^ release_tests ^ {|
}

static vex_Frame *vex_test_run(vex_List_Test tests) {
  vex_F_test_run *F = vex_frame_new(sizeof *F, vex_test_run_step, vex_test_run_cancel);
  F->tests = tests;
  F->output_ok = 1;
  return &F->base.frame;
}

static int vex_test_run_step(vex_Frame *vex_frame) {
  vex_F_test_run *F = (vex_F_test_run *)vex_frame;
  vex_Test *test;
  switch (F->base.frame.state) {
  case 0:
  for (F->i = 0; F->i < F->tests.length; F->i++) {
    test = &((vex_Test *)F->tests.items)[F->i];
    if (test->start) {
      VEX_AWAIT(1, test->start(test->env));
      F->r = VEX_TAKE(vex_A_Result_Nothing_Error);
    } else F->r = test->run(test->env);
    test = &((vex_Test *)F->tests.items)[F->i];
    if (F->r.ok) {
      F->passed++;
      F->line = vex_concat(2, "\xe2\x9c\x93 ", test->name);
    } else {
      F->failed++;
      const char *message = vex_error_message(F->r.error);
      F->line = vex_concat(4, "\xe2\x9c\x97 ", test->name, ": ", message);
      vex_release_text(message);
      vex_release_Error(F->r.error);
    }
    VEX_WAIT_FD(2, STDOUT_FILENO, POLLOUT);
    if (!vex_output_log(F->line).ok) F->output_ok = 0;
    vex_release_text(F->line);
  }
  VEX_WAIT_FD(3, STDOUT_FILENO, POLLOUT);
  {
    const char *p = vex_integer_to_text(F->passed), *f = vex_integer_to_text(F->failed);
    const char *summary = vex_concat(4, p, " passed, ", f, " failed");
    if (!vex_output_log(summary).ok) F->output_ok = 0;
    vex_release_text(summary);
    vex_release_text(p);
    vex_release_text(f);
  }
  |} ^ release_tests ^ {|
  F->base.result = F->failed == 0 && F->output_ok ? 0 : 1;
  return VEX_DONE;
  }
  abort();
}
|})
    end
  (* The frame's type of an async function giving t starts like this: the result after the
     frame, so the caller takes it out whatever function it called. *)
  and async_view t =
    let t = sub t in
    need t;
    let n = "vex_A_" ^ mangle t in
    if not (List.mem n !defined) then begin
      defined := n :: !defined;
      bprintf structs "typedef struct { vex_Frame frame; %s result; } %s;\n" (c_type t) n
    end;
    n
  (* An async function as a state machine: vex_F_<name>, its frame's type; <name>, which
     starts it from its C parameters [params] (after [prelude]), giving each of [inputs]
     (a variable, its type, its C value) its field; and <name>_step, which runs its body
     from where it paused. [owned]: the variables it must release. *)
  and async_function ?(prelude = "") name params ret inputs owned body =
    let saved = (!frame, !var_names, !points, !again_used, !scopes, !c_names, !replaced) in
    let saved_cancels = (!cancels, !cancel_start) in
    frame := Some (ref []);
    var_names := [];
    points := 0;
    cancels := [];
    again_used := false;
    scopes := [];
    c_names := [];
    replaced := [];
    let view = async_view ret in
    (* vex_m_Rocket_launch's frame is vex_F_m_Rocket_launch. *)
    let frame_t = "vex_F_" ^ if String.starts_with ~prefix:"vex_" name then String.sub name 4 (String.length name - 4) else name in
    let fill =
      String.concat ""
        (List.map
           (fun (x, t, from) ->
             let f = frame_field (c_type t) ("v_" ^ x) in
             var_names := (x, f) :: !var_names;
             sprintf "  %s = %s;\n" f from)
           inputs)
    in
    cancel_start := String.concat "" (List.map release_var owned);
    let start = !cancel_start in
    let code = gen_stmts ~owned ret body in
    let fields = !(Option.get !frame) and again = !again_used and points_held = List.rev !cancels in
    cancels := fst saved_cancels;
    cancel_start := snd saved_cancels;
    let fr, vn, pt, ag, sc, cn, rp = saved in
    frame := fr;
    var_names := vn;
    points := pt;
    again_used := ag;
    scopes := sc;
    c_names := cn;
    replaced := rp;
    bprintf structs "typedef struct {\n  %s base;\n%s} %s;\n" view
      (String.concat "" (List.map (fun (t, n) -> sprintf "  %s %s;\n" t n) fields))
      frame_t;
    bprintf prototypes "static vex_Frame *%s(%s);\nstatic int %s_step(vex_Frame *vex_frame);\nstatic void %s_cancel(vex_Frame *vex_frame);\n" name params name name;
    bprintf bodies "\nstatic vex_Frame *%s(%s) {\n%s  %s *F = vex_frame_new(sizeof *F, %s_step, %s_cancel);\n%s  return &F->base.frame;\n}\n"
      name params prelude frame_t name name fill;
    (* What the frame holds where it stopped: its parameters at the start, its result once
       it ended, and at each resume point what pause_point found alive there. *)
    let case (n, code) = if code = "" then "" else sprintf "  case %d: %sbreak;\n" n code in
    let cases =
      case (-1, release ret "F->base.result") ^ case (0, start) ^ String.concat "" (List.map case points_held)
    in
    bprintf bodies "\nstatic void %s_cancel(vex_Frame *vex_frame) {\n  %s *F = (%s *)vex_frame;\n  (void)F;\n  switch (F->base.frame.state) {\n%s  }\n}\n"
      name frame_t frame_t cases;
    bprintf bodies "\nstatic int %s_step(vex_Frame *vex_frame) {\n  %s *F = (%s *)vex_frame;\n  switch (F->base.frame.state) {\n  case 0:;\n%s%s  }\n  abort();\n}\n"
      name frame_t frame_t (if again then "  vex_again:;\n" else "") code
  in
  let signature ?cname_override f =
    let (_, param_tys, ret), cname, receiver =
      match f.owner with
      | Free -> assert false
      | Receiver (rname, _, rty) ->
          let rt = resolve unions rty in
          let n = match declared unions rt with Some n -> n | None -> Option.get (extended_name rt) in
          need rt;
          ( Hashtbl.find c.methods_tbl (n, f.fname),
            sprintf "vex_m_%s_%s" n f.fname,
            [ sprintf "%s v_%s" (c_type rt) rname ] )
      | Constructor (n, _) when f.fname <> "new" -> (Hashtbl.find c.statics (n, f.fname), sprintf "vex_s_%s_%s" n f.fname, [])
      | Constructor (n, _) -> (Hashtbl.find c.ctors n, "vex_new_" ^ n, [])
    in
    let cname = Option.value ~default:cname cname_override in
    let ret = sub ret in
    need ret;
    List.iter need param_tys;
    again_receiver :=
      (match f.owner with
       | Receiver (rname, _, rty) -> Some (rname, c_type (resolve unions rty))
       | _ -> None);
    again_params := List.map2 (fun (n, _, _) t -> (n, c_type t)) f.params param_tys;
    let params =
      receiver @ List.map2 (fun (n, _, _) t -> sprintf "%s v_%s" (c_type t) n) f.params param_tys
    in
    let params = if params = [] then "void" else String.concat ", " params in
    (ret, cname, params)
  in
  (* The texts a function owns from the start: its parameters, receiver included. *)
  let owned_params f =
    let receiver = match f.owner with Receiver (n, _, te) -> [ (n, resolve unions te) ] | _ -> [] in
    List.filter_map
      (fun (n, t) -> if counted t then Some (n, t) else None)
      (receiver
      @ List.map
          (fun (n, _, te) ->
            (* Any function value is released alike: its exact type is not needed. *)
            if te.tfunc <> None then (n, T_func (false, [], T_nothing)) else (n, resolve unions te))
          f.params)
  in
  (* A function's body; one written with return again starts with vex_again, where each
     round goes back to. *)
  let function_body f ret =
    again_used := false;
    let body = gen_stmts ~owned:(owned_params f) ret (lowered f.body) in
    if !again_used then "vex_again:;\n" ^ body else body
  in
  (* A function: a plain C function, or an async one's state machine, whose frame gets the
     receiver and the parameters. *)
  let write_function ?cname_override f =
    let ret, cname, params = signature ?cname_override f in
    if f.is_async then begin
      let receiver = match f.owner with Receiver (n, _, te) -> [ (n, resolve unions te) ] | _ -> [] in
      let param_tys =
        match f.owner with
        | Receiver (_, _, rty) ->
            let rt = resolve unions rty in
            let n = match declared unions rt with Some n -> n | None -> Option.get (extended_name rt) in
            let _, tys, _ = Hashtbl.find c.methods_tbl (n, f.fname) in
            tys
        | Constructor (n, _) -> let _, tys, _ = Hashtbl.find c.statics (n, f.fname) in tys
        | Free -> assert false
      in
      let inputs = receiver @ List.map2 (fun (n, _, _) t -> (n, sub t)) f.params param_tys in
      async_function cname params ret (List.map (fun (n, t) -> (n, t, "v_" ^ n)) inputs) (owned_params f) (lowered f.body)
    end
    else begin
      let sig_ = sprintf "static %s %s(%s)" (c_type ret) cname params in
      bprintf prototypes "%s;\n" sig_;
      bprintf bodies "\n%s {\n%s}\n" sig_ (function_body f ret)
    end
  in
  List.iter (fun f -> if func_type_params unions f = [] then write_function f) prog.funcs;
  (* A contract's functions run the function of the type the value really is. *)
  List.iter
    (fun (cd : contract_decl) ->
      let n = cd.cname in
      need (T_contract n);
      let implementers = List.filter (fun (_, implements) -> List.mem_assoc n implements) keepers in
      List.iter
        (fun (m, (is_async, params, ret)) ->
          need ret;
          List.iter (fun (_, t) -> need t) params;
          (* An async one gives the frame of the function it starts. *)
          let rc = if is_async then "vex_Frame *" else c_type ret in
          let sig_ =
            sprintf "static %s vex_c_%s_%s(vex_C_%s vex_self%s)" rc n m n
              (String.concat "" (List.map (fun (p, t) -> sprintf ", %s v_%s" (c_type t) p) params))
          in
          bprintf prototypes "%s;\n" sig_;
          let cases =
            List.map
              (fun (k, _) ->
                let t = resolve unions { tname = k; targs = []; tpos = no_pos; tfunc = None } in
                sprintf "  case %d: { %s r = vex_m_%s_%s(%s%s); %sreturn r; }\n" (type_id k) rc k m
                  (share t (sprintf "*(%s *)vex_self.value" (c_type t)))
                  (String.concat "" (List.map (fun (p, _) -> ", v_" ^ p) params))
                  (release (T_contract n) "vex_self"))
              implementers
          in
          bprintf bodies "\n%s {\n  switch (vex_self.type) {\n%s  }\n  abort();\n}\n" sig_ (String.concat "" cases))
        (Hashtbl.find unions.sigs_of n))
    prog.contracts;
  async_function "vex_main" "void" T_exit_code [] [] (lowered prog.main);
  let main_body =
    "  /* The top level is the first task: the loop runs until every task ended. */\n\
    \  vex_Task top = { .frame = vex_main(), .fd = -1, .until = -1 };\n\
    \  vex_ready_push(&top);\n\
    \  vex_loop();\n\
    \  /* Stopped by a signal: every task is cancelled with the top level, which owns them. */\n\
    \  if (vex_stop) {\n\
    \    vex_cancel_task(&top);\n\
    \    vex_stopped();\n\
    \  }\n\
    \  /* Every task left waits, and none can go on. */\n\
    \  if (!top.ended) {\n\
    \    fputs(\"vex: every task waits, and none can go on.\\n\", stderr);\n\
    \    vex_cancel_task(&top);\n\
    \    return 1;\n\
    \  }\n\
    \  int code = ((vex_A_ExitCode *)top.frame)->result;\n\
    \  vex_free(top.frame);\n\
    \  return code;\n"
  in
  (* Each instance of generic code asked for so far, and those they ask for in turn. *)
  while not (Queue.is_empty pending_instances) do
    let f, s, name = Queue.pop pending_instances in
    cur := s;
    write_function ~cname_override:name f;
    cur := []
  done;
  (* message() of any error: a built-in text, an assertion's own, or the type's message(). *)
  let declared_errors = List.filter is_error_decl prog.types in
  bprintf bodies "\nstatic const char *vex_error_message(VexError e) {\n  switch (e.kind) {\n";
  List.iter
    (fun (n, text) ->
      if List.mem n message_errors then
        bprintf bodies "  case VEX_KIND_%s: return e.payload ? vex_share((const char *)e.payload) : %s;\n" n (c_string text)
      else bprintf bodies "  case VEX_KIND_%s: return %s;\n" n (c_string text))
    builtin_messages;
  (* message() owns its error: it gets its own share. *)
  List.iter (fun d -> bprintf bodies "  case VEX_KIND_%s: return vex_m_%s_message(vex_share_Error(e));\n" d.tdname d.tdname) declared_errors;
  bprintf bodies "  }\n  return VEX_TEXT(\"An error occurred.\");\n}\n";
  String.concat ""
    [
      "#include <errno.h>\n#include <math.h>\n#include <poll.h>\n#include <signal.h>\n#include <stdarg.h>\n";
      "#include <stdint.h>\n#include <stdio.h>\n#include <stdlib.h>\n#include <string.h>\n";
      "#include <unistd.h>\n#include <fcntl.h>\n#include <dirent.h>\n#include <sys/stat.h>\n#include <time.h>\n";
      "#ifdef __APPLE__\n#include <sys/random.h>\n#endif\n#ifdef __linux__\n#include <sys/syscall.h>\n#endif\n";
      (* The event loop's back end (see Waiting in the runtime). *)
      "#if defined(__linux__) && !defined(VEX_USE_POLL)\n#include <sys/epoll.h>\n#define VEX_EPOLL 1\n";
      "#elif (defined(__APPLE__) || defined(__FreeBSD__) || defined(__OpenBSD__) || defined(__NetBSD__) || defined(__DragonFly__)) && !defined(VEX_USE_POLL)\n";
      "#include <sys/event.h>\n#define VEX_KQUEUE 1\n#endif\n";
      (* Sockets, for the HTTP server and client, and the limit on open files. *)
      "#include <sys/socket.h>\n#include <sys/resource.h>\n#include <netinet/in.h>\n#include <netinet/tcp.h>\n#include <netdb.h>\n\n";
      String.concat ""
        (List.mapi (fun i n -> sprintf "#define VEX_KIND_%s %d\n" n (i + 1)) all_kinds);
      vex_head_decls;
      "typedef struct { int kind; int code; void *payload; } VexError;\n";
      "typedef struct { int64_t digits; int scale; } vex_Decimal;\n";
      "typedef struct { int64_t length; unsigned char *items; } vex_Bytes;\n";
      "typedef struct vex_LineSource vex_LineSource;\n";
      "typedef struct { vex_LineSource *source; int64_t offset; } vex_LineReader;\n";
      "typedef struct { const char *text; vex_LineSource *source; int64_t offset; } vex_Line;\n";
      "static void vex_release_lines(vex_LineSource *source);\n";
      "typedef struct { int *handle; } vex_FileWriter;\n";
      "typedef struct vex_InputNode vex_InputNode;\n";
      "typedef struct { vex_InputNode *node; } vex_InputReader;\n";
      "typedef struct { vex_InputNode *node; } vex_InputLine;\n";
      "static void vex_release_input(vex_InputNode *node);\n";
      "typedef struct { int64_t length; void *keys; void *values; uint32_t *slots; int64_t capacity; } vex_Map;\n";
      "typedef struct { int64_t port, max_body, header_ms, stop_ms; } vex_HttpServer;\n";
      "typedef struct vex_HttpReq *vex_HttpRequest;\ntypedef struct vex_HttpRes *vex_HttpResponse;\ntypedef struct vex_StopCell *vex_Stop;\n";
      "typedef struct vex_WsCell *vex_WebSocket;\ntypedef struct vex_WsRoomCell *vex_WebSocketRoom;\n";
      frame_decls;
      Buffer.contents structs;
      {|
|};
      output_error_kind ();
      {|
static void vex_out_of_memory(void);
static const char *vex_error_message(VexError e);
static const char *vex_integer_to_text(int64_t n);
static const char *vex_float_to_text(double f);
static const char *vex_concat(int count, ...);
static const char *vex_join(int64_t length, const char **items, const char *separator);
static void *vex_alloc(size_t size);
static void vex_release_Error(VexError a);
static void *vex_share_env(void *env);
static void vex_release_env(void *env);
static void vex_free(const void *p);
static void vex_retain(const void *p);
static int vex_drop(const void *p);
static int vex_only_user(const void *p);
static void *vex_room(void *p, int64_t length, size_t size);
static void *vex_copy(const void *p, int64_t length, size_t size);
static int vex_nested_later(const void *p, void (*release)(const void *), const void *a, size_t size);
static void vex_nested_end(void);
static const char *vex_share(const char *p);
static void vex_release_text(const char *p);

/* A test: its name, and its function with the values that function uses: run, or start
   when it is async. */
typedef struct { const char *name; Result_Nothing_Error (*run)(void *); void *env; vex_Frame *(*start)(void *); } vex_Test;

/* Output.log succeeds once the text and its newline are fully written. It writes with
   write(2), not stdio, so every failure is seen with its errno. An interrupted write
   is retried, and a full non-blocking output is waited for, as await promises. */
static Result_Nothing_Error vex_output_log(const char *message) {
  Result_Nothing_Error r = { 1, 0, { 0, 0 } };
  size_t length = strlen(message) + 1;
  char *line = malloc(length);
  if (!line) vex_out_of_memory();
  memcpy(line, message, length - 1);
  line[length - 1] = '\n';
  size_t written = 0;
  while (written < length) {
    ssize_t n = write(STDOUT_FILENO, line + written, length - written);
    if (n >= 0) {
      written += (size_t)n;
    } else if (errno == EINTR) {
      continue;
    } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
      struct pollfd ready = { STDOUT_FILENO, POLLOUT, 0 };
      poll(&ready, 1, -1);
    } else {
      r.ok = 0;
      r.error = (VexError){ vex_output_error_kind(errno), errno };
      break;
    }
  }
  free(line);
  return r;
}

static Result_Integer_Error vex_Integer_plus(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0 } };
  if (__builtin_add_overflow(a, b, &r.value)) {
    r.ok = 0;
    r.value = 0;
    r.error = (VexError){ VEX_KIND_OverflowError, 0 };
  }
  return r;
}

static Result_Integer_Error vex_integer_error(int kind) {
  return (Result_Integer_Error){ 0, 0, (VexError){ kind, 0, 0 } };
}
static Result_Integer_Error vex_Integer_minus(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0, 0 } };
  if (__builtin_sub_overflow(a, b, &r.value)) return vex_integer_error(VEX_KIND_OverflowError);
  return r;
}
static Result_Integer_Error vex_Integer_multiplied_by(int64_t a, int64_t b) {
  Result_Integer_Error r = { 1, 0, { 0, 0, 0 } };
  if (__builtin_mul_overflow(a, b, &r.value)) return vex_integer_error(VEX_KIND_OverflowError);
  return r;
}
static Result_Integer_Error vex_Integer_divided_by(int64_t a, int64_t b) {
  if (b == 0) return vex_integer_error(VEX_KIND_DivisionByZeroError);
  if (a == INT64_MIN && b == -1) return vex_integer_error(VEX_KIND_OverflowError);
  return (Result_Integer_Error){ 1, a / b, { 0, 0, 0 } };
}
static Result_Integer_Error vex_Integer_remainder(int64_t a, int64_t b) {
  if (b == 0) return vex_integer_error(VEX_KIND_DivisionByZeroError);
  /* INT64_MIN % -1 is undefined in C, and always 0. */
  if (b == -1) return (Result_Integer_Error){ 1, 0, { 0, 0, 0 } };
  return (Result_Integer_Error){ 1, a % b, { 0, 0, 0 } };
}

/* A Float is always finite, and -0.0 is 0.0. */
static Result_Float_Error vex_float_result(double x) {
  if (!isfinite(x)) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_OverflowError, 0, 0 } };
  return (Result_Float_Error){ 1, x == 0.0 ? 0.0 : x, { 0, 0, 0 } };
}
static Result_Float_Error vex_Float_plus(double a, double b) { return vex_float_result(a + b); }
static Result_Float_Error vex_Float_minus(double a, double b) { return vex_float_result(a - b); }
static Result_Float_Error vex_Float_multiplied_by(double a, double b) { return vex_float_result(a * b); }
static Result_Float_Error vex_Float_divided_by(double a, double b) {
  if (b == 0.0) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_DivisionByZeroError, 0, 0 } };
  return vex_float_result(a / b);
}

static int vex_Integer_equals(int64_t a, int64_t b) { return a == b; }
static int vex_Integer_is_less_than(int64_t a, int64_t b) { return a < b; }
static int vex_Integer_is_greater_than(int64_t a, int64_t b) { return a > b; }
static int vex_Integer_is_between(int64_t a, int64_t minimum, int64_t maximum) {
  return a >= minimum && a <= maximum;
}
static int vex_Float_equals(double a, double b) { return a == b; }
static int vex_Float_is_less_than(double a, double b) { return a < b; }
static int vex_Float_is_greater_than(double a, double b) { return a > b; }
static int vex_Float_is_between(double a, double minimum, double maximum) {
  return a >= minimum && a <= maximum;
}
static int vex_String_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static int vex_String_is_empty(const char *a) { return a[0] == '\0'; }
static int vex_String_contains(const char *a, const char *b) { return strstr(a, b) != 0; }
static int vex_String_starts_with(const char *a, const char *b) { return strncmp(a, b, strlen(b)) == 0; }
static int vex_String_ends_with(const char *a, const char *b) {
  size_t la = strlen(a), lb = strlen(b);
  return lb <= la && strcmp(a + la - lb, b) == 0;
}
static char *vex_string_part(const char *from, size_t length) {
  char *s = vex_alloc(length + 1);
  memcpy(s, from, length);
  s[length] = '\0';
  return s;
}
static int vex_Boolean_equals(int a, int b) { return (!a) == (!b); }
static const char *vex_Integer_to_string(int64_t a) { return vex_integer_to_text(a); }
static const char *vex_Float_to_string(double a) { return vex_float_to_text(a); }
static const char *vex_Boolean_to_string(int a) { return a ? VEX_TEXT("true") : VEX_TEXT("false"); }
static const char *vex_String_to_string(const char *a) { return vex_share(a); }
static const char *vex_Symbol_to_string(const char *a) { return vex_share(a); }

/* Bytes: raw data in a block of its own, counted even when empty. A function given Bytes
   only borrows them, and gives back values of its own. */
static vex_Bytes vex_bytes_of(int64_t length, const char *from) {
  unsigned char *items = vex_alloc((size_t)length);
  memcpy(items, from, (size_t)length);
  return (vex_Bytes){ length, items };
}
static vex_Bytes vex_String_to_bytes(const char *a) { return vex_bytes_of((int64_t)strlen(a), a); }
static int64_t vex_Bytes_length(vex_Bytes a) { return a.length; }
static int vex_Bytes_is_empty(vex_Bytes a) { return a.length == 0; }
static vex_Maybe_Integer vex_Bytes_get(vex_Bytes a, int64_t index) {
  if (index < 0 || index >= a.length) return (vex_Maybe_Integer){ 0 };
  int64_t *value = vex_alloc(sizeof *value);
  *value = a.items[index];
  return (vex_Maybe_Integer){ value };
}
static vex_Bytes vex_Bytes_append(vex_Bytes a, vex_Bytes b) {
  unsigned char *items = vex_alloc((size_t)(a.length + b.length));
  memcpy(items, a.items, (size_t)a.length);
  memcpy(items + a.length, b.items, (size_t)b.length);
  return (vex_Bytes){ a.length + b.length, items };
}
static int vex_Bytes_equals(vex_Bytes a, vex_Bytes b) {
  return a.length == b.length && memcmp(a.items, b.items, (size_t)a.length) == 0;
}
static vex_List_Integer vex_Bytes_to_integers(vex_Bytes a) {
  int64_t *items = vex_alloc((size_t)a.length * sizeof *items);
  for (int64_t i = 0; i < a.length; i++) items[i] = a.items[i];
  return (vex_List_Integer){ a.length, items };
}
static const char *vex_Bytes_to_hex(vex_Bytes a) {
  char *s = vex_alloc((size_t)a.length * 2 + 1);
  for (int64_t i = 0; i < a.length; i++) {
    s[2 * i] = "0123456789abcdef"[a.items[i] >> 4];
    s[2 * i + 1] = "0123456789abcdef"[a.items[i] & 15];
  }
  s[a.length * 2] = '\0';
  return s;
}
/* Read as UTF-8, strictly: no byte 0, which no text holds, no overlong form, no surrogate
   and nothing past U+10FFFF. The same rule as String.is_valid_utf_8 in vexc --run. */
static Result_String_Error vex_Bytes_to_string(vex_Bytes a) {
  Result_String_Error failed = { 0, 0, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  const unsigned char *p = a.items;
  int64_t i = 0, n = a.length, slow = 0;
  while (i < n) {
    /* Eight plain letters at once: none is a 0, nor starts a longer one. Otherwise, the
       eight are read one by one. */
    while (i >= slow && n - i >= 8) {
      uint64_t eight;
      memcpy(&eight, p + i, 8);
      if (((eight - 0x0101010101010101ULL) | eight) & 0x8080808080808080ULL) slow = i + 8;
      else i += 8;
    }
    if (i == n) break;
    unsigned c = p[i], low = 0x80, high = 0xBF;
    int more;
    if (c == 0) return failed;
    if (c < 0x80) { i++; continue; }
    if (c >= 0xC2 && c <= 0xDF) more = 1;
    else if (c >= 0xE0 && c <= 0xEF) { more = 2; if (c == 0xE0) low = 0xA0; if (c == 0xED) high = 0x9F; }
    else if (c >= 0xF0 && c <= 0xF4) { more = 3; if (c == 0xF0) low = 0x90; if (c == 0xF4) high = 0x8F; }
    else return failed;
    if (i + more >= n) return failed;
    if (p[i + 1] < low || p[i + 1] > high) return failed;
    for (int k = 2; k <= more; k++)
      if (p[i + k] < 0x80 || p[i + k] > 0xBF) return failed;
    i += more + 1;
  }
  char *s = vex_alloc((size_t)n + 1);
  memcpy(s, a.items, (size_t)n);
  s[n] = '\0';
  return (Result_String_Error){ 1, s, (VexError){ 0, 0, 0 } };
}
/* Bytes from numbers, each from 0 to 255, or a ConversionError. */
static Result_Bytes_Error vex_Bytes_from_integers(vex_List_Integer integers) {
  int64_t *c = integers.items;
  for (int64_t i = 0; i < integers.length; i++)
    if (c[i] < 0 || c[i] > 255)
      return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  unsigned char *items = vex_alloc((size_t)integers.length);
  for (int64_t i = 0; i < integers.length; i++) items[i] = (unsigned char)c[i];
  return (Result_Bytes_Error){ 1, { integers.length, items }, (VexError){ 0, 0, 0 } };
}
/* Bytes as Vex writes them: Bytes(value = [104, 105]). */
static const char *vex_bytes_text(vex_Bytes a) {
  char *s = vex_alloc((size_t)a.length * 5 + 24), *p = s;
  p += sprintf(p, "Bytes(value = [");
  for (int64_t i = 0; i < a.length; i++) p += sprintf(p, i ? ", %d" : "%d", a.items[i]);
  sprintf(p, "])");
  return s;
}

/* Paths, files and folders: each is its path's text. A function given one only borrows
   it. A relative path starts from the folder the program runs from. */
static int vex_path_valid(const char *p) {
  size_t n = strlen(p);
  return n > 0 && (n == 1 || p[n - 1] != '/') && !strstr(p, "//");
}
static int vex_path_part_valid(const char *p) { return *p && !strchr(p, '/'); }
/* The path, or an InvalidPathError when there is none. */
static Result_Path_Error vex_path_result(const char *p) {
  if (!p) return (Result_Path_Error){ 0, 0, (VexError){ VEX_KIND_InvalidPathError, 0, 0 } };
  return (Result_Path_Error){ 1, p, (VexError){ 0, 0, 0 } };
}
static Result_Path_Error vex_String_to_path(const char *a) { return vex_path_result(vex_path_valid(a) ? vex_share(a) : 0); }
static Result_Path_Error vex_path_from_parts(int64_t length, const char **parts) {
  if (length == 0) return vex_path_result(0);
  for (int64_t i = 0; i < length; i++)
    if (!vex_path_part_valid(parts[i])) return vex_path_result(0);
  return vex_path_result(vex_join(length, parts, "/"));
}
static const char *vex_path_join(const char *base, const char *part) {
  return strcmp(base, "/") == 0 ? vex_concat(2, "/", part) : vex_concat(3, base, "/", part);
}
static Result_Path_Error vex_Path_join(const char *a, const char *part) {
  return vex_path_result(vex_path_part_valid(part) ? vex_path_join(a, part) : 0);
}
static int vex_Path_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static const char *vex_Path_to_string(const char *a) { return vex_share(a); }
static const char *vex_File_path(const char *a) { return vex_share(a); }
static const char *vex_Directory_path(const char *a) { return vex_share(a); }

/* An errno as the error of a file or folder: not_found is the error for a path that
   leads nowhere. */
static VexError vex_fs_error(int code, int not_found) {
  int kind = VEX_KIND_UnknownFileSystemError;
  if (code == ENOENT || code == ENOTDIR) kind = not_found;
  else if (code == EACCES || code == EPERM || code == EROFS) kind = VEX_KIND_AccessDeniedError;
  else if (code == ENOSPC) kind = VEX_KIND_DiskFullError;
#ifdef EDQUOT
  else if (code == EDQUOT) kind = VEX_KIND_DiskFullError;
#endif
  return (VexError){ kind, code, 0 };
}
static VexError vex_fs_kind(int kind) { return (VexError){ kind, 0, 0 }; }
static Result_Nothing_Error vex_fs_result(VexError e) { return (Result_Nothing_Error){ !e.kind, 0, e }; }
static int vex_is_directory(const char *path) {
  struct stat st;
  return stat(path, &st) == 0 && S_ISDIR(st.st_mode);
}
static int vex_fs_open(const char *path, int flags, int mode) {
  int fd;
  do fd = open(path, flags | O_CLOEXEC, mode); while (fd < 0 && errno == EINTR);
  return fd;
}
/* A file opened to be read, or -1 with the error. */
static int vex_file_open_read(const char *path, VexError *e) {
  int fd = vex_fs_open(path, O_RDONLY, 0);
  if (fd < 0) {
    *e = errno == EISDIR ? vex_fs_kind(VEX_KIND_NotAFileError) : vex_fs_error(errno, VEX_KIND_FileNotFoundError);
    return -1;
  }
  struct stat st;
  if (fstat(fd, &st) == 0 && S_ISDIR(st.st_mode)) {
    close(fd);
    *e = vex_fs_kind(VEX_KIND_NotAFileError);
    return -1;
  }
  return fd;
}
/* A new file opened to be written, or -1 with the error: never one that exists. */
static int vex_file_open_new(const char *path, int mode, VexError *e) {
  int fd = vex_fs_open(path, O_WRONLY | O_CREAT | O_EXCL, mode);
  if (fd < 0) {
    int code = errno;
    if (code == EEXIST)
      *e = vex_fs_kind(vex_is_directory(path) ? VEX_KIND_NotAFileError : VEX_KIND_FileAlreadyExistsError);
    else *e = vex_fs_error(code, VEX_KIND_ParentDirectoryNotFoundError);
  }
  return fd;
}
static VexError vex_write_all(int fd, const unsigned char *data, size_t length) {
  size_t written = 0;
  while (written < length) {
    ssize_t n = write(fd, data + written, length - written);
    if (n >= 0) written += (size_t)n;
    else if (errno != EINTR) return vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
  }
  return vex_fs_kind(0);
}
/* Closes a written file: some disks report a failed write only then. */
static VexError vex_close_written(int fd, VexError e) {
  if (close(fd) != 0 && !e.kind && errno != EINTR) return vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
  return e;
}
/* A whole file's bytes, or the error. */
static VexError vex_file_read(const char *path, vex_Bytes *out) {
  VexError e;
  int fd = vex_file_open_read(path, &e);
  if (fd < 0) return e;
  size_t capacity = 4096, length = 0;
  unsigned char *data = malloc(capacity);
  if (!data) vex_out_of_memory();
  for (;;) {
    if (length == capacity) {
      capacity *= 2;
      data = realloc(data, capacity);
      if (!data) vex_out_of_memory();
    }
    ssize_t n = read(fd, data + length, capacity - length);
    if (n > 0) length += (size_t)n;
    else if (n == 0) break;
    else if (errno != EINTR) {
      int code = errno;
      free(data);
      close(fd);
      return code == EISDIR ? vex_fs_kind(VEX_KIND_NotAFileError) : vex_fs_error(code, VEX_KIND_UnknownFileSystemError);
    }
  }
  close(fd);
  unsigned char *items = vex_alloc(length);
  memcpy(items, data, length);
  free(data);
  *out = (vex_Bytes){ (int64_t)length, items };
  return vex_fs_kind(0);
}
static Result_Bytes_Error vex_File_bytes(const char *path) {
  vex_Bytes b = { 0, 0 };
  VexError e = vex_file_read(path, &b);
  return (Result_Bytes_Error){ !e.kind, b, e };
}
/* The text of a file: a NotUtf8TextError when its bytes are not UTF-8, or hold a 0. */
static Result_String_Error vex_File_content(const char *path) {
  vex_Bytes b;
  VexError e = vex_file_read(path, &b);
  if (e.kind) return (Result_String_Error){ 0, 0, e };
  Result_String_Error r = vex_Bytes_to_string(b);
  vex_free(b.items);
  if (!r.ok) r.error = vex_fs_kind(VEX_KIND_NotUtf8TextError);
  return r;
}
static Result_Nothing_Error vex_File_create(const char *path, const char *content) {
  VexError e;
  int fd = vex_file_open_new(path, 0666, &e);
  if (fd < 0) return vex_fs_result(e);
  return vex_fs_result(vex_close_written(fd, vex_write_all(fd, (const unsigned char *)content, strlen(content))));
}
/* How many times the program changed what a file holds or where a path leads. Adding at
   the end of a file does not count: what was read of it before is still there. */
static int64_t vex_files_changed = 0;
/* Writes to a file that exists: overwrite empties it first, append writes after its end. */
static Result_Nothing_Error vex_file_write(const char *path, int flags, const char *content) {
  int fd = vex_fs_open(path, O_WRONLY | flags, 0);
  if (fd < 0) return vex_fs_result(errno == EISDIR ? vex_fs_kind(VEX_KIND_NotAFileError) : vex_fs_error(errno, VEX_KIND_FileNotFoundError));
  return vex_fs_result(vex_close_written(fd, vex_write_all(fd, (const unsigned char *)content, strlen(content))));
}
static Result_Nothing_Error vex_File_overwrite(const char *path, const char *content) {
  vex_files_changed++;
  return vex_file_write(path, O_TRUNC, content);
}
static Result_Nothing_Error vex_File_append(const char *path, const char *content) { return vex_file_write(path, O_APPEND, content); }
static int vex_File_exists(const char *path) {
  struct stat st;
  return stat(path, &st) == 0 && !S_ISDIR(st.st_mode);
}
static int vex_Directory_exists(const char *path) { return vex_is_directory(path); }
/* Copies a file to a new one, a part at a time. A copy that failed is removed. */
static VexError vex_file_copy(const char *from, const char *to) {
  VexError e;
  int in = vex_file_open_read(from, &e);
  if (in < 0) return e;
  struct stat st;
  int out = vex_file_open_new(to, fstat(in, &st) == 0 ? (int)(st.st_mode & 0777) : 0666, &e);
  if (out < 0) {
    close(in);
    return e;
  }
  unsigned char *part = malloc(65536);
  if (!part) vex_out_of_memory();
  e = vex_fs_kind(0);
  for (;;) {
    ssize_t n = read(in, part, 65536);
    if (n == 0) break;
    if (n < 0) {
      if (errno == EINTR) continue;
      e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
      break;
    }
    e = vex_write_all(out, part, (size_t)n);
    if (e.kind) break;
  }
  free(part);
  close(in);
  e = vex_close_written(out, e);
  if (e.kind) unlink(to);
  return e;
}
static Result_Nothing_Error vex_File_copy(const char *from, const char *to) { return vex_fs_result(vex_file_copy(from, to)); }
/* Renames, but never onto something that exists: the system refuses it where it can, and
   it is checked first elsewhere. */
static int vex_rename_new(const char *from, const char *to) {
#if defined(__APPLE__) && defined(RENAME_EXCL)
  if (renamex_np(from, to, RENAME_EXCL) == 0) return 0;
  if (errno != ENOTSUP && errno != EINVAL) return -1;
#elif defined(__linux__) && defined(SYS_renameat2)
  if (syscall(SYS_renameat2, AT_FDCWD, from, AT_FDCWD, to, 1 /* RENAME_NOREPLACE */) == 0) return 0;
  if (errno != ENOSYS && errno != EINVAL) return -1;
#endif
  struct stat st;
  if (lstat(to, &st) == 0) {
    errno = EEXIST;
    return -1;
  }
  return rename(from, to);
}
/* Moves a file: on another disk, it is copied, then the first one is deleted. */
static Result_Nothing_Error vex_File_move(const char *from, const char *to) {
  struct stat st;
  vex_files_changed++;
  if (stat(from, &st) != 0) return vex_fs_result(vex_fs_error(errno, VEX_KIND_FileNotFoundError));
  if (S_ISDIR(st.st_mode)) return vex_fs_result(vex_fs_kind(VEX_KIND_NotAFileError));
  if (vex_rename_new(from, to) == 0) return vex_fs_result(vex_fs_kind(0));
  int code = errno;
  if (code == EXDEV) {
    VexError e = vex_file_copy(from, to);
    if (!e.kind && unlink(from) != 0) e = vex_fs_error(errno, VEX_KIND_FileNotFoundError);
    return vex_fs_result(e);
  }
  if (code == EEXIST)
    return vex_fs_result(vex_fs_kind(vex_is_directory(to) ? VEX_KIND_NotAFileError : VEX_KIND_FileAlreadyExistsError));
  return vex_fs_result(vex_fs_error(code, VEX_KIND_ParentDirectoryNotFoundError));
}
static Result_FileSize_Error vex_File_size(const char *path) {
  struct stat st;
  if (stat(path, &st) != 0) return (Result_FileSize_Error){ .ok = 0, .error = vex_fs_error(errno, VEX_KIND_FileNotFoundError) };
  if (S_ISDIR(st.st_mode)) return (Result_FileSize_Error){ .ok = 0, .error = vex_fs_kind(VEX_KIND_NotAFileError) };
  return (Result_FileSize_Error){ .ok = 1, .value = { (int64_t)st.st_size, { 1 } } };
}
static Result_Nothing_Error vex_File_delete(const char *path) {
  struct stat st;
  vex_files_changed++;
  if (lstat(path, &st) == 0 && S_ISDIR(st.st_mode)) return vex_fs_result(vex_fs_kind(VEX_KIND_NotAFileError));
  if (unlink(path) != 0) return vex_fs_result(vex_fs_error(errno, VEX_KIND_FileNotFoundError));
  return vex_fs_result(vex_fs_kind(0));
}
/* The error for a folder that cannot be opened: a file there is not a folder. */
static VexError vex_directory_error(const char *path, int code) {
  struct stat st;
  if (stat(path, &st) == 0 && !S_ISDIR(st.st_mode)) return vex_fs_kind(VEX_KIND_NotADirectoryError);
  return vex_fs_error(code, VEX_KIND_DirectoryNotFoundError);
}
typedef struct { const char **items; int64_t length, capacity; } vex_paths;
static void vex_paths_add(vex_paths *l, const char *p) {
  if (l->length == l->capacity) {
    l->capacity = l->capacity ? l->capacity * 2 : 16;
    l->items = realloc(l->items, (size_t)l->capacity * sizeof *l->items);
    if (!l->items) vex_out_of_memory();
  }
  l->items[l->length++] = p;
}
static int vex_path_order(const void *a, const void *b) { return strcmp(*(const char *const *)a, *(const char *const *)b); }
/* The files of a folder, and with recursive those of the folders inside it. */
static VexError vex_directory_list(const char *path, int recursive, vex_paths *out) {
  DIR *d = opendir(path);
  if (!d) return vex_directory_error(path, errno);
  VexError e = vex_fs_kind(0);
  struct dirent *entry;
  while ((entry = readdir(d))) {
    if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
    const char *child = vex_path_join(path, entry->d_name);
    if (vex_is_directory(child)) {
      if (recursive) e = vex_directory_list(child, 1, out);
      vex_release_text(child);
      if (e.kind) break;
    } else vex_paths_add(out, child);
  }
  closedir(d);
  return e;
}
static Result_List_File_Error vex_Directory_files(const char *path, int recursive) {
  vex_paths l = { 0, 0, 0 };
  VexError e = vex_directory_list(path, recursive, &l);
  if (e.kind) {
    for (int64_t i = 0; i < l.length; i++) vex_release_text(l.items[i]);
    free(l.items);
    return (Result_List_File_Error){ 0, { 0, 0 }, e };
  }
  if (l.length) qsort(l.items, (size_t)l.length, sizeof *l.items, vex_path_order);
  const char **items = vex_alloc((size_t)l.length * sizeof *items);
  if (l.length) memcpy(items, l.items, (size_t)l.length * sizeof *items);
  free(l.items);
  return (Result_List_File_Error){ 1, { l.length, items }, vex_fs_kind(0) };
}
/* Makes one folder: a folder already there is a DirectoryAlreadyExistsError. */
static VexError vex_make_directory(const char *path) {
  if (mkdir(path, 0777) == 0) return vex_fs_kind(0);
  int code = errno;
  if (code == EEXIST) return vex_fs_kind(vex_is_directory(path) ? VEX_KIND_DirectoryAlreadyExistsError : VEX_KIND_NotADirectoryError);
  return vex_fs_error(code, VEX_KIND_ParentDirectoryNotFoundError);
}
/* With parents, each missing folder that holds it is made first, from the outside in. */
static Result_Nothing_Error vex_Directory_create(const char *path, int parents) {
  if (parents) {
    size_t n = strlen(path);
    char *prefix = malloc(n + 1);
    if (!prefix) vex_out_of_memory();
    for (size_t i = 1; i < n; i++) {
      if (path[i] != '/') continue;
      memcpy(prefix, path, i);
      prefix[i] = '\0';
      VexError e = vex_make_directory(prefix);
      if (e.kind && e.kind != VEX_KIND_DirectoryAlreadyExistsError) {
        free(prefix);
        return vex_fs_result(e.kind == VEX_KIND_ParentDirectoryNotFoundError ? vex_fs_kind(VEX_KIND_UnknownFileSystemError) : e);
      }
    }
    free(prefix);
  }
  return vex_fs_result(vex_make_directory(path));
}
/* Deletes a folder, only when it is empty. */
static Result_Nothing_Error vex_Directory_delete(const char *path) {
  if (rmdir(path) == 0) return vex_fs_result(vex_fs_kind(0));
  int code = errno;
  if (code == ENOTEMPTY || code == EEXIST) return vex_fs_result(vex_fs_kind(VEX_KIND_DirectoryNotEmptyError));
  return vex_fs_result(vex_directory_error(path, code));
}
/* Line by line: a reader is a file's source and where its next line starts. The source is
   shared by every reader and line made from one lines(): the path, and a part of the file
   read ahead, so the file is opened once per part and not once per line. Only the part
   and one line are in memory.
   A line is taken from the part only when it is whole there: at the end of the part, the
   file is read again, which finds the lines added meanwhile. The part is also read again
   once the program overwrote, moved or deleted any file (see vex_files_changed), so what
   it wrote is what it reads. */
#define VEX_LINES_PART 65536
struct vex_LineSource {
  const char *path;
  char *data;             /* the part: length bytes of the file, from its byte at */
  int64_t at;
  size_t length, capacity;
  int64_t changed;        /* vex_files_changed when it was read */
};
static vex_LineReader vex_File_lines(const char *path) {
  vex_LineSource *source = vex_alloc(sizeof *source);
  *source = (vex_LineSource){ vex_share(path), 0, 0, 0, 0, 0 };
  return (vex_LineReader){ source, 0 };
}
static void vex_release_lines(vex_LineSource *source) {
  if (!vex_drop(source)) return;
  vex_release_text(source->path);
  free(source->data);
  vex_free(source);
}
/* Reads the part starting at offset: at least up to the first "\n", or the end of the
   file. */
static VexError vex_lines_fill(vex_LineSource *s, int64_t offset) {
  VexError e;
  s->at = offset;
  s->length = 0;
  s->changed = vex_files_changed;
  int fd = vex_file_open_read(s->path, &e);
  if (fd < 0) return e;
  if (lseek(fd, (off_t)offset, SEEK_SET) < 0) {
    e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
    close(fd);
    return e;
  }
  /* The room a long line took is given back. */
  if (s->capacity != VEX_LINES_PART) {
    free(s->data);
    s->capacity = VEX_LINES_PART;
    s->data = malloc(s->capacity);
    if (!s->data) vex_out_of_memory();
  }
  for (;;) {
    if (s->length == s->capacity) {
      s->capacity *= 2;
      s->data = realloc(s->data, s->capacity);
      if (!s->data) vex_out_of_memory();
    }
    ssize_t n = read(fd, s->data + s->length, s->capacity - s->length);
    if (n < 0) {
      if (errno == EINTR) continue;
      e = vex_fs_error(errno, VEX_KIND_UnknownFileSystemError);
      s->length = 0;
      close(fd);
      return e;
    }
    if (n == 0) break;
    s->length += (size_t)n;
    if (memchr(s->data + s->length - n, '\n', (size_t)n)) break;
  }
  close(fd);
  return vex_fs_kind(0);
}
static Result_Maybe_Line_Error vex_LineReader_next(vex_LineReader r) {
  vex_LineSource *s = r.source;
  const char *from = 0, *end = 0;
  size_t left = 0;
  if (s->changed == vex_files_changed && r.offset >= s->at && r.offset - s->at < (int64_t)s->length) {
    from = s->data + (r.offset - s->at);
    left = s->length - (size_t)(r.offset - s->at);
    end = memchr(from, '\n', left);
  }
  if (!end) {
    VexError e = vex_lines_fill(s, r.offset);
    if (e.kind) return (Result_Maybe_Line_Error){ 0, { 0 }, e };
    from = s->data;
    left = s->length;
    /* At the end of the file: no more lines. */
    if (left == 0) return (Result_Maybe_Line_Error){ 1, { 0 }, vex_fs_kind(0) };
    end = memchr(from, '\n', left);
  }
  int64_t length = end ? end - from : (int64_t)left;
  Result_String_Error text = vex_Bytes_to_string((vex_Bytes){ length, (unsigned char *)from });
  if (!text.ok) return (Result_Maybe_Line_Error){ 0, { 0 }, vex_fs_kind(VEX_KIND_NotUtf8TextError) };
  vex_Line *line = vex_alloc(sizeof *line);
  vex_retain(s);
  *line = (vex_Line){ text.value, s, r.offset + length + (end != 0) };
  return (Result_Maybe_Line_Error){ 1, { line }, vex_fs_kind(0) };
}
static const char *vex_Line_text(vex_Line a) { return vex_share(a.text); }
static vex_LineReader vex_Line_next(vex_Line a) {
  vex_retain(a.source);
  return (vex_LineReader){ a.source, a.offset };
}
/* The console's input, read with read(2) into a buffer of its own rather than stdio's, so
   the event loop can see whether a line is there before waiting for stdin. */
static struct {
  char *data;
  size_t start, length; /* what was read and not used yet: length bytes, from start */
  size_t capacity;
  int ended, error;
} vex_stdin;
/* Reads what stdin gives at once, after the buffer; 0 at the end or on an error. Called
   when no whole line is left, so only the start of one is moved to the front. */
static int vex_input_fill(void) {
  if (vex_stdin.start) {
    memmove(vex_stdin.data, vex_stdin.data + vex_stdin.start, vex_stdin.length);
    vex_stdin.start = 0;
  }
  if (vex_stdin.capacity - vex_stdin.length < 4096) {
    vex_stdin.capacity = vex_stdin.capacity * 2 + 65536;
    vex_stdin.data = realloc(vex_stdin.data, vex_stdin.capacity);
    if (!vex_stdin.data) vex_out_of_memory();
  }
  ssize_t n;
  do n = read(STDIN_FILENO, vex_stdin.data + vex_stdin.length, vex_stdin.capacity - vex_stdin.length);
  while (n < 0 && errno == EINTR);
  if (n > 0) vex_stdin.length += (size_t)n;
  else if (n == 0) vex_stdin.ended = 1;
  else vex_stdin.error = errno;
  return n > 0;
}
static int vex_input_has_line(void) {
  return vex_stdin.ended || vex_stdin.error || (vex_stdin.length && memchr(vex_stdin.data + vex_stdin.start, '\n', vex_stdin.length));
}
/* Whether the next line, the end or an error is there, reading only what stdin already has. */
static int vex_input_ready(void) {
  while (!vex_input_has_line()) {
    if (!vex_fd_ready(STDIN_FILENO, POLLIN)) return 0;
    vex_input_fill();
  }
  return 1;
}
/* The next line of the input: 1 with its text, without its "\n", 0 once the input ended,
   or -1 with the error. */
static int vex_input_read(const char **text, VexError *e) {
  while (!vex_input_has_line()) vex_input_fill();
  char *data = vex_stdin.data + vex_stdin.start;
  char *end = vex_stdin.length ? memchr(data, '\n', vex_stdin.length) : NULL;
  /* The lines read before an error come first. */
  if (!end && vex_stdin.error) {
    *e = (VexError){ VEX_KIND_UnknownInputError, vex_stdin.error, 0 };
    vex_stdin.error = 0;
    return -1;
  }
  if (!end && vex_stdin.length == 0) return 0;
  size_t n = end ? (size_t)(end - data) : vex_stdin.length;
  size_t taken = end ? n + 1 : n;
  Result_String_Error r = vex_Bytes_to_string((vex_Bytes){ (int64_t)n, (unsigned char *)data });
  vex_stdin.start += taken;
  vex_stdin.length -= taken;
  if (!r.ok) {
    *e = (VexError){ VEX_KIND_NotUtf8TextError, 0, 0 };
    return -1;
  }
  *text = r.value;
  return 1;
}
static Result_Maybe_String_Error vex_input_line(void) {
  const char *text = NULL;
  VexError e = { 0, 0, 0 };
  int found = vex_input_read(&text, &e);
  if (found < 0) return (Result_Maybe_String_Error){ 0, { 0 }, e };
  if (found == 0) return (Result_Maybe_String_Error){ 1, { 0 }, e };
  const char **box = vex_alloc(sizeof *box);
  *box = text;
  return (Result_Maybe_String_Error){ 1, { box }, e };
}
/* A reader of the console's input is a node, read at its first next(), which keeps what
   it read: the line's text and the node of the line after it, the end, or the error. */
struct vex_InputNode {
  int state; /* 0: not read yet, 1: a line, 2: the end, 3: an error */
  const char *text;
  vex_InputNode *next;
  VexError error;
};
static vex_InputNode *vex_input_node(void) {
  vex_InputNode *node = vex_alloc(sizeof *node);
  *node = (vex_InputNode){ 0, NULL, NULL, { 0, 0, 0 } };
  return node;
}
/* Frees the nodes no longer used one after the other, so a long chain of lines read and
   kept is freed without going deeper on the stack. */
static void vex_release_input(vex_InputNode *node) {
  while (node && vex_drop(node)) {
    vex_InputNode *next = node->next;
    if (node->text) vex_release_text(node->text);
    vex_free(node);
    node = next;
  }
}
static vex_InputReader vex_input_lines(void) { return (vex_InputReader){ vex_input_node() }; }
static Result_Maybe_InputLine_Error vex_InputReader_next(vex_InputReader r) {
  vex_InputNode *node = r.node;
  if (node->state == 0) {
    int found = vex_input_read(&node->text, &node->error);
    node->state = found > 0 ? 1 : found == 0 ? 2 : 3;
    if (found > 0) node->next = vex_input_node();
  }
  if (node->state == 3) return (Result_Maybe_InputLine_Error){ 0, { 0 }, node->error };
  if (node->state == 2) return (Result_Maybe_InputLine_Error){ 1, { 0 }, (VexError){ 0, 0, 0 } };
  vex_InputLine *line = vex_alloc(sizeof *line);
  vex_retain(node);
  *line = (vex_InputLine){ node };
  return (Result_Maybe_InputLine_Error){ 1, { line }, (VexError){ 0, 0, 0 } };
}
static const char *vex_InputLine_text(vex_InputLine a) { return vex_share(a.node->text); }
static vex_InputReader vex_InputLine_next(vex_InputLine a) {
  vex_retain(a.node->next);
  return (vex_InputReader){ a.node->next };
}
/* A writer adds lines at the end of a file that exists. */
static Result_FileWriter_Error vex_File_writer(const char *path) {
  int fd = vex_fs_open(path, O_WRONLY | O_APPEND, 0);
  if (fd < 0) {
    VexError e = errno == EISDIR ? vex_fs_kind(VEX_KIND_NotAFileError) : vex_fs_error(errno, VEX_KIND_FileNotFoundError);
    return (Result_FileWriter_Error){ 0, { 0 }, e };
  }
  int *handle = vex_alloc(sizeof *handle);
  *handle = fd;
  return (Result_FileWriter_Error){ 1, { handle }, vex_fs_kind(0) };
}
/* The line and its "\n", in one write. */
static Result_Nothing_Error vex_FileWriter_append_line(vex_FileWriter w, const char *line) {
  size_t length = strlen(line);
  unsigned char *data = malloc(length + 1);
  if (!data) vex_out_of_memory();
  memcpy(data, line, length);
  data[length] = '\n';
  VexError e = vex_write_all(*w.handle, data, length + 1);
  free(data);
  return vex_fs_result(e);
}
/* A size: the exact number of bytes, and as people read it, by powers of 1000. The same
   steps as file_size_text in vexc --run. */
static int64_t vex_FileSize_byte_count(vex_FileSize a) { return vex_FileSize_total(a); }
static const char *vex_FileSize_to_text(vex_FileSize size) {
  int64_t a = vex_FileSize_total(size);
  char text[64];
  if (a < 1000) snprintf(text, sizeof text, a == 1 ? "1 byte" : "%lld bytes", (long long)a);
  else {
    static const char *names[] = { "KB", "MB", "GB", "TB", "PB", "EB" };
    int64_t unit = 1000;
    for (int i = 0; i < 6; i++) {
      int64_t d = unit / 10;
      int64_t tenths = a / d + (a % d >= (d + 1) / 2 ? 1 : 0);
      if (tenths >= 10000 && i < 5) { unit *= 1000; continue; }
      if (tenths % 10 == 0) snprintf(text, sizeof text, "%lld %s", (long long)(tenths / 10), names[i]);
      else snprintf(text, sizeof text, "%lld.%lld %s", (long long)(tenths / 10), (long long)(tenths % 10), names[i]);
      break;
    }
  }
  return vex_concat(1, text);
}
/* A number and its unit known only while running (written ones are checked while
   compiling): the same steps as quantity_error in vexc --run. */
#define VEX_QUANTITY(Name) \
  static Result_##Name##_Error vex_##Name##_of(int64_t value, vex_E_##Name##Unit unit) { \
    if (value < 0) return (Result_##Name##_Error){ .ok = 0, .error = { VEX_KIND_Negative##Name##Error, 0, 0 } }; \
    if (value > INT64_MAX / vex_##Name##_units[unit.tag]) return (Result_##Name##_Error){ .ok = 0, .error = { VEX_KIND_OverflowError, 0, 0 } }; \
    return (Result_##Name##_Error){ .ok = 1, .value = { value, unit } }; \
  }
VEX_QUANTITY(Duration)
VEX_QUANTITY(FileSize)
static int64_t vex_Duration_to_milliseconds(vex_Duration a) { return vex_Duration_total(a); }
static int vex_Duration_equals(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) == vex_Duration_total(b); }
static int vex_Duration_is_less_than(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) < vex_Duration_total(b); }
static int vex_Duration_is_greater_than(vex_Duration a, vex_Duration b) { return vex_Duration_total(a) > vex_Duration_total(b); }
static int vex_Symbol_equals(const char *a, const char *b) { return strcmp(a, b) == 0; }
static double vex_Integer_to_float(int64_t a) { return (double)a; }
/* A number written the way Vex writes one: -12, or 2.5 when decimals are allowed. */
static int vex_number_text(const char *s, int decimals) {
  const char *p = s + (*s == '-');
  const char *q = p;
  while (*q >= '0' && *q <= '9') q++;
  if (q == p) return 0;
  if (*q == '\0') return 1;
  if (!decimals || *q != '.') return 0;
  const char *r = ++q;
  while (*r >= '0' && *r <= '9') r++;
  return r > q && *r == '\0';
}
static Result_Integer_Error vex_String_to_integer(const char *a) {
  if (!vex_number_text(a, 0)) return vex_integer_error(VEX_KIND_ConversionError);
  errno = 0;
  long long n = strtoll(a, 0, 10);
  if (errno == ERANGE) return vex_integer_error(VEX_KIND_ConversionError);
  return (Result_Integer_Error){ 1, (int64_t)n, { 0, 0, 0 } };
}
static Result_Float_Error vex_String_to_float(const char *a) {
  double f = vex_number_text(a, 1) ? strtod(a, 0) : NAN;
  if (!isfinite(f)) return (Result_Float_Error){ 0, 0.0, (VexError){ VEX_KIND_ConversionError, 0, 0 } };
  return (Result_Float_Error){ 1, f == 0.0 ? 0.0 : f, { 0, 0, 0 } };
}
/* An Integer holds -2^63 up to 2^63 - 1. */
static Result_Integer_Error vex_float_to_integer(double r) {
  if (!(r >= -9223372036854775808.0 && r < 9223372036854775808.0)) return vex_integer_error(VEX_KIND_OverflowError);
  return (Result_Integer_Error){ 1, (int64_t)r, { 0, 0, 0 } };
}
static Result_Integer_Error vex_Float_round(double a) { return vex_float_to_integer(round(a)); }
static Result_Integer_Error vex_Float_floor(double a) { return vex_float_to_integer(floor(a)); }
static Result_Integer_Error vex_Float_ceil(double a) { return vex_float_to_integer(ceil(a)); }
static int vex_Boolean_not(int a) { return !a; }
/* Functions, not && and ||: both sides are always evaluated, like any argument. */
static int vex_Boolean_and(int a, int b) { return a && b; }
static int vex_Boolean_or(int a, int b) { return a || b; }

/* A Decimal is digits / 10^scale, with 64-bit digits and a scale from 0 to 18. The
   compiler runs the same steps when it checks a constructor at compile time. */
static const int64_t vex_pow10[19] = {
  1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000,
  100000000000, 1000000000000, 10000000000000, 100000000000000, 1000000000000000,
  10000000000000000, 100000000000000000, 1000000000000000000
};
static Result_Decimal_Error vex_decimal_ok(int64_t digits, int scale) {
  return (Result_Decimal_Error){ 1, (vex_Decimal){ digits, scale }, { 0, 0, 0 } };
}
static Result_Decimal_Error vex_decimal_error(int kind) {
  return (Result_Decimal_Error){ 0, (vex_Decimal){ 0, 0 }, (VexError){ kind, 0, 0 } };
}
static int vex_decimal_rescale(vex_Decimal a, int scale, int64_t *out) {
  return !__builtin_mul_overflow(a.digits, vex_pow10[scale - a.scale], out);
}

/* Random: bytes from the system's secure source, which has no seed to guess. */
static void vex_random_fill(void *p, size_t n) {
  char *b = p;
  while (n) {
    size_t k = n > 256 ? 256 : n;
    if (getentropy(b, k) != 0) {
      fputs("The system gave no random bytes.\n", stderr);
      exit(70);
    }
    b += k;
    n -= k;
  }
}
/* Asking the system costs far more than a number, so 32 are asked at once, the most it
   gives in one call. Each is used once, then erased. */
static uint64_t vex_random_u64(void) {
  static uint64_t ready[32];
  static int left = 0;
  if (left == 0) {
    vex_random_fill(ready, sizeof ready);
    left = 32;
  }
  uint64_t r = ready[--left];
  ready[left] = 0;
  return r;
}
/* A number from 0 to n - 1, each as likely: the few draws that would favour the small
   numbers are drawn again. */
static uint64_t vex_random_below(uint64_t n) {
  uint64_t least = -n % n, r;
  do r = vex_random_u64(); while (r < least);
  return r % n;
}
/* From minimum to maximum, both included. The whole range of Integer has 2^64 values. */
static uint64_t vex_random_between(int64_t minimum, int64_t maximum) {
  uint64_t span = (uint64_t)maximum - (uint64_t)minimum + 1;
  return (uint64_t)minimum + (span == 0 ? vex_random_u64() : vex_random_below(span));
}
static Result_Integer_Error vex_random_integer(int64_t minimum, int64_t maximum) {
  if (minimum > maximum) return vex_integer_error(VEX_KIND_EmptyRangeError);
  return (Result_Integer_Error){ 1, (int64_t)vex_random_between(minimum, maximum), { 0, 0, 0 } };
}
/* `length` bytes from the system's secure source. */
static Result_Bytes_Error vex_random_bytes(int64_t length) {
  if (length < 0) return (Result_Bytes_Error){ 0, { 0, 0 }, (VexError){ VEX_KIND_NegativeLengthError, 0, 0 } };
  unsigned char *items = vex_alloc((size_t)length);
  vex_random_fill(items, (size_t)length);
  return (Result_Bytes_Error){ 1, { length, items }, (VexError){ 0, 0, 0 } };
}
/* A value with `scale` digits after the dot, from minimum to maximum, both included:
   the bounds are never rounded, so the value always lies between them. In 128 bits,
   the bounds at that scale cannot overflow; only the value can fail to fit a Decimal. */
static __int128 vex_random_bound(vex_Decimal a, int scale, int up) {
  if (scale >= a.scale) return (__int128)a.digits * vex_pow10[scale - a.scale];
  int64_t q = vex_pow10[a.scale - scale], d = a.digits / q, r = a.digits % q;
  if (r != 0 && up && a.digits > 0) d++;
  if (r != 0 && !up && a.digits < 0) d--;
  return d;
}
static Result_Decimal_Error vex_random_decimal(vex_Decimal minimum, vex_Decimal maximum, int64_t scale) {
  if (scale < 0 || scale > 18) return vex_decimal_error(VEX_KIND_OverflowError);
  __int128 low = vex_random_bound(minimum, (int)scale, 1), high = vex_random_bound(maximum, (int)scale, 0);
  if (low > high) return vex_decimal_error(VEX_KIND_EmptyRangeError);
  if (low < INT64_MIN || high > INT64_MAX) return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok((int64_t)vex_random_between((int64_t)low, (int64_t)high), (int)scale);
}
static Result_Decimal_Error vex_Decimal_plus(vex_Decimal a, vex_Decimal b) {
  int s = a.scale > b.scale ? a.scale : b.scale;
  int64_t x, y, r;
  if (!vex_decimal_rescale(a, s, &x) || !vex_decimal_rescale(b, s, &y) || __builtin_add_overflow(x, y, &r))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, s);
}
static Result_Decimal_Error vex_Decimal_minus(vex_Decimal a, vex_Decimal b) {
  int s = a.scale > b.scale ? a.scale : b.scale;
  int64_t x, y, r;
  if (!vex_decimal_rescale(a, s, &x) || !vex_decimal_rescale(b, s, &y) || __builtin_sub_overflow(x, y, &r))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, s);
}
/* Every digit is kept: 2.50 times 1.2 is 3.000. */
static Result_Decimal_Error vex_Decimal_multiplied_by(vex_Decimal a, vex_Decimal b) {
  int64_t r;
  if (a.scale + b.scale > 18 || __builtin_mul_overflow(a.digits, b.digits, &r))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, a.scale + b.scale);
}
/* Whole parts first, then the parts after the dot, which always fit side by side. */
static int vex_decimal_compare(vex_Decimal a, vex_Decimal b) {
  int64_t ia = a.digits / vex_pow10[a.scale], ib = b.digits / vex_pow10[b.scale];
  if (ia != ib) return ia < ib ? -1 : 1;
  int s = a.scale > b.scale ? a.scale : b.scale;
  int64_t fa = (a.digits % vex_pow10[a.scale]) * vex_pow10[s - a.scale];
  int64_t fb = (b.digits % vex_pow10[b.scale]) * vex_pow10[s - b.scale];
  return (fa > fb) - (fa < fb);
}
static int vex_Decimal_equals(vex_Decimal a, vex_Decimal b) { return vex_decimal_compare(a, b) == 0; }

/* Maps: keys and values in the order they were added, and slots, a table that finds
   the place of a key from its hash. A slot holds that place plus one, or 0 when empty: a
   map holds 4 billion keys at most, so a slot is half as large as a pointer. There are
   always at least twice as many slots as keys, so a search ends quickly. */
typedef uint64_t (*vex_key_hash)(const void *);
typedef int (*vex_key_equals)(const void *, const void *);
static uint64_t vex_mix(uint64_t x) {
  x ^= x >> 30; x *= 0xbf58476d1ce4e5b9ULL;
  x ^= x >> 27; x *= 0x94d049bb133111ebULL;
  return x ^ (x >> 31);
}
static uint64_t vex_hash_Integer(const void *p) { return vex_mix((uint64_t)*(const int64_t *)p); }
static int vex_key_equals_Integer(const void *a, const void *b) { return *(const int64_t *)a == *(const int64_t *)b; }
static uint64_t vex_hash_Boolean(const void *p) { return vex_mix(!*(const int *)p); }
static int vex_key_equals_Boolean(const void *a, const void *b) { return !*(const int *)a == !*(const int *)b; }
static uint64_t vex_hash_String(const void *p) {
  uint64_t h = 1469598103934665603ULL;
  for (const unsigned char *s = (const unsigned char *)*(const char *const *)p; *s; s++) h = (h ^ *s) * 1099511628211ULL;
  return vex_mix(h);
}
static int vex_key_equals_String(const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b) == 0;
}
/* 2.5 and 2.50 are the same key: the zeros at the end are dropped before hashing. */
static uint64_t vex_hash_Decimal(const void *p) {
  vex_Decimal d = *(const vex_Decimal *)p;
  while (d.scale > 0 && d.digits % 10 == 0) { d.digits /= 10; d.scale--; }
  return vex_mix((uint64_t)d.digits ^ ((uint64_t)d.scale << 58));
}
static int vex_key_equals_Decimal(const void *a, const void *b) {
  return vex_decimal_compare(*(const vex_Decimal *)a, *(const vex_Decimal *)b) == 0;
}
/* An enumerable is known by its tag alone. */
static uint64_t vex_hash_tag(const void *p) { return vex_mix((uint64_t)*(const int *)p); }
static int vex_key_equals_tag(const void *a, const void *b) { return *(const int *)a == *(const int *)b; }

/* New slots for a map, all empty. */
static void vex_map_slots(vex_Map *m, int64_t capacity) {
  m->capacity = capacity;
  m->slots = vex_alloc((size_t)capacity * sizeof *m->slots);
  memset(m->slots, 0, (size_t)capacity * sizeof *m->slots);
}
/* The first empty slot for a key that is not in the map. */
static uint64_t vex_map_free_slot(const vex_Map *m, const void *key, vex_key_hash hash) {
  uint64_t s = hash(key) & (uint64_t)(m->capacity - 1);
  while (m->slots[s]) s = (s + 1) & (uint64_t)(m->capacity - 1);
  return s;
}
/* The place of key in the map, or -1. */
static int64_t vex_map_find(vex_Map m, const void *key, size_t ks, vex_key_hash hash, vex_key_equals equals) {
  if (m.capacity == 0) return -1;
  for (uint64_t i = hash(key) & (uint64_t)(m.capacity - 1);; i = (i + 1) & (uint64_t)(m.capacity - 1)) {
    int64_t s = m.slots[i];
    if (s == 0) return -1;
    if (equals((const char *)m.keys + (s - 1) * ks, key)) return s - 1;
  }
}
/* A map of n keys and values, in order. A key given again keeps its first place, with the
   last value given for it. */
static vex_Map vex_map_build(int64_t n, const void *keys, const void *values, size_t ks, size_t vs,
                             vex_key_hash hash, vex_key_equals equals) {
  vex_Map m = { 0, vex_alloc(n * ks), vex_alloc(n * vs), 0, 0 };
  if (n >= UINT32_MAX) vex_out_of_memory();
  int64_t capacity = 1;
  while (capacity < 2 * n) capacity *= 2;
  vex_map_slots(&m, capacity);
  for (int64_t i = 0; i < n; i++) {
    const char *key = (const char *)keys + i * ks, *value = (const char *)values + i * vs;
    int64_t j = vex_map_find(m, key, ks, hash, equals);
    if (j >= 0) { memcpy((char *)m.values + j * vs, value, vs); continue; }
    memcpy((char *)m.keys + m.length * ks, key, ks);
    memcpy((char *)m.values + m.length * vs, value, vs);
    m.slots[vex_map_free_slot(&m, key, hash)] = (uint32_t)++m.length;
  }
  return m;
}
/* A map with the same keys and values, in blocks of its own with room for one more. */
__attribute__((unused)) static vex_Map vex_map_copy(vex_Map m, size_t ks, size_t vs) {
  vex_Map r = m;
  r.keys = vex_copy(m.keys, m.length, ks);
  r.values = vex_copy(m.values, m.length, vs);
  r.slots = vex_alloc((size_t)m.capacity * sizeof *m.slots);
  memcpy(r.slots, m.slots, (size_t)m.capacity * sizeof *m.slots);
  return r;
}
/* Adds a key that is not in the map, at the end, with its value. The map is changed in
   place: nothing else uses it. */
__attribute__((unused)) static void vex_map_add(vex_Map *m, const void *key, const void *value, size_t ks, size_t vs, vex_key_hash hash) {
  if (m->length + 1 >= UINT32_MAX) vex_out_of_memory();
  m->keys = vex_room(m->keys, m->length, ks);
  m->values = vex_room(m->values, m->length, vs);
  memcpy((char *)m->keys + m->length * ks, key, ks);
  memcpy((char *)m->values + m->length * vs, value, vs);
  m->length++;
  if (m->capacity >= 2 * m->length) {
    m->slots[vex_map_free_slot(m, key, hash)] = (uint32_t)m->length;
    return;
  }
  /* Twice as many slots, where each key is given its place again. */
  vex_free(m->slots);
  vex_map_slots(m, 2 * m->capacity);
  for (int64_t i = 0; i < m->length; i++)
    m->slots[vex_map_free_slot(m, (const char *)m->keys + i * ks, hash)] = (uint32_t)(i + 1);
}
/* Sets are maps whose values take no room. Both sets' values, in order, without duplicates. */
static vex_Map vex_set_union(vex_Map a, vex_Map b, size_t ks, vex_key_hash hash, vex_key_equals equals) {
  char *keys = vex_alloc((a.length + b.length) * ks);
  memcpy(keys, a.keys, a.length * ks);
  memcpy(keys + a.length * ks, b.keys, b.length * ks);
  vex_Map r = vex_map_build(a.length + b.length, keys, keys, ks, 0, hash, equals);
  vex_free(keys);
  return r;
}
/* The values of a that b has too (present = 1), or that b does not have (present = 0). */
static vex_Map vex_set_keep(vex_Map a, vex_Map b, int present, size_t ks, vex_key_hash hash, vex_key_equals equals) {
  char *keys = vex_alloc(a.length * ks);
  int64_t n = 0;
  for (int64_t i = 0; i < a.length; i++) {
    const char *key = (const char *)a.keys + i * ks;
    if ((vex_map_find(b, key, ks, hash, equals) >= 0) == present) memcpy(keys + n++ * ks, key, ks);
  }
  vex_Map r = vex_map_build(n, keys, keys, ks, 0, hash, equals);
  vex_free(keys);
  return r;
}
/* A new map: the same, without key. Always new, even without the key: its blocks are its own. */
static vex_Map vex_map_without(vex_Map m, const void *key, size_t ks, size_t vs, vex_key_hash hash, vex_key_equals equals) {
  int64_t j = vex_map_find(m, key, ks, hash, equals);
  if (j < 0) return vex_map_copy(m, ks, vs);
  int64_t n = m.length - 1;
  vex_Map r = { n, vex_alloc(n * ks), vex_alloc(n * vs), 0, 0 };
  memcpy(r.keys, m.keys, j * ks);
  memcpy(r.values, m.values, j * vs);
  memcpy((char *)r.keys + j * ks, (const char *)m.keys + (j + 1) * ks, (n - j) * ks);
  memcpy((char *)r.values + j * vs, (const char *)m.values + (j + 1) * vs, (n - j) * vs);
  int64_t capacity = 1;
  while (capacity < 2 * n) capacity *= 2;
  vex_map_slots(&r, capacity);
  for (int64_t i = 0; i < n; i++) r.slots[vex_map_free_slot(&r, (const char *)r.keys + i * ks, hash)] = (uint32_t)(i + 1);
  return r;
}
static int vex_Decimal_is_less_than(vex_Decimal a, vex_Decimal b) { return vex_decimal_compare(a, b) < 0; }
static int vex_Decimal_is_greater_than(vex_Decimal a, vex_Decimal b) { return vex_decimal_compare(a, b) > 0; }
static int vex_Decimal_is_between(vex_Decimal a, vex_Decimal minimum, vex_Decimal maximum) {
  return vex_decimal_compare(a, minimum) >= 0 && vex_decimal_compare(a, maximum) <= 0;
}
/* What a division leaves after the kept digits, compared with half of the last one. */
enum { VEX_EXACT, VEX_BELOW_HALF, VEX_HALF, VEX_ABOVE_HALF };
static uint64_t vex_magnitude(int64_t d) { return d < 0 ? 0 - (uint64_t)d : (uint64_t)d; }
/* The magnitude of ua / ub * 10^e, cut to a whole number, and what it leaves; 0 when it
   cannot fit. Each digit is found by adding the remainder ten times, so nothing
   overflows. */
static int vex_magnitude_divide(uint64_t ua, uint64_t ub, int e, uint64_t *q, int *rest) {
  if (e >= 0) {
    uint64_t t = ua / ub, r = ua % ub;
    for (int i = 0; i < e; i++) {
      if (t > 922337203685477580ULL) return 0;
      uint64_t r10 = 0, digit = 0;
      for (int j = 0; j < 10; j++) {
        r10 += r;
        if (r10 >= ub) { r10 -= ub; digit++; }
      }
      t = t * 10 + digit;
      r = r10;
    }
    *q = t;
    *rest = r == 0 ? VEX_EXACT : r < ub - r ? VEX_BELOW_HALF : r == ub - r ? VEX_HALF : VEX_ABOVE_HALF;
  } else {
    uint64_t p = (uint64_t)vex_pow10[-e], t = ua / ub, r = ua % ub, m = t % p, half = p / 2;
    *q = t / p;
    *rest = m == 0 && r == 0 ? VEX_EXACT
          : m < half ? VEX_BELOW_HALF
          : m == half ? (r == 0 ? VEX_HALF : VEX_ABOVE_HALF)
          : VEX_ABOVE_HALF;
  }
  return 1;
}
/* Rounds the magnitude q by the tag of a Rounding: HalfEven, HalfUp, Up, Down, Ceiling,
   Floor, from 1. */
static int vex_decimal_rounded(int rounding, int negative, uint64_t q, int rest, int64_t *out) {
  int up = 0;
  if (rest != VEX_EXACT) switch (rounding) {
    case 1: up = rest == VEX_ABOVE_HALF || (rest == VEX_HALF && (q & 1)); break;
    case 2: up = rest != VEX_BELOW_HALF; break;
    case 3: up = 1; break;
    case 4: up = 0; break;
    case 5: up = !negative; break;
    default: up = negative;
  }
  q += up;
  if (negative) {
    if (q > 9223372036854775808ULL) return 0;
    *out = q == 9223372036854775808ULL ? INT64_MIN : -(int64_t)q;
  } else {
    if (q > 9223372036854775807ULL) return 0;
    *out = (int64_t)q;
  }
  return 1;
}
static Result_Decimal_Error vex_decimal_divide(vex_Decimal a, vex_Decimal b, int64_t scale, int rounding) {
  if (b.digits == 0) return vex_decimal_error(VEX_KIND_DivisionByZeroError);
  if (scale < 0 || scale > 18) return vex_decimal_error(VEX_KIND_OverflowError);
  uint64_t q;
  int rest;
  int64_t d;
  if (!vex_magnitude_divide(vex_magnitude(a.digits), vex_magnitude(b.digits), (int)scale + b.scale - a.scale, &q, &rest)
      || !vex_decimal_rounded(rounding, (a.digits < 0) != (b.digits < 0), q, rest, &d))
    return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(d, (int)scale);
}
static Result_Decimal_Error vex_Decimal_divided_by(vex_Decimal a, vex_Decimal b, int64_t scale, vex_E_Rounding rounding) {
  return vex_decimal_divide(a, b, scale, rounding.tag);
}
static Result_Decimal_Error vex_Decimal_round(vex_Decimal a, int64_t scale, vex_E_Rounding rounding) {
  return vex_decimal_divide(a, (vex_Decimal){ 1, 0 }, scale, rounding.tag);
}
/* Written with its scale: 2.50 reads "2.50", and 0.05 keeps its 0. */
static const char *vex_Decimal_to_string(vex_Decimal a) {
  if (a.scale == 0) return vex_integer_to_text(a.digits);
  char digits[24];
  int n = snprintf(digits, sizeof digits, "%llu", (unsigned long long)vex_magnitude(a.digits));
  int whole = n - a.scale;
  char *s = vex_alloc(48), *p = s;
  if (a.digits < 0) *p++ = '-';
  if (whole > 0) { memcpy(p, digits, whole); p += whole; } else *p++ = '0';
  *p++ = '.';
  for (int i = whole; i < 0; i++) *p++ = '0';
  int from = whole > 0 ? whole : 0;
  memcpy(p, digits + from, n - from);
  p[n - from] = '\0';
  return s;
}
static double vex_Decimal_to_float(vex_Decimal a) {
  const char *s = vex_Decimal_to_string(a);
  double f = strtod(s, 0);
  vex_release_text(s);
  return f;
}
static vex_Decimal vex_Integer_to_decimal(int64_t a) { return (vex_Decimal){ a, 0 }; }
static int vex_number_text(const char *s, int decimals);
/* Read as written: "2.50" keeps its scale, 2. */
static Result_Decimal_Error vex_String_to_decimal(const char *a) {
  if (!vex_number_text(a, 1)) return vex_decimal_error(VEX_KIND_ConversionError);
  const char *dot = strchr(a, '.');
  size_t scale = dot ? strlen(dot + 1) : 0;
  if (scale > 18) return vex_decimal_error(VEX_KIND_ConversionError);
  char *digits = vex_alloc(strlen(a) + 1), *p = digits;
  for (const char *c = a; *c; c++) if (*c != '.') *p++ = *c;
  *p = '\0';
  errno = 0;
  long long d = strtoll(digits, 0, 10);
  vex_free(digits);
  if (errno == ERANGE) return vex_decimal_error(VEX_KIND_ConversionError);
  return vex_decimal_ok((int64_t)d, (int)scale);
}
/* A Float is read with the 15 digits Float.to_string writes, so 0.1 is 0.1 and not its
   binary 0.1000000000000000055, then rounded to the scale. */
static Result_Decimal_Error vex_Float_to_decimal(double f, int64_t scale, vex_E_Rounding rounding) {
  if (scale < 0 || scale > 18) return vex_decimal_error(VEX_KIND_OverflowError);
  char text[48], digits[24];
  snprintf(text, sizeof text, "%.14e", f);
  char *e_at = strchr(text, 'e');
  int k = 0;
  for (char *c = text; c < e_at; c++) if (*c != '.') digits[k++] = *c;
  digits[k] = '\0';
  int64_t d = strtoll(digits, 0, 10), r;
  int e = atoi(e_at + 1) - 14 + (int)scale;
  if (d == 0) return vex_decimal_ok(0, (int)scale);
  if (e >= 0) {
    if (e > 18 || __builtin_mul_overflow(d, vex_pow10[e], &r)) return vex_decimal_error(VEX_KIND_OverflowError);
    return vex_decimal_ok(r, (int)scale);
  }
  uint64_t q = 0;
  int rest = VEX_BELOW_HALF;
  if (-e <= 18) vex_magnitude_divide(vex_magnitude(d), 1, e, &q, &rest);
  if (!vex_decimal_rounded(rounding.tag, d < 0, q, rest, &r)) return vex_decimal_error(VEX_KIND_OverflowError);
  return vex_decimal_ok(r, (int)scale);
}

static void vex_out_of_memory(void) {
  fputs("vex: out of memory\n", stderr);
  abort();
}

/* The digits of n, written so that they stop right before end: where they start. At most
   20 characters, the sign included. */
static char *vex_digits(char *end, int64_t n) {
  uint64_t left = n < 0 ? 0 - (uint64_t)n : (uint64_t)n;
  do *--end = (char)('0' + left % 10); while (left /= 10);
  if (n < 0) *--end = '-';
  return end;
}
static const char *vex_integer_to_text(int64_t n) {
  char digits[20], *end = digits + sizeof digits, *from = vex_digits(end, n);
  size_t length = (size_t)(end - from);
  char *s = vex_alloc(length + 1);
  memcpy(s, from, length);
  s[length] = '\0';
  return s;
}

/* 15 significant digits, and always a dot: 200.0 reads "200.0". The compiler formats
   Floats the same way when it runs a constructor at compile time. */
static const char *vex_float_to_text(double f) {
  char *s = vex_alloc(32);
  snprintf(s, 30, "%.15g", f);
  if (!strpbrk(s, ".e")) strcat(s, ".0");
  return s;
}

/* Every value on the heap is allocated here, behind a header holding its counter: the
   number of things using it. An empty list still gets a valid pointer. */
static int64_t vex_live = 0, vex_live_peak = 0;
static void *vex_alloc(size_t size) {
  vex_Head *h = malloc(sizeof *h + (size ? size : 1));
  if (!h) vex_out_of_memory();
  h->refs = 1;
  h->check = VEX_CHECK;
  h->room = 0;
  if (++vex_live > vex_live_peak) vex_live_peak = vex_live;
  return h + 1;
}
/* The header of a value. A value without one is a bug in vexc: stop at once. */
static vex_Head *vex_head(const void *p) {
  vex_Head *h = (vex_Head *)p - 1;
  if (h->check != VEX_CHECK) {
    fputs("vex: a value without a counter was counted\n", stderr);
    abort();
  }
  return h;
}
/* One more user. A text written in the code is never freed, so it is never counted. */
__attribute__((unused)) static void vex_retain(const void *p) {
  vex_Head *h = vex_head(p);
  if (h->refs > 0) h->refs++;
}
/* One user less: 1 when that was the last one, and the caller must then release what the
   value holds and free it. */
__attribute__((unused)) static int vex_drop(const void *p) {
  vex_Head *h = vex_head(p);
  return h->refs > 0 && --h->refs == 0;
}
/* Not inlined: gcc would otherwise warn that a text written in the code may be freed,
   not seeing that its counter of -1 never reaches 0. */
__attribute__((noinline)) static void vex_free(const void *p) {
  vex_Head *h = vex_head(p);
  /* Both at once: free(3) may read them as one number, which is slow after writing half. */
  h->check = h->room = 0;
  vex_live--;
  free(h);
}
/* Whether nothing else uses a value: its only user, who is done with it, can then change
   it in place to make the next one, like a list with one more item. */
__attribute__((unused)) static int vex_only_user(const void *p) { return vex_head(p)->refs == 1; }
/* The block p of length items of size bytes, with only one user, where one more item can
   be added. It grows by half when it is full, so adding items one by one copies each of
   them a few times at most. Its room is how many items it can hold, or 0 when it was made
   for the ones it has (or for more than 4 billion: it then grows by one). */
__attribute__((unused)) static void *vex_room(void *p, int64_t length, size_t size) {
  vex_Head *h = vex_head(p);
  if (h->room > length || size == 0) return p;
  uint64_t room = (uint64_t)length + (uint64_t)length / 2 + 4;
  if (room > UINT32_MAX) room = (uint64_t)length + 1;
  h = realloc(h, sizeof *h + room * size);
  if (!h) vex_out_of_memory();
  h->room = room > UINT32_MAX ? 0 : (uint32_t)room;
  return h + 1;
}
/* A copy of the block p of length items, with room for one more. */
__attribute__((unused)) static void *vex_copy(const void *p, int64_t length, size_t size) {
  void *copy = vex_alloc(((size_t)length + 1) * size);
  memcpy(copy, p, (size_t)length * size);
  if (length < UINT32_MAX) vex_head(copy)->room = (uint32_t)length + 1;
  return copy;
}
/* A text given to one more user, who will release it. */
static const char *vex_share(const char *p) {
  vex_retain(p);
  return p;
}
/* A user of a text is done with it: freed when it was the last. */
static void vex_release_text(const char *p) {
  if (vex_drop(p)) vex_free(p);
}
/* Nested values: releasing a block releases what it holds, like a list its items, which may
   hold more, a million deep for a value built by a loop. Each level would go deeper on the
   stack, so past VEX_NESTED_MAX levels a block is left in vex_laters, and the first
   release, the one that nothing holds, takes them one after the other before it ends. A
   block goes there with one user again, and its release starts over: release is given a, a
   copy of the value whose block is p. */
#define VEX_NESTED_MAX 100
typedef struct vex_Later vex_Later;
struct vex_Later { vex_Later *next; void (*release)(const void *); char value[]; };
static vex_Later *vex_laters = 0;
static int vex_nested = 0;
/* A block's last user is gone: whether it is released later. If not, what it holds is
   released now, then vex_nested_end() ends it. */
__attribute__((unused)) static int vex_nested_later(const void *p, void (*release)(const void *), const void *a, size_t size) {
  if (vex_nested < VEX_NESTED_MAX) {
    vex_nested++;
    return 0;
  }
  vex_Later *l = malloc(sizeof *l + size);
  if (!l) vex_out_of_memory();
  l->next = vex_laters;
  l->release = release;
  memcpy(l->value, a, size);
  vex_laters = l;
  vex_head(p)->refs = 1;
  return 1;
}
__attribute__((unused)) static void vex_nested_end(void) {
  /* The first release stays counted while it takes the others, so theirs come here too. */
  while (vex_nested == 1 && vex_laters) {
    vex_Later *l = vex_laters;
    vex_laters = l->next;
    l->release(l->value);
    free(l);
  }
  vex_nested--;
}
/* A stored function's values: its block starts with how to release them. */
static void *vex_share_env(void *env) {
  if (env) vex_retain(env);
  return env;
}
static void vex_later_env(const void *env) { vex_release_env(*(void *const *)env); }
static void vex_release_env(void *env) {
  if (!env || !vex_drop(env) || vex_nested_later(env, vex_later_env, &env, sizeof env)) return;
  (*(void (**)(void *))env)(env);
  vex_free(env);
  vex_nested_end();
}
/* Tasks and the event loop. One thread runs every task, so reference counts need no locks.
   A task runs its frames one after the other (see vex_task_run): a frame awaiting a call
   gives the call's frame, which runs until it ended, then its caller goes on. A frame
   that must wait gives VEX_WAIT, and the loop runs the other tasks meanwhile; with none
   ready, it waits for the first descriptor or time it needs (see Waiting). */
struct vex_Task {
  vex_Frame *frame; /* the frame to run next, or, once it ended, its first one */
  vex_Task *next;   /* in the ready queue */
  int fd;           /* what it waits for: fd ready for events (POLLIN or POLLOUT), or -1, */
  short events;     /* (or both: either wakes it) */
  int64_t until;    /* and a time on vex_now(), in microseconds, or -1: the first one wins */
  int ended;        /* whether its first frame ended, so its result can be taken */
  vex_Task *joiner; /* the task awaiting it, to wake once it ended */
  vex_Frame *owner; /* the frame that spawned it, which awaits it before it ends */
  void (*on_end)(vex_Task *); /* or what frees it once it ended, when no frame awaits it, */
  void *of;                   /* and what that is about, like a WebSocket's handler's socket */
  vex_Task *before, *after; /* among every spawned task not freed yet (vex_spawned) */
  struct vex_Chan *parked;  /* the channel it waits on, to receive or to send, or 0 */
  int woken;                 /* taken off its channel to go on, and not cancelled meanwhile */
  vex_Task *chan_next;      /* among the tasks waiting on that channel */
  int receiving;            /* whether it waits there to receive, or to send */
  int timed_out;            /* woken by its time, not by its fd or its channel */
  vex_Task *fd_before, *fd_after; /* among the tasks waiting on the same fd, for the same events */
  size_t timer_at;          /* its place in vex_timers, from 1, or 0 */
  uint64_t since;           /* when it started waiting, counted in waits */
  int joining;              /* it awaits a task with a limit, waiting for its time too */
};
static struct { vex_Task *first, *last; } vex_ready;
static vex_Task *vex_running = 0;
static vex_Frame *vex_running_frame = 0;
static vex_Task *vex_spawned = 0;
static void *vex_frame_new(size_t size, int (*step)(vex_Frame *), void (*cancel)(vex_Frame *)) {
  vex_Frame *f = vex_alloc(size);
  memset(f, 0, size);
  f->step = step;
  f->cancel = cancel;
  return f;
}
/* Microseconds on a clock that never goes back. */
static int64_t vex_now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000000 + t.tv_nsec / 1000;
}
/* When a sleep of that many milliseconds, starting now, is over: never sooner, since the
   clock is read rounded down, so one more microsecond is waited (none for a sleep of 0,
   which only gives the other tasks a turn). A Duration too long for the clock waits as
   long as the clock can count. */
__attribute__((unused)) static int64_t vex_sleep_until(int64_t milliseconds) {
  int64_t until, now = vex_now();
  if (milliseconds == 0) return now;
  if (__builtin_mul_overflow(milliseconds, (int64_t)1000, &until) || __builtin_add_overflow(until, now + 1, &until)) return INT64_MAX;
  return until;
}
/* Whether fd is ready, without waiting: an error or a hang-up counts, so the call sees it. */
static int vex_fd_ready(int fd, short events) {
  struct pollfd p = { fd, events, 0 };
  return poll(&p, 1, 0) != 0;
}
/* The running task waits for fd, for a time, or for both, whichever comes first: its step
   gives back what these give. */
static int vex_wait_fd(int fd, short events) {
  vex_running->fd = fd;
  vex_running->events = events;
  vex_running->until = -1;
  return VEX_WAIT;
}
static int vex_wait_until(int64_t time) {
  vex_running->fd = -1;
  vex_running->until = time;
  return VEX_WAIT;
}
__attribute__((unused)) static int vex_wait_fd_until(int fd, short events, int64_t time) {
  vex_running->fd = fd;
  vex_running->events = events;
  vex_running->until = time;
  return VEX_WAIT;
}
/* Whether the running task was woken by its time rather than by what it waited for; read
   once, by the frame that waited. */
__attribute__((unused)) static int vex_took_too_long(void) {
  int late = vex_running->timed_out;
  vex_running->timed_out = 0;
  return late;
}
static void vex_ready_push(vex_Task *t) {
  t->next = 0;
  if (vex_ready.last) vex_ready.last->next = t;
  else vex_ready.first = t;
  vex_ready.last = t;
}
/* Waiting. A waiting task is in up to two places, never in a list of every waiting task,
   so a round of the loop costs what woke, not what waits:
   - with a time, in vex_timers, a heap ordered by time, then by when it started waiting;
   - with a descriptor, in that descriptor's list of tasks waiting to read, to write, or
     for either (vex_fds, indexed by the descriptor).
   The kernel is told which descriptors have tasks waiting, and for what, once per wait,
   by the back end chosen while compiling the C: epoll(7) on Linux, kqueue(2) on macOS and
   the BSDs, both one-shot, so a descriptor stops being watched once it woke its tasks.
   Elsewhere, or with VEX_USE_POLL defined, poll(2) is given every descriptor with tasks
   waiting, at each round. A descriptor the back end refuses (a regular file or /dev/null
   on Linux, /dev/null on macOS) is given to poll(2) the same way, with the back end's own
   descriptor among them, while tasks wait on it.
   Whichever comes first, the descriptor or the time, wakes the task, and the other is
   cleared: a task woken by its time has timed_out set and no longer waits on its
   descriptor, nor on its channel. Nothing is allocated for a wait, so nothing is freed
   twice. The tasks woken in a round go on in the order they started waiting, those whose
   limit on a channel is over last.
   A signal stopping the program writes to vex_wake, which the back end always watches. */
static int vex_wake[2] = { -1, -1 };
#define VEX_IN 1
#define VEX_OUT 2
typedef struct { vex_Task *in, *in_last, *out, *out_last, *both, *both_last; int armed, added, polled; size_t polled_at; } vex_FdWaits;
static struct { vex_FdWaits *items; int size; } vex_fds;
static int vex_fd_waiting = 0;
static struct { int *items; size_t length, size; } vex_polled;
/* Each with its task's time and when it started waiting, so ordering reads no task. */
typedef struct { int64_t until; uint64_t since; vex_Task *task; } vex_Timer;
static struct { vex_Timer *items; size_t length, size; } vex_timers;
static struct { struct { vex_Task *task; uint64_t order; } *items; size_t length, size; } vex_woken;
static struct pollfd *vex_pollfds = 0;
static size_t vex_pollfds_size = 0;
static uint64_t vex_waits = 0;
static int vex_io = -1, vex_io_opened = 0;
/* Grows an array of malloc(3) to hold at least n items (the loop's own, not Vex values). */
static void *vex_grow(void *items, size_t *size, size_t n, size_t item) {
  if (n <= *size) return items;
  size_t more = *size ? *size : 16;
  while (more < n) more *= 2;
  items = realloc(items, more * item);
  if (!items) vex_out_of_memory();
  *size = more;
  return items;
}
static int vex_timer_before(const vex_Timer *a, const vex_Timer *b) {
  return a->until < b->until || (a->until == b->until && a->since < b->since);
}
static void vex_timer_put(size_t i, vex_Timer t) {
  vex_timers.items[i] = t;
  t.task->timer_at = i;
}
static void vex_timer_up(size_t i) {
  vex_Timer t = vex_timers.items[i];
  while (i > 1 && vex_timer_before(&t, &vex_timers.items[i / 2])) {
    vex_timer_put(i, vex_timers.items[i / 2]);
    i /= 2;
  }
  vex_timer_put(i, t);
}
static void vex_timer_down(size_t i) {
  vex_Timer t = vex_timers.items[i];
  for (;;) {
    size_t c = 2 * i;
    if (c > vex_timers.length) break;
    if (c < vex_timers.length && vex_timer_before(&vex_timers.items[c + 1], &vex_timers.items[c])) c++;
    if (!vex_timer_before(&vex_timers.items[c], &t)) break;
    vex_timer_put(i, vex_timers.items[c]);
    i = c;
  }
  vex_timer_put(i, t);
}
static void vex_timer_add(vex_Task *t) {
  vex_timers.items = vex_grow(vex_timers.items, &vex_timers.size, vex_timers.length + 2, sizeof *vex_timers.items);
  vex_timers.items[++vex_timers.length] = (vex_Timer){ t->until, t->since, t };
  vex_timer_up(vex_timers.length);
}
static void vex_timer_remove(vex_Task *t) {
  size_t i = t->timer_at;
  if (!i) return;
  t->timer_at = 0;
  vex_Timer last = vex_timers.items[vex_timers.length--];
  if (i > vex_timers.length) return;
  vex_timer_put(i, last);
  vex_timer_up(i);
  vex_timer_down(last.task->timer_at);
}
/* The back end: opened at the first wait on a descriptor. vex_io stays -1 when there is
   none, or it could not be opened: every descriptor is then given to poll(2). */
static void vex_io_open(void) {
  if (vex_io_opened) return;
  vex_io_opened = 1;
#if defined(VEX_EPOLL)
  vex_io = epoll_create1(EPOLL_CLOEXEC);
  struct epoll_event e = { .events = EPOLLIN, .data.fd = vex_wake[0] };
  if (vex_io >= 0 && vex_wake[0] >= 0 && epoll_ctl(vex_io, EPOLL_CTL_ADD, vex_wake[0], &e) < 0) {
    close(vex_io);
    vex_io = -1;
  }
#elif defined(VEX_KQUEUE)
  vex_io = kqueue();
  if (vex_io >= 0) fcntl(vex_io, F_SETFD, FD_CLOEXEC);
  struct kevent e;
  EV_SET(&e, vex_wake[0], EVFILT_READ, EV_ADD, 0, 0, 0);
  if (vex_io >= 0 && vex_wake[0] >= 0 && kevent(vex_io, &e, 1, 0, 0, 0) < 0) {
    close(vex_io);
    vex_io = -1;
  }
#endif
}
/* Tells the back end what fd is watched for (VEX_IN, VEX_OUT, both or nothing) from now
   on: -1 when it refuses the descriptor. */
static int vex_io_watch(int fd, vex_FdWaits *w, int want) {
  vex_io_open();
  if (want == w->armed) return 0;
  if (vex_io < 0) return -1;
#if defined(VEX_EPOLL)
  if (!want) {
    epoll_ctl(vex_io, EPOLL_CTL_DEL, fd, 0);
    w->added = w->armed = 0;
    return 0;
  }
  struct epoll_event e = { .events = EPOLLONESHOT | (want & VEX_IN ? EPOLLIN : 0) | (want & VEX_OUT ? EPOLLOUT : 0), .data.fd = fd };
  int op = w->added ? EPOLL_CTL_MOD : EPOLL_CTL_ADD;
  /* The descriptor may have been closed and opened again since: the kernel then forgot
     it, or still knows it. */
  if (epoll_ctl(vex_io, op, fd, &e) < 0) {
    if (errno == ENOENT) op = EPOLL_CTL_ADD;
    else if (errno == EEXIST) op = EPOLL_CTL_MOD;
    else return -1;
    if (epoll_ctl(vex_io, op, fd, &e) < 0) return -1;
  }
  w->added = 1;
  w->armed = want;
  return 0;
#elif defined(VEX_KQUEUE)
  static const short filters[2] = { EVFILT_READ, EVFILT_WRITE };
  for (int i = 0; i < 2; i++) {
    int bit = i ? VEX_OUT : VEX_IN;
    struct kevent e;
    if ((want & bit) && !(w->armed & bit)) {
      EV_SET(&e, fd, filters[i], EV_ADD | EV_ONESHOT, 0, 0, 0);
      if (kevent(vex_io, &e, 1, 0, 0, 0) < 0) return -1;
      w->armed |= bit;
    } else if (!(want & bit) && (w->armed & bit)) {
      EV_SET(&e, fd, filters[i], EV_DELETE, 0, 0, 0);
      kevent(vex_io, &e, 1, 0, 0, 0);
      w->armed &= ~bit;
    }
  }
  return 0;
#else
  (void)fd;
  (void)w;
  (void)want;
  return -1;
#endif
}
/* Once the tasks waiting on fd changed: the back end, or poll(2), watches it for them. */
static void vex_fd_update(int fd) {
  vex_FdWaits *w = &vex_fds.items[fd];
  int want = (w->in || w->both ? VEX_IN : 0) | (w->out || w->both ? VEX_OUT : 0);
  if (!w->polled && vex_io_watch(fd, w, want) < 0) w->polled = 1;
  if (!w->polled) return;
  if (want && !w->polled_at) {
    vex_polled.items = vex_grow(vex_polled.items, &vex_polled.size, vex_polled.length + 1, sizeof *vex_polled.items);
    vex_polled.items[vex_polled.length++] = fd;
    w->polled_at = vex_polled.length;
  } else if (!want && w->polled_at) {
    int moved = vex_polled.items[--vex_polled.length];
    vex_polled.items[w->polled_at - 1] = moved;
    vex_fds.items[moved].polled_at = w->polled_at;
    w->polled_at = 0;
    w->polled = 0;
    vex_io_watch(fd, w, 0);
  }
}
static vex_Task **vex_fd_list(vex_FdWaits *w, vex_Task *t, vex_Task ***last) {
  int in = t->events & POLLIN, out = t->events & POLLOUT;
  *last = in && out ? &w->both_last : in ? &w->in_last : &w->out_last;
  return in && out ? &w->both : in ? &w->in : &w->out;
}
static void vex_fd_add(vex_Task *t) {
  int fd = t->fd;
  if (fd >= vex_fds.size) {
    size_t size = (size_t)vex_fds.size;
    vex_fds.items = vex_grow(vex_fds.items, &size, (size_t)fd + 1, sizeof *vex_fds.items);
    memset(vex_fds.items + vex_fds.size, 0, (size - (size_t)vex_fds.size) * sizeof *vex_fds.items);
    vex_fds.size = (int)size;
  }
  vex_FdWaits *w = &vex_fds.items[fd];
  vex_Task **last, **first = vex_fd_list(w, t, &last);
  t->fd_after = 0;
  t->fd_before = *last;
  if (*last) (*last)->fd_after = t;
  else *first = t;
  *last = t;
  vex_fd_waiting++;
  vex_fd_update(fd);
}
static void vex_fd_remove(vex_Task *t) {
  vex_FdWaits *w = &vex_fds.items[t->fd];
  vex_Task **last, **first = vex_fd_list(w, t, &last);
  if (t->fd_before) t->fd_before->fd_after = t->fd_after;
  else *first = t->fd_after;
  if (t->fd_after) t->fd_after->fd_before = t->fd_before;
  else *last = t->fd_before;
  t->fd_before = t->fd_after = 0;
  vex_fd_waiting--;
}
/* A task stops waiting, and goes on in this round; after_the_rest for a limit on a
   channel. */
static void vex_woke(vex_Task *t, int after_the_rest) {
  vex_timer_remove(t);
  t->fd = -1;
  t->until = -1;
  vex_woken.items = vex_grow(vex_woken.items, &vex_woken.size, vex_woken.length + 1, sizeof *vex_woken.items);
  vex_woken.items[vex_woken.length].task = t;
  vex_woken.items[vex_woken.length++].order = t->since | (after_the_rest ? UINT64_C(1) << 63 : 0);
}
/* fd is ready, for reading or writing: the tasks waiting on it for that go on. */
static void vex_fd_woke(int fd, int in, int out) {
  if (fd < 0 || fd >= vex_fds.size) return;
  vex_FdWaits *w = &vex_fds.items[fd];
  while (in && w->in) {
    vex_Task *t = w->in;
    vex_fd_remove(t);
    vex_woke(t, 0);
  }
  while (out && w->out) {
    vex_Task *t = w->out;
    vex_fd_remove(t);
    vex_woke(t, 0);
  }
  while ((in || out) && w->both) {
    vex_Task *t = w->both;
    vex_fd_remove(t);
    vex_woke(t, 0);
  }
  vex_fd_update(fd);
}
/* A task starts waiting, for what its step said. */
static void vex_wait_start(vex_Task *t) {
  t->since = vex_waits++;
  t->timed_out = 0;
  if (t->until >= 0) vex_timer_add(t);
  if (t->fd >= 0) vex_fd_add(t);
}
static void vex_chan_wake(struct vex_Chan *c, vex_Task *t);
/* The first task in vex_timers, whose time came: it goes on, and no longer waits for its
   descriptor or its channel. */
static void vex_timer_over(vex_Task *t) {
  vex_timer_remove(t);
  if (t->parked) {
    vex_chan_wake(t->parked, t);
    t->timed_out = 1;
    vex_woke(t, 1);
    return;
  }
  if (t->fd >= 0) {
    int fd = t->fd;
    vex_fd_remove(t);
    vex_fd_update(fd);
    t->timed_out = 1;
  }
  vex_woke(t, 0);
}
/* Reads what the back end says is ready, waiting at most timeout milliseconds (-1: until
   something is). */
static void vex_io_events(int timeout) {
#if defined(VEX_EPOLL)
  struct epoll_event events[256];
  int n;
  while ((n = epoll_wait(vex_io, events, 256, timeout)) < 0)
    if (errno != EINTR || vex_stop || vex_signal) return;
  for (int i = 0; i < n; i++) {
    int fd = events[i].data.fd;
    if (fd == vex_wake[0] || fd < 0 || fd >= vex_fds.size) continue;
    uint32_t e = events[i].events;
    /* One-shot: the descriptor is no longer watched, until vex_fd_update asks again. */
    vex_fds.items[fd].armed = 0;
    vex_fd_woke(fd, (e & (EPOLLIN | EPOLLERR | EPOLLHUP)) != 0, (e & (EPOLLOUT | EPOLLERR | EPOLLHUP)) != 0);
  }
#elif defined(VEX_KQUEUE)
  struct kevent events[256];
  struct timespec limit = { timeout / 1000, (long)(timeout % 1000) * 1000000 };
  int n;
  while ((n = kevent(vex_io, 0, 0, events, 256, timeout < 0 ? 0 : &limit)) < 0)
    if (errno != EINTR || vex_stop || vex_signal) return;
  for (int i = 0; i < n; i++) {
    int fd = (int)events[i].ident;
    if (fd == vex_wake[0] || fd < 0 || fd >= vex_fds.size) continue;
    int bit = events[i].filter == EVFILT_WRITE ? VEX_OUT : VEX_IN;
    vex_fds.items[fd].armed &= ~bit;
    vex_fd_woke(fd, bit == VEX_IN, bit == VEX_OUT);
  }
#else
  (void)timeout;
#endif
}
/* Waits at most timeout milliseconds for a descriptor some task waits on, or the signal
   pipe, and wakes the tasks waiting on those that are ready. */
static void vex_io_wait(int timeout) {
  vex_io_open();
  if (vex_io >= 0 && !vex_polled.length) {
    vex_io_events(timeout);
    return;
  }
  /* poll(2): each descriptor the back end refused, then the back end's own descriptor,
     or the signal pipe when there is no back end. */
  size_t n = vex_polled.length;
  vex_pollfds = vex_grow(vex_pollfds, &vex_pollfds_size, n + 1, sizeof *vex_pollfds);
  for (size_t i = 0; i < n; i++) {
    vex_FdWaits *w = &vex_fds.items[vex_polled.items[i]];
    vex_pollfds[i] = (struct pollfd){ vex_polled.items[i], (short)((w->in || w->both ? POLLIN : 0) | (w->out || w->both ? POLLOUT : 0)), 0 };
  }
  vex_pollfds[n] = (struct pollfd){ vex_io >= 0 ? vex_io : vex_wake[0], POLLIN, 0 };
  while (poll(vex_pollfds, (nfds_t)n + 1, timeout) < 0)
    if (errno != EINTR || vex_stop || vex_signal) return;
  for (size_t i = 0; i < n; i++) {
    short r = vex_pollfds[i].revents;
    if (r) vex_fd_woke(vex_pollfds[i].fd, (r & ~POLLOUT) != 0, (r & ~POLLIN) != 0);
  }
  if (vex_io >= 0 && vex_pollfds[n].revents) vex_io_events(0);
}
/* The tasks woken in this round go to the ready queue, in the order they started
   waiting, those whose limit on a channel is over last. */
static int vex_woken_order(const void *a, const void *b) {
  uint64_t x = ((const __typeof__(*vex_woken.items) *)a)->order, y = ((const __typeof__(*vex_woken.items) *)b)->order;
  return x < y ? -1 : x > y;
}
static void vex_woken_go(void) {
  /* Times of the same length come in that order already. */
  for (size_t i = 1; i < vex_woken.length; i++)
    if (vex_woken.items[i].order < vex_woken.items[i - 1].order) {
      qsort(vex_woken.items, vex_woken.length, sizeof *vex_woken.items, vex_woken_order);
      break;
    }
  for (size_t i = 0; i < vex_woken.length; i++) vex_ready_push(vex_woken.items[i].task);
  vex_woken.length = 0;
}
/* Once every task ended: what the loop kept is given back. */
static void vex_io_end(void) {
  if (vex_io >= 0) close(vex_io);
  vex_io = -1;
  vex_io_opened = 0;
  free(vex_fds.items);
  free(vex_polled.items);
  free(vex_timers.items);
  free(vex_woken.items);
  free(vex_pollfds);
  memset(&vex_fds, 0, sizeof vex_fds);
  memset(&vex_polled, 0, sizeof vex_polled);
  memset(&vex_timers, 0, sizeof vex_timers);
  memset(&vex_woken, 0, sizeof vex_woken);
  vex_pollfds = 0;
  vex_pollfds_size = 0;
}
/* spawn: a new task running frame, after the tasks ready before it. It is on the heap,
   like its frame, and freed with it by the await that takes its result. The frame
   spawning it owns it until then: a stopped program cancels it with that frame. */
__attribute__((unused)) static vex_Task *vex_spawn(vex_Frame *frame) {
  vex_Task *t = vex_alloc(sizeof *t);
  memset(t, 0, sizeof *t);
  t->frame = frame;
  t->fd = -1;
  t->until = -1;
  t->owner = vex_running_frame;
  t->after = vex_spawned;
  if (vex_spawned) vex_spawned->before = t;
  vex_spawned = t;
  vex_ready_push(t);
  return t;
}
static void vex_task_free(vex_Task *t) {
  if (t->before) t->before->after = t->after;
  else vex_spawned = t->after;
  if (t->after) t->after->before = t->before;
  vex_free(t);
}
/* Whether t ended; if not, the running task waits for it, outside the loop's lists, and
   t wakes it when it ends. */
__attribute__((unused)) static int vex_task_ended(vex_Task *t) {
  if (t->ended) return 1;
  t->joiner = vex_running;
  return 0;
}
/* Runs a task until it waits or ends: its frames run in a loop, not on the C stack, so
   async calls can nest as deep as memory allows. */
/* A signal came while servers stopped by one serve: each stops accepting, and the
   program stops once the last one ended. The byte the handler wrote is read, so the loop
   does not wake for it again. */
static void vex_signal_take(void) {
  vex_signal_taken = 1;
  char bytes[16];
  while (vex_wake[0] >= 0 && read(vex_wake[0], bytes, sizeof bytes) > 0) {}
  if (vex_signal_drain) vex_signal_drain();
  if (vex_draining <= 0) vex_stop = vex_signal;
}
/* Whether the program is stopped, a signal for servers taken first. */
static int vex_stop_now(void) {
  if (vex_signal && !vex_signal_taken) vex_signal_take();
  return vex_stop != 0;
}
/* A server stopped by a signal ended: once it was the last one, after a signal, the
   program stops. */
__attribute__((unused)) static void vex_drained(void) {
  vex_draining--;
  if (vex_draining <= 0 && vex_signal_taken) vex_stop = vex_signal;
}
static void vex_task_run(vex_Task *t) {
  vex_Frame *f = t->frame;
  int step;
  vex_running = t;
  for (;;) {
    vex_running_frame = f;
    step = f->step(f);
    if (step == VEX_CALL) {
      f->callee->caller = f;
      f = f->callee;
      /* Each await is a place where a stopped program stops: the call is cancelled
         before it starts. */
      if (vex_stop_now()) { step = VEX_STOP; break; }
    } else if (step == VEX_DONE) {
      f->state = -1;
      if (!f->caller) break;
      /* Or with its result, before its caller takes it. */
      if (vex_stop_now()) { step = VEX_STOP; break; }
      f = f->caller;
    } else break;
  }
  vex_running = 0;
  vex_running_frame = 0;
  t->frame = f;
  if (step == VEX_WAIT) vex_wait_start(t);
  else if (step == VEX_DONE && t->on_end) t->on_end(t);
  else if (step == VEX_DONE) {
    t->ended = 1;
    if (t->joiner && !t->joiner->joining) vex_ready_push(t->joiner);
    /* One awaiting it with a limit goes on now, unless its time already woke it. */
    else if (t->joiner && t->joiner->timer_at) {
      vex_timer_remove(t->joiner);
      t->joiner->until = -1;
      vex_ready_push(t->joiner);
    }
  }
}
/* Channels. A channel keeps the values sent and not received yet, in the order sent, up
   to its capacity, each in the block a Maybe points to, so receive gives it as it is. Its
   receiving end (Channel<T>, a vex_ChanEnd) is a counted block of its own, held only by
   the variables of tasks: once the last one is released, the values waiting are freed,
   and a value sent after that is freed at once, the channel still counting it as
   waiting, so a sender to a full channel waits as it would have. The channel itself is
   counted by its receiving end and by each Sender (a vex_Chan *).
   A task waiting to receive, or to send to a full channel, is parked on the channel,
   outside the loop's lists, and the task that sends, or makes room, wakes the first one.
   Each such wait has a limit (within =): a parked task is also in vex_timers, and the
   loop wakes it once its limit is over, with timed_out set;
   its frame then gives a TimeoutError, unless what it waited for came meanwhile, which
   wins (see vex_loop). */
struct vex_Chan {
  void **items;  /* a ring of size slots, from first; 0 once the receiving end is gone */
  int64_t size, first, length, capacity;
  int open;      /* whether its receiving end is still held */
  void (*drop)(void *);  /* releases a value's block */
  vex_Task *receivers, *receivers_last, *senders, *senders_last;
};
struct vex_ChanEnd { vex_Chan *chan; };
__attribute__((unused)) static vex_ChanEnd *vex_chan_new(int64_t capacity, void (*drop)(void *)) {
  vex_Chan *c = vex_alloc(sizeof *c);
  memset(c, 0, sizeof *c);
  c->capacity = capacity;
  c->open = 1;
  c->drop = drop;
  vex_ChanEnd *e = vex_alloc(sizeof *e);
  e->chan = c;
  return e;
}
/* A Sender is released: the channel is freed with its last user, its values already freed
   with its receiving end. */
static void vex_chan_release(vex_Chan *c) {
  if (vex_drop(c)) vex_free(c);
}
__attribute__((unused)) static vex_Chan *vex_chan_share(vex_Chan *c) {
  vex_retain(c);
  return c;
}
/* The receiving end is released: once no task holds it, the values waiting are freed. */
static void vex_chan_end_release(vex_ChanEnd *e) {
  if (!vex_drop(e)) return;
  vex_Chan *c = e->chan;
  vex_free(e);
  void **items = c->items;
  int64_t first = c->first, size = c->size, length = c->length;
  c->open = 0;
  c->items = 0;
  c->size = 0;
  c->first = 0;
  for (int64_t i = 0; i < length; i++) c->drop(items[(first + i) % size]);
  if (items) vex_free(items);
  vex_chan_release(c);
}
__attribute__((unused)) static vex_ChanEnd *vex_chan_end_share(vex_ChanEnd *e) {
  vex_retain(e);
  return e;
}
/* channel.sender(): borrows the receiving end. */
__attribute__((unused)) static vex_Chan *vex_chan_sender(vex_ChanEnd *e) {
  vex_retain(e->chan);
  return e->chan;
}
static void vex_park(vex_Task **first, vex_Task **last, vex_Task *t) {
  t->chan_next = 0;
  if (*last) (*last)->chan_next = t;
  else *first = t;
  *last = t;
}
static void vex_unpark(vex_Task **first, vex_Task **last, vex_Task *t) {
  vex_Task *before = 0;
  for (vex_Task *s = *first; s; before = s, s = s->chan_next)
    if (s == t) {
      if (before) before->chan_next = t->chan_next;
      else *first = t->chan_next;
      if (*last == t) *last = before;
      t->chan_next = 0;
      return;
    }
}
/* The running task parks on c, to receive or to send, until its limit. */
static int vex_chan_park(vex_Chan *c, int receiving, int64_t until) {
  vex_Task *t = vex_running;
  t->parked = c;
  t->woken = 0;
  t->receiving = receiving;
  if (receiving) vex_park(&c->receivers, &c->receivers_last, t);
  else vex_park(&c->senders, &c->senders_last, t);
  t->fd = -1;
  t->until = until;
  t->since = vex_waits++;
  vex_timer_add(t);
  return VEX_JOIN;
}
/* The task parked on c, to receive or to send, goes on: what it waits for came, or its
   limit is over. */
static void vex_chan_wake(vex_Chan *c, vex_Task *t) {
  if (t->receiving) vex_unpark(&c->receivers, &c->receivers_last, t);
  else vex_unpark(&c->senders, &c->senders_last, t);
  vex_timer_remove(t);
  t->until = -1;
  t->parked = 0;
  t->woken = 1;
}
/* A task woken for what came on c is cancelled before it could run: the next one waiting
   goes on in its place, or it would wait although a value, or room, is there. */
static void vex_chan_hand_over(vex_Chan *c, vex_Task *t) {
  if (!t->woken) return;
  t->woken = 0;
  vex_Task *next = t->receiving ? (c->length > 0 ? c->receivers : 0) : (c->length < c->capacity ? c->senders : 0);
  if (!next) return;
  vex_chan_wake(c, next);
  vex_ready_push(next);
}
/* A TimeoutError, saying what did not happen within the limit, in milliseconds. */
static VexError vex_timeout_error(int receiving, int64_t milliseconds) {
  char text[160];
  snprintf(text, sizeof text, receiving ? "Nothing was received within %lld millisecond%s." : "The channel stayed full for %lld millisecond%s, so the value was not sent.",
           (long long)milliseconds, milliseconds == 1 ? "" : "s");
  return (VexError){ VEX_KIND_TimeoutError, 0, (void *)vex_concat(1, text) };
}
/* await task(within =): the task did not end in time, so it was cancelled. */
__attribute__((unused)) static VexError vex_task_timeout(int64_t milliseconds) {
  char text[160];
  snprintf(text, sizeof text, "The task did not end within %lld millisecond%s, so it was cancelled.", (long long)milliseconds, milliseconds == 1 ? "" : "s");
  return (VexError){ VEX_KIND_TimeoutError, 0, (void *)vex_concat(1, text) };
}
/* sender.send(value =, within =): a frame holding the channel and the value's block, both
   its own, until the limit; once it is over, the value is freed, not sent, and the frame
   gives a TimeoutError. */
typedef struct { vex_Frame frame; int ok; VexError error; vex_Chan *chan; void *value; vex_Task *task; int64_t limit, until; } vex_F_send;
static int vex_send_step(vex_Frame *f) {
  vex_F_send *F = (vex_F_send *)f;
  vex_Chan *c = F->chan;
  int late = vex_running->timed_out;
  vex_running->timed_out = 0;
  if (c->length >= c->capacity) {
    if (late) {
      F->task = 0;
      c->drop(F->value);
      F->value = 0;
      F->chan = 0;
      vex_chan_release(c);
      F->ok = 0;
      F->error = vex_timeout_error(0, F->limit);
      return VEX_DONE;
    }
    F->task = vex_running;
    return vex_chan_park(c, 0, F->until);
  }
  if (c->open) {
    if (c->length == c->size) {
      /* The ring grows twice as large, up to the capacity. */
      int64_t size = c->size ? c->size * 2 : 4;
      if (size > c->capacity) size = c->capacity;
      void **items = vex_alloc((size_t)size * sizeof *items);
      for (int64_t i = 0; i < c->length; i++) items[i] = c->items[(c->first + i) % c->size];
      if (c->items) vex_free(c->items);
      c->items = items;
      c->size = size;
      c->first = 0;
    }
    c->items[(c->first + c->length) % c->size] = F->value;
  } else c->drop(F->value);
  c->length++;
  F->value = 0;
  if (c->receivers) {
    vex_Task *t = c->receivers;
    vex_chan_wake(c, t);
    vex_ready_push(t);
  }
  F->chan = 0;
  F->task = 0;
  vex_chan_release(c);
  F->ok = 1;
  return VEX_DONE;
}
static void vex_send_cancel(vex_Frame *f) {
  vex_F_send *F = (vex_F_send *)f;
  if (F->chan && F->task) vex_chan_hand_over(F->chan, F->task);
  if (F->value) F->chan->drop(F->value);
  if (F->chan) vex_chan_release(F->chan);
  if (F->error.payload && vex_drop(F->error.payload)) vex_free(F->error.payload);
}
/* The limit starts when the send is awaited. */
__attribute__((unused)) static vex_Frame *vex_chan_send(vex_Chan *c, void *value, int64_t within) {
  vex_F_send *F = vex_frame_new(sizeof *F, vex_send_step, vex_send_cancel);
  F->chan = c;
  F->value = value;
  F->limit = within;
  F->until = vex_sleep_until(within);
  return &F->frame;
}
/* The awaiting frame takes the send's result, and frees its frame: whether it was sent,
   or its TimeoutError. */
__attribute__((unused)) static int vex_chan_sent(vex_Frame *f, VexError *error) {
  vex_F_send *F = (vex_F_send *)f;
  int ok = F->ok;
  *error = F->error;
  vex_free(F);
  return ok;
}
/* channel.receive(within =): the next value's block, or 0 and a TimeoutError once the
   limit is over with nothing received. */
typedef struct { vex_Frame frame; void *result; VexError error; vex_ChanEnd *end; void (*drop)(void *); vex_Task *task; int64_t limit, until; } vex_F_receive;
static int vex_receive_step(vex_Frame *f) {
  vex_F_receive *F = (vex_F_receive *)f;
  vex_Chan *c = F->end->chan;
  int late = vex_running->timed_out;
  vex_running->timed_out = 0;
  if (c->length > 0) {
    F->result = c->items[c->first];
    c->first = (c->first + 1) % c->size;
    c->length--;
    if (c->senders) {
      vex_Task *t = c->senders;
      vex_chan_wake(c, t);
      vex_ready_push(t);
    }
  } else if (late) {
    F->result = 0;
    F->error = vex_timeout_error(1, F->limit);
  } else {
    F->task = vex_running;
    return vex_chan_park(c, 1, F->until);
  }
  F->task = 0;
  vex_chan_end_release(F->end);
  F->end = 0;
  return VEX_DONE;
}
static void vex_receive_cancel(vex_Frame *f) {
  vex_F_receive *F = (vex_F_receive *)f;
  if (F->end) {
    if (F->task) vex_chan_hand_over(F->end->chan, F->task);
    vex_chan_end_release(F->end);
  }
  if (F->result) F->drop(F->result);
  if (F->error.payload && vex_drop(F->error.payload)) vex_free(F->error.payload);
}
__attribute__((unused)) static vex_Frame *vex_chan_receive(vex_ChanEnd *e, void (*drop)(void *), int64_t within) {
  vex_F_receive *F = vex_frame_new(sizeof *F, vex_receive_step, vex_receive_cancel);
  F->end = e;
  F->drop = drop;
  F->limit = within;
  F->until = vex_sleep_until(within);
  return &F->frame;
}
/* The awaiting frame takes the value's block, or 0 and the TimeoutError, and frees the
   receive's frame. */
__attribute__((unused)) static void *vex_chan_received(vex_Frame *f, VexError *error) {
  vex_F_receive *F = (vex_F_receive *)f;
  void *b = F->result;
  *error = F->error;
  vex_free(F);
  return b;
}
/* With VEX_LEAKS set to a file, the program writes there how many values it left alive,
   then the most it held at once. */
static const char *vex_leaks_file = 0;
static void vex_leaks_report(void) {
  FILE *f = fopen(vex_leaks_file, "w");
  if (!f) return;
  fprintf(f, "%lld\n%lld\n", (long long)vex_live, (long long)vex_live_peak);
  fclose(f);
}
static void vex_leaks_start(void) {
  vex_leaks_file = getenv("VEX_LEAKS");
  if (vex_leaks_file && *vex_leaks_file) atexit(vex_leaks_report);
}
/* Stopping: SIGINT (Ctrl-C), SIGTERM or SIGHUP only records the signal in vex_stop and
   writes a byte to a pipe the loop also watches (vex_wake), so a task waiting for input
   or a time wakes. A pipe rather than signalfd(2) or EVFILT_SIGNAL: the same on every
   back end, poll(2) included, and the signals stay unblocked, so a program started from
   Vex later gets them as usual. The loop then runs no task further: every one stops where it is, at an await,
   and vex_cancel_task frees what it holds. The handlers go back to the default action
   first, so a second signal ends the program at once. A signal ignored when the program
   started, like SIGHUP under nohup or SIGINT for a job started with &, stays ignored. */
static const int vex_stop_signals[3] = { SIGINT, SIGTERM, SIGHUP };
static int vex_caught[3] = { 0, 0, 0 };
static void vex_on_signal(int sig) {
  int saved = errno;
  struct sigaction d;
  memset(&d, 0, sizeof d);
  d.sa_handler = SIG_DFL;
  for (int i = 0; i < 3; i++)
    if (vex_caught[i]) sigaction(vex_stop_signals[i], &d, 0);
  if (vex_draining > 0) vex_signal = sig;
  else vex_stop = sig;
  char byte = 0;
  if (write(vex_wake[1], &byte, 1) < 0) {}
  errno = saved;
}
/* stdin, stdout and stderr, when the program starts with some closed: the next descriptor
   opened would take their place, like a file that would then receive what the program
   prints. /dev/null takes it instead, opened the wrong way around, so reading or writing it
   fails with EBADF, as when it is closed. open gives the lowest one free, so each its own. */
static void vex_standard_files_start(void) {
  for (int fd = STDIN_FILENO; fd <= STDERR_FILENO; fd++)
    if (fcntl(fd, F_GETFD) < 0 && open("/dev/null", fd == STDIN_FILENO ? O_WRONLY : O_RDONLY) < 0) return;
}
/* Open files: the soft limit goes up to the hard one when a program starts, like Go and
   nginx do, so a server holds as many connections as the system lets it rather than 1024
   (Linux) or 256 (macOS). macOS refuses a limit above OPEN_MAX for some hard limits. */
static void vex_open_files_start(void) {
  struct rlimit r;
  if (getrlimit(RLIMIT_NOFILE, &r) != 0 || r.rlim_cur >= r.rlim_max) return;
  rlim_t was = r.rlim_cur;
  r.rlim_cur = r.rlim_max;
  if (setrlimit(RLIMIT_NOFILE, &r) == 0) return;
#ifdef OPEN_MAX
  if (r.rlim_max > OPEN_MAX && was < OPEN_MAX) {
    r.rlim_cur = OPEN_MAX;
    setrlimit(RLIMIT_NOFILE, &r);
  }
#else
  (void)was;
#endif
}
static void vex_signals_start(void) {
  if (pipe(vex_wake) < 0) return;
  for (int i = 0; i < 2; i++) {
    fcntl(vex_wake[i], F_SETFL, fcntl(vex_wake[i], F_GETFL) | O_NONBLOCK);
    fcntl(vex_wake[i], F_SETFD, FD_CLOEXEC);
  }
  struct sigaction a, old;
  memset(&a, 0, sizeof a);
  a.sa_handler = vex_on_signal;
  sigemptyset(&a.sa_mask);
  for (int i = 0; i < 3; i++) sigaddset(&a.sa_mask, vex_stop_signals[i]);
  for (int i = 0; i < 3; i++) {
    if (sigaction(vex_stop_signals[i], 0, &old) == 0 && old.sa_handler == SIG_IGN) continue;
    vex_caught[i] = 1;
    sigaction(vex_stop_signals[i], &a, 0);
  }
}
/* Functions calling each other too deeply: the program's one stack is full, and the system
   sends SIGSEGV, or SIGBUS on some. The program then says so and exits with 2, like with
   vexc --run, instead of crashing. The handler runs on a small stack of its own, since no
   room is left on the other, and frees nothing: the program stopped in the middle of a
   function. Only an address where the stack grows counts, from vex_stack_low to
   vex_stack_high; any other is a bug in vexc, left to what handled the signal before. */
static char vex_fault_stack[65536];
static uintptr_t vex_stack_low = 0, vex_stack_high = 0;
static const int vex_fault_signals[2] = { SIGSEGV, SIGBUS };
static struct sigaction vex_fault_before[2];
static void vex_on_fault(int sig, siginfo_t *info, void *context) {
  (void)context;
  uintptr_t at = (uintptr_t)info->si_addr;
  /* On Linux, a signal sent by kill(1) has a code of 0 or less, and no address. */
  if (info->si_code > 0 && at >= vex_stack_low && at < vex_stack_high) {
    static const char message[] = "The program called itself too deeply, and stopped.\n";
    if (write(STDERR_FILENO, message, sizeof message - 1) < 0) {}
    _exit(2);
  }
  /* Raised again, and not only left to fail again: a signal sent by kill(1) would not, and
     macOS does not tell the two apart. */
  for (int i = 0; i < 2; i++) sigaction(vex_fault_signals[i], &vex_fault_before[i], 0);
  raise(sig);
}
static void vex_stack_start(void) {
  /* A call may need more than what is left: up to a megabyte past the limit counts too. */
  const uintptr_t past = 1 << 20;
  uintptr_t here = (uintptr_t)__builtin_frame_address(0);
  struct rlimit r;
  if (getrlimit(RLIMIT_STACK, &r) != 0) return;
  vex_stack_high = here;
  vex_stack_low = r.rlim_cur == RLIM_INFINITY || r.rlim_cur >= here - 2 * past ? past : here - (uintptr_t)r.rlim_cur - past;
  stack_t own;
  memset(&own, 0, sizeof own);
  own.ss_sp = vex_fault_stack;
  own.ss_size = sizeof vex_fault_stack;
  if (sigaltstack(&own, 0) != 0) return;
  struct sigaction a;
  memset(&a, 0, sizeof a);
  a.sa_sigaction = vex_on_fault;
  a.sa_flags = SA_SIGINFO | SA_ONSTACK;
  sigemptyset(&a.sa_mask);
  for (int i = 0; i < 2; i++) sigaction(vex_fault_signals[i], &a, &vex_fault_before[i]);
}
/* A stopped task: each of its frames, from the one it stopped in to its first, releases
   what it holds where it stopped (its cancel, by its state), the tasks it spawned and has
   not awaited first, then is freed. */
static void vex_cancel_task(vex_Task *t);
static void vex_cancel_frame(vex_Frame *f) {
  for (vex_Task *s = vex_spawned; s;) {
    if (s->owner == f) {
      vex_cancel_task(s);
      vex_task_free(s);
      s = vex_spawned;
    } else s = s->after;
  }
  f->cancel(f);
  vex_free(f);
}
/* A task cancelled while the program goes on leaves every place it waits in first: a
   descriptor's list, vex_timers, a channel, the tasks woken in this round and the ready
   queue; a task it awaits no longer wakes it. */
static void vex_task_unwait(vex_Task *t) {
  if (t->parked) {
    vex_chan_wake(t->parked, t);
    t->woken = 0;
  }
  if (t->fd >= 0 && t->fd < vex_fds.size) {
    vex_FdWaits *w = &vex_fds.items[t->fd];
    if (t->fd_before || t->fd_after || w->in == t || w->out == t || w->both == t) {
      int fd = t->fd;
      vex_fd_remove(t);
      vex_fd_update(fd);
    }
  }
  vex_timer_remove(t);
  t->fd = -1;
  t->until = -1;
  size_t kept = 0;
  for (size_t i = 0; i < vex_woken.length; i++)
    if (vex_woken.items[i].task != t) vex_woken.items[kept++] = vex_woken.items[i];
  vex_woken.length = kept;
  for (vex_Task **p = &vex_ready.first, *before = 0; *p; before = *p, p = &(*p)->next)
    if (*p == t) {
      *p = t->next;
      if (vex_ready.last == t) vex_ready.last = before;
      t->next = 0;
      break;
    }
  for (vex_Task *s = vex_spawned; s; s = s->after)
    if (s->joiner == t) s->joiner = 0;
}
static void vex_cancel_task(vex_Task *t) {
  vex_task_unwait(t);
  for (vex_Frame *f = t->frame, *caller; f; f = caller) {
    caller = f->caller;
    vex_cancel_frame(f);
  }
  t->frame = 0;
}
/* The program was stopped: what is left was freed, so it ends by the signal itself, as
   shells expect (130 for SIGINT, 143 for SIGTERM, 129 for SIGHUP). */
static void vex_stopped(void) {
  if (vex_leaks_file && *vex_leaks_file) vex_leaks_report();
  sigset_t set;
  sigemptyset(&set);
  sigaddset(&set, (int)vex_stop);
  sigprocmask(SIG_UNBLOCK, &set, 0);
  signal((int)vex_stop, SIG_DFL);
  raise((int)vex_stop);
  _exit(128 + (int)vex_stop);
}
/* Runs the tasks until none is left, or the program is stopped. */
static void vex_loop(void) {
  for (;;) {
    while (vex_ready.first && !vex_stop_now()) {
      vex_Task *t = vex_ready.first;
      vex_ready.first = t->next;
      if (!vex_ready.first) vex_ready.last = 0;
      vex_task_run(t);
    }
    if (vex_stop) return;
    /* No task can run, nor will. */
    if (!vex_fd_waiting && !vex_timers.length) {
      vex_io_end();
      return;
    }
    /* In milliseconds, rounded up, so the wait never ends before the first time. */
    int timeout = -1;
    if (vex_timers.length) {
      int64_t now = vex_now(), until = vex_timers.items[1].until;
      int64_t left = until > now ? (until - now + 999) / 1000 : 0;
      timeout = left > INT32_MAX ? INT32_MAX : (int)left;
    }
    /* Only times to wait for, the first one already there: nothing to ask the kernel. */
    if (timeout != 0 || vex_fd_waiting) vex_io_wait(timeout);
    if (vex_stop_now()) return;
    int64_t now = vex_now();
    while (vex_timers.length && vex_timers.items[1].until <= now) vex_timer_over(vex_timers.items[1].task);
    vex_woken_go();
  }
}

static const char *vex_join(int64_t length, const char **items, const char *separator) {
  size_t total = 1, gap = strlen(separator);
  for (int64_t i = 0; i < length; i++) total += strlen(items[i]) + (i ? gap : 0);
  char *s = vex_alloc(total), *end = s;
  for (int64_t i = 0; i < length; i++) {
    if (i) { memcpy(end, separator, gap); end += gap; }
    size_t n = strlen(items[i]);
    memcpy(end, items[i], n);
    end += n;
  }
  *end = '\0';
  return s;
}

/* Assertions: Result.Ok, or an AssertionError whose payload is the message. */
static Result_Nothing_Error vex_assertion(int passed, const char *message) {
  if (passed) return (Result_Nothing_Error){ 1, 0, { 0, 0, 0 } };
  return (Result_Nothing_Error){ 0, 0, (VexError){ VEX_KIND_AssertionError, 0, (void *)message } };
}
static const char *vex_boolean_text(int b) { return b ? VEX_TEXT("Boolean.True") : VEX_TEXT("Boolean.False"); }
static const char *vex_quoted(const char *s) { return vex_concat(3, "\"", s, "\""); }
static Result_Nothing_Error vex_assert_true(int value) {
  return vex_assertion(value, VEX_TEXT("Expected Boolean.True, but got Boolean.False."));
}
static Result_Nothing_Error vex_assert_fail(const char *message) { return vex_assertion(0, message); }
static Result_Nothing_Error vex_assert_false(int value) {
  return vex_assertion(!value, VEX_TEXT("Expected Boolean.False, but got Boolean.True."));
}
#define VEX_ASSERT_EQUAL(Name, CType, Same, Text) \
  static Result_Nothing_Error vex_assert_equal_##Name(CType actual, CType expected) { \
    if (Same) return vex_assertion(1, 0); \
    const char *e = Text(expected), *a = Text(actual); \
    const char *message = vex_concat(5, "Expected ", e, ", but got ", a, "."); \
    vex_release_text(e); \
    vex_release_text(a); \
    return vex_assertion(0, message); \
  }
VEX_ASSERT_EQUAL(Integer, int64_t, actual == expected, vex_integer_to_text)
VEX_ASSERT_EQUAL(Float, double, actual == expected, vex_float_to_text)
VEX_ASSERT_EQUAL(String, const char *, strcmp(actual, expected) == 0, vex_quoted)
VEX_ASSERT_EQUAL(Boolean, int, (!actual) == (!expected), vex_boolean_text)
VEX_ASSERT_EQUAL(Decimal, vex_Decimal, vex_decimal_compare(actual, expected) == 0, vex_Decimal_to_string)
static const char *vex_symbol_text(const char *r) { return vex_concat(3, "Symbol(value = \"", r, "\")"); }
VEX_ASSERT_EQUAL(Symbol, const char *, strcmp(actual, expected) == 0, vex_symbol_text)
VEX_ASSERT_EQUAL(Bytes, vex_Bytes, vex_Bytes_equals(actual, expected), vex_bytes_text)

/* Test.run: runs each test in order, prints one line for it, then a summary. The exit
   code is 0 when every test passed, 1 otherwise, or when the output failed. */

static const char *vex_concat(int count, ...) {
  va_list ap;
  size_t length = 0;
  va_start(ap, count);
  for (int i = 0; i < count; i++) length += strlen(va_arg(ap, const char *));
  va_end(ap);
  char *s = vex_alloc(length + 1), *end = s;
  *end = '\0';
  va_start(ap, count);
  for (int i = 0; i < count; i++) end = stpcpy(end, va_arg(ap, const char *));
  va_end(ap);
  return s;
}

|};
      (* The symbol table is large: only programs that cut texts get it. *)
      (let code = Buffer.contents bodies ^ main_body in
       let uses name =
         let n = String.length name and m = String.length code in
         let rec at i = i + n <= m && (String.sub code i n = name || at (i + 1)) in
         at 0
       in
       if List.exists uses [ "vex_String_length"; "vex_String_split"; "vex_String_to_symbols"; "vex_Symbol_codes"; "vex_Symbol_from_codes" ]
       then symbol_runtime ()
       else "");
      (* The HTTP server and client: only in programs that use them. *)
      (let code = Buffer.contents bodies ^ main_body in
       let uses name =
         let n = String.length name and m = String.length code in
         let rec at i = i + n <= m && (String.sub code i n = name || at (i + 1)) in
         at 0
       in
       if List.exists uses [ "vex_http_"; "vex_HttpServer_"; "vex_HttpRequest_"; "vex_HttpResponse_"; "vex_HttpStatus_"; "vex_Stop_" ] || sockets
       then http_runtime ()
       else "");
      (* WebSockets, after what they build on. *)
      (if sockets then websocket_runtime ~text:(type_id "WebSocketText") ~bytes:(type_id "WebSocketBytes") else "");
      (let code = Buffer.contents bodies ^ main_body in
       let n = String.length code in
       let rec at i = i + 9 <= n && (String.sub code i 9 = "vex_json_" || String.sub code i 9 = "vex_out_d" || at (i + 1)) in
       if at 0 then json_runtime () else "");
      Buffer.contents prototypes;
      Buffer.contents bodies;
      "\nint main(void) {\n  /* A closed pipe must become Result.Error, not kill the program. */\n";
      "  signal(SIGPIPE, SIG_IGN);\n  vex_standard_files_start();\n  vex_stack_start();\n  vex_leaks_start();\n  vex_signals_start();\n  vex_open_files_start();\n";
      main_body;
      "}\n";
    ]

(* ---------- Modules: a program and the files it imports ----------

   The program file starts with "platform console"; every other file starts with
   "module app" and declares one thing, named like the file: a type with its new, its
   other functions on the type and of its values (Longitude.vex), a union (PlaceError.vex), or a function (describe.vex).
   "from app import Longitude" reads Longitude.vex next to the program. Each file sees
   what it declares, what it imports, and the built-ins; the files are then checked
   together as one program. *)

(* The files open in an editor, by absolute path: their text as it is being typed, read
   instead of the file on disk. Only the language server fills it. *)
let open_documents : (string, string) Hashtbl.t = Hashtbl.create 8

(* An absolute path without "." or "..": geography/../Integer.vex is Integer.vex. *)
let normalize_path (p : string) =
  let p = if Filename.is_relative p then Filename.concat (Sys.getcwd ()) p else p in
  let parts =
    List.fold_left
      (fun acc part ->
        match (part, acc) with
        | ("" | "."), _ -> acc
        | "..", _ :: rest -> rest
        | "..", [] -> []
        | _ -> part :: acc)
      [] (String.split_on_char '/' p)
  in
  "/" ^ String.concat "/" (List.rev parts)

let read_file path =
  match if Hashtbl.length open_documents = 0 then None else Hashtbl.find_opt open_documents (normalize_path path) with
  | Some text -> text
  | None ->
  let ic = open_in_bin path in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

(* What a file declares at its top level, by name. *)
let declared_names (p : program) =
  List.map (fun d -> d.tdname) p.types
  @ List.map (fun d -> d.uname) p.unions
  @ List.map (fun c -> c.cname) p.contracts
  @ List.filter_map (fun f -> if f.owner = Free then Some f.fname else None) p.funcs

(* Integer.vex, Float.vex, String.vex or Boolean.vex adds functions to that built-in
   type, and holds nothing else. *)
let check_extension_file (p : program) (name : string) =
  let file = Filename.basename p.file in
  let only = sprintf "%s adds functions to the built-in %s, so it only declares functions of %s:\n\
                      function (%s: %s) name(...): Type { ... }" file name name (snake_of name) name in
  List.iter (fun d -> fail d.tdpos only) p.types;
  List.iter (fun d -> fail d.upos only) p.unions;
  List.iter (fun c -> fail c.cpos only) p.contracts;
  List.iter
    (fun f ->
      match f.owner with
      | Receiver (_, _, rty) when rty.tname = name -> ()
      | Constructor (t, _) when t = name -> ()
      | Receiver (_, _, rty) ->
          fail f.fpos (sprintf "This is a function of %s, so it goes in %s.vex, next to its type." rty.tname rty.tname)
      | Constructor (t, tpos) -> fail tpos (sprintf "%s.%s goes in %s.vex, next to its type." t f.fname t)
      | Free -> fail f.fpos only)
    p.funcs

(* A module file holds one thing, named like the file. *)
let check_one_thing (p : program) (name : string) =
  if List.mem_assoc name extensible then check_extension_file p name else
  let file = Filename.basename p.file in
  let what = function
    | `Type -> "the type" | `Union -> "the union" | `Enumerable -> "the enumerable" | `Contract -> "the contract" | `Function -> "the function"
  in
  let things =
    List.map (fun d -> (d.tdname, d.tdpos, `Type)) p.types
    @ List.map (fun d -> (d.uname, d.upos, if d.variants <> [] then `Enumerable else `Union)) p.unions
    @ List.map (fun c -> (c.cname, c.cpos, `Contract)) p.contracts
    @ List.filter_map (fun f -> if f.owner = Free then Some (f.fname, f.fpos, `Function) else None) p.funcs
  in
  (match List.filter (fun (n, _, _) -> n = name) things with
   | [] ->
       fail p.platform_pos
         (sprintf "%s must declare %s, the name it is imported by%s." file name
            (match things with
             | (other, _, _) :: _ ->
                 sprintf ", but it declares %s.\nRename the file %s.vex, or the declaration %s" other other name
             | [] -> ""))
   | _ -> ());
  List.iter
    (fun (n, pos, kind) ->
      if n <> name then
        fail pos
          (sprintf "A file holds one thing, and %s holds %s. Move %s %s to its own file, %s.vex." file name
             (what kind) n n))
    things;
  List.iter
    (fun f ->
      match f.owner with
      | Receiver (_, _, rty) when rty.tname <> name ->
          fail f.fpos (sprintf "This is a function of %s, so it goes in %s.vex, next to its type." rty.tname rty.tname)
      | Constructor (t, tpos) when t <> name -> fail tpos (sprintf "%s.%s goes in %s.vex, next to its type." t f.fname t)
      | _ -> ())
    p.funcs

(* Every name a file uses that another file could declare: types, unions and functions,
   with where each use is. *)
let names_used (p : program) : (string * pos) list =
  let acc = ref [] in
  (* Each use starts with the name: an error about it underlines the name alone. *)
  let add n pos = acc := (n, first_bytes (String.length n) pos) :: !acc in
  let rec texpr (t : type_expr) =
    (match t.tfunc with
     | Some (_, params, ret) ->
         List.iter (fun (_, _, p) -> texpr p) params;
         texpr ret
     | None -> add t.tname t.tpos);
    List.iter texpr t.targs
  in
  let rec expr (e : expr) =
    match e.desc with
    | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Text _ | Var _ -> ()
    | Nothing_value -> add "Nothing" e.pos
    | Variant (enum, _, None) -> add enum e.pos
    | Variant (enum, _, Some i) ->
        add enum e.pos;
        expr i
    | Static_of (t, _, args) ->
        texpr t;
        List.iter arg (Option.value ~default:[] args)
    | Call (n, args) | Construct (n, args) | Static (n, _, args) ->
        add n e.pos;
        List.iter
          (fun a -> match a.value.desc with Var f when n = "Test" && a.arg_name = "run" -> add f a.value.pos | _ -> arg a)
          args
    | Method (r, _, args) ->
        expr r;
        List.iter
          (fun a -> match a.value.desc with Var n when a.arg_name = "with" -> add n a.value.pos | _ -> arg a)
          args
    | Method_of (r, _, targs, args) ->
        expr r;
        List.iter texpr targs;
        List.iter arg args
    | Field (i, _) | Await i | Spawn i | Again i | Try i | Box (i, _) | Widen (i, _) -> expr i
    | Empty_set t -> texpr t
    | Match (sc, arms) ->
        expr sc;
        List.iter
          (fun (a : arm) ->
            (match a.pattern with P_type n | P_variant (n, _) -> add n a.arm_pos);
            (match a.binding with Some (_, _, Some te) -> texpr te | _ -> ());
            match a.body with Value b -> expr b | Block (b, _) -> stmts b)
          arms
    | List_lit items -> List.iter expr items
    | Lambda l ->
        List.iter (fun (_, _, t) -> texpr t) l.l_params;
        texpr l.l_ret;
        stmts l.l_body
  and arg a = expr a.value
  and stmts l =
    List.iter
      (function
        | Variable (_, _, _, t, e) ->
            texpr t;
            expr e
        | Return (_, e) | Yield (_, e) | Expr_stmt e -> expr e)
      l
  in
  List.iter
    (fun d ->
      List.iter (fun (i, ipos) -> add i ipos) d.implements;
      List.iter (fun (_, _, t) -> texpr t) d.fields)
    p.types;
  List.iter
    (fun c ->
      List.iter
        (fun sg ->
          List.iter (fun (_, _, t) -> texpr t) sg.s_params;
          texpr sg.s_ret)
        c.sigs)
    p.contracts;
  List.iter
    (fun d ->
      List.iter (fun (i, ipos) -> add i ipos) d.uimplements;
      List.iter texpr d.members;
      (* A variant named like a type is a mistake the checker explains: count it as used. *)
      List.iter (fun (v, vpos) -> add v vpos) d.variants)
    p.unions;
  List.iter
    (fun f ->
      (match f.owner with Receiver (_, _, t) -> texpr t | Constructor (n, pos) -> add n pos | Free -> ());
      List.iter (fun (_, _, t) -> texpr t) f.params;
      texpr f.ret;
      stmts f.body)
    p.funcs;
  stmts p.main;
  List.rev !acc

(* A file may use what it declares, what it imports, and the built-ins. [owner] tells
   which file of the project declares a name. *)
let check_file_names (p : program) (owner : (string, program) Hashtbl.t) =
  let seen = ref [] in
  (* An import already reported is not reported again as never used. *)
  let wrong = ref [] in
  List.iter
    (fun (m, name, ipos) ->
      let before = List.length !errors in
      recover () (fun () ->
      if m = "vex" && not (List.mem name importable) then
        fail ipos
          (* The whole list is long, so it is only given when no name is close. *)
          (if closest_names name importable = [] then
             sprintf "vex has no '%s'. Available: %s." name (String.concat ", " importable)
           else did_you_mean name importable (sprintf "vex has no '%s'." name));
      let extension = List.mem_assoc name extensible in
      (* Integer from app is the built-in Integer with the project's functions. *)
      if extension && m = "vex" && List.exists (fun (m', n', _) -> n' = name && m' <> "vex") p.imports then
        fail ipos
          (sprintf "from app import %s gives the built-in %s with the functions of %s.vex, so it replaces from vex import %s.\n\
                    Keep only: from app import %s" name name name name name);
      if List.mem (m, name) !seen || ((not extension) && List.exists (fun (_, n') -> n' = name) !seen) then
        fail ipos (sprintf "'%s' is imported twice." name);
      seen := (m, name) :: !seen);
      if List.length !errors > before then wrong := ipos :: !wrong)
    p.imports;
  let mine =
    declared_names p
    @ List.filter (fun n -> Filename.basename p.file = n ^ ".vex" && p.platform = "") (List.map fst extensible)
  in
  let imported = List.map (fun (_, n, _) -> n) p.imports in
  let used = names_used p in
  (* A name that is not imported is reported once, where the file first uses it. *)
  let missing = ref [] in
  List.iter
    (fun (n, pos) ->
      recover () @@ fun () ->
      if List.mem n imported || List.mem n mine || List.mem n !missing then ()
      else begin
      missing := n :: !missing;
      if n = "Output" then fail pos "'Output' is not imported. Add: from vex import Output"
      else if List.mem n importable then
        fail pos (sprintf "%s is a built-in, and a file imports every built-in it names.\nImport it: from vex import %s" n n)
      else
        match Hashtbl.find_opt owner n with
        | Some (q : program) when q.platform <> "" ->
            fail pos
              (sprintf "%s is declared in %s, the program, which no file can import. Move it to its own file, %s.vex."
                 n (Filename.basename q.file) n)
        | Some q ->
            fail pos
              (sprintf "%s is declared in %s. Import it: from %s import %s" n (Filename.basename q.file)
                 (match q.module_name with Some (m, _) -> m | None -> "")
                 n)
        | None -> ()
      end)
    (List.sort (fun (_, (a : pos)) (_, (b : pos)) -> compare (a.line, a.col) (b.line, b.col)) used);
  List.iter
    (fun (m, n, ipos) ->
      (* Functions added to a built-in are called on values, which may never name the type. *)
      let extension = m <> "vex" && List.mem_assoc n extensible in
      if (not extension) && (not (List.memq ipos !wrong)) && not (List.exists (fun (u, _) -> u = n) used) then
        unused_names := (ipos, sprintf "%s is imported but never used. Remove this import." n) :: !unused_names)
    p.imports

(* Reads the program and every file it imports, directly or not, and gives them as one
   program to check. *)
(* The files the last load read, the program first. *)
let loaded_files : string list ref = ref []

let load (main_path : string) : program =
  loaded_files := [];
  unused_names := [];
  unknown_names := [];
  let parse_file path = loaded_files := !loaded_files @ [ path ]; parse (lex path (read_file path)) in
  let main = parse_file main_path in
  if main.platform = "" then
    fail main.platform_pos
      (sprintf "%s is a part of a module, not a program. Compile the file that starts with: platform console"
         (Filename.basename main_path));
  (* The project's folder: the program's folder, or the folder above it for each part
     after the first of its module. The program in geography/ says module app.geography. *)
  let parts m = String.split_on_char '.' m in
  let dir = Filename.dirname main_path in
  let project, root =
    match main.module_name with
    | None -> ("", dir)
    | Some (m, mpos) ->
        let folders = List.tl (parts m) in
        let absolute =
          if dir = "." then Sys.getcwd ()
          else if Filename.is_relative dir then Filename.concat (Sys.getcwd ()) dir
          else dir
        in
        let rec check d = function
          | [] -> ()
          | f :: rest ->
              if Filename.basename d <> f then
                fail mpos
                  (sprintf "The module %s lives in the folder %s, but this file is in %s." m
                     (String.concat "/" folders) (Filename.basename d));
              check (Filename.dirname d) rest
        in
        check absolute (List.rev folders);
        (List.hd (parts m), List.fold_left (fun d _ -> Filename.concat d "..") dir folders)
  in
  let folder_of m =
    List.fold_left (fun d f -> if d = "." then f else Filename.concat d f) root (List.tl (parts m))
  in
  let path_of m name = if folder_of m = "." then name ^ ".vex" else Filename.concat (folder_of m) (name ^ ".vex") in
  let files = Hashtbl.create 8 in
  let order = ref [] in
  let rec visit (p : program) =
    List.iter
      (fun (m, name, ipos) ->
        if m <> "vex" then begin
          (match p.module_name with
           | None ->
               fail ipos
                 (sprintf "To import from %s, this file must belong to it. Add after the platform line: module %s"
                    m (List.hd (parts m)))
           | Some _ when List.hd (parts m) <> project ->
               fail ipos
                 (sprintf "This project is %s, so it imports from %s (or a folder of it, like %s.name) or from vex, not from %s."
                    project project project m)
           | Some _ -> ());
          if List.mem name (declared_names p) then
            fail ipos (sprintf "%s is declared in this file, so it needs no import." name);
          if not (Hashtbl.mem files (m, name)) then begin
            (* Exactly this name: a file system that ignores case must not find longitude.vex. *)
            let folder = folder_of m in
            let exists = Sys.file_exists folder && Array.mem (name ^ ".vex") (Sys.readdir folder) in
            if not exists then
              fail ipos
                (did_you_mean name
                   (if Sys.file_exists folder then
                      List.filter_map
                        (fun f -> if Filename.check_suffix f ".vex" && is_upper f.[0] then Some (Filename.chop_suffix f ".vex") else None)
                        (Array.to_list (Sys.readdir folder))
                    else [])
                   (sprintf "There is no file %s, so %s cannot be imported from %s." (path_of m name) name m));
            let q = parse_file (path_of m name) in
            if q.platform <> "" then
              fail ipos
                (sprintf "%s.vex is a program, so it cannot be imported. Make it start with: module %s" name m);
            (match q.module_name with
             | Some (qm, qpos) when qm <> m ->
                 fail qpos (sprintf "This file belongs to the module %s, but it is imported from %s." qm m)
             | _ -> ());
            check_one_thing q name;
            Hashtbl.add files (m, name) q;
            order := q :: !order;
            visit q
          end
        end)
      p.imports
  in
  visit main;
  let all = main :: List.rev !order in
  (* Which extension files each file sees: those it imports. *)
  List.iter
    (fun (p : program) ->
      List.iter
        (fun (m, name, _) ->
          if m <> "vex" && List.mem_assoc name extensible then begin
            let path = path_of m name in
            Hashtbl.replace extension_module path m;
            Hashtbl.replace extension_imports p.file
              (path :: Option.value ~default:[] (Hashtbl.find_opt extension_imports p.file))
          end)
        p.imports)
    all;
  (* Who declares each name, to tell a file what it forgot to import. *)
  let owner = Hashtbl.create 16 in
  List.iter
    (fun (p : program) ->
      List.iter
        (fun n ->
          (match Hashtbl.find_opt owner n with
           | Some (q : program) ->
               fail p.platform_pos
                 (if q.file = p.file then sprintf "%s is declared twice in %s. A name is declared once in a project." n (Filename.basename p.file)
                  else sprintf "%s is declared in both %s and %s. A name is declared once in a project." n q.file p.file)
           | None -> ());
          Hashtbl.replace owner n p)
        (declared_names p))
    all;
  errors := [];
  List.iter (fun p -> check_file_names p owner) all;
  (* Every mistake in the imports of every file, before checking what the names mean. Those
     never used wait for the errors of the program, in [unused_names]. *)
  if !errors <> [] then stop_on_errors_and_unused ();
  with_websockets
  {
    main with
    imports = List.concat_map (fun (p : program) -> List.filter (fun (m, _, _) -> m = "vex") p.imports) all;
    unions = List.concat_map (fun (p : program) -> p.unions) all;
    types = List.concat_map (fun (p : program) -> p.types) all;
    contracts = List.concat_map (fun (p : program) -> p.contracts) all;
    funcs = List.concat_map (fun (p : program) -> p.funcs) all;
  }

(* ---------- Running ----------

   vexc --run, and the playground's Run button, run a checked program without a C
   compiler: the same values, the same text and the same exit code as the program the C
   code makes. An async call runs at once, as every call is awaited where it is written;
   a task pauses where it would wait, as an OCaml 5 effect (see Tasks above).
   tests/run.sh compares both for every test program. *)

(* Files and folders for vexc --run, through OCaml's Sys and channels, giving the same
   errors as the C runtime. Each is checked first where OCaml's message would not tell
   them apart. In the playground, js_of_ocaml keeps them in memory. *)
let fs_has text part =
  let n = String.length text and k = String.length part in
  let rec go i = i + k <= n && (String.sub text i k = part || go (i + 1)) in
  go 0

(* The error for OCaml's message about a failed call: not_found for a path that leads nowhere. *)
let fs_error ~not_found message =
  let m = String.lowercase_ascii message in
  if fs_has m "no such file" || fs_has m "not a directory" then not_found
  else if fs_has m "permission denied" || fs_has m "not permitted" || fs_has m "read-only" then "AccessDeniedError"
  else if fs_has m "no space" || fs_has m "quota" then "DiskFullError"
  else "UnknownFileSystemError"

let fs_try ~not_found f = try Ok (f ()) with Sys_error m -> Error (fs_error ~not_found m)
let fs_is_directory p = try Sys.is_directory p with Sys_error _ -> false

let fs_read p =
  if fs_is_directory p then Error "NotAFileError"
  else
    fs_try ~not_found:"FileNotFoundError" (fun () ->
        let ic = open_in_bin p in
        Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> In_channel.input_all ic))

let fs_output p flags content =
  let oc = open_out_gen (Open_wronly :: Open_binary :: flags) 0o666 p in
  Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () -> output_string oc content; close_out oc)

(* Never a file that exists. *)
let fs_create p content =
  if Sys.file_exists p then Error (if fs_is_directory p then "NotAFileError" else "FileAlreadyExistsError")
    (* Checked first, since the playground's memory would make the folder. *)
  else if not (fs_is_directory (Filename.dirname p)) then Error "ParentDirectoryNotFoundError"
  else fs_try ~not_found:"ParentDirectoryNotFoundError" (fun () -> fs_output p [ Open_creat; Open_excl ] content)

(* Only a file that exists. *)
let fs_write p flags content =
  if fs_is_directory p then Error "NotAFileError"
  else if not (Sys.file_exists p) then Error "FileNotFoundError"
  else fs_try ~not_found:"FileNotFoundError" (fun () -> fs_output p flags content)

let fs_copy p q =
  match fs_read p with
  | Error e -> Error e
  | Ok content -> (
      match fs_create q content with
      | Error e ->
          (* A copy that failed while writing is removed. *)
          if e <> "FileAlreadyExistsError" && e <> "NotAFileError" && Sys.file_exists q then (try Sys.remove q with Sys_error _ -> ());
          Error e
      | Ok () -> Ok ())

(* On another disk, the file is copied, then the first one is deleted. *)
let fs_move p q =
  if fs_is_directory p then Error "NotAFileError"
  else if not (Sys.file_exists p) then Error "FileNotFoundError"
  else if Sys.file_exists q then Error (if fs_is_directory q then "NotAFileError" else "FileAlreadyExistsError")
  else
    let copy_then_delete () =
      match fs_copy p q with Ok () -> fs_try ~not_found:"FileNotFoundError" (fun () -> Sys.remove p) | Error e -> Error e
    in
    try Ok (Sys.rename p q) with
    | Sys_error m when fs_has (String.lowercase_ascii m) "cross-device" -> copy_then_delete ()
    | Sys_error m -> Error (fs_error ~not_found:"ParentDirectoryNotFoundError" m)
    (* The playground's files, in memory, cannot be renamed. *)
    | Failure _ -> copy_then_delete ()

let fs_size p =
  if fs_is_directory p then Error "NotAFileError"
  else
    fs_try ~not_found:"FileNotFoundError" (fun () ->
        let ic = open_in_bin p in
        Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> Int64.of_int (in_channel_length ic)))

let fs_delete p =
  if fs_is_directory p then Error "NotAFileError" else fs_try ~not_found:"FileNotFoundError" (fun () -> Sys.remove p)

(* The line starting at offset, without its "\n", and where the next one starts; None at
   the end of the file. *)
let fs_read_line p offset =
  if fs_is_directory p then Error "NotAFileError"
  else
    fs_try ~not_found:"FileNotFoundError" (fun () ->
        let ic = open_in_bin p in
        Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
            seek_in ic (Int64.to_int offset);
            match input_line ic with
            | line -> Some (line, Int64.of_int (pos_in ic))
            | exception End_of_file -> None))

(* A file that exists, open to add lines at its end. *)
let fs_writer p =
  if fs_is_directory p then Error "NotAFileError"
  else if not (Sys.file_exists p) then Error "FileNotFoundError"
  else fs_try ~not_found:"FileNotFoundError" (fun () -> open_out_gen [ Open_wronly; Open_append; Open_binary ] 0o666 p)

let fs_append_line oc line =
  fs_try ~not_found:"FileNotFoundError" (fun () ->
      output_string oc line;
      output_char oc '\n';
      flush oc)

(* A file there is not a folder. *)
let fs_directory_error p m =
  if Sys.file_exists p && not (fs_is_directory p) then "NotADirectoryError" else fs_error ~not_found:"DirectoryNotFoundError" m

(* The files of a folder, sorted by path; with recursive, those of the folders inside it. *)
let fs_files p recursive =
  let rec list p =
    let names = Array.to_list (Sys.readdir p) in
    List.concat_map
      (fun name ->
        let c = if p = "/" then "/" ^ name else p ^ "/" ^ name in
        if fs_is_directory c then if recursive then list c else [] else [ c ])
      names
  in
  if Sys.file_exists p && not (fs_is_directory p) then Error "NotADirectoryError"
  else try Ok (List.sort compare (list p)) with Sys_error m -> Error (fs_directory_error p m)

let fs_make_directory p =
  if Sys.file_exists p then Error (if fs_is_directory p then "DirectoryAlreadyExistsError" else "NotADirectoryError")
  else fs_try ~not_found:"ParentDirectoryNotFoundError" (fun () -> Sys.mkdir p 0o777)

(* With parents, each missing folder that holds it is made first, from the outside in. *)
let fs_create_directory p parents =
  let rec prefixes i =
    if i >= String.length p then Ok ()
    else if p.[i] = '/' && i > 0 then
      match fs_make_directory (String.sub p 0 i) with
      | Ok () | Error "DirectoryAlreadyExistsError" -> prefixes (i + 1)
      | Error "ParentDirectoryNotFoundError" -> Error "UnknownFileSystemError"
      | Error e -> Error e
    else prefixes (i + 1)
  in
  match if parents then prefixes 1 else Ok () with Error e -> Error e | Ok () -> fs_make_directory p

(* Only an empty folder. *)
let fs_delete_directory p =
  if Sys.file_exists p && not (fs_is_directory p) then Error "NotADirectoryError"
  else if not (Sys.file_exists p) then Error "DirectoryNotFoundError"
  else
    try if Sys.readdir p <> [||] then Error "DirectoryNotEmptyError" else Ok (Sys.rmdir p)
    with Sys_error m -> Error (if fs_has (String.lowercase_ascii m) "not empty" then "DirectoryNotEmptyError" else fs_directory_error p m)

(* ---------- Tasks, for vexc --run and the playground ----------

   Like a compiled program, a program run by vexc --run is made of tasks on one thread, its
   top level the first one. A task that must wait performs Wait, with what it waits for,
   unless it is already there (wait_ready): the scheduler keeps the rest of the task, an
   OCaml 5 continuation, and runs the other tasks meanwhile. Once none can go on,
   run_tasks gives what they wait for: vexc --run then waits for the first of them with
   select(2), and the playground gives the page back until one is there. spawn starts a
   task with start_task, after computing the call's operands in the task spawning it; an
   await of a task that has not ended waits for Joined, which run_tasks alone looks at. *)
type wait =
  | Input_line  (* a line of the console's input, or its end *)
  | Output  (* the console's output can be written *)
  | Time of float  (* a time, in seconds on Unix.gettimeofday *)
  | Turn  (* the playground's page gets a turn, every few milliseconds *)
  | Joined of task_cell  (* a spawned task to end: run_tasks sees it, never vexc --run or the page *)
  | Joined_until of task_cell * float  (* the same, or a time, whichever first *)
  | Parked of parked  (* on a channel, which resumes it: run_tasks never sees it *)
  (* a socket ready to read, or to write, or a time, or a Stop that fired, whichever first *)
  | Socket of Unix.file_descr * bool * float * stop option
  | Wired of web_socket * bool * bool * float  (* a WebSocket's descriptor to read, to write, or neither, a time, or a poke *)
  | Drained_until of int ref * float  (* a server's connections all ended, or a time, whichever first: run_tasks sees it, never vexc --run *)

type _ Effect.t += Wait : wait -> unit Effect.t

let ready_tasks : (unit -> unit) Queue.t = Queue.create ()

(* A task, to cancel it while the program goes on, like a server cancels the requests
   still answered once its stop_timeout is over: gone, it is never resumed, it leaves the
   channel it is parked on, and the tasks it spawned are cancelled with it. cleanup then
   ends what it holds outside the program, like a client's WebSocket, and unwind its stack:
   while a task waits, it raises Task_cancelled where it does. *)
type task_ctl = {
  mutable gone : bool;
  mutable parked_at : parked option;
  mutable children : task_ctl list;
  parent : task_ctl option;
  mutable cleanup : unit -> unit;
  mutable unwind : unit -> unit;
}

(* Ends a task where it is. OCaml never frees the stack of a continuation that is dropped,
   so a cancelled task must be left this way. Only start_task catches it; what a finally
   does on the way must not wait, nor close again what cleanup closed. *)
exception Task_cancelled

let root_ctl = { gone = false; parked_at = None; children = []; parent = None; cleanup = ignore; unwind = ignore }

(* The task running. *)
let current_ctl = ref root_ctl

(* What cancels a task spawned by the running one. *)
let new_ctl () = { gone = false; parked_at = None; children = []; parent = Some !current_ctl; cleanup = ignore; unwind = ignore }

(* In the order they started waiting, with their task. *)
let waiting_tasks : (wait * task_ctl * (unit -> unit)) list ref = ref []

(* Whether what a task would wait for is already there, without waiting. *)
let wait_ready : (wait -> bool) ref = ref (fun _ -> true)

let wait_for w = if not (!wait_ready w) then Effect.perform (Wait w)

(* The signal stopping vexc --run (2 for SIGINT, 15 for SIGTERM, 1 for SIGHUP), 0 until one
   came. Like a compiled program, each task then stops at its next await, or its next round
   of return again in an async function (stop_point). The tasks waiting are dropped by
   run_tasks, their stacks never freed, since vexc --run ends right after. *)
let stop_signal = ref 0

(* While servers stopped by a signal serve, draining counts them, and a signal goes to
   signal_pending instead: take_signal fires their Stop, and stop_signal is set once the
   last one ended (drained). *)
let signal_pending = ref 0
let signal_taken = ref false
let draining = ref 0
let signal_stops : stop list ref = ref []

let take_signal () =
  if !signal_pending <> 0 && not !signal_taken then begin
    signal_taken := true;
    List.iter (fun (s : stop) -> s.fired <- true) !signal_stops;
    if !draining <= 0 then stop_signal := !signal_pending
  end

let drained () =
  decr draining;
  if !draining <= 0 && !signal_taken then stop_signal := !signal_pending

let stop_point () =
  take_signal ();
  if !stop_signal <> 0 then raise Task_cancelled

(* A new task, run once the tasks before it waited or ended. An exception leaving it
   leaves run_tasks too, except Task_cancelled. *)
let start_task ?ctl (f : unit -> unit) =
  let parent = !current_ctl in
  let ctl = match ctl with Some c -> c | None -> new_ctl () in
  parent.children <- ctl :: parent.children;
  let ended () = parent.children <- List.filter (fun c -> c != ctl) parent.children in
  let resume go () =
    if not ctl.gone then begin
      current_ctl := ctl;
      go ()
    end
  in
  (* The rest of the task, k, runs once: as it goes on, or as it is cancelled. *)
  let suspended (k : (unit, unit) Effect.Deep.continuation) =
    ctl.unwind <- (fun () -> Effect.Deep.discontinue k Task_cancelled);
    resume (fun () ->
        ctl.parked_at <- None;
        ctl.unwind <- ignore;
        Effect.Deep.continue k ())
  in
  Queue.push
    (resume (fun () ->
         Effect.Deep.match_with f ()
           {
             retc = (fun () -> ended ());
             exnc = (fun e -> ended (); match e with Task_cancelled -> () | e -> raise e);
             effc =
               (fun (type a) (e : a Effect.t) ->
                 match e with
                 | Wait (Parked p) ->
                     Some
                       (fun (k : (a, unit) Effect.Deep.continuation) ->
                         ctl.parked_at <- Some p;
                         p.resume <- suspended k)
                 | Wait w ->
                     Some (fun (k : (a, unit) Effect.Deep.continuation) -> waiting_tasks := !waiting_tasks @ [ (w, ctl, suspended k) ])
                 | _ -> None);
           }))
    ready_tasks


(* Every task parked on a channel, in the order they started waiting: run_tasks wakes each
   one once its limit is over, with timed_out set. *)
let timed : parked list ref = ref []

(* A task leaves the channel it is parked on. *)
let unpark (p : parked) =
  p.on.receivers <- List.filter (fun q -> q != p) p.on.receivers;
  p.on.senders <- List.filter (fun q -> q != p) p.on.senders;
  timed := List.filter (fun q -> q != p) !timed

(* A parked task goes on: what it waits for came, or its limit is over. *)
let wake (p : parked) =
  unpark p;
  Queue.push p.resume ready_tasks

(* Cancels a task and those it spawned: none is resumed again, and each leaves the channel
   it is parked on. Its stack, when it started, is unwound last: the finally of http_serve
   puts back the cleanup there was before it. *)
let rec cancel_task ctl =
  ctl.gone <- true;
  (match ctl.parked_at with
  | Some p ->
      let ch = p.on in
      let waits = List.memq p ch.receivers || List.memq p ch.senders in
      unpark p;
      ctl.parked_at <- None;
      (* Woken for what came on the channel, but cancelled before it could run: the next
         one waiting goes on in its place, or it would wait although a value, or room, is
         there. *)
      if not waits then (
        match (p.receives, ch.receivers, ch.senders) with
        | Some true, next :: _, _ when not (Queue.is_empty ch.items) -> wake next
        | Some false, _, next :: _ when Int64.of_int (Queue.length ch.items) < ch.capacity -> wake next
        | _ -> ())
  | None -> ());
  (match ctl.parent with Some parent -> parent.children <- List.filter (fun c -> c != ctl) parent.children | None -> ());
  List.iter cancel_task ctl.children;
  ctl.cleanup ();
  ctl.unwind ()

(* Drops every task without unwinding it: vexc --run then starts or ends, and in the
   playground JavaScript frees them. *)
let clear_tasks () =
  Queue.clear ready_tasks;
  waiting_tasks := [];
  timed := []

(* The running task waits on ch, until a time, and is woken by a task that sends or makes
   room, or by its limit: whether its limit is over. *)
let park (ch : chan) ~receiving until =
  let p = { resume = ignore; timed_out = false; on = ch; until; gone = (fun () -> false); receives = Some receiving } in
  if receiving then ch.receivers <- ch.receivers @ [ p ] else ch.senders <- ch.senders @ [ p ];
  timed := !timed @ [ p ];
  Effect.perform (Wait (Parked p));
  p.timed_out

(* A TimeoutError, saying what did not happen within the limit, like a compiled program. *)
let timeout_error ~receiving (ms : int64) =
  let s = if ms = 1L then "" else "s" in
  V_error
    (V_message_error
       ( "TimeoutError",
         if receiving then sprintf "Nothing was received within %Ld millisecond%s." ms s
         else sprintf "The channel stayed full for %Ld millisecond%s, so the value was not sent." ms s ))

let limit_end (ms : int64) = Unix.gettimeofday () +. (Int64.to_float ms /. 1000.)

(* sender.send(value =, within =): waits while the channel is full, up to the limit, then
   puts the value in it, and wakes the first task waiting to receive. Once the limit is
   over, the value is not sent. *)
let chan_send (ch : chan) (v : value) (ms : int64) =
  let until = limit_end ms in
  let rec go late =
    if Int64.of_int (Queue.length ch.items) >= ch.capacity then
      if late then timeout_error ~receiving:false ms else go (park ch ~receiving:false until)
    else begin
      Queue.push v ch.items;
      (match ch.receivers with p :: _ -> wake p | [] -> ());
      V_ok V_nothing
    end
  in
  go false

(* channel.receive(within =): the next value, waiting for one up to the limit, and wakes
   the first task waiting to send. A value there when the limit is over still wins. *)
let chan_receive (ch : chan) (ms : int64) =
  let until = limit_end ms in
  let rec go late =
    match Queue.take_opt ch.items with
    | Some v ->
        (match ch.senders with p :: _ -> wake p | [] -> ());
        V_ok v
    | None -> if late then timeout_error ~receiving:true ms else go (park ch ~receiving:true until)
  in
  go false

(* Runs the tasks until each one ended or waits: gives what they wait for, nothing once
   they all ended. A task waiting for Turn goes on at the next call, after the page's turn. *)
let run_tasks () =
  let turns, others = List.partition (fun (w, _, _) -> w = Turn) !waiting_tasks in
  waiting_tasks := others;
  List.iter (fun (_, _, k) -> Queue.push k ready_tasks) turns;
  let ready = function
    | Joined c -> c.task_result <> None
    | Joined_until (c, t) -> c.task_result <> None || Unix.gettimeofday () >= t
    | Drained_until (n, t) -> !n = 0 || Unix.gettimeofday () >= t
    | Turn -> false
    | w -> !wait_ready w
  in
  let rec go () =
    take_signal ();
    if !stop_signal <> 0 then (clear_tasks (); []) else
    let over, still = List.partition (fun (w, _, _) -> ready w) (List.filter (fun (_, ctl, _) -> not ctl.gone) !waiting_tasks) in
    waiting_tasks := still;
    List.iter (fun (_, _, k) -> Queue.push k ready_tasks) over;
    if Queue.is_empty ready_tasks then begin
      (* The tasks parked on a channel whose limit is over, in the order they started waiting. *)
      let now = Unix.gettimeofday () in
      match List.filter (fun p -> p.until <= now) !timed with
      | [] ->
          List.filter_map
            (function Joined _ -> None | Drained_until (_, t) | Joined_until (_, t) -> Some (Time t) | w -> Some w)
            (List.map (fun (w, _, _) -> w) !waiting_tasks)
          @ List.filter_map (fun p -> if p.until < infinity then Some (Time p.until) else None) !timed
      | over ->
          List.iter (fun p -> wake p; p.timed_out <- true) over;
          go ()
    end
    else begin
      (Queue.pop ready_tasks) ();
      go ()
    end
  in
  go ()

(* vexc --run's console input, read with Unix.read into a buffer of its own rather than an
   in_channel's, so select(2) tells whether the next line can be read. *)
let stdin_data = Buffer.create 4096
let stdin_ended = ref false
let stdin_failed = ref false

let stdin_fill () =
  let chunk = Bytes.create 65536 in
  match Unix.read Unix.stdin chunk 0 65536 with
  | 0 -> stdin_ended := true
  | n -> Buffer.add_subbytes stdin_data chunk 0 n
  | exception Unix.Unix_error (Unix.EINTR, _, _) -> ()
  | exception Unix.Unix_error _ -> stdin_failed := true

let stdin_has_line () = !stdin_ended || !stdin_failed || String.contains (Buffer.contents stdin_data) '\n'

(* Whether fd can be read (or written) without waiting; a failure counts, so the call sees it. *)
let fd_ready ?(write = false) fd =
  match Unix.select (if write then [] else [ fd ]) (if write then [ fd ] else []) [] 0.0 with
  | r, w, _ -> r <> [] || w <> []
  | exception Unix.Unix_error _ -> true

let native_ready = function
  | Input_line ->
      let rec go () = stdin_has_line () || (fd_ready Unix.stdin && (stdin_fill (); go ())) in
      go ()
  | Output -> fd_ready ~write:true Unix.stdout
  | Time t -> Unix.gettimeofday () >= t
  | Turn -> true
  | Joined c -> c.task_result <> None
  | Joined_until (c, t) -> c.task_result <> None || Unix.gettimeofday () >= t
  | Drained_until (n, t) -> !n = 0 || Unix.gettimeofday () >= t
  | Socket (fd, write, until, stop) ->
      (match stop with Some s -> s.fired | None -> false) || Unix.gettimeofday () >= until || fd_ready ~write fd
  | Wired (ws, reading, writing, until) -> (
      ws.w_poked
      || (match ws.w_stop with Some s -> s.fired && ws.w_why = None | None -> false)
      || (match ws.w_taker with Some (_, gone) -> gone () | None -> false)
      || (match ws.w_turn with Some (_, gone) -> gone () | None -> false)
      || Unix.gettimeofday () >= until
      || match ws.w_fd with Some fd -> (reading && fd_ready fd) || (writing && fd_ready ~write:true fd) | None -> false)
  | Parked _ -> false

(* Waits until one of the waits is over. *)
let native_block waits =
  let sockets write =
    List.filter_map
      (function
        | Socket (fd, w, _, _) when w = write -> Some fd
        | Wired (ws, reading, writing, _) when if write then writing else reading -> ws.w_fd
        | _ -> None)
      waits
  in
  let reads = (if List.mem Input_line waits then [ Unix.stdin ] else []) @ sockets false in
  let writes = (if List.mem Output waits then [ Unix.stdout ] else []) @ sockets true in
  let times = List.filter_map (function Time t -> Some t | (Socket (_, _, t, _) | Wired (_, _, _, t)) when t < infinity -> Some t | _ -> None) waits in
  let timeout = match times with [] -> -1.0 | t :: rest -> max 0.0 (List.fold_left min t rest -. Unix.gettimeofday ()) in
  try ignore (Unix.select reads writes [] timeout) with Unix.Unix_error (Unix.EINTR, _, _) -> ()

let () = wait_ready := native_ready

(* vexc --run's console output. A line is written at once with write(2), like by the C
   runtime's vex_output_log, not through stdout's buffer: a failure is then the result of
   the Output.log it happened in. An interrupted write is retried, and a full non-blocking
   output is waited for; any other failure raises its Unix_error. *)
let write_output line =
  let text = line ^ "\n" in
  let length = String.length text in
  let rec go at =
    if at < length then
      match Unix.single_write_substring Unix.stdout text at (length - at) with
      | n -> go (at + n)
      | exception Unix.Unix_error (Unix.EINTR, _, _) -> go at
      | exception Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) ->
          native_block [ Output ];
          go at
  in
  go 0

(* The standard descriptors closed when vexc started are taken by /dev/null, like by the C
   runtime's vex_standard_files_start, so nothing the program opens takes their place. *)
let hold_standard_files () =
  List.iter
    (fun (fd, wrong_way) ->
      match Unix.fstat fd with
      | exception Unix.Unix_error (Unix.EBADF, _, _) -> (
          try ignore (Unix.openfile "/dev/null" [ wrong_way ] 0) with Unix.Unix_error _ -> ())
      | _ | (exception Unix.Unix_error _) -> ())
    [ (Unix.stdin, Unix.O_WRONLY); (Unix.stdout, Unix.O_RDONLY); (Unix.stderr, Unix.O_RDONLY) ]

(* The error of a failed write, the same as in output_errors. OCaml has no name for EDQUOT,
   only its message. *)
let output_error = function
  | Unix.EPIPE -> "BrokenPipeError"
  | Unix.ECONNRESET -> "ConnectionResetError"
  | Unix.EDESTADDRREQ -> "DestinationUnavailableError"
  | Unix.EIO -> "DeviceError"
  | Unix.ENXIO -> "DeviceNotFoundError"
  | Unix.ENOSPC -> "DiskFullError"
  | Unix.EBADF -> "FileDescriptorUnavailableError"
  | Unix.EDEADLK -> "FileNotDownloadedError"
  | Unix.EFBIG -> "FileTooLargeError"
  | Unix.EINVAL -> "InvalidOutputError"
  | Unix.ENETDOWN -> "NetworkDownError"
  | Unix.ENETUNREACH -> "NetworkUnreachableError"
  | Unix.EPERM | Unix.EACCES -> "PermissionDeniedError"
  | Unix.ENOBUFS -> "SystemBuffersFullError"
  | e when fs_has (String.lowercase_ascii (Unix.error_message e)) "quota" -> "QuotaExceededError"
  | _ -> "UnknownOutputError"

(* ---------- HTTP, for vexc --run ----------

   The same server and client as the C runtime's (see HTTP there), on OCaml's sockets: a
   task per connection, waiting with Socket, so select(2) watches it; select only watches
   descriptors below 1024, so a server here takes about a thousand connections at once, and
   closes the ones past that at once. The playground has no network: there, serving or
   sending stops the program with No_network. *)
let http_network = ref true

exception No_network

let no_network_message =
  "The playground has no network, so a server cannot listen and a request cannot be sent here. Run this program with vexc on your computer."

let http_utf8 s = if String.is_valid_utf_8 s && not (String.contains s '\000') then Some s else None

let http_hex c =
  match c with '0' .. '9' -> Char.code c - 48 | 'a' .. 'f' -> Char.code c - 87 | 'A' .. 'F' -> Char.code c - 55 | _ -> -1

(* A part of a URL decoded: %XX, and + as a space in a query; None when it is not valid, or not UTF-8. *)
let http_decode s plus =
  let n = String.length s and b = Buffer.create (String.length s) in
  let rec go i =
    if i >= n then true
    else
      match s.[i] with
      | '%' ->
          if i + 2 >= n then false
          else
            let h = http_hex s.[i + 1] and l = http_hex s.[i + 2] in
            if h < 0 || l < 0 then false
            else (
              Buffer.add_char b (Char.chr ((h * 16) + l));
              go (i + 3))
      | '+' when plus -> Buffer.add_char b ' '; go (i + 1)
      | c -> Buffer.add_char b c; go (i + 1)
  in
  if go 0 then http_utf8 (Buffer.contents b) else None

let http_index_from s i p =
  let n = String.length s in
  let rec go i = if i >= n then n else if p s.[i] then i else go (i + 1) in
  go i

(* The path and the query of a request's target: None when one does not decode, or a key
   of the query comes twice. *)
let http_target t =
  let n = String.length t in
  let q = http_index_from t 0 (fun c -> c = '?' || c = '#') in
  match http_decode (String.sub t 0 q) false with
  | None -> None
  | Some path ->
      let e = http_index_from t q (fun c -> c = '#') in
      let i = if q < n && t.[q] = '?' then q + 1 else e in
      let parts = if i >= e then [] else String.split_on_char '&' (String.sub t i (e - i)) in
      let rec go acc = function
        | [] -> Some (path, List.rev acc)
        | "" :: rest -> go acc rest
        | part :: rest -> (
            let k, v =
              match String.index_opt part '=' with
              | Some j -> (String.sub part 0 j, String.sub part (j + 1) (String.length part - j - 1))
              | None -> (part, "")
            in
            match (http_decode k true, http_decode v true) with
            | Some k, Some v when not (List.mem_assoc k acc) -> go ((k, v) :: acc) rest
            | _ -> None)
      in
      go [] parts

(* A plain HTTP URL: its host, its authority (host and port as written), its port and its
   target. *)
let http_url url =
  let n = String.length url in
  if n < 7 || String.lowercase_ascii (String.sub url 0 7) <> "http://" || String.exists (fun c -> Char.code c <= 32 || Char.code c >= 127) url then None
  else
    let e = http_index_from url 7 (fun c -> c = '/' || c = '?' || c = '#') in
    let a = String.sub url 7 (e - 7) in
    if a = "" || String.contains a '@' then None
    else
      let host_port =
        if a.[0] = '[' then
          match String.index_opt a ']' with
          | None -> None
          | Some j ->
              let rest = String.sub a (j + 1) (String.length a - j - 1) in
              if rest = "" then Some (String.sub a 1 (j - 1), None)
              else if rest.[0] = ':' then Some (String.sub a 1 (j - 1), Some (String.sub rest 1 (String.length rest - 1)))
              else None
        else
          match String.index_opt a ':' with
          | Some j -> Some (String.sub a 0 j, Some (String.sub a (j + 1) (String.length a - j - 1)))
          | None -> Some (a, None)
      in
      let port_of = function
        | None -> Some 80
        | Some "" -> None
        | Some p when String.for_all (fun c -> c >= '0' && c <= '9') p && String.length p <= 5 ->
            let v = int_of_string p in
            if v >= 1 && v <= 65535 then Some v else None
        | Some _ -> None
      in
      match host_port with
      | Some (host, p) when host <> "" -> (
          match port_of p with
          | None -> None
          | Some port ->
              let h = http_index_from url e (fun c -> c = '#') in
              let t = String.sub url e (h - e) in
              let target = if t = "" then "/" else if t.[0] = '?' then "/" ^ t else t in
              Some (host, a, port, target))
      | _ -> None

let http_request_new meth url body =
  let path, query =
    match http_url url with
    | Some (_, _, _, target) -> ( match http_target target with Some (p, q) -> (p, q) | None -> ("", []))
    | None -> ("", [])
  in
  { r_method = meth; r_url = Some url; r_path = path; r_query = query; r_headers = []; r_body = body }

(* with_header: the header's name, or None when the value cannot be sent. *)
let http_header_name variant value = if http_header_value_valid value then List.assoc_opt variant http_headers else None

(* The same headers with name holding value, in its place when it was there. *)
let http_set_header headers name value =
  if List.mem_assoc name headers then List.map (fun (k, v) -> if k = name then (k, value) else (k, v)) headers else headers @ [ (name, value) ]

(* A header given again: its values joined with ", ". *)
let http_add_header headers name value =
  if List.mem_assoc name headers then List.map (fun (k, v) -> if k = name then (k, v ^ ", " ^ value) else (k, v)) headers else headers @ [ (name, value) ]

let http_status_variant code = List.find_map (fun (v, c, _) -> if c = code then Some v else None) http_statuses
let http_status_code v = List.find_map (fun (v', c, _) -> if v = v' then Some c else None) http_statuses |> Option.get
let http_status_reason v = List.find_map (fun (v', _, r) -> if v = v' then Some r else None) http_statuses |> Option.get

let http_token_char c = http_header_name_valid (String.make 1 c)

(* Header lines, each ending with CRLF, into names and values: None for a line that is not one. *)
let http_header_lines block =
  let rec go acc i =
    if i >= String.length block then Some acc
    else
      match
        let rec eol j = if j + 1 >= String.length block then None else if block.[j] = '\r' && block.[j + 1] = '\n' then Some j else eol (j + 1) in
        eol i
      with
      | None -> None
      | Some j -> (
          let line = String.sub block i (j - i) in
          match String.index_opt line ':' with
          | None | Some 0 -> None
          | Some c ->
              let name = String.sub line 0 c in
              let trim s =
                let n = String.length s in
                let a = ref 0 and b = ref n in
                while !a < n && (s.[!a] = ' ' || s.[!a] = '\t') do incr a done;
                while !b > !a && (s.[!b - 1] = ' ' || s.[!b - 1] = '\t') do decr b done;
                String.sub s !a (!b - !a)
              in
              let value = trim (String.sub line (c + 1) (String.length line - c - 1)) in
              if (not (String.for_all http_token_char name)) || not (http_header_value_valid value) then None
              else (
                match http_utf8 value with
                | None -> None
                | Some value -> go (http_add_header acc (String.lowercase_ascii name) value) (j + 2)))
  in
  go [] 0

let http_has_token list token =
  List.exists (fun t -> String.lowercase_ascii (String.trim t) = token) (String.split_on_char ',' list)

let http_find s sub from =
  let n = String.length s and k = String.length sub in
  let rec go i = if i + k > n then None else if String.sub s i k = sub then Some i else go (i + 1) in
  go from

let http_date () =
  let t = Unix.gmtime (Unix.time ()) in
  let days = [| "Sun"; "Mon"; "Tue"; "Wed"; "Thu"; "Fri"; "Sat" |]
  and months = [| "Jan"; "Feb"; "Mar"; "Apr"; "May"; "Jun"; "Jul"; "Aug"; "Sep"; "Oct"; "Nov"; "Dec" |] in
  sprintf "%s, %02d %s %d %02d:%02d:%02d GMT" days.(t.tm_wday) t.tm_mday months.(t.tm_mon) (1900 + t.tm_year) t.tm_hour t.tm_min t.tm_sec

(* A response as the server writes it. *)
let http_response_text status headers body ~closing ~is_head =
  let code = http_status_code status in
  let empty = code = 204 || code = 304 in
  let b = Buffer.create (String.length body + 256) in
  bprintf b "HTTP/1.1 %d %s\r\n" code (http_status_reason status);
  List.iter (fun (k, v) -> bprintf b "%s: %s\r\n" k v) headers;
  if not empty then bprintf b "content-length: %d\r\n" (String.length body);
  bprintf b "date: %s\r\n" (http_date ());
  if closing then Buffer.add_string b "connection: close\r\n";
  Buffer.add_string b "\r\n";
  if (not empty) && not is_head then Buffer.add_string b body;
  Buffer.contents b

type http_head = { h_method : string; h_is_head : bool; h_path : string; h_query : (string * string) list; h_headers : (string * string) list; h_chunked : bool; h_length : int; h_keep : bool; h_minor : int }

(* The request's head, without its empty line: the head, or the status to answer. *)
let http_parse_head head max_body =
  let eol = Option.get (http_find head "\r\n" 0) in
  let line = String.sub head 0 eol in
  match String.split_on_char ' ' line with
  | [ meth; target; version ] when meth <> "" && target <> "" -> (
      let v = version in
      if String.length v <> 8 || String.sub v 0 5 <> "HTTP/" || v.[5] < '0' || v.[5] > '9' || v.[6] <> '.' || v.[7] < '0' || v.[7] > '9' then Error 400
      else if not (String.for_all http_token_char meth) then Error 400
      else if v.[5] <> '1' then Error 505
      else
        let minor = Char.code v.[7] - 48 in
        match List.find_map (fun (variant, m) -> if m = meth then Some variant else None) http_methods with
        | None -> Error 501
        | Some variant -> (
            if target.[0] <> '/' || String.exists (fun c -> Char.code c < 33 || Char.code c > 126) target then Error 400
            else
              match http_target target with
              | None -> Error 400
              | Some (path, query) -> (
                  match http_header_lines (String.sub head (eol + 2) (String.length head - eol - 2)) with
                  | None -> Error 400
                  | Some headers -> (
                      let get n = List.assoc_opt n headers in
                      let host_bad = match get "host" with None -> true | Some h -> String.contains h ',' in
                      if minor >= 1 && host_bad then Error 400
                      else
                        let body =
                          match (get "transfer-encoding", get "content-length") with
                          | Some _, Some _ -> Error 400
                          | Some _, None when minor = 0 -> Error 400
                          | Some te, None -> if String.lowercase_ascii te = "chunked" then Ok (true, 0) else Error 501
                          | None, Some cl ->
                              if cl = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') cl) then Error 400
                              else if String.length cl > 18 then Error 413
                              else
                                let n = int_of_string cl in
                                if Int64.of_int n > max_body then Error 413 else Ok (false, n)
                          | None, None -> Ok (false, 0)
                        in
                        match body with
                        | Error e -> Error e
                        | Ok (chunked, length) ->
                            let keep = minor >= 1 && not (match get "connection" with Some c -> http_has_token c "close" | None -> false) in
                            let expect = match get "expect" with Some e -> String.lowercase_ascii e = "100-continue" | None -> false in
                            Ok
                              ( { h_method = variant; h_is_head = meth = "HEAD"; h_path = path; h_query = query; h_headers = headers; h_chunked = chunked; h_length = length; h_keep = keep; h_minor = minor },
                                expect && minor >= 1 && (chunked || length > 0) ) ))))
  | _ -> Error 400

let ms_later ms = Unix.gettimeofday () +. (Int64.to_float ms /. 1000.)

let http_would_block = function Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR -> true | _ -> false

(* Where random values come from: the system's secure source, like compiled programs.
   The playground replaces it with the browser's, crypto.getRandomValues. *)
let random_source : (int -> string) ref =
  ref (fun n ->
      let ic = open_in_bin "/dev/urandom" in
      Fun.protect ~finally:(fun () -> close_in ic) (fun () -> really_input_string ic n))

(* ---------- WebSockets, for vexc --run ----------

   The same as the C runtime's (see WebSockets there): the connection's task is the socket's
   pump, which alone reads and closes the descriptor; the handler runs in a task of its own,
   its child, so cancelling the connection cancels it. Tasks waiting to receive or to send are
   parked on w_gate, one whose message is being written on w_flush. *)
let ws_sha1 text =
  let rol x k = ((x lsl k) lor (x lsr (32 - k))) land 0xFFFFFFFF in
  let n = String.length text in
  let total = (((n + 8) / 64) + 1) * 64 in
  let byte p = if p < n then Char.code text.[p] else if p = n then 0x80 else if p >= total - 8 then ((n * 8) lsr (8 * (total - 1 - p))) land 255 else 0 in
  let h = [| 0x67452301; 0xEFCDAB89; 0x98BADCFE; 0x10325476; 0xC3D2E1F0 |] in
  for block = 0 to (total / 64) - 1 do
    let w = Array.make 80 0 in
    for i = 0 to 15 do
      let p = (block * 64) + (i * 4) in
      w.(i) <- (byte p lsl 24) lor (byte (p + 1) lsl 16) lor (byte (p + 2) lsl 8) lor byte (p + 3)
    done;
    for i = 16 to 79 do w.(i) <- rol (w.(i - 3) lxor w.(i - 8) lxor w.(i - 14) lxor w.(i - 16)) 1 done;
    let a = ref h.(0) and b = ref h.(1) and c = ref h.(2) and d = ref h.(3) and e = ref h.(4) in
    for i = 0 to 79 do
      let f, k =
        if i < 20 then ((!b land !c) lor (lnot !b land !d), 0x5A827999)
        else if i < 40 then (!b lxor !c lxor !d, 0x6ED9EBA1)
        else if i < 60 then ((!b land !c) lor (!b land !d) lor (!c land !d), 0x8F1BBCDC)
        else (!b lxor !c lxor !d, 0xCA62C1D6)
      in
      let t = (rol !a 5 + (f land 0xFFFFFFFF) + !e + k + w.(i)) land 0xFFFFFFFF in
      e := !d; d := !c; c := rol !b 30; b := !a; a := t
    done;
    List.iteri (fun i v -> h.(i) <- (h.(i) + v) land 0xFFFFFFFF) [ !a; !b; !c; !d; !e ]
  done;
  String.init 20 (fun i -> Char.chr ((h.(i / 4) lsr (24 - (8 * (i mod 4)))) land 255))

let ws_digits = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

let ws_base64 s =
  let n = String.length s in
  let at i = if i < n then Char.code s.[i] else 0 in
  String.concat ""
    (List.init ((n + 2) / 3) (fun j ->
         let i = j * 3 in
         let v = (at i lsl 16) lor (at (i + 1) lsl 8) lor at (i + 2) in
         let d k = String.make 1 ws_digits.[(v lsr k) land 63] in
         d 18 ^ d 12 ^ (if i + 1 < n then d 6 else "=") ^ if i + 2 < n then d 0 else "="))

let ws_accept key = ws_base64 (ws_sha1 (key ^ "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"))

let ws_key_ok key =
  String.length key = 24
  && String.sub key 22 2 = "=="
  && String.for_all (String.contains ws_digits) (String.sub key 0 22)
  && String.index ws_digits key.[21] land 15 = 0

let ws_new ~client ~max ~ping stop =
  let place () = { items = Queue.create (); capacity = 1L; receivers = []; senders = [] } in
  { w_fd = None; w_client = client; w_max = Int64.to_int (Stdlib.max 1L max); w_ping = Stdlib.max 1L ping; w_stop = stop; w_gate = place (); w_flush = place ();
    w_poked = false; w_turn = None; w_taker = None; w_handled = false; w_head = Buffer.create 14; w_in_payload = false; w_left = 0; w_mask_at = 0;
    w_message = 0; w_data = Buffer.create 16; w_control = Buffer.create 16; w_rest = ""; w_ready = None; w_out = ""; w_at = 0; w_queued = 0; w_written = 0;
    w_pong = None; w_pinged = false; w_heard = 0.0; w_close_sent = false; w_close_got = false; w_failing = false; w_broken = false; w_close_by = infinity; w_why = None;
    w_marks = Queue.create (); w_told = 0 }

let ws_later time ms = time +. (Int64.to_float ms /. 1000.)

(* The task woken to take its turn; one cancelled meanwhile gives it up. *)
let ws_held = function Some (_, gone) -> not (gone ()) | None -> false
let ws_mine holder p = match (holder, p) with Some (q, _), Some p -> q == p | _ -> false

let ws_next_sender ws =
  if (not (ws_held ws.w_turn)) && ws.w_out = "" then
    match ws.w_gate.senders with
    | p :: _ -> ws.w_turn <- Some (p, p.gone); wake p
    | [] -> ws.w_turn <- None

let ws_next_receiver ws =
  if (not (ws_held ws.w_taker)) && ws.w_ready <> None then
    match ws.w_gate.receivers with
    | p :: _ -> ws.w_taker <- Some (p, p.gone); wake p
    | [] -> ws.w_taker <- None

let ws_finish ws kind text =
  if ws.w_why = None then begin
    ws.w_why <- Some (kind, text);
    List.iter wake ws.w_gate.receivers;
    List.iter wake ws.w_gate.senders
  end

let ws_lost ws how =
  ws_finish ws "ConnectionLostError" (sprintf "The connection was lost: %s." how);
  ws.w_broken <- true

let ws_hung_up = "the other side hung up without closing the WebSocket"

let ws_frame ws opcode data =
  let n = String.length data and b = Buffer.create 16 in
  let masked = if ws.w_client then 0x80 else 0 in
  Buffer.add_uint8 b (0x80 lor opcode);
  if n < 126 then Buffer.add_uint8 b (masked lor n)
  else if n < 65536 then (Buffer.add_uint8 b (masked lor 126); Buffer.add_uint16_be b n)
  else (Buffer.add_uint8 b (masked lor 127); Buffer.add_int64_be b (Int64.of_int n));
  if ws.w_client then begin
    let mask = !random_source 4 in
    Buffer.add_string b mask;
    String.iteri (fun i c -> Buffer.add_char b (Char.chr (Char.code c lxor Char.code mask.[i land 3]))) data
  end
  else Buffer.add_string b data;
  let frame = Buffer.contents b in
  ws.w_out <- (if ws.w_out = "" then frame else ws.w_out ^ frame);
  ws.w_queued <- ws.w_queued + String.length frame

(* Whether out is empty, the kernel full, or the connection over. *)
let rec ws_flush ws =
  match ws.w_fd with
  | None -> `Over
  | Some _ when ws.w_broken -> `Over
  | Some fd -> (
      if ws.w_at < String.length ws.w_out then
        match Unix.single_write_substring fd ws.w_out ws.w_at (String.length ws.w_out - ws.w_at) with
        | k ->
            ws.w_at <- ws.w_at + k;
            ws.w_written <- ws.w_written + k;
            while (match Queue.peek_opt ws.w_marks with Some mark -> mark <= ws.w_written | None -> false) do ignore (Queue.pop ws.w_marks) done;
            ws_flush ws
        | exception Unix.Unix_error (Unix.EINTR, _, _) -> ws_flush ws
        | exception Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) ->
            (* With a room's messages after it, a send looks at whether its own was written:
               out may not be empty for long. *)
            if not (Queue.is_empty ws.w_marks) then List.iter wake ws.w_flush.senders;
            `Full
        | exception Unix.Unix_error _ ->
            ws_lost ws ws_hung_up;
            `Over
      else begin
        ws.w_out <- "";
        ws.w_at <- 0;
        List.iter wake ws.w_flush.senders;
        match ws.w_pong with
        | Some data when not ws.w_close_sent ->
            ws.w_pong <- None;
            ws_frame ws 10 data;
            ws_flush ws
        | _ ->
            ws_next_sender ws;
            `Empty
      end)

let ws_cut_reason reason =
  if String.length reason <= close_reason_max then reason
  else
    let rec back n = if n > 0 && Char.code reason.[n] land 0xC0 = 0x80 then back (n - 1) else n in
    String.sub reason 0 (back close_reason_max)

let ws_send_close ws code reason =
  if not ws.w_close_sent then begin
    ws.w_close_sent <- true;
    ws.w_close_by <- Unix.gettimeofday () +. 5.;
    ws_frame ws 8 (if code = 0 then "" else sprintf "%c%c%s" (Char.chr (code lsr 8)) (Char.chr (code land 255)) (ws_cut_reason reason))
  end

let ws_close_text who code reason =
  if code = 0 then sprintf "%s closed the WebSocket without a code." who
  else if reason = "" then sprintf "%s closed the WebSocket with the code %d." who code
  else sprintf "%s closed the WebSocket with the code %d and the reason \"%s\"." who code reason

let ws_shut ws who code reason =
  if ws.w_why = None then begin
    ws_finish ws "WebSocketClosedError" (ws_close_text who code reason);
    ws.w_ready <- None;
    if ws.w_fd <> None then ws_send_close ws code reason;
    ws.w_poked <- true
  end

let ws_fail ws code what =
  ws_finish ws "WebSocketProtocolError" (sprintf "The other side %s." what);
  ws_send_close ws code "";
  ws.w_failing <- true

let ws_framed ws =
  let first = Char.code (Buffer.nth ws.w_head 0) in
  Buffer.clear ws.w_head;
  ws.w_in_payload <- false;
  match first land 15 with
  | 9 -> ws.w_pong <- Some (Buffer.contents ws.w_control)
  | 8 -> (
      let data = Buffer.contents ws.w_control in
      let n = String.length data in
      let closed code reason =
        ws.w_close_got <- true;
        ws_finish ws "WebSocketClosedError" (ws_close_text "The other side" code reason);
        ws_send_close ws code ""
      in
      if n = 0 then closed 0 ""
      else if n = 1 then ws_fail ws 1002 "sent a close whose code is cut"
      else
        let code = String.get_uint16_be data 0 in
        if not (close_code_valid (Int64.of_int code)) then ws_fail ws 1002 "sent a close with a code that is not one"
        else
          match http_utf8 (String.sub data 2 (n - 2)) with
          | None -> ws_fail ws 1007 "sent a close whose reason is not a text"
          | Some reason -> closed code reason)
  | opcode when opcode < 8 && first land 0x80 <> 0 ->
      let text = ws.w_message = 1 and data = Buffer.contents ws.w_data in
      ws.w_message <- 0;
      Buffer.reset ws.w_data;
      if ws.w_why = None then begin
        (if not text then ws.w_ready <- Some (V_record ("WebSocketBytes", [ ("bytes", V_bytes data) ]))
         else
           match http_utf8 data with
           | Some t -> ws.w_ready <- Some (V_record ("WebSocketText", [ ("text", V_string t) ]))
           | None ->
               ws_fail ws 1007 (if String.contains data '\000' then "sent a text holding the byte 0, which no String holds" else "sent a text that is not valid UTF-8"));
        ws_next_receiver ws
      end
  | _ -> ()

(* Looks at what came, until a message is ready: what is left. *)
let ws_feed ws data =
  let n = String.length data in
  let rec go i =
    if i >= n || ws.w_ready <> None || ws.w_close_got || ws.w_failing then i
    else begin
      let i =
        if not ws.w_in_payload then begin
          Buffer.add_char ws.w_head data.[i];
          let at k = Char.code (Buffer.nth ws.w_head k) in
          let have = Buffer.length ws.w_head in
          if have >= 2 then begin
            let fin = at 0 land 0x80 <> 0 and opcode = at 0 land 15 and masked = at 1 land 0x80 <> 0 and len = at 1 land 127 in
            let bad =
              if have > 2 then None
              else if at 0 land 0x70 <> 0 then Some "sent a frame using an extension, and none was agreed on"
              else if (opcode > 2 && opcode < 8) || opcode > 10 then Some "sent a frame of an unknown kind"
              else if (not masked) && not ws.w_client then Some "sent a frame that is not masked"
              else if masked && ws.w_client then Some "sent a masked frame, which only a client does"
              else if opcode >= 8 && ((not fin) || len > 125) then Some "sent a ping, a pong or a close that is cut or too long"
              else if opcode = 0 && ws.w_message = 0 then Some "sent the rest of a message that did not start"
              else if (opcode = 1 || opcode = 2) && ws.w_message <> 0 then Some "started a message before the end of another"
              else None
            in
            let extra = if len = 126 then 2 else if len = 127 then 8 else 0 in
            match bad with
            | Some what -> ws_fail ws 1002 what
            | None when have < 2 + extra + if masked then 4 else 0 -> ()
            | None ->
                let head = Buffer.contents ws.w_head in
                let length = if extra = 0 then len else if extra = 2 then String.get_uint16_be head 2 else Int64.to_int (String.get_int64_be head 2) in
                if (extra = 2 && length < 126) || (extra = 8 && (length < 65536 || String.get_int64_be head 2 < 0L)) then
                  ws_fail ws 1002 "sent a frame whose length is not written as it must be"
                else if opcode < 8 && length > ws.w_max - Buffer.length ws.w_data then
                  ws_fail ws 1009 (sprintf "sent a message larger than %d byte%s" ws.w_max (if ws.w_max = 1 then "" else "s"))
                else begin
                  if opcode >= 8 then Buffer.clear ws.w_control else if opcode > 0 then ws.w_message <- opcode;
                  ws.w_in_payload <- true;
                  ws.w_left <- length;
                  ws.w_mask_at <- 0
                end
          end;
          i + 1
        end
        else begin
          let k = min (n - i) ws.w_left in
          let head = Buffer.contents ws.w_head in
          let into = if Char.code head.[0] land 15 >= 8 then ws.w_control else ws.w_data in
          let at = ws.w_mask_at and from = String.length head - 4 in
          if Char.code head.[1] land 0x80 = 0 then Buffer.add_substring into data i k
          else Buffer.add_string into (String.init k (fun j -> Char.chr (Char.code data.[i + j] lxor Char.code head.[from + ((at + j) land 3)])));
          ws.w_mask_at <- (at + k) land 3;
          ws.w_left <- ws.w_left - k;
          i + k
        end
      in
      if ws.w_in_payload && ws.w_left = 0 then ws_framed ws;
      go i
    end
  in
  let used = go 0 in
  if ws.w_failing then "" else String.sub data used (n - used)

let ws_hang_up ws =
  (match ws.w_fd with
   | Some fd ->
       (if ws.w_broken then try Unix.setsockopt_optint fd Unix.SO_LINGER (Some 0) with Unix.Unix_error _ -> ());
       (try Unix.close fd with Unix.Unix_error _ -> ())
   | None -> ());
  ws.w_fd <- None;
  List.iter wake ws.w_flush.senders

(* The connection ends, or was cancelled: the socket's other users see it lost. *)
let ws_end ws =
  if ws.w_fd <> None then begin
    ws_lost ws "the server stopped";
    ws.w_broken <- false;
    ws_hang_up ws
  end

(* The pump: until the descriptor is closed and the handler ended. *)
let ws_pump ws fd rest (handler : unit -> int * string) =
  ws.w_fd <- Some fd;
  ws.w_rest <- rest;
  ws.w_heard <- Unix.gettimeofday ();
  start_task (fun () ->
      let code, reason = handler () in
      ws_shut ws "The program" code reason;
      ws.w_handled <- true;
      ws.w_poked <- true);
  let chunk = Bytes.create 16384 in
  let shut = ref false in
  let wait reading writing until = Effect.perform (Wait (Wired (ws, reading, writing, until))) in
  let rec go reads =
    ws.w_poked <- false;
    (match ws.w_stop with Some s when s.fired -> ws_shut ws "The server is stopping, so it" 1001 "" | _ -> ());
    (* A task given its turn, then cancelled before it went on. *)
    if not (ws_held ws.w_taker) then ws.w_taker <- None;
    if not (ws_held ws.w_turn) then ws.w_turn <- None;
    ws_next_receiver ws;
    match ws_flush ws with
    | `Over -> ws_hang_up ws
    | `Empty when ws.w_close_got -> ws_hang_up ws
    | (`Empty | `Full) as flushed ->
        if flushed = `Empty && ws.w_failing && not !shut then begin
          shut := true;
          try Unix.shutdown fd Unix.SHUTDOWN_SEND with Unix.Unix_error _ -> ()
        end;
        let now = Unix.gettimeofday () in
        let reading = ws.w_ready = None && not ws.w_close_got in
        let silent = ws_later ws.w_heard ws.w_ping in
        let until = if ws.w_close_sent then ws.w_close_by else if ws.w_ready <> None then infinity else if ws.w_pinged then ws_later silent ws.w_ping else silent in
        if ws.w_close_sent && now >= until then begin
          ws.w_broken <- true;
          ws_hang_up ws
        end
        else if reading && ws.w_rest <> "" then begin
          let rest = ws.w_rest in
          ws.w_rest <- "";
          ws.w_rest <- ws_feed ws rest;
          go reads
        end
        else begin
          let full = flushed = `Full in
          let idle () =
            if reading && (not ws.w_close_sent) && now >= until then
              if ws.w_pinged then begin
                ws_lost ws (sprintf "the other side did not answer a ping within %Ld millisecond%s" ws.w_ping (if ws.w_ping = 1L then "" else "s"));
                ws_hang_up ws
              end
              else begin
                ws.w_pinged <- true;
                ws_frame ws 9 "";
                go reads
              end
            else begin
              wait reading full until;
              go 0
            end
          in
          if not reading || reads >= 16 then idle ()
          else
            match Unix.read fd chunk 0 16384 with
            | 0 ->
                ws_lost ws ws_hung_up;
                ws.w_broken <- false;
                ws_hang_up ws
            | k ->
                ws.w_heard <- now;
                ws.w_pinged <- false;
                if not ws.w_failing then ws.w_rest <- ws_feed ws (Bytes.sub_string chunk 0 k);
                go (reads + 1)
            | exception Unix.Unix_error (e, _, _) when http_would_block e -> idle ()
            | exception Unix.Unix_error _ ->
                ws_lost ws ws_hung_up;
                ws_hang_up ws
        end
  in
  go 0;
  while not ws.w_handled do
    ws.w_poked <- false;
    wait false false infinity
  done

let ws_error ws = match ws.w_why with Some (kind, text) -> V_error (V_message_error (kind, text)) | None -> failwith "a WebSocket that is still open"

(* The running task waits in one of the socket's places: where it waited, and whether its limit is over. *)
let ws_park place ~receiving until =
  let ctl = !current_ctl in
  let p = { resume = ignore; timed_out = false; on = place; until; gone = (fun () -> ctl.gone); receives = None } in
  if receiving then place.receivers <- place.receivers @ [ p ] else place.senders <- place.senders @ [ p ];
  timed := !timed @ [ p ];
  Effect.perform (Wait (Parked p));
  (Some p, p.timed_out)

let ws_receive ?limit ws ms =
  let until = Option.value ~default:(limit_end ms) limit in
  let rec go (p, late) =
    let mine = ws_mine ws.w_taker p in
    if mine then ws.w_taker <- None;
    match ws.w_ready with
    | Some m when mine || not (ws_held ws.w_taker) ->
        ws.w_ready <- None;
        ws.w_heard <- Unix.gettimeofday ();
        ws.w_pinged <- false;
        ws.w_poked <- true;
        V_ok m
    | _ when ws.w_why <> None -> ws_error ws
    | _ when late -> timeout_error ~receiving:true ms
    | _ -> go (ws_park ws.w_gate ~receiving:true until)
  in
  go (None, false)

let ws_send ws opcode data ms =
  let until = limit_end ms in
  let mark = ref 0 in
  let rec go (p, late) =
    let mine = ws_mine ws.w_turn p in
    if mine then ws.w_turn <- None;
    if !mark = 0 && ws.w_why = None && (mine || (ws.w_out = "" && (not (ws_held ws.w_turn)) && ws.w_gate.senders = [])) then begin
      ws_frame ws opcode data;
      mark := ws.w_queued;
      if ws_flush ws <> `Empty then ws.w_poked <- true
    end;
    if !mark > 0 && ws.w_written >= !mark then V_ok V_nothing
    else if if !mark > 0 then ws.w_fd = None || ws.w_broken else ws.w_why <> None then ws_error ws
    else if late then begin
      let s = if ms = 1L then "" else "s" in
      ws_lost ws (sprintf "a message was not sent within %Ld millisecond%s" ms s);
      ws.w_poked <- true;
      V_error (V_message_error ("TimeoutError", sprintf "The message was not sent within %Ld millisecond%s, so the connection was cut." ms s))
    end
    else go (ws_park (if !mark > 0 then ws.w_flush else ws.w_gate) ~receiving:false until)
  in
  go (None, false)

(* Rooms: see the C runtime's. *)
let room_told = ref 0

let room_broadcast room text except =
  incr room_told;
  List.iter (fun ws -> ws.w_told <- !room_told) except;
  List.iter
    (fun { m_socket = ws } ->
      if ws.w_told <> !room_told && ws.w_why = None && ws.w_fd <> None then begin
        ws.w_told <- !room_told;
        if Queue.length ws.w_marks >= room.room_capacity then ignore (ws_flush ws);
        if ws.w_broken then ws.w_poked <- true
        else if Queue.length ws.w_marks >= room.room_capacity then begin
          let n = Queue.length ws.w_marks in
          ws_lost ws (sprintf "the other side reads too slowly, and %d message%s waiting for it" n (if n = 1 then " was" else "s were"));
          ws.w_poked <- true
        end
        else begin
          let writing = ws.w_out <> "" in
          ws_frame ws 1 text;
          let mark = ws.w_queued in
          if (not writing) && ws_flush ws <> `Empty then ws.w_poked <- true;
          if (not ws.w_broken) && ws.w_written < mark then Queue.push mark ws.w_marks
        end
      end)
    room.members

let room_join room ws (on_message : string -> value) =
  let member = { m_socket = ws } in
  room.members <- room.members @ [ member ];
  Fun.protect ~finally:(fun () -> room.members <- List.filter (fun m -> m != member) room.members) @@ fun () ->
  let rec go () =
    match ws_receive ~limit:infinity ws 0L with
    | V_ok (V_record ("WebSocketText", [ (_, V_string text) ])) -> (
        match on_message text with V_some close -> V_ok close | _ -> go ())
    | V_ok _ ->
        ws_fail ws 1003 "sent bytes, and a room takes only texts";
        ws.w_poked <- true;
        ws_error ws
    | failed -> failed
  in
  go ()

(* The handshake: the socket's settings go on, or the answer refusing it. *)
let ws_upgrade (o : ws_open) ~minor meth headers =
  let get n = Option.value ~default:"" (List.assoc_opt n headers) in
  let again = [ ("upgrade", "websocket"); ("connection", "upgrade"); ("sec-websocket-version", "13") ] in
  let origin = get "origin" in
  if minor < 1 || meth <> "Get" || (not (http_has_token (get "upgrade") "websocket")) || not (http_has_token (get "connection") "upgrade") then
    Error ("UpgradeRequired", again, "Only a WebSocket answers here.")
  else if get "sec-websocket-version" <> "13" then Error ("UpgradeRequired", again, "Only version 13 of WebSocket is known.")
  else if not (ws_key_ok (get "sec-websocket-key")) then Error ("BadRequest", [], "The sec-websocket-key header must be 16 bytes in base64.")
  else if origin <> "" && not (List.mem origin o.o_origins) then Error ("Forbidden", [], "This origin is not one of those the WebSocket allows.")
  else Ok (ws_accept (get "sec-websocket-key"))

(* One connection's task: requests one after the other, each given to the handler. ended
   closes it when the task is cancelled. *)
let http_conn (_, max_body, header_ms, _) (stop : stop) (handler : http_request -> http_response) fd (ended : (unit -> unit) ref) =
  let buf = ref "" in
  let chunk = Bytes.create 65536 in
  (* `Read, `Closed, `Again, or `Full past max bytes. *)
  let read max =
    if String.length !buf >= max then `Full
    else
      match Unix.read fd chunk 0 (min 65536 (max - String.length !buf)) with
      | 0 -> `Closed
      | k -> buf := !buf ^ Bytes.sub_string chunk 0 k; `Read
      | exception Unix.Unix_error (e, _, _) when http_would_block e -> `Again
      | exception Unix.Unix_error _ -> `Closed
  in
  let drop n = buf := String.sub !buf n (String.length !buf - n) in
  (* Gives whether everything was written. *)
  let write s =
    let n = String.length s in
    let rec go off until =
      if off >= n then true
      else
        match Unix.single_write_substring fd s off (n - off) with
        | k -> go (off + k) (ms_later header_ms)
        | exception Unix.Unix_error (e, _, _) when http_would_block e ->
            wait_for (Socket (fd, true, until, None));
            if Unix.gettimeofday () >= until && not (fd_ready ~write:true fd) then false else go off until
        | exception Unix.Unix_error _ -> false
    in
    go 0 (ms_later header_ms)
  in
  let close () = !ended () in
  (* An answer of the server itself, then what the client still sends is dropped for a moment. *)
  let refuse code =
    let status = Option.get (http_status_variant code) in
    let reason = http_status_reason status in
    if write (http_response_text status [ ("content-type", "text/plain; charset=utf-8") ] reason ~closing:true ~is_head:false) then begin
      (try Unix.shutdown fd Unix.SHUTDOWN_SEND with Unix.Unix_error _ -> ());
      let until = ms_later 1000L in
      let rec linger () =
        match Unix.read fd chunk 0 65536 with
        | 0 -> ()
        | _ -> linger ()
        | exception Unix.Unix_error (e, _, _) when http_would_block e ->
            wait_for (Socket (fd, false, until, None));
            if Unix.gettimeofday () < until || fd_ready fd then linger ()
        | exception Unix.Unix_error _ -> ()
      in
      linger ()
    end;
    close ()
  in
  let rec next_request () =
    let until = ms_later header_ms in
    let rec head () =
      let skip = http_index_from !buf 0 (fun c -> c <> '\r' && c <> '\n') in
      if skip > 0 then drop skip;
      match http_find !buf "\r\n\r\n" 0 with
      | Some i -> if i + 4 > 16384 + 2 then `Refuse 431 else `Head (i + 4)
      | None ->
          if String.length !buf > 16384 then `Refuse 431
          else if Unix.gettimeofday () >= until || (stop.fired && !buf = "") then if !buf = "" then `Close else `Refuse 408
          else (
            match read (16384 + 1024) with
            | `Closed -> `Close
            | `Read | `Full -> head ()
            | `Again ->
                wait_for (Socket (fd, false, until, if !buf = "" then Some stop else None));
                head ())
    in
    match head () with
    | `Close -> close ()
    | `Refuse code -> refuse code
    | `Head end_ -> (
        match http_parse_head (String.sub !buf 0 (end_ - 2)) max_body with
        | Error code -> refuse code
        | Ok (h, go_on) -> (
            if go_on then ignore (try Unix.single_write_substring fd "HTTP/1.1 100 Continue\r\n\r\n" 0 25 with Unix.Unix_error _ -> 0);
            drop end_;
            let until = ms_later header_ms in
            let body = Buffer.create 64 in
            let trailers = ref false in
            (* `Done used, `More, or `Refuse code. *)
            let rec decode () =
              if not h.h_chunked then if String.length !buf < h.h_length then `More else (Buffer.add_string body (String.sub !buf 0 h.h_length); `Done h.h_length)
              else
                match http_find !buf "\r\n" 0 with
                | None -> if String.length !buf > 4096 then `Refuse 400 else `More
                | Some eol ->
                    if !trailers then (
                      drop (eol + 2);
                      if eol = 0 then `Done 0 else decode ())
                    else
                      let line = String.sub !buf 0 eol in
                      let digits = http_index_from line 0 (fun c -> http_hex c < 0) in
                      if digits = 0 || (digits < eol && not (List.mem line.[digits] [ ';'; ' '; '\t' ])) then `Refuse 400
                      else if digits > 15 then `Refuse 413
                      else
                        let size = int_of_string ("0x" ^ String.sub line 0 digits) in
                        if size = 0 then (
                          drop (eol + 2);
                          trailers := true;
                          decode ())
                        else if Int64.of_int (Buffer.length body + size) > max_body then `Refuse 413
                        else
                          let need = eol + 2 + size + 2 in
                          if String.length !buf < need then `More
                          else if String.sub !buf (need - 2) 2 <> "\r\n" then `Refuse 400
                          else (
                            Buffer.add_string body (String.sub !buf (eol + 2) size);
                            drop need;
                            decode ())
            in
            let limit = (if h.h_chunked then Int64.to_int max_body + 4096 else h.h_length) + 16384 in
            let rec read_body () =
              match decode () with
              | `Done used -> `Done used
              | `Refuse code -> `Refuse code
              | `More -> (
                  if Unix.gettimeofday () >= until then `Refuse 408
                  else
                    match read limit with
                    | `Closed -> `Close
                    | `Full -> `Refuse 413
                    | `Read -> read_body ()
                    | `Again ->
                        wait_for (Socket (fd, false, until, None));
                        read_body ())
            in
            match read_body () with
            | `Close -> close ()
            | `Refuse code -> refuse code
            | `Done used ->
                drop used;
                let request =
                  { r_method = h.h_method; r_url = None; r_path = h.h_path; r_query = h.h_query; r_headers = h.h_headers; r_body = Buffer.contents body }
                in
                let response = handler request in
                let closing = (not h.h_keep) || stop.fired in
                let opened = Option.map (fun o -> (o, ws_upgrade o ~minor:h.h_minor h.h_method h.h_headers)) response.s_open in
                match opened with
                | Some (o, Ok accept) ->
                    let b = Buffer.create 256 in
                    bprintf b "HTTP/1.1 101 Switching Protocols\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-accept: %s\r\n" accept;
                    List.iter (fun (k, v) -> bprintf b "%s: %s\r\n" k v) response.s_headers;
                    Buffer.add_string b "\r\n";
                    if not (write (Buffer.contents b)) then close ()
                    else begin
                      let ws = ws_new ~client:false ~max:o.o_max ~ping:o.o_ping (Some stop) in
                      ended := (fun () -> ws_end ws);
                      ws_pump ws fd !buf (fun () -> o.o_handler ws)
                    end
                | _ ->
                let text =
                  match opened with
                  | Some (_, Error (status, headers, text)) ->
                      http_response_text status (("content-type", "text/plain; charset=utf-8") :: headers) text ~closing ~is_head:h.h_is_head
                  | _ ->
                  if response.s_broken then http_response_text "InternalServerError" [] "" ~closing ~is_head:h.h_is_head
                  else http_response_text response.s_status response.s_headers response.s_body ~closing ~is_head:h.h_is_head
                in
                if not (write text) then close () else if closing then close () else next_request ()))
  in
  next_request ()

(* Listens on every address of the machine: the socket, or the name of the error. *)
let http_listen port =
  if not !http_network then raise No_network;
  if port < 1L || port > 65535L then Error "AddressError"
  else
    let bind domain addr =
      let fd = Unix.socket ~cloexec:true domain Unix.SOCK_STREAM 0 in
      try
        Unix.setsockopt fd Unix.SO_REUSEADDR true;
        if domain = Unix.PF_INET6 then (try Unix.setsockopt fd Unix.IPV6_ONLY false with Unix.Unix_error _ -> ());
        Unix.bind fd (Unix.ADDR_INET (addr, Int64.to_int port));
        Unix.listen fd 4096;
        Unix.set_nonblock fd;
        Ok fd
      with Unix.Unix_error (e, _, _) ->
        Unix.close fd;
        Error e
    in
    let name = function Unix.EADDRINUSE -> "PortInUseError" | Unix.EACCES | Unix.EPERM -> "PortPermissionError" | _ -> "AddressError" in
    match (try bind Unix.PF_INET6 Unix.inet6_addr_any with Unix.Unix_error (e, _, _) -> Error e) with
    | Ok fd -> Ok fd
    | Error ((Unix.EADDRINUSE | Unix.EACCES | Unix.EPERM) as e) -> Error (name e)
    | Error _ -> (
        match (try bind Unix.PF_INET Unix.inet_addr_any with Unix.Unix_error (e, _, _) -> Error e) with
        | Ok fd -> Ok fd
        | Error e -> Error (name e))

(* server.serve: accepts until the Stop fires, then waits for each connection's task. *)
let http_serve settings (stop : stop) handler (listening : (Unix.file_descr, string) result) =
  match listening with
  | Error name -> Error name
  | Ok fd ->
      let count = ref 0 in
      (* Each connection's task, to cancel those left once stop_timeout is over. *)
      let conns : ((unit -> unit) ref * task_ctl) list ref = ref [] in
      if stop.on_signal then begin
        incr draining;
        signal_stops := stop :: !signal_stops
      end;
      let _, _, _, stop_ms = settings in
      let over () =
        if stop.on_signal then begin
          signal_stops := List.filter (fun s -> s != stop) !signal_stops;
          drained ()
        end
      in
      let listens = ref true in
      let deaf () = if !listens then (listens := false; Unix.close fd) in
      (* The server itself cancelled, like by the limit of an await: its port is free again,
         and the connections whose tasks, cancelled with it, never started are closed. *)
      let ctl = !current_ctl in
      let before = ctl.cleanup in
      ctl.cleanup <-
        (fun () ->
          deaf ();
          List.iter (fun (ended, _) -> !ended ()) !conns;
          conns := [];
          before ());
      Fun.protect ~finally:(fun () -> ctl.cleanup <- before; over ()) @@ fun () ->
      while not stop.fired do
        wait_for (Socket (fd, false, infinity, Some stop));
        if not stop.fired then
          match Unix.accept ~cloexec:true fd with
          | c, _ ->
              (* select(2) only watches descriptors below 1024. *)
              if (Obj.magic c : int) >= 1000 then Unix.close c
              else begin
                Unix.set_nonblock c;
                (try Unix.setsockopt c Unix.TCP_NODELAY true with Unix.Unix_error _ -> ());
                incr count;
                let ctl = new_ctl () in
                let ended = ref ignore in
                (* Once: the number of a closed descriptor may already be another's. *)
                (ended := fun () -> ended := ignore; try Unix.close c with Unix.Unix_error _ -> ());
                conns := (ended, ctl) :: !conns;
                start_task ~ctl (fun () ->
                    Fun.protect
                      ~finally:(fun () ->
                        !ended ();
                        decr count;
                        conns := List.filter (fun (_, x) -> x != ctl) !conns)
                      (fun () -> http_conn settings stop handler c ended))
              end
          | exception Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR | Unix.ECONNABORTED), _, _) -> ()
          | exception Unix.Unix_error _ -> Effect.perform (Wait (Time (Unix.gettimeofday () +. 0.1)))
      done;
      deaf ();
      (* The requests being answered have until stop_timeout, then those left are cancelled. *)
      if !count > 0 then Effect.perform (Wait (Drained_until (count, Unix.gettimeofday () +. (Int64.to_float stop_ms /. 1000.))));
      List.iter
        (fun (ended, ctl) ->
          cancel_task ctl;
          !ended ())
        !conns;
      conns := [];
      Ok ()

(* The response read until here: `Done, `More, or `Invalid. *)
let http_parse_response data ~ended ~is_head =
  match http_find data "\r\n\r\n" 0 with
  | None -> if ended then `Invalid else `More
  | Some h -> (
      let head_end = h + 4 in
      let eol = Option.get (http_find data "\r\n" 0) in
      let line = String.sub data 0 eol in
      let ok =
        String.length line >= 12
        && String.sub line 0 7 = "HTTP/1."
        && line.[8] = ' '
        && line.[9] >= '1' && line.[9] <= '5'
        && String.for_all (fun c -> c >= '0' && c <= '9') (String.sub line 10 2)
        && (String.length line = 12 || line.[12] = ' ')
      in
      if not ok then `Invalid
      else
        let code = int_of_string (String.sub line 9 3) in
        match (http_status_variant code, http_header_lines (String.sub data (eol + 2) (head_end - 2 - eol - 2))) with
        | None, _ | _, None -> `Invalid
        | Some status, Some headers -> (
            let rest = String.sub data head_end (String.length data - head_end) in
            let get n = List.assoc_opt n headers in
            let body =
              if is_head || code = 204 || code = 304 then `Body ""
              else
                match (get "transfer-encoding", get "content-length") with
                | Some te, _ when String.lowercase_ascii te = "chunked" ->
                    let b = Buffer.create 64 in
                    let rec go at =
                      match http_find rest "\r\n" at with
                      | None -> if ended then `Invalid else `More
                      | Some eol ->
                          let digits = http_index_from rest at (fun c -> http_hex c < 0) - at in
                          if digits = 0 then `Invalid
                          else
                            let size = int_of_string ("0x" ^ String.sub rest at (min digits 15)) in
                            if size = 0 then `Body (Buffer.contents b)
                            else if String.length rest < eol + 2 + size + 2 then if ended then `Invalid else `More
                            else (
                              Buffer.add_string b (String.sub rest (eol + 2) size);
                              go (eol + 2 + size + 2))
                    in
                    go 0
                | _, Some cl -> (
                    match int_of_string_opt cl with
                    | Some n when n >= 0 && String.for_all (fun c -> c >= '0' && c <= '9') cl ->
                        if String.length rest < n then if ended then `Invalid else `More else `Body (String.sub rest 0 n)
                    | _ -> `Invalid)
                | _ -> if ended then `Body rest else `More
            in
            match body with
            | `Invalid -> `Invalid
            | `More -> `More
            | `Body b -> `Done { s_status = status; s_broken = false; s_headers = headers; s_body = b; s_open = None }))

(* Connects a descriptor that does not block, up to a time. *)
let http_connect fd addr until =
  match Unix.connect fd addr with
  | () -> `Ok
  | exception Unix.Unix_error ((Unix.EINPROGRESS | Unix.EWOULDBLOCK | Unix.EAGAIN), _, _) ->
      wait_for (Socket (fd, true, until, None));
      if not (fd_ready ~write:true fd) then `Late else (match Unix.getsockopt_error fd with None -> `Ok | Some _ -> `Refused)
  | exception Unix.Unix_error _ -> `Refused

(* Writes a whole request, up to a time. A server that closed the connection may have
   answered already, so that is not an error here. *)
let http_write_until fd out until =
  let rec write off =
    if off >= String.length out then `Ok
    else
      match Unix.single_write_substring fd out off (String.length out - off) with
      | k -> write (off + k)
      | exception Unix.Unix_error (e, _, _) when http_would_block e ->
          wait_for (Socket (fd, true, until, None));
          if fd_ready ~write:true fd then write off else `Late
      | exception Unix.Unix_error _ -> `Ok
  in
  write 0

(* request.send(within =): connects, writes the request, reads the response. *)
let http_send (r : http_request) (ms : int64) =
  if not !http_network then raise No_network;
  let until = ms_later ms in
  let failed name = Error (`Named name) in
  let late () = Error (`Late (sprintf "No response came within %Ld millisecond%s." ms (if ms = 1L then "" else "s"))) in
  match http_url (Option.value ~default:"" r.r_url) with
  | None -> failed "InvalidUrlError"
  | Some (host, authority, port, target) -> (
      match (try Unix.getaddrinfo host (string_of_int port) [ Unix.AI_SOCKTYPE Unix.SOCK_STREAM ] with Not_found -> []) with
      | [] -> failed "HostNotFoundError"
      | a :: _ -> (
          let fd = Unix.socket ~cloexec:true a.Unix.ai_family Unix.SOCK_STREAM 0 in
          let close () = try Unix.close fd with Unix.Unix_error _ -> () in
          Unix.set_nonblock fd;
          (* Cancelled in the middle, the connection is closed too. *)
          let ctl = !current_ctl in
          let before = ctl.cleanup in
          ctl.cleanup <- (fun () -> close (); before ());
          let meth = List.assoc r.r_method http_methods in
          let is_head = meth = "HEAD" in
          let b = Buffer.create 256 in
          bprintf b "%s %s HTTP/1.1\r\n" meth target;
          if not (List.mem_assoc "host" r.r_headers) then bprintf b "host: %s\r\n" authority;
          List.iter (fun (k, v) -> bprintf b "%s: %s\r\n" k v) r.r_headers;
          if r.r_body <> "" || (meth <> "GET" && not is_head) then bprintf b "content-length: %d\r\n" (String.length r.r_body);
          Buffer.add_string b "connection: close\r\n\r\n";
          Buffer.add_string b r.r_body;
          let out = Buffer.contents b in
          let connected = http_connect fd a.Unix.ai_addr until in
          let result =
            match connected with
            | `Late -> late ()
            | `Refused -> failed "ConnectionRefusedError"
            | `Ok -> (
                match http_write_until fd out until with
                | `Late -> late ()
                | `Ok ->
                    let data = Buffer.create 4096 and chunk = Bytes.create 65536 in
                    let rec read () =
                      match Unix.read fd chunk 0 65536 with
                      | 0 -> (
                          match http_parse_response (Buffer.contents data) ~ended:true ~is_head with
                          | `Done resp -> Ok resp
                          | _ -> failed (if Buffer.length data = 0 then "ConnectionResetError" else "InvalidResponseError"))
                      | k -> (
                          Buffer.add_subbytes data chunk 0 k;
                          match http_parse_response (Buffer.contents data) ~ended:false ~is_head with
                          | `Done resp -> Ok resp
                          | `Invalid -> failed "InvalidResponseError"
                          | `More -> read ())
                      | exception Unix.Unix_error (e, _, _) when http_would_block e ->
                          if Unix.gettimeofday () >= until then late ()
                          else (
                            wait_for (Socket (fd, false, until, None));
                            read ())
                      | exception Unix.Unix_error _ ->
                          if Buffer.length data = 0 then failed "ConnectionResetError"
                          else (
                            match http_parse_response (Buffer.contents data) ~ended:true ~is_head with
                            | `Done resp -> Ok resp
                            | _ -> failed "InvalidResponseError")
                    in
                    read ())
          in
          ctl.cleanup <- before;
          close ();
          result))

(* A WebSocketRequest's open(within =, handler =): connects, asks for the socket, then is its
   pump until it is closed and the handler ended. Ok, or the error. *)
let ws_open url ~max ~ping ms (handler : web_socket -> unit) =
  if not !http_network then raise No_network;
  let until = ms_later ms in
  let failed name = Error (`Named name) in
  let late () = Error (`Message ("TimeoutError", sprintf "The WebSocket was not open within %Ld millisecond%s." ms (if ms = 1L then "" else "s"))) in
  let plain =
    if String.length url >= 5 && String.lowercase_ascii (String.sub url 0 5) = "ws://" then http_url ("http://" ^ String.sub url 5 (String.length url - 5)) else None
  in
  match plain with
  | None -> failed "InvalidWebSocketUrlError"
  | Some (host, authority, port, target) -> (
      match (try Unix.getaddrinfo host (string_of_int port) [ Unix.AI_SOCKTYPE Unix.SOCK_STREAM ] with Not_found -> []) with
      | [] -> failed "HostNotFoundError"
      | a :: _ -> (
          let fd = Unix.socket ~cloexec:true a.Unix.ai_family Unix.SOCK_STREAM 0 in
          Unix.set_nonblock fd;
          let close () = try Unix.close fd with Unix.Unix_error _ -> () in
          let ctl = !current_ctl in
          ctl.cleanup <- close;
          let refused e =
            ctl.cleanup <- ignore;
            close ();
            e
          in
          let key = ws_base64 (!random_source 16) in
          let ask =
            sprintf "GET %s HTTP/1.1\r\nhost: %s\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-version: 13\r\nsec-websocket-key: %s\r\n\r\n" target authority key
          in
          match http_connect fd a.Unix.ai_addr until with
          | `Late -> refused (late ())
          | `Refused -> refused (failed "ConnectionRefusedError")
          | `Ok -> (
              match http_write_until fd ask until with
              | `Late -> refused (late ())
              | `Ok -> (
                  let data = Buffer.create 1024 and chunk = Bytes.create 4096 in
                  let ended () = failed (if Buffer.length data = 0 then "ConnectionResetError" else "InvalidResponseError") in
                  let rec read () =
                    match http_find (Buffer.contents data) "\r\n\r\n" 0 with
                    | Some h -> Ok (h + 4)
                    | None when Buffer.length data >= 16384 -> failed "InvalidResponseError"
                    | None -> (
                        match Unix.read fd chunk 0 4096 with
                        | 0 -> ended ()
                        | k ->
                            Buffer.add_subbytes data chunk 0 k;
                            read ()
                        | exception Unix.Unix_error (e, _, _) when http_would_block e ->
                            if Unix.gettimeofday () >= until then late ()
                            else begin
                              wait_for (Socket (fd, false, until, None));
                              read ()
                            end
                        | exception Unix.Unix_error _ -> ended ())
                  in
                  match read () with
                  | Error e -> refused (Error e)
                  | Ok head -> (
                      let data = Buffer.contents data in
                      let eol = Option.get (http_find data "\r\n" 0) in
                      let line = String.sub data 0 eol in
                      let digit c = c >= '0' && c <= '9' in
                      if
                        not
                          (String.length line >= 12 && String.sub line 0 7 = "HTTP/1." && line.[8] = ' ' && line.[9] >= '1' && line.[9] <= '5' && digit line.[10]
                         && digit line.[11]
                          && (String.length line = 12 || line.[12] = ' '))
                      then refused (failed "InvalidResponseError")
                      else if String.sub line 9 3 <> "101" then
                        refused (Error (`Message ("WebSocketRefusedError", sprintf "The server did not open a WebSocket: it answered with the status %s." (String.sub line 9 3))))
                      else
                        let opened =
                          match http_header_lines (String.sub data (eol + 2) (head - 2 - eol - 2)) with
                          | None -> false
                          | Some headers ->
                              let get n = Option.value ~default:"" (List.assoc_opt n headers) in
                              String.lowercase_ascii (get "upgrade") = "websocket"
                              && http_has_token (get "connection") "upgrade"
                              && get "sec-websocket-accept" = ws_accept key
                              && (not (List.mem_assoc "sec-websocket-extensions" headers))
                              && not (List.mem_assoc "sec-websocket-protocol" headers)
                        in
                        if not opened then refused (Error (`Message ("WebSocketRefusedError", "The server did not open a WebSocket: its answer does not fit what was asked.")))
                        else begin
                          let ws = ws_new ~client:true ~max ~ping None in
                          ctl.cleanup <- (fun () -> ws_end ws);
                          ws_pump ws fd (String.sub data head (String.length data - head)) (fun () ->
                              handler ws;
                              (1000, ""));
                          ctl.cleanup <- ignore;
                          Ok ()
                        end)))))

(* The console's input, a line at a time, without its "\n": None once it ended. vexc --run
   reads stdin; the playground asks the page. *)
let input_source : (unit -> string option) ref =
  ref (fun () ->
      while not (stdin_has_line ()) do stdin_fill () done;
      let data = Buffer.contents stdin_data in
      match String.index_opt data '\n' with
      | Some i ->
          Buffer.clear stdin_data;
          Buffer.add_string stdin_data (String.sub data (i + 1) (String.length data - i - 1));
          Some (String.sub data 0 i)
      | None when data <> "" ->
          Buffer.clear stdin_data;
          Some data
      | None when !stdin_failed ->
          stdin_failed := false;
          raise (Sys_error "the input failed")
      | None -> None)

(* The next line, or the name of its error. *)
let read_input_line () =
  match !input_source () with
  | Some line when String.is_valid_utf_8 line && not (String.contains line '\000') -> Ok (Some line)
  | Some _ -> Error "NotUtf8TextError"
  | None -> Ok None
  | exception Sys_error _ -> Error "UnknownInputError"

(* 64 random bits. *)
let random_bits () = String.get_int64_le (!random_source 8) 0

(* From minimum to maximum, both included, each as likely: the bits above the largest
   multiple of the span are drawn again, so no value comes up more often. *)
let random_between minimum maximum =
  let span = Int64.add (Int64.sub maximum minimum) 1L in
  if span = 0L then random_bits () (* every Integer *)
  else
    let skip = Int64.unsigned_rem (Int64.neg span) span in
    let rec draw () =
      let r = random_bits () in
      if Int64.unsigned_compare r skip < 0 then draw () else Int64.add minimum (Int64.unsigned_rem r span)
    in
    draw ()

let random_below n = Int64.to_int (random_between 0L (Int64.of_int (n - 1)))

(* Called every 10,000 steps of a program: the playground gives the page a turn there. *)
let on_steps : (unit -> unit) ref = ref ignore

(* Starts a program as the first task; the exit code is there once its tasks ended. *)
let start_program (prog : program) (c : checked) ~(print : string -> unit) : int option ref =
  let u = c.u in
  let turn = ref 10_000 in
  let lookup env n = match List.assoc_opt n env with Some v -> v | None -> failwith ("no value named " ^ n) in
  let field v f =
    match v with
    | V_record (_, fs) -> ( match List.assoc_opt f fs with Some v -> v | None -> failwith ("no field " ^ f))
    | V_quantity (n, value, unit) -> if f = "value" then V_int value else V_enum (n ^ "Unit", unit)
    | _ -> failwith ("no record for the field " ^ f)
  in
  let ty_of (e : expr) = match e.ty with Some t -> t | None -> failwith "an expression without a type" in
  (* The name of the type a value really is, for a match on types and for dispatch. *)
  let type_name = function
    | V_record (n, _) | V_builtin_error n -> n
    | V_message_error (n, _) -> n
    | V_enum (n, _) -> n
    | _ -> failwith "a value without a declared type"
  in
  let rec same a b =
    let fields fa fb =
      List.length fa = List.length fb
      && List.for_all (fun (k, v) -> match List.assoc_opt k fb with Some w -> same v w | None -> false) fa
    in
    let has items x = List.exists (same x) items in
    match (a, b) with
    | V_enum (x, v), V_enum (y, w) -> x = y && v = w
    | V_record (x, fa), V_record (y, fb) -> x = y && fields fa fb
    | V_list xs, V_list ys -> List.length xs = List.length ys && List.for_all2 same xs ys
    | V_some x, V_some y -> same x y
    | V_decimal (da, sa), V_decimal (db, sb) -> decimal_compare (da, sa) (db, sb) = 0
    | V_map xs, V_map ys ->
        List.length xs = List.length ys
        && List.for_all (fun (k, v) -> match List.find_opt (fun (k', _) -> same k k') ys with Some (_, w) -> same v w | None -> false) xs
    | V_set xs, V_set ys -> List.length xs = List.length ys && List.for_all (has ys) xs
    | V_float x, V_float y -> x = y
    | V_quantity _, V_quantity _ -> total_of a = total_of b
    | _ -> a = b
  in
  let find_key m k = List.find_opt (fun (k', _) -> same k k') m in
  (* A value as Vex writes it, in the message of a failed Assert.equal. *)
  let rec show t v =
    match (t, v) with
    | T_integer, V_int n -> Int64.to_string n
    | T_float, V_float f -> float_text f
    | T_decimal, V_decimal (d, s) -> decimal_text (d, s)
    | T_string, V_string s -> "\"" ^ s ^ "\""
    | T_symbol, V_symbol s -> "Symbol(value = \"" ^ s ^ "\")"
    | T_bytes, V_bytes b -> bytes_text b
    | T_boolean, V_bool b -> if b then "Boolean.True" else "Boolean.False"
    | T_nothing, _ -> "Nothing"
    | _, V_quantity (n, value, unit) -> sprintf "%s(value = %Ld, unit = %sUnit.%s)" n value n unit
    | _, V_enum (n, x) -> n ^ "." ^ x
    | T_oneof _, V_record (n, _) | T_contract _, V_record (n, _) -> show (T_user (n, [])) v
    | T_user (n, args), V_record (_, fs) ->
        let shown = List.map (fun (f, ft) -> f ^ " = " ^ show ft (List.assoc f fs)) (fields_of_t u n args) in
        if shown = [] then n ^ " {}" else n ^ " { " ^ String.concat ", " shown ^ " }"
    | T_list _, V_list [] -> show_ty t ^ "()"
    | T_list i, V_list items -> "[" ^ String.concat ", " (List.map (show i) items) ^ "]"
    | T_map (k, w), V_map m ->
        if m = [] then show_ty t ^ "()" else "[" ^ String.concat ", " (List.map (fun (a, b) -> show k a ^ ": " ^ show w b) m) ^ "]"
    | T_set i, V_set items ->
        if items = [] then sprintf "Set<%s>()" (show_ty i)
        else "[" ^ String.concat ", " (List.map (show i) items) ^ "].to_set()"
    | T_entry (k, w), V_record (_, fs) -> sprintf "Entry(key = %s, value = %s)" (show k (List.assoc "key" fs)) (show w (List.assoc "value" fs))
    | T_maybe _, V_none -> "Maybe.None"
    | T_maybe i, V_some x -> "Maybe.Some(value = " ^ show i x ^ ")"
    | _ -> failwith ("cannot show a value of type " ^ show_ty t)
  in
  let error n = V_error (V_builtin_error n) in
  let message_of call er =
    match er with
    | V_builtin_error n -> List.assoc n builtin_messages
    | V_message_error (_, m) -> m
    | V_record (n, _) -> ( match call n "message" er [] with V_string m -> m | _ -> failwith "message")
    | _ -> failwith "not an error"
  in
  let rec eval env (e : expr) : value =
    decr turn;
    if !turn = 0 then begin
      turn := 10_000;
      !on_steps ()
    end;
    let args_of args = List.map (fun a -> (a.arg_name, eval env a.value)) args in
    match e.desc with
    | Method_of _ -> failwith "parse_json<...> and json<...> are checked first"
    | Int n -> V_int n
    | Nothing_value -> V_nothing
    | Float (f, _) -> V_float f
    | Decimal_lit (d, s) -> V_decimal (d, s)
    | Symbol_lit s -> V_symbol s
    | Bytes_lit b -> V_bytes b
    | Text parts ->
        V_string
          (String.concat ""
             (List.map
                (function
                  | Lit s -> s
                  | Interp it -> (
                      let v = List.fold_left field (lookup env it.var) it.fields in
                      match v with
                      | V_int n -> Int64.to_string n
                      | V_float f -> float_text f
                      | V_decimal (d, s) -> decimal_text (d, s)
                      | V_bool b -> if b then "true" else "false"
                      | V_string s | V_symbol s | V_path s -> s
                      | _ -> ( match call_method (type_name v) "to_string" v [] with V_string s -> s | _ -> failwith "to_string")))
                parts))
    | Var n -> lookup env n
    | Call ("Test", args) ->
        let av = args_of args in
        (match lookup av "name" with V_string n -> V_test (n, lookup av "run") | _ -> failwith "Test")
    | Call (("Entry" | "[entry]"), args) ->
        let av = args_of args in
        V_record ("Entry", [ ("key", lookup av "key"); ("value", lookup av "value") ])
    | Call ("[map]", [ a ]) -> (
        match eval env a.value with
        | V_list entries -> V_map (List.map (fun en -> (field en "key", field en "value")) entries)
        | _ -> failwith "map literal")
    | Empty_set _ -> ( match ty_of e with T_list _ -> V_list [] | T_map _ -> V_map [] | _ -> V_set [])
    | Call ("Path", [ a ]) -> ( match eval env a.value with V_string p -> V_path p | _ -> failwith "Path")
    | Call ("File", [ a ]) -> ( match eval env a.value with V_path p -> V_file p | _ -> failwith "File")
    | Call ("Directory", [ a ]) -> ( match eval env a.value with V_path p -> V_directory p | _ -> failwith "Directory")
    | Call ((("Duration" | "FileSize") as n), args) ->
        make_quantity n (args_of args) ~checked:(match e.ty with Some (T_result _) -> false | _ -> true)
    | Call ("HttpServer", args) -> (
        let av = args_of args in
        match (lookup av "port", lookup av "max_body_size", lookup av "header_timeout", lookup av "stop_timeout") with
        | V_int port, body, header, stop -> V_http_server (port, total_of body, total_of header, total_of stop)
        | _ -> failwith "HttpServer")
    | Call ("HttpRequest", args) -> (
        let av = args_of args in
        match (lookup av "method", lookup av "url", lookup av "body") with
        | V_enum (_, m), V_string url, V_bytes body -> V_http_request (http_request_new m url body)
        | _ -> failwith "HttpRequest")
    | Call ("Stop", []) -> V_stop { fired = false; on_signal = false }
    | Call ("WebSocketRoom", args) -> (
        match lookup (args_of args) "capacity" with
        | V_int n -> V_web_socket_room { room_capacity = Int64.to_int n; members = [] }
        | _ -> failwith "WebSocketRoom")
    | Static ("Stop", "on_signal", []) -> V_stop { fired = false; on_signal = true }
    | Static ("HttpResponse", "websocket", args) -> (
        let av = args_of args in
        let handler = lookup av "handler" in
        let run ws =
          match apply handler [ V_web_socket ws ] with
          | V_record (_, fs) -> (
              match (List.assoc "code" fs, List.assoc "reason" fs) with V_int c, V_string why -> (Int64.to_int c, why) | _ -> failwith "WebSocketClose")
          | _ -> failwith "handler"
        in
        match (lookup av "origins", lookup av "max_message_size", lookup av "ping_every") with
        | V_list origins, max, ping ->
            let origins = List.map (function V_string o -> o | _ -> failwith "origins") origins in
            V_http_response
              { s_status = "UpgradeRequired"; s_broken = false; s_headers = []; s_body = "";
                s_open = Some { o_origins = origins; o_max = total_of max; o_ping = total_of ping; o_handler = run } }
        | _ -> failwith "websocket")
    | Static ("HttpResponse", m, args) -> (
        let av = args_of args in
        let status = match lookup av "status" with V_enum (_, s) -> s | _ -> failwith "HttpResponse" in
        let make kind body = V_http_response { s_status = status; s_broken = false; s_headers = [ ("content-type", kind) ]; s_body = body; s_open = None } in
        match m with
        | "text" -> ( match lookup av "content" with V_string t -> make "text/plain; charset=utf-8" t | _ -> failwith "text")
        | "html" -> ( match lookup av "content" with V_string t -> make "text/html; charset=utf-8" t | _ -> failwith "html")
        | "json" ->
            let v = List.find (fun a -> a.arg_name = "content") args in
            let b = Buffer.create 64 in
            json_write u b (ty_of v.value) (lookup av "content");
            make "application/json" (Buffer.contents b)
        | _ -> (
            match (lookup av "content", lookup av "content_type") with
            | V_bytes b, V_string t ->
                V_http_response { s_status = status; s_broken = not (http_content_type_valid t); s_headers = [ ("content-type", t) ]; s_body = b; s_open = None }
            | _ -> failwith "bytes"))
    | Call (name, args) when is_upper name.[0] -> (
        match Hashtbl.find_opt c.ctors name with
        | Some (f, _, cret) -> (
            match run f (args_of args) with
            (* Proved valid while compiling: the value, out of its Result. *)
            | V_ok v when is_result cret && not (is_result (ty_of e)) -> v
            | v -> v)
        | None when List.mem name error_types -> V_builtin_error name
        | None -> record name (args_of args))
    | Call (name, args) -> apply_named (lookup env name) (args_of args)
    | Construct (name, args) -> record name (args_of args)
    | List_lit items -> V_list (List.map (eval env) items)
    | Lambda l -> V_lambda (l, env)
    | Box (inner, _) | Widen (inner, _) -> eval env inner
    | Field (inner, f) -> field (eval env inner) f
    | Static (n, m, args) when Hashtbl.mem c.statics (n, m) ->
        let f, _, _ = Hashtbl.find c.statics (n, m) in
        run f (args_of args)
    | Static_of (_, "", Some [ { value = { desc = Int n; _ }; _ } ]) ->
        V_channel { items = Queue.create (); capacity = n; receivers = []; senders = [] }
    | Static_of (te, m, args) ->
        let f, _, _ = Hashtbl.find c.statics (te.tname, m) in
        run f (args_of (Option.value ~default:[] args))
    | Static ("Output", "log", [ a ]) -> (
        wait_for Output;
        match eval env a.value with
        | V_string s -> ( match print s with () -> V_ok V_nothing | exception Unix.Unix_error (e, _, _) -> error (output_error e))
        | _ -> failwith "Output.log")
    | Static ("Input", "line", []) -> (
        wait_for Input_line;
        match read_input_line () with
        | Ok None -> V_ok V_none
        | Ok (Some line) -> V_ok (V_some (V_string line))
        | Error name -> error name)
    | Static ("Input", "lines", []) -> V_input_reader { state = Unread }
    (* Always through the scheduler, so even a sleep of 0 gives the other tasks a turn. *)
    | Static ("Clock", "sleep", [ a ]) ->
        let ms = total_of (eval env a.value) in
        Effect.perform (Wait (Time (Unix.gettimeofday () +. (Int64.to_float ms /. 1000.))));
        V_nothing
    | Static ("Symbol", "from_codes", [ a ]) -> (
        let codes =
          match eval env a.value with
          | V_list items ->
              List.map (function V_int n when n >= 0L && n <= 0x10FFFFL -> Int64.to_int n | _ -> -1) items
          | _ -> failwith "from_codes"
        in
        match symbol_of_codes codes with Some r -> V_ok (V_symbol r) | None -> error "ConversionError")
    | Static ("Bytes", "from_integers", [ a ]) -> (
        match eval env a.value with V_list items -> bytes_of_integers items | _ -> failwith "from_integers")
    | Static ("Path", "from_parts", [ a ]) -> (
        match eval env a.value with V_list items -> path_from_values items | _ -> failwith "from_parts")
    | Static ("Random", "integer", args) -> (
        let av = args_of args in
        match (lookup av "minimum", lookup av "maximum") with
        | V_int a, V_int b -> if a > b then error "EmptyRangeError" else V_ok (V_int (random_between a b))
        | _ -> failwith "Random.integer")
    | Static ("Random", "decimal", args) -> (
        let av = args_of args in
        match (lookup av "minimum", lookup av "maximum", lookup av "scale") with
        | V_decimal (da, sa), V_decimal (db, sb), V_int scale ->
            if scale < 0L || scale > 18L then error "OverflowError"
            else
              let scale = Int64.to_int scale in
              (* The bounds at that scale, never rounded outside: None past 64 bits, with its side. *)
              let bound d s up =
                if scale >= s then (match checked_mul d (pow10 (scale - s)) with Some x -> `In x | None -> if d > 0L then `Above else `Below)
                else
                  let q = pow10 (s - scale) in
                  let x = Int64.div d q and r = Int64.rem d q in
                  `In (if r <> 0L && up && d > 0L then Int64.add x 1L else if r <> 0L && (not up) && d < 0L then Int64.sub x 1L else x)
              in
              let rank = function `Below -> (0, 0L) | `In x -> (1, x) | `Above -> (2, 0L) in
              let low = bound da sa true and high = bound db sb false in
              if compare (rank low) (rank high) > 0 then error "EmptyRangeError"
              else (
                match (low, high) with
                | `In l, `In h -> V_ok (V_decimal (random_between l h, scale))
                | _ -> error "OverflowError")
        | _ -> failwith "Random.decimal")
    | Static ("Random", "boolean", []) -> V_bool (Char.code (!random_source 1).[0] land 1 = 1)
    | Static ("Random", "bytes", [ a ]) -> (
        match eval env a.value with
        | V_int n when n < 0L -> error "NegativeLengthError"
        | V_int n -> V_ok (V_bytes (!random_source (Int64.to_int n)))
        | _ -> failwith "Random.bytes")
    | Static ("Random", "pick", [ a ]) -> (
        match eval env a.value with
        | V_list [] -> V_none
        | V_list items -> V_some (List.nth items (random_below (List.length items)))
        | _ -> failwith "Random.pick")
    | Static ("Random", "shuffle", [ a ]) -> (
        match eval env a.value with
        | V_list items ->
            let arr = Array.of_list items in
            for i = Array.length arr - 1 downto 1 do
              let j = random_below (i + 1) in
              let x = arr.(i) in
              arr.(i) <- arr.(j);
              arr.(j) <- x
            done;
            V_list (Array.to_list arr)
        | _ -> failwith "Random.shuffle")
    | Static ("Test", "run", [ a ]) -> (
        match eval env a.value with
        | V_list tests ->
            let passed = ref 0 and failed = ref 0 and output_ok = ref true in
            let print line =
              wait_for Output;
              try print line with Unix.Unix_error _ -> output_ok := false
            in
            List.iter
              (function
                | V_test (name, run) -> (
                    match apply_named run [] with
                    | V_ok _ -> incr passed; print ("\xe2\x9c\x93 " ^ name)
                    | V_error er -> incr failed; print ("\xe2\x9c\x97 " ^ name ^ ": " ^ message_of call_method er)
                    | _ -> failwith "a test gave no Result")
                | _ -> failwith "Test.run")
              tests;
            print (sprintf "%d passed, %d failed" !passed !failed);
            V_int (if !failed = 0 && !output_ok then 0L else 1L)
        | _ -> failwith "Test.run")
    | Static ("Assert", m, args) -> (
        let av = args_of args in
        let assertion ok message = if ok then V_ok V_nothing else V_error (V_message_error ("AssertionError", message)) in
        match m with
        | "true" -> assertion (lookup av "value" = V_bool true) "Expected Boolean.True, but got Boolean.False."
        | "false" -> assertion (lookup av "value" = V_bool false) "Expected Boolean.False, but got Boolean.True."
        | "fail" -> ( match lookup av "message" with V_string s -> V_error (V_message_error ("AssertionError", s)) | _ -> failwith "Assert.fail")
        | "equal" ->
            let actual = lookup av "actual" and expected = lookup av "expected" in
            let t = ty_of (List.find (fun a -> a.arg_name = "actual") args).value in
            assertion (same actual expected) (sprintf "Expected %s, but got %s." (show t expected) (show t actual))
        | _ -> failwith ("Assert." ^ m))
    | Static (n, m, _) -> failwith (sprintf "%s.%s" n m)
    (* A task: once it ended, what it gave. *)
    | Await ({ desc = Var _; ty = Some (T_task _); _ } as v) ->
        stop_point ();
        joined (eval env v)
    (* A task with a limit: once it is over, the task is cancelled. *)
    | Await { desc = Method (({ desc = Var _; ty = Some (T_task _); _ } as v), "within", [ w ]); _ } -> (
        stop_point ();
        match (eval env v, eval env w.value) with
        | V_task c, limit ->
            let ms = total_of limit in
            let until = limit_end ms in
            (* Always through the scheduler, like a compiled program: with a limit of 0, the
               task still starts, and those cancelled do not pile up in ready_tasks. *)
            if c.task_result = None then Effect.perform (Wait (Joined_until (c, until)));
            (match c.task_result with
            | Some r -> V_ok r
            | None ->
                c.task_cancel ();
                let s = if ms = 1L then "" else "s" in
                V_error (V_message_error ("TimeoutError", sprintf "The task did not end within %Ld millisecond%s, so it was cancelled." ms s)))
        | _ -> failwith "await within")
    | Await { desc = Method (({ ty = Some (T_list (T_task _)); _ } as v), "all", []); _ } -> (
        stop_point ();
        match eval env v with V_list tasks -> V_list (List.map joined tasks) | _ -> failwith "all")
    | Await inner ->
        stop_point ();
        eval env inner
    (* spawn: the call's operands are known now, in this task; the call runs in a new one. *)
    | Spawn call ->
        let frozen = ref env and count = ref 0 in
        let operand (x : expr) =
          match x.desc with
          | Lambda _ -> x
          | _ ->
              let v = eval env x in
              incr count;
              let n = sprintf "spawn %d" !count in
              frozen := (n, v) :: !frozen;
              { x with desc = Var n }
        in
        let args = List.map (fun a -> { a with value = operand a.value }) in
        let desc =
          match call.desc with
          | Static (m, f, a) -> Static (m, f, args a)
          | Static_of (t, f, Some a) -> Static_of (t, f, Some (args a))
          | Call (n, a) -> Call (n, args a)
          | Method (r, "serve", a) when ty_of r = T_http_server ->
              (* A spawned server listens at once, like a compiled one. *)
              let r = operand r in
              let listening =
                match eval !frozen r with
                | V_http_server (port, _, _, _) -> (
                    match http_listen port with Ok fd -> V_ok (V_socket fd) | Error name -> V_error (V_builtin_error name))
                | _ -> failwith "serve"
              in
              frozen := ("spawn listening", listening) :: !frozen;
              Method (r, "serve", args a @ [ { arg_name = "listening"; arg_pos = call.pos; value = { call with desc = Var "spawn listening" } } ])
          | Method (r, f, a) ->
              let r = operand r in
              Method (r, f, args a)
          | d -> d
        in
        let cell = { task_result = None; task_cancel = ignore } and env = !frozen in
        let ctl = new_ctl () in
        cell.task_cancel <- (fun () -> cancel_task ctl);
        (* A server's port is taken already: it is given back when its task is cancelled
           before it starts. *)
        (match List.assoc_opt "spawn listening" env with
        | Some (V_ok (V_socket fd)) -> ctl.cleanup <- (fun () -> Unix.close fd)
        | _ -> ());
        start_task ~ctl (fun () -> ctl.cleanup <- ignore; cell.task_result <- Some (eval env { call with desc }));
        V_task cell
    (* Only the value of a return, run by block. *)
    | Again _ -> failwith "again outside a return"
    | Method (recv, "to_json", []) ->
        let b = Buffer.create 64 in
        json_write u b (ty_of recv) (eval env recv);
        V_string (Buffer.contents b)
    | Method (recv, "parse_json", []) when ty_of recv = T_string -> (
        let t = match ty_of e with T_result (t, _) -> t | _ -> failwith "parse_json" in
        match eval env recv with
        | V_string s -> (
            match json_parse_text s with
            | Error m -> V_error (V_message_error ("JsonSyntaxError", m))
            | Ok j -> ( try V_ok (json_read u t j []) with Json_wrong (k, m) -> V_error (V_message_error (k, m))))
        | _ -> failwith "parse_json")
    | Method (recv, "json", []) when (match ty_of recv with T_http_request | T_http_response -> true | _ -> false) -> (
        let t = match ty_of e with T_result (t, _) -> t | _ -> failwith "json" in
        let headers, body =
          match eval env recv with
          | V_http_request r -> (r.r_headers, r.r_body)
          | V_http_response r -> (r.s_headers, r.s_body)
          | _ -> failwith "json"
        in
        let wrong_type m = V_error (V_message_error ("JsonContentTypeError", m)) in
        match List.assoc_opt "content-type" headers with
        | None -> wrong_type json_type_missing
        | Some t when not (http_json_type t) -> wrong_type (sprintf "%s\"%s\"." json_type_wrong t)
        | Some _ -> (
            (* A byte 0 as a 1, like the C runtime, so the syntax error says where. *)
            match http_utf8 (String.map (fun c -> if c = '\000' then '\001' else c) body) with
            | None -> error "JsonNotUtf8Error"
            | Some s -> (
                match json_parse_text s with
                | Error m -> V_error (V_message_error ("JsonSyntaxError", m))
                | Ok j -> ( try V_ok (json_read u t j []) with Json_wrong (k, m) -> V_error (V_message_error (k, m))))))
    | Method (recv, m, args) -> (
        let rv = eval env recv in
        let av = args_of args in
        let arg n = lookup av n in
        match rv with
        | V_channel ch when m = "sender" -> V_sender ch
        | V_channel ch when m = "receive" -> chan_receive ch (total_of (arg "within"))
        | V_sender ch when m = "send" ->
            let ms = total_of (arg "within") in
            chan_send ch (arg "value") ms
        | V_http_server (port, _, _, _) when m = "serve" -> (
            let stop = match arg "until" with V_stop s -> s | _ -> failwith "serve" in
            let handler = arg "handler" in
            let listening =
              match List.assoc_opt "listening" av with
              | Some (V_ok (V_socket fd)) -> Ok fd
              | Some (V_error (V_builtin_error name)) -> Error name
              | _ -> http_listen port
            in
            let answer request = match apply handler [ V_http_request request ] with V_http_response r -> r | _ -> failwith "handler" in
            match (rv, http_serve (match rv with V_http_server (a, b, c, d) -> (a, b, c, d) | _ -> assert false) stop answer listening) with
            | _, Ok () -> V_ok V_nothing
            | _, Error name -> error name)
        | V_http_request r -> (
            let pairs l = V_map (List.map (fun (k, v) -> (V_string k, V_string v)) l) in
            match m with
            | "method" -> V_enum ("HttpMethod", r.r_method)
            | "path" -> V_string r.r_path
            | "query" -> pairs r.r_query
            | "headers" -> pairs r.r_headers
            | "body" -> V_bytes r.r_body
            | "text" -> ( match http_utf8 r.r_body with Some t -> V_ok (V_string t) | None -> error "NotUtf8TextError")
            | "with_header" -> (
                match (arg "name", arg "value") with
                | V_enum (_, n), V_string v -> (
                    match http_header_name n v with
                    | Some l -> V_ok (V_http_request { r with r_headers = http_set_header r.r_headers l v })
                    | None -> error "InvalidHeaderError")
                | _ -> failwith "with_header")
            | "send" -> (
                match http_send r (total_of (arg "within")) with
                | Ok resp -> V_ok (V_http_response resp)
                | Error (`Named name) -> error name
                | Error (`Late text) -> V_error (V_message_error ("TimeoutError", text)))
            | _ -> failwith ("HttpRequest." ^ m))
        | V_http_response r -> (
            match m with
            | "status" -> V_enum ("HttpStatus", r.s_status)
            | "headers" -> V_map (List.map (fun (k, v) -> (V_string k, V_string v)) r.s_headers)
            | "body" -> V_bytes r.s_body
            | "text" -> ( match http_utf8 r.s_body with Some t -> V_ok (V_string t) | None -> error "NotUtf8TextError")
            | "with_header" -> (
                match (arg "name", arg "value") with
                | V_enum (_, n), V_string v -> (
                    match http_header_name n v with
                    | Some l -> V_ok (V_http_response { r with s_headers = http_set_header r.s_headers l v; s_broken = r.s_broken && l <> "content-type" })
                    | None -> error "InvalidHeaderError")
                | _ -> failwith "with_header")
            | _ -> failwith ("HttpResponse." ^ m))
        | V_enum ("HttpStatus", v) when m = "code" -> V_int (Int64.of_int (http_status_code v))
        | V_record ("WebSocketRequest", _) when m = "open" && not (Hashtbl.mem c.methods_tbl ("WebSocketRequest", m)) -> (
            let result = ref V_nothing in
            match field rv "url" with
            | V_string url -> (
                let max = total_of (field rv "max_message_size") and ping = total_of (field rv "ping_every") in
                match ws_open url ~max ~ping (total_of (arg "within")) (fun ws -> result := apply (arg "handler") [ V_web_socket ws ]) with
                | Ok () -> V_ok !result
                | Error (`Named name) -> error name
                | Error (`Message (kind, text)) -> V_error (V_message_error (kind, text)))
            | _ -> failwith "open")
        | V_web_socket ws -> (
            let within () = total_of (arg "within") in
            match m with
            | "receive" -> ws_receive ws (within ())
            | "send" -> ( match arg "text" with V_string t -> ws_send ws 1 t (within ()) | _ -> failwith "send")
            | "send_bytes" -> ( match arg "bytes" with V_bytes b -> ws_send ws 2 b (within ()) | _ -> failwith "send_bytes")
            | "close" -> (
                match (arg "code", arg "reason") with
                | V_int code, V_string reason ->
                    ws_shut ws "The program" (Int64.to_int code) reason;
                    V_nothing
                | _ -> failwith "close")
            | _ -> failwith ("WebSocket." ^ m))
        | V_web_socket_room room -> (
            match m with
            | "join" -> (
                match arg "socket" with
                | V_web_socket ws -> room_join room ws (fun text -> apply (arg "on_message") [ V_string text ])
                | _ -> failwith "join")
            | "broadcast" -> (
                match (arg "text", arg "except") with
                | V_string text, V_list except ->
                    room_broadcast room text (List.map (function V_web_socket ws -> ws | _ -> failwith "except") except);
                    V_nothing
                | _ -> failwith "broadcast")
            | _ -> failwith ("WebSocketRoom." ^ m))
        | V_stop s when m = "now" ->
            s.fired <- true;
            V_nothing
        | _ when m = "equals" && (match rv with V_int _ | V_float _ | V_decimal _ | V_string _ | V_symbol _ | V_bytes _ | V_path _ | V_bool _ -> false | _ -> true) ->
            V_bool (same rv (arg "value"))
        | V_list items -> list_method e recv items m av
        | V_map entries -> map_method entries m av
        | V_set items -> set_method items m av
        | (V_builtin_error _ | V_message_error _) when m = "message" -> V_string (message_of call_method rv)
        (* A field holding a function. *)
        | V_record (_, fs) when (match List.assoc_opt m fs with Some (V_lambda _) -> true | _ -> false) ->
            apply_named (List.assoc m fs) av
        | V_record _ | V_enum _ when (match recv.ty with Some (T_contract _) -> true | _ -> false) ->
            call_method (type_name rv) m rv av
        | _ -> (
            match owner_of_method u c.methods_tbl (ty_of recv) m with
            | Some n when Hashtbl.mem c.methods_tbl (n, m) -> call_method n m rv av
            | _ -> (
                match (rv, m) with
                | V_enum (_, _), _ | V_record _, _ -> call_method (type_name rv) m rv av
                | (V_file _ | V_directory _), _ when m <> "path" && m <> "lines" -> file_method rv m av
                | (V_line_reader _ | V_file_writer _ | V_input_reader _), _ -> file_method rv m av
                | _ -> builtin_value rv m av)))
    | Variant ("Boolean", v, _) -> V_bool (v = "True")
    | Variant ("Maybe", "Some", Some p) -> V_some (eval env p)
    | Variant ("Maybe", _, _) -> V_none
    | Variant ("Result", "Ok", None) -> V_ok V_nothing
    | Variant ("Result", "Ok", Some p) -> V_ok (eval env p)
    | Variant ("Result", _, Some p) -> V_error (eval env p)
    | Variant (n, v, _) -> V_enum (n, v)
    | Try inner -> ( match eval env inner with V_ok v -> v | V_error er -> raise (Tried er) | _ -> failwith "try")
    | Match (scrutinee, arms) -> (
        let sv = eval env scrutinee in
        let matches a =
          match (a.pattern, sv) with
          | P_variant (_, "Ok"), V_ok _ | P_variant (_, "Error"), V_error _ -> true
          | P_variant (_, "True"), V_bool true | P_variant (_, "False"), V_bool false -> true
          | P_variant (_, "Some"), V_some _ | P_variant (_, "None"), V_none -> true
          | P_variant (n, v), V_enum (n', v') -> v = v' && (n = n' || not (Hashtbl.mem u.enums n))
          | P_type "Error", (V_record _ | V_builtin_error _ | V_message_error _) -> true
          | P_type n, (V_record _ | V_builtin_error _ | V_message_error _ | V_enum _) ->
              let leaves = type_leaves u (resolve u { tname = n; targs = []; tpos = a.arm_pos; tfunc = None }) in
              List.mem (type_name sv) (if leaves = [] then [ n ] else leaves)
          | _ -> false
        in
        let a = match List.find_opt matches arms with Some a -> a | None -> failwith "no arm matched" in
        let env =
          match (a.binding, sv) with
          | None, _ -> env
          | Some (b, _, _), (V_ok v | V_error v | V_some v) -> (b, v) :: env
          | Some _, _ -> failwith "a name for a variant that holds nothing"
        in
        match a.body with Value b -> eval env b | Block (stmts, _) -> block env stmts)
  and joined = function
    | V_task c ->
        if c.task_result = None then Effect.perform (Wait (Joined c));
        Option.get c.task_result
    | _ -> failwith "await of a task"
  and record name given =
    match Hashtbl.find_opt u.fields_of name with
    | Some fields -> V_record (name, List.map (fun (f, _) -> (f, lookup given f)) fields)
    | None -> V_record (name, given)
  and block env = function
    | [] -> failwith "a block without yield"
    | Yield (_, e) :: _ -> eval env e
    | Return (_, { desc = Again inner; _ }) :: _ -> (
        (* The next round's values are all known before it starts. *)
        let values args = List.map (fun a -> (a.arg_name, eval env a.value)) args in
        match (match inner.desc with Await c -> c | _ -> inner).desc with
        | Method (r, _, args) ->
            let rv = eval env r in
            raise (Again_round (Some rv, values args))
        | Static (_, _, args) | Static_of (_, _, Some args) -> raise (Again_round (None, values args))
        | _ -> failwith "again on another function")
    | Return (_, e) :: _ -> raise (Returned (eval env e))
    | Variable (_, n, _, _, e) :: rest -> block ((n, eval env e) :: env) rest
    | Expr_stmt e :: rest ->
        ignore (eval env e);
        block env rest
  (* A function written with return again runs as a loop: each round starts from the
     values the last one gave, so the rounds do not pile up. *)
  and run f env =
    let env = ref env and result = ref None in
    while Option.is_none !result do
      match run_body f.body !env with
      | v -> result := Some v
      | exception Again_round (rv, av) ->
          env := (match (rv, f.owner) with Some v, Receiver (r, _, _) -> (r, v) :: av | _ -> av);
          if f.is_async then stop_point ()
    done;
    Option.get !result
  and run_body body env = try ignore (block env body); failwith "a function without return" with Returned v -> v | Tried er -> V_error er
  (* A function of a type, or a contract's, run for the type the value really is. *)
  and call_method n m rv av =
    match Hashtbl.find_opt c.methods_tbl (n, m) with
    | Some (f, _, _) ->
        let r = match f.owner with Receiver (r, _, _) -> r | _ -> failwith "receiver" in
        run f ((r, rv) :: av)
    | None -> failwith (sprintf "%s has no function %s" n m)
  (* An anonymous function, given its values by name. *)
  and apply_named fn av =
    match fn with
    | V_lambda (l, cenv) -> run_body l.l_body (List.map (fun (n, _, _) -> (n, lookup av n)) l.l_params @ cenv)
    | _ -> failwith "not a function"
  and apply fn inputs =
    match fn with
    | V_lambda (l, cenv) -> run_body l.l_body (List.map2 (fun (n, _, _) v -> (n, v)) l.l_params inputs @ cenv)
    | _ -> failwith "not a function"
  (* Files and folders, on the disk, or in the playground in memory. *)
  and file_method rv m av =
    let text n = match lookup av n with V_string s -> s | _ -> failwith m in
    let done_ = function Ok () -> V_ok V_nothing | Error name -> error name in
    match (rv, m) with
    | V_file p, "content" -> (
        match fs_read p with
        | Ok s when String.is_valid_utf_8 s && not (String.contains s '\000') -> V_ok (V_string s)
        | Ok _ -> error "NotUtf8TextError"
        | Error name -> error name)
    | V_file p, "bytes" -> ( match fs_read p with Ok s -> V_ok (V_bytes s) | Error name -> error name)
    | V_file p, "create" -> done_ (fs_create p (text "content"))
    | V_file p, "overwrite" -> done_ (fs_write p [ Open_trunc ] (text "content"))
    | V_file p, "append" -> done_ (fs_write p [ Open_append ] (text "content"))
    | V_file p, "exists" -> V_bool (Sys.file_exists p && not (fs_is_directory p))
    | V_file p, "copy" -> ( match lookup av "to" with V_file q -> done_ (fs_copy p q) | _ -> failwith m)
    | V_file p, "move" -> ( match lookup av "to" with V_file q -> done_ (fs_move p q) | _ -> failwith m)
    | V_file p, "size" -> ( match fs_size p with Ok n -> V_ok (V_quantity ("FileSize", n, "Bytes")) | Error name -> error name)
    | V_file p, "delete" -> done_ (fs_delete p)
    | V_directory p, "files" -> (
        match fs_files p (lookup av "recursive" = V_bool true) with
        | Ok l -> V_ok (V_list (List.map (fun f -> V_file f) l))
        | Error name -> error name)
    | V_directory p, "exists" -> V_bool (fs_is_directory p)
    | V_directory p, "create" -> done_ (fs_create_directory p (lookup av "parents" = V_bool true))
    | V_directory p, "delete" -> done_ (fs_delete_directory p)
    | V_line_reader (p, offset), "next" -> (
        match fs_read_line p offset with
        | Ok None -> V_ok V_none
        | Ok (Some (line, next)) when String.is_valid_utf_8 line && not (String.contains line '\000') ->
            V_ok (V_some (V_line (line, p, next)))
        | Ok (Some _) -> error "NotUtf8TextError"
        | Error name -> error name)
    | V_file p, "writer" -> ( match fs_writer p with Ok oc -> V_ok (V_file_writer oc) | Error name -> error name)
    | V_file_writer oc, "append_line" -> done_ (fs_append_line oc (text "line"))
    | V_input_reader node, "next" -> (
        if node.state = Unread then wait_for Input_line;
        if node.state = Unread then
          node.state <-
            (match read_input_line () with
             | Ok None -> Ended
             | Ok (Some line) -> Read (line, { state = Unread })
             | Error name -> Failed name);
        match node.state with
        | Read (line, next) -> V_ok (V_some (V_input_line (line, next)))
        | Ended | Unread -> V_ok V_none
        | Failed name -> error name)
    | _ -> failwith (sprintf "the built-in function %s" m)
  and builtin_value rv m av =
    try builtin_method rv m av with Give_up -> failwith (sprintf "the built-in function %s" m)
  and list_method e recv items m av =
    let arg n = lookup av n in
    match m with
    | "length" -> V_int (Int64.of_int (List.length items))
    | "is_empty" -> V_bool (items = [])
    | "get" -> (
        match arg "index" with
        | V_int i when i >= 0L && i < Int64.of_int (List.length items) -> V_some (List.nth items (Int64.to_int i))
        | _ -> V_none)
    | "first" -> ( match items with x :: _ -> V_some x | [] -> V_none)
    | "last" -> ( match List.rev items with x :: _ -> V_some x | [] -> V_none)
    | "find" -> ( match List.find_opt (fun x -> apply (arg "with") [ x ] = V_bool true) items with Some x -> V_some x | None -> V_none)
    | "append" -> V_list (items @ [ arg "value" ])
    | "join" -> (
        match arg "separator" with
        | V_string sep -> V_string (String.concat sep (List.map (function V_string x -> x | _ -> failwith "join") items))
        | _ -> failwith "join")
    | "to_path" -> path_from_values items
    | "sum" ->
        let step total item =
          match (total, item) with
          | V_ok (V_int a), V_int b -> ( match checked_add a b with Some x -> V_ok (V_int x) | None -> error "OverflowError")
          | V_ok (V_float a), V_float b ->
              let x = a +. b in
              if Float.is_finite x then V_ok (V_float (if x = 0.0 then 0.0 else x)) else error "OverflowError"
          | V_ok (V_decimal (da, sa)), V_decimal (db, sb) -> (
              match decimal_add checked_add (da, sa) (db, sb) with Some (d, s) -> V_ok (V_decimal (d, s)) | None -> error "OverflowError")
          | (V_error _ as er), _ -> er
          | _ -> failwith "sum"
        in
        let start =
          match ty_of recv with
          | T_list T_float -> V_ok (V_float 0.0)
          | T_list T_decimal -> V_ok (V_decimal (0L, 0))
          | _ -> V_ok (V_int 0L)
        in
        List.fold_left step start items
    | "map" -> V_list (List.map (fun x -> apply (arg "with") [ x ]) items)
    | "filter" -> V_list (List.filter (fun x -> apply (arg "with") [ x ] = V_bool true) items)
    | "aggregate" ->
        let f = arg "with" in
        (* A total that can fail starts as Result.Ok(start), and stops at the first error. *)
        let fallible = match e.ty with Some (T_result _ | T_async (T_result _)) -> true | _ -> false in
        if fallible then
          List.fold_left
            (fun total x -> match total with V_ok t -> apply f [ x; t ] | er -> er)
            (V_ok (arg "start")) items
        else List.fold_left (fun t x -> apply f [ x; t ]) (arg "start") items
    | "unique" -> V_list (List.rev (List.fold_left (fun acc x -> if List.exists (same x) acc then acc else x :: acc) [] items))
    | "to_set" ->
        let rec go acc = function
          | [] -> V_ok (V_set (List.rev acc))
          | x :: rest -> if List.exists (same x) acc then error "DuplicateValueError" else go (x :: acc) rest
        in
        go [] items
    | "to_map" ->
        let rec go acc = function
          | [] -> V_ok (V_map (List.rev acc))
          | en :: rest ->
              let k = field en "key" in
              if find_key acc k <> None then error "DuplicateKeyError" else go ((k, field en "value") :: acc) rest
        in
        go [] items
    | _ -> failwith ("List has no " ^ m)
  and map_method entries m av =
    let arg n = lookup av n in
    match m with
    | "length" -> V_int (Int64.of_int (List.length entries))
    | "is_empty" -> V_bool (entries = [])
    | "get" -> ( match find_key entries (arg "key") with Some (_, v) -> V_some v | None -> V_none)
    | "has" -> V_bool (find_key entries (arg "key") <> None)
    | "with" ->
        let k = arg "key" and v = arg "value" in
        if find_key entries k <> None then V_map (List.map (fun (k', w) -> if same k k' then (k', v) else (k', w)) entries)
        else V_map (entries @ [ (k, v) ])
    | "without" -> V_map (List.filter (fun (k', _) -> not (same (arg "key") k')) entries)
    | "keys" -> V_list (List.map fst entries)
    | "values" -> V_list (List.map snd entries)
    | "entries" -> V_list (List.map (fun (k, v) -> V_record ("Entry", [ ("key", k); ("value", v) ])) entries)
    | _ -> failwith ("Map has no " ^ m)
  and set_method items m av =
    let arg n = lookup av n in
    let has l x = List.exists (same x) l in
    let other () = match arg "value" with V_set l -> l | _ -> failwith "set" in
    match m with
    | "length" -> V_int (Int64.of_int (List.length items))
    | "is_empty" -> V_bool (items = [])
    | "has" -> V_bool (has items (arg "value"))
    | "with" -> let x = arg "value" in V_set (if has items x then items else items @ [ x ])
    | "without" -> V_set (List.filter (fun y -> not (same (arg "value") y)) items)
    | "union" -> V_set (items @ List.filter (fun y -> not (has items y)) (other ()))
    | "intersection" -> let o = other () in V_set (List.filter (has o) items)
    | "difference" -> let o = other () in V_set (List.filter (fun y -> not (has o y)) items)
    | "values" -> V_list items
    | _ -> failwith ("Set has no " ^ m)
  in
  let code = ref None in
  clear_tasks ();
  start_task (fun () ->
      code :=
        Some
          (match block [] prog.main with
           | V_int n -> Int64.to_int n
           | _ -> failwith "the program gave no exit code"
           | exception Returned (V_int n) -> Int64.to_int n));
  code

(* vexc --run: runs a program until its tasks ended, waiting with select(2), and gives its
   exit code. *)
let interpret (prog : program) (c : checked) ~(print : string -> unit) : int =
  (* SIGINT, SIGTERM and SIGHUP stop the program, unless ignored when it started; the
     first one puts them back to their default action, so a second one ends it at once. *)
  let signals = [ (Sys.sigint, 2); (Sys.sigterm, 15); (Sys.sighup, 1) ] in
  let caught = ref [] in
  let on_signal number _ =
    List.iter (fun s -> Sys.set_signal s Sys.Signal_default) !caught;
    if !draining > 0 then signal_pending := number else stop_signal := number
  in
  List.iter
    (fun (s, number) ->
      match Sys.signal s (Sys.Signal_handle (on_signal number)) with
      | Sys.Signal_ignore -> Sys.set_signal s Sys.Signal_ignore
      | _ -> caught := s :: !caught)
    signals;
  (* Writing to a closed pipe is an error the program sees, instead of a signal ending it. *)
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  hold_standard_files ();
  let code = start_program prog c ~print in
  let rec go () = match run_tasks () with [] -> () | waits -> native_block waits; go () in
  go ();
  (* Stopped: it ends by the signal itself, as shells expect. *)
  if !stop_signal <> 0 then begin
    let s, number = List.find (fun (_, n) -> n = !stop_signal) signals in
    Sys.set_signal s Sys.Signal_default;
    Unix.kill (Unix.getpid ()) s;
    exit (128 + number)
  end;
  match !code with
  | Some n -> n
  | None ->
      (* Like a compiled program: every task left waits, and none can go on. *)
      prerr_string "vex: every task waits, and none can go on.\n";
      1

(* ---------- Formatting ---------- *)

(* Every program has one layout, the one vexc --format writes, and a file in another
   layout does not compile. The parser ignores line breaks, so the formatter works on
   tokens: it chooses where lines break, how they are indented and how tokens are spaced,
   and never changes a token, except a comma left before a closing bracket.

   - Lines that obviously continue are joined: after =, ->, :, ., a keyword, or before
     =, ->, :, ",", {, (, <, >. A chain of calls may put each ".call(...)" on its own
     line, one level further.
   - ( and [ hold their items on one line, or one per line when a line break follows
     the opener; the closer is then alone on its line.
   - A { ... } block with a line break inside is written over several lines, with no
     blank line after { or before }.
   - Four spaces per level; at most one blank line in a row; none at the top of the file.
   - The imports come first: from vex, sorted, then from the project, sorted. *)

type fkind = F_word | F_text | F_sym | F_comment | F_multi (* a multi-line text: its lines, without margin *)
type ftok = { ftext : string; fkind : fkind; mutable nl : int (* line breaks before: 0, 1, or 2 for a blank line *); mutable gone : bool }

let format_tokens (src : string) : ftok array =
  let n = String.length src in
  let toks = ref [] and breaks = ref 0 and i = ref 0 in
  let push ftext fkind =
    toks := { ftext; fkind; nl = min !breaks 2; gone = false } :: !toks;
    breaks := 0
  in
  while !i < n do
    let c = src.[!i] in
    let start = !i in
    if c = '\n' then (incr breaks; incr i)
    else if c = ' ' || c = '\t' || c = '\r' then incr i
    else if c = '/' && !i + 1 < n && src.[!i + 1] = '/' then begin
      while !i < n && src.[!i] <> '\n' do incr i done;
      let text = String.sub src start (!i - start) in
      let len = ref (String.length text) in
      while !len > 0 && (text.[!len - 1] = ' ' || text.[!len - 1] = '\t' || text.[!len - 1] = '\r') do decr len done;
      push (String.sub text 0 !len) F_comment
    end
    else if c = '"' && !i + 2 < n && src.[!i + 1] = '"' && src.[!i + 2] = '"' then begin
      (* The lexer checked it: its lines, then the closing triple quote that sets the margin. *)
      let rec lines acc from =
        let stop = match String.index_from_opt src from '\n' with Some e -> e | None -> n in
        let k = ref from in
        while !k < stop && src.[!k] = ' ' do incr k done;
        if !k + 2 < stop && src.[!k] = '"' && src.[!k + 1] = '"' && src.[!k + 2] = '"' then (List.rev acc, !k - from, !k + 3)
        else lines (String.sub src from (stop - from) :: acc) (stop + 1)
      in
      let content, margin, after = lines [] (!i + 4) in
      let strip l = if String.trim l = "" then "" else String.sub l margin (String.length l - margin) in
      i := after;
      push (String.concat "\n" (List.map strip content) ^ (if content = [] then "" else "\n")) F_multi
    end
    else if c = '"' then begin
      incr i;
      while !i < n && src.[!i] <> '"' && src.[!i] <> '\n' do incr i done;
      if !i < n && src.[!i] = '"' then incr i;
      push (String.sub src start (!i - start)) F_text
    end
    else if c = '-' && !i + 1 < n && src.[!i + 1] = '>' then (i := !i + 2; push "->" F_sym)
    else if is_digit c || (c = '-' && !i + 1 < n && is_digit src.[!i + 1]) then begin
      (* The lexer checked where each '_' is; they are kept as written. *)
      let digits () = while !i < n && (is_digit src.[!i] || src.[!i] = '_') do incr i done in
      incr i;
      digits ();
      if !i + 1 < n && src.[!i] = '.' && is_digit src.[!i + 1] then begin
        incr i;
        digits ()
      end;
      push (String.sub src start (!i - start)) F_word
    end
    else if is_letter c then begin
      while !i < n && (is_letter src.[!i] || is_digit src.[!i]) do incr i done;
      push (String.sub src start (!i - start)) F_word
    end
    else (incr i; push (String.make 1 c) F_sym)
  done;
  Array.of_list (List.rev !toks)

(* Spaces per level. The README writes its examples with 2: its checker doubles them. *)
let indent_size = 4

let format_source (src : string) : string =
  let toks = format_tokens src in
  let count = Array.length toks in
  let is t s = t.fkind = F_sym && t.ftext = s in
  let comment t = t.fkind = F_comment in
  (* Lines that obviously continue. *)
  let continues_after = [ "="; "->"; ":"; "."; "<"; "|" ] and continues_before = [ "="; "->"; ":"; ","; "{"; "("; "<"; ">" ] in
  for k = 1 to count - 1 do
    let a = toks.(k - 1) and b = toks.(k) in
    if b.nl > 0 && (not (comment a)) && not (comment b) then
      if (a.fkind = F_sym && List.mem a.ftext continues_after)
         || (a.fkind = F_word && List.mem a.ftext keywords && not (k >= 2 && is toks.(k - 2) "."))
         || (b.fkind = F_sym && List.mem b.ftext continues_before)
      then b.nl <- 0
  done;
  (* Groups: each bracket's tokens at its own level, then the brackets inside. *)
  let closer_of = function "(" -> ")" | "[" -> "]" | "{" -> "}" | _ -> "" in
  (* Blank lines between the statements of a block, or of the file: statements of one
     kind (variable, try, other calls) on one line each stay together; a blank line
     comes between kinds, around a statement over several lines, before return and
     yield, and around declarations. A comment goes with the statement below it, with a
     blank line above it. *)
  let pad_statements (level : int list) (stop : int) =
    let starts = List.filter (fun k -> toks.(k).nl > 0 && not (is toks.(k) ".")) level in
    let starts = match level with first :: _ when not (List.mem first starts) -> first :: starts | _ -> starts in
    (* Statements: the comments above them, their first token, and where the next begins. *)
    let rec gather acc comments = function
      | k :: rest when comment toks.(k) -> gather acc (k :: comments) rest
      | k :: rest ->
          let first = match List.rev comments with c :: _ -> c | [] -> k in
          gather ((first, k, List.rev comments) :: acc) [] rest
      | [] -> List.rev acc
    in
    let statements = gather [] [] starts in
    let kind k =
      let t = toks.(k) in
      if t.fkind <> F_word then "call"
      else
        match t.ftext with
        | "variable" -> "variable"
        | "try" -> "try"
        | "return" | "yield" -> "return"
        | "from" | "import" -> "import"
        | "platform" | "module" -> "header"
        | "type" | "union" | "enumerable" | "contract" | "function" | "async" -> "declaration"
        | _ -> "call"
    in
    let rec walk = function
      | (first, k, comments) :: ((next_first, _, _) :: _ as rest) ->
          let multi = ref false in
          for i = k to next_first - 1 do
            if (i > k && toks.(i).nl > 0 && not toks.(i).gone) || toks.(i).fkind = F_multi then multi := true
          done;
          List.iteri (fun i c -> if i > 0 then toks.(c).nl <- 1) comments;
          if comments <> [] then toks.(k).nl <- 1;
          ((first, kind k, !multi, comments <> []) :: walk rest)
      | [ (first, k, comments) ] ->
          let multi = ref false in
          for i = k to stop - 1 do
            if (i > k && toks.(i).nl > 0 && not toks.(i).gone) || toks.(i).fkind = F_multi then multi := true
          done;
          List.iteri (fun i c -> if i > 0 then toks.(c).nl <- 1) comments;
          if comments <> [] then toks.(k).nl <- 1;
          [ (first, kind k, !multi, comments <> []) ]
      | [] -> []
    in
    let rec pairs = function
      | (_, ka, ma, _) :: (((first, kb, mb, commented) :: _) as rest) ->
          if ka <> "import" && kb <> "import" then
            toks.(first).nl <-
              (if ka <> kb || ma || mb || commented || kb = "return" || kb = "declaration" then 2 else 1);
          pairs rest
      | _ -> ()
    in
    pairs (walk statements)
  in
  (* A block of statements, not of arms, fields, members or promises. *)
  let statement_block opener_index level =
    let rec line_start k = if k = 0 || toks.(k).nl > 0 then k else line_start (k - 1) in
    let head = toks.(line_start opener_index) in
    (not (head.fkind = F_word && List.mem head.ftext [ "type"; "union"; "enumerable"; "contract" ]))
    && (not (List.exists (fun k -> is toks.(k) "->") level))
    && not (List.exists (fun k -> toks.(k).nl > 0 && k + 1 < count && is toks.(k + 1) "=") level)
  in
  let rec group opener k =
    (* k is the first token after the opener; gives the closer's index and the tokens of this level. *)
    let opener_at = k - 1 in
    let close = closer_of opener in
    let level = ref [] and k = ref k in
    while !k < count && not (is toks.(!k) close && not toks.(!k).gone) do
      let t = toks.(!k) in
      level := !k :: !level;
      if t.fkind = F_sym && closer_of t.ftext <> "" then k := group t.ftext (!k + 1) + 1 else incr k
    done;
    let level = List.rev !level and j = !k in
    if j < count then begin
      let at k = toks.(k) in
      if opener = "{" then begin
        let broken = j < count && (at j).nl > 0 || List.exists (fun k -> (at k).nl > 0) level in
        if level = [] then (at j).nl <- 0
        else if broken then begin
          List.iteri (fun idx k -> if idx = 0 then (at k).nl <- 1) level;
          (at j).nl <- 1;
          if statement_block opener_at level then begin
            pad_statements level j;
            (at (List.hd level)).nl <- 1
          end
        end
        else (List.iter (fun k -> (at k).nl <- 0) level; (at j).nl <- 0)
      end
      else begin
        (* A comma left before the closer goes. *)
        let level =
          match List.rev level with
          | last :: rest when is (at last) "," -> (at last).gone <- true; List.rev rest
          | _ -> level
        in
        let broken = (match level with first :: _ -> (at first).nl > 0 | [] -> false) || List.exists (fun k -> comment (at k)) level in
        if level = [] then (at j).nl <- 0
        else if broken then begin
          let prev = ref None in
          List.iter
            (fun k ->
              (at k).nl <-
                (match !prev with
                 | None -> 1
                 | Some p when is (at p) "," || comment (at p) || comment (at k) -> 1
                 | Some _ -> 0);
              prev := Some k)
            level;
          (at j).nl <- 1
        end
        else (List.iter (fun k -> (at k).nl <- 0) level; (at j).nl <- 0)
      end
    end;
    j
  in
  (* The top level: groups, and no blank line at the top. *)
  let k = ref 0 and top = ref [] in
  while !k < count do
    let t = toks.(!k) in
    top := !k :: !top;
    if t.fkind = F_sym && closer_of t.ftext <> "" then k := group t.ftext (!k + 1) + 1 else incr k
  done;
  pad_statements (List.rev !top) count;
  if count > 0 then toks.(0).nl <- 0;
  (* Lines of tokens, then spaces between them. *)
  let toks = List.filter (fun t -> not t.gone) (Array.to_list toks) in
  let space before a b =
    let s x = a.fkind = F_sym && a.ftext = x and s' x = b.fkind = F_sym && b.ftext = x in
    if s' "," then ""
    else if s "(" || s "[" then ""
    else if s' ")" || s' "]" then ""
    else if s "." || s' "." then ""
    else if s' ":" then ""
    else if s "<" || s' "<" || s' ">" then ""
    else if s' "(" then
      if s ">" || s ")" then ""
      else if a.fkind = F_word && List.mem a.ftext keywords && not (match before with Some p -> p.fkind = F_sym && p.ftext = "." | None -> false) then " "
      else if a.fkind = F_word then ""
      else " "
    else if s "{" && s' "}" then ""
    else " "
  in
  let lines = ref [] and current = ref [] in
  let blank_before = ref [] in
  List.iter
    (fun t ->
      if t.nl > 0 && !current <> [] then begin
        lines := List.rev !current :: !lines;
        blank_before := (t.nl > 1) :: !blank_before;
        current := []
      end
      else if !current = [] then blank_before := false :: !blank_before;
      current := t :: !current)
    toks;
  if !current <> [] then lines := List.rev !current :: !lines;
  let lines = List.rev !lines and blanks = List.rev !blank_before in
  (* Indentation: one level per bracket left open, counted from the line that opened it. *)
  let stack = ref [] in
  let rendered =
    List.map2
      (fun line blank ->
        let indent =
          match (line, !stack) with
          | first :: _, top :: _ when first.fkind = F_sym && List.mem first.ftext [ ")"; "]"; "}" ] -> top
          | _, top :: _ -> top + indent_size
          | _, [] -> 0
        in
        (* A chain of calls, one per line, goes one level further. *)
        let indent = match line with first :: _ when first.fkind = F_sym && first.ftext = "." -> indent + indent_size | _ -> indent in
        List.iter
          (fun t ->
            if t.fkind = F_sym then
              if closer_of t.ftext <> "" then stack := indent :: !stack
              else if List.mem t.ftext [ ")"; "]"; "}" ] then (match !stack with _ :: r -> stack := r | [] -> ()))
          line;
        let b = Buffer.create 80 in
        Buffer.add_string b (String.make indent ' ');
        (* A multi-line text goes one level further than its line. *)
        let text t =
          if t.fkind <> F_multi then t.ftext
          else
            let margin = String.make (indent + indent_size) ' ' in
            let body = if t.ftext = "" then [] else String.split_on_char '\n' (String.sub t.ftext 0 (String.length t.ftext - 1)) in
            "\"\"\"\n" ^ String.concat "" (List.map (fun l -> (if l = "" then "" else margin ^ l) ^ "\n") body) ^ margin ^ "\"\"\""
        in
        let rec emit before = function
          | [] -> ()
          | [ t ] -> Buffer.add_string b (text t)
          | a :: (c :: _ as rest) ->
              Buffer.add_string b (text a);
              Buffer.add_string b (space before a c);
              emit (Some a) rest
        in
        emit None line;
        (blank, Buffer.contents b))
      lines blanks
  in
  (* Imports: from vex first, then from the project, each sorted. *)
  let import_of (_, l) =
    match String.split_on_char ' ' l with [ "from"; m; "import"; name ] -> Some (m, name) | _ -> None
  in
  let rec split_imports acc = function
    | x :: rest when import_of x <> None -> split_imports (x :: acc) rest
    | rest -> (List.rev acc, rest)
  in
  let rec place before = function
    | x :: rest when import_of x = None -> place (x :: before) rest
    | rest -> (List.rev before, rest)
  in
  let head, rest = place [] rendered in
  let imports, after = split_imports [] rest in
  let rendered =
    if imports = [] then rendered
    else
      let pairs = List.sort_uniq compare (List.filter_map import_of imports) in
      let vex, project = List.partition (fun (m, _) -> m = "vex") pairs in
      let line blank (m, n) = (blank, sprintf "from %s import %s" m n) in
      (* A blank line before the imports, between both kinds, and after them. *)
      (* A comment just above the imports stays with them. *)
      let header = match List.rev head with (_, l) :: _ -> not (String.length (String.trim l) >= 2 && String.sub (String.trim l) 0 2 = "//") | [] -> false in
      let vex = List.mapi (fun i p -> line (i = 0 && (header || (head <> [] && fst (List.hd imports)))) p) vex in
      let project = List.mapi (fun i p -> line (i = 0 && (vex <> [] || header)) p) project in
      let after = match after with (_, l) :: rest -> (true, l) :: rest | [] -> [] in
      head @ vex @ project @ after
  in
  String.concat "" (List.map (fun (blank, l) -> (if blank then "\n" else "") ^ l ^ "\n") rendered)

(* The tokens a file means, without positions: formatting must keep them, apart from a
   comma before a closing bracket. *)
let meaning (file : string) (src : string) : string list =
  let key = function
    | Ident s -> "w " ^ s
    | Text_lit parts ->
        "t " ^ String.concat "" (List.map (function Lit s -> s | Interp it -> "${" ^ String.concat "." (it.var :: it.fields) ^ "}") parts)
    | Int_lit v -> "i " ^ Int64.to_string v
    | Float_lit (_, s) -> "f " ^ s
    | Sym s -> "s " ^ s
    | Eof -> "eof"
  in
  let saved = !todos in
  let toks = Array.to_list (Array.map (fun (t, _) -> key t) (lex file src)) in
  todos := saved;
  let rec drop = function
    | "s ," :: (("s )" | "s ]") :: _ as rest) -> drop rest
    | x :: rest -> x :: drop rest
    | [] -> []
  in
  (* Imports may be sorted: their order means nothing. *)
  let rec imports found rest = function
    | "w from" :: tail ->
        let rec take acc = function
          | "w import" :: name :: tail -> (String.concat " " (List.rev (name :: "w import" :: acc)), tail)
          | x :: tail -> take (x :: acc) tail
          | [] -> (String.concat " " (List.rev acc), [])
        in
        let one, tail = take [ "w from" ] tail in
        imports (one :: found) rest tail
    | x :: tail -> imports found (x :: rest) tail
    | [] -> List.sort compare found @ List.rev rest
  in
  imports [] [] (drop toks)

(* The file in its one layout, or the source itself when formatting would change its
   meaning, which never happens unless the formatter is wrong. *)
let formatted (file : string) (src : string) : string =
  let out = format_source src in
  if meaning file out = meaning file src then out
  else fail (whole_line file src 1) "The formatter could not rewrite this file without changing it. Please report it."

(* The first line where the file differs from its layout, and what changes there. *)
let first_difference (src : string) (out : string) : int * string =
  let a = String.split_on_char '\n' src and b = String.split_on_char '\n' out in
  let blank s = String.trim s = "" in
  let rec go i a b =
    match (a, b) with
    | x :: ra, y :: rb when x = y -> go (i + 1) ra rb
    | x :: _, y :: _ when blank x && not (blank y) -> (i, "This blank line would be gone.")
    | _ :: _, y :: _ when blank y -> (i, "A blank line would come before this one.")
    | _, y :: _ -> (i, "This line would read:\n" ^ y)
    | _, [] -> (i, "This line would be gone.")
  in
  go 1 a b

let not_formatted file src line change how =
  fail (whole_line file src line) (sprintf "This file is not formatted: %s.\n%s" how change)

(* ---------- Driver ---------- *)

(* Every file the last load read is in its one layout. *)
let check_layout (main_path : string) =
  List.iter
    (fun path ->
      recover () @@ fun () ->
      let src = read_file path in
      let out = formatted path src in
      if out <> src then
        let line, expected = first_difference src out in
        not_formatted path src line expected (sprintf "vexc --format %s rewrites it" main_path))
    !loaded_files

(* Every error of the program, then the files that are not formatted. *)
let compile (main_path : string) : string =
  let prog = load main_path in
  let code =
    recover None (fun () ->
        let c = check prog in
        evaluate_constructors prog c;
        Some (generate prog c))
  in
  (* Last: the layout. *)
  check_layout main_path;
  stop_on_errors_and_unused ();
  Option.get code

(* The errors, one after the other, then how many there are when there are several. *)
let print_errors (main_path : string) (found : (pos * string) list) =
  List.iteri
    (fun i ((pos : pos), msg) ->
      if i > 0 then prerr_newline ();
      eprintf "%s:%d:%d\n%s\n" (if pos.file = "" then main_path else pos.file) pos.line pos.col msg)
    found;
  match List.length found with n when n > 1 -> eprintf "\n%d errors.\n" n | _ -> ()

(* vexc --run main.vex: checks the program like vexc, then runs it without a C compiler.
   Only the layout is not checked, so a program can be tried before it is formatted:
   compiling still refuses it until it is. *)
let run_file (main_path : string) =
  match
    let prog = load main_path in
    let checked =
      recover None (fun () ->
          let c = check prog in
          evaluate_constructors prog c;
          Some c)
    in
    stop_on_errors_and_unused ();
    (prog, Option.get checked)
  with
  | exception Compile_error (pos, msg) ->
      print_errors main_path [ (pos, msg) ];
      exit 1
  | exception Compile_errors found ->
      print_errors main_path found;
      exit 1
  | exception Sys_error msg ->
      prerr_endline msg;
      exit 1
  | prog, c -> (
      match interpret prog c ~print:write_output with
      | code -> exit code
      | exception Stack_overflow ->
          prerr_endline "The program called itself too deeply, and stopped.";
          exit 2)

(* vexc --format main.vex: rewrites the program and the files it imports in their one
   layout. Each file must read as Vex, but not compile yet. *)
let format_files (main_path : string) =
  try
    ignore (load main_path);
    let changed =
      List.filter
        (fun path ->
          let src = read_file path in
          let out = formatted path src in
          if out <> src then begin
            let oc = open_out_bin path in
            output_string oc out;
            close_out oc;
            true
          end
          else false)
        !loaded_files
    in
    (match changed with
     | [] -> print_endline "Already formatted."
     | l -> List.iter (fun p -> printf "Formatted %s\n" p) l);
    exit 0
  with
  | Compile_error (pos, msg) ->
      print_errors main_path [ (pos, msg) ];
      exit 1
  | Compile_errors found ->
      print_errors main_path found;
      exit 1
  | Sys_error msg ->
      prerr_endline msg;
      exit 1

(* The playground checks one file in the browser, where there is no folder to import
   from and no C compiler: it gives the generated C, or the first error. The Run button
   checks with ~layout:false, like vexc --run. *)
let check_source ?(layout = true) (name : string) (src : string) : (string, (pos * string) list) result =
  try
    todos := [];
    errors := [];
    unused_names := [];
    let main = parse (lex name src) in
    if main.platform = "" then
      fail main.platform_pos "The playground checks a program, so the file starts with: platform console";
    List.iter
      (fun (m, _, ipos) ->
        if m <> "vex" then
          fail ipos (sprintf "The playground checks one file, so it only imports from vex, not from %s." m))
      main.imports;
    let owner = Hashtbl.create 16 in
    List.iter (fun n -> Hashtbl.replace owner n main) (declared_names main);
    check_file_names main owner;
    if !errors <> [] then stop_on_errors_and_unused ();
    let main = with_websockets main in
    let code =
      recover None (fun () ->
          let c = check main in
          evaluate_constructors main c;
          Some (generate main c))
    in
    if layout then
      recover () (fun () ->
          let out = formatted name src in
          if out <> src then begin
            let line, expected = first_difference src out in
            not_formatted name src line expected "press Format to rewrite it"
          end);
    stop_on_errors_and_unused ();
    Ok (Option.get code)
  with
  | Compile_error (pos, msg) -> Error [ (pos, msg) ]
  | Compile_errors found -> Error found
  | Stack_overflow -> Error [ (no_pos, "This program is nested too deeply for the compiler.") ]
  | e -> Error [ (no_pos, "The compiler failed unexpectedly: " ^ Printexc.to_string e) ]

(* The playground's Run button. The program runs as tasks, like with vexc --run, but the
   page is never blocked: run_step runs them until they all wait or ended, or until they
   ran for a few milliseconds, then gives the page back with what to do next. *)
type run_session = {
  out : Buffer.t;  (* printed since the page last took it *)
  lines : string Queue.t;  (* lines of input the page gave, not read yet *)
  mutable input_ended : bool;
  mutable code : int option ref;
}

type run_step =
  | Finished of int  (* the exit code *)
  | Stopped of string  (* why it stopped *)
  | Needs_input  (* waits for a line, or the end of the input *)
  | Resume_in of float  (* seconds after which run_step goes on *)

let run_start (name : string) (src : string) : (run_session, (pos * string) list) result =
  match check_source ~layout:false name src with
  | Error e -> Error e
  | Ok _ ->
      let main = with_websockets (parse (lex name src)) in
      let c = check main in
      let session = { out = Buffer.create 256; lines = Queue.create (); input_ended = false; code = ref None } in
      let print line = Buffer.add_string session.out line; Buffer.add_char session.out '\n' in
      input_source := (fun () -> if Queue.is_empty session.lines then None else Some (Queue.pop session.lines));
      wait_ready :=
        (function
          | Input_line -> session.input_ended || not (Queue.is_empty session.lines)
          | Output -> true
          | Time t -> Unix.gettimeofday () >= t
          | Turn -> false
          | Joined c -> c.task_result <> None
          | Joined_until (c, t) -> c.task_result <> None || Unix.gettimeofday () >= t
          | Drained_until (n, t) -> !n = 0 || Unix.gettimeofday () >= t
          (* The playground stops a program before it waits on the network. *)
          | Socket _ | Wired _ | Parked _ -> false);
      (* A task computing for long gives the page a turn every 30 milliseconds. *)
      let turn_start = ref (Unix.gettimeofday ()) in
      on_steps :=
        (fun () ->
          if Unix.gettimeofday () -. !turn_start > 0.03 then begin
            Effect.perform (Wait Turn);
            turn_start := Unix.gettimeofday ()
          end);
      session.code <- start_program main c ~print;
      Ok session

(* What the program printed since the last call. *)
let run_output session =
  let text = Buffer.contents session.out in
  Buffer.clear session.out;
  text

(* A line typed in the page, or None for the end of the input. *)
let run_input session line =
  match line with Some l -> Queue.push l session.lines | None -> session.input_ended <- true

let run_step session : run_step =
  match run_tasks () with
  | [] -> ( match !(session.code) with Some n -> Finished n
      | None -> Stopped "Every task waits, and none can go on.")
  | waits ->
      if List.mem Turn waits then Resume_in 0.0
      else if List.mem Input_line waits then Needs_input
      else (
        match List.filter_map (function Time t -> Some t | _ -> None) waits with
        | t :: rest -> Resume_in (max 0.0 (List.fold_left min t rest -. Unix.gettimeofday ()))
        | [] -> Resume_in 0.0)
  | exception No_network ->
      clear_tasks ();
      Stopped no_network_message
  | exception Stack_overflow ->
      clear_tasks ();
      Stopped "The program called itself too deeply, and stopped."
  | exception e ->
      clear_tasks ();
      (* In the browser, a stack that runs out can show up as another exception. *)
      let text = String.lowercase_ascii (Printexc.to_string e) in
      let has s = let n = String.length s in let rec at i = i + n <= String.length text && (String.sub text i n = s || at (i + 1)) in at 0 in
      if has "stack overflow" || has "call stack" || has "too much recursion" then
        Stopped "The program called itself too deeply, and stopped."
      else Stopped ("The playground failed to run this program: " ^ Printexc.to_string e)

(* Stop: its tasks are dropped. *)
let run_stop () = clear_tasks ()

(* The playground's Format button: the program in its one layout, when it reads as Vex. *)
let format_playground (name : string) (src : string) : (string, (pos * string) list) result =
  try
    let saved = !todos in
    ignore (parse (lex name src));
    todos := saved;
    Ok (formatted name src)
  with Compile_error (pos, msg) -> Error [ (pos, msg) ]

(* vexc --todos [--fail] main.vex: lists the todos of the program and of the files it
   imports. With --fail, exits with 1 while any is left. *)
let list_todos file ~fail_if_any =
  try
    ignore (load file);
    stop_on_errors_and_unused ();
    let found = List.sort_uniq compare (List.map (fun ((p : pos), text) -> ((p.file, p.line), text)) !todos) in
    let width = List.fold_left (fun w ((f, l), _) -> max w (String.length (sprintf "%s:%d" f l))) 0 found in
    List.iter (fun ((f, l), text) -> printf "%-*s  %s\n" width (sprintf "%s:%d" f l) text) found;
    (match List.length found with
     | 0 -> print_endline "No todos left."
     | 1 -> print_endline "1 todo left."
     | n -> printf "%d todos left.\n" n);
    exit (if fail_if_any && found <> [] then 1 else 0)
  with
  | Compile_error (pos, msg) ->
      print_errors file [ (pos, msg) ];
      exit 2
  | Compile_errors found ->
      print_errors file found;
      exit 2
  | Sys_error msg ->
      prerr_endline msg;
      exit 2

(* ---------- Language server: vexc --lsp ----------

   The Language Server Protocol, over stdin and stdout, for any editor: each message is a
   "Content-Length: N" header, a blank line, then N bytes of JSON. The editor sends the
   text of the files it opens, as they are being typed; the server answers with every
   error of each file, and formats a file when asked. Nothing else may write to stdout. *)

type json = J_null | J_bool of bool | J_num of float | J_str of string | J_arr of json list | J_obj of (string * json) list

let json_parse (s : string) : json =
  let n = String.length s and i = ref 0 in
  let peek () = if !i < n then s.[!i] else '\000' in
  let ws () = while !i < n && (match s.[!i] with ' ' | '\t' | '\n' | '\r' -> true | _ -> false) do incr i done in
  let bad () = failwith "not JSON" in
  let expect c = ws (); if peek () <> c then bad (); incr i in
  let word w v = if !i + String.length w <= n && String.sub s !i (String.length w) = w then (i := !i + String.length w; v) else bad () in
  let hex4 () =
    if !i + 4 > n then bad ();
    let v = int_of_string ("0x" ^ String.sub s !i 4) in
    i := !i + 4;
    v
  in
  let text () =
    let b = Buffer.create 16 in
    let rec go () =
      if !i >= n then bad ();
      let c = s.[!i] in
      incr i;
      match c with
      | '"' -> Buffer.contents b
      | '\\' ->
          if !i >= n then bad ();
          let e = s.[!i] in
          incr i;
          (match e with
           | 'n' -> Buffer.add_char b '\n'
           | 't' -> Buffer.add_char b '\t'
           | 'r' -> Buffer.add_char b '\r'
           | 'b' -> Buffer.add_char b '\b'
           | 'f' -> Buffer.add_char b '\012'
           | 'u' ->
               let c = hex4 () in
               let c =
                 if c >= 0xD800 && c <= 0xDBFF && !i + 1 < n && s.[!i] = '\\' && s.[!i + 1] = 'u' then begin
                   i := !i + 2;
                   let low = hex4 () in
                   0x10000 + ((c - 0xD800) lsl 10) + (low - 0xDC00)
                 end
                 else c
               in
               Buffer.add_string b (utf8_encode c)
           | c -> Buffer.add_char b c);
          go ()
      | c -> Buffer.add_char b c; go ()
    in
    go ()
  in
  let rec value () =
    ws ();
    match peek () with
    | '{' ->
        incr i;
        ws ();
        if peek () = '}' then (incr i; J_obj [])
        else
          let rec fields acc =
            ws ();
            expect '"';
            let k = text () in
            expect ':';
            let v = value () in
            ws ();
            match peek () with
            | ',' -> incr i; fields ((k, v) :: acc)
            | '}' -> incr i; J_obj (List.rev ((k, v) :: acc))
            | _ -> bad ()
          in
          fields []
    | '[' ->
        incr i;
        ws ();
        if peek () = ']' then (incr i; J_arr [])
        else
          let rec items acc =
            let v = value () in
            ws ();
            match peek () with
            | ',' -> incr i; items (v :: acc)
            | ']' -> incr i; J_arr (List.rev (v :: acc))
            | _ -> bad ()
          in
          items []
    | '"' -> incr i; J_str (text ())
    | 't' -> word "true" (J_bool true)
    | 'f' -> word "false" (J_bool false)
    | 'n' -> word "null" J_null
    | _ ->
        let start = !i in
        while !i < n && String.contains "-+.eE0123456789" s.[!i] do incr i done;
        if !i = start then bad ();
        J_num (float_of_string (String.sub s start (!i - start)))
  in
  value ()

let rec json_text = function
  | J_null -> "null"
  | J_bool b -> if b then "true" else "false"
  | J_num f -> if Float.is_integer f then sprintf "%.0f" f else sprintf "%.17g" f
  | J_str s ->
      let b = Buffer.create (String.length s + 2) in
      Buffer.add_char b '"';
      String.iter
        (function
          | '"' -> Buffer.add_string b "\\\""
          | '\\' -> Buffer.add_string b "\\\\"
          | '\n' -> Buffer.add_string b "\\n"
          | '\r' -> Buffer.add_string b "\\r"
          | '\t' -> Buffer.add_string b "\\t"
          | c when Char.code c < 0x20 -> Buffer.add_string b (sprintf "\\u%04x" (Char.code c))
          | c -> Buffer.add_char b c)
        s;
      Buffer.add_char b '"';
      Buffer.contents b
  | J_arr l -> "[" ^ String.concat "," (List.map json_text l) ^ "]"
  | J_obj l -> "{" ^ String.concat "," (List.map (fun (k, v) -> json_text (J_str k) ^ ":" ^ json_text v) l) ^ "}"

let member k = function J_obj l -> Option.value ~default:J_null (List.assoc_opt k l) | _ -> J_null
let json_string = function J_str s -> s | _ -> ""
let num n = J_num (float_of_int n)

(* A message from the editor, or None when it closed stdin. *)
let lsp_read () : json option =
  let rec headers length =
    match input_line stdin with
    | exception End_of_file -> None
    | line ->
        let line = String.trim line in
        if line = "" then (match length with Some n -> Some n | None -> headers None)
        else
          match String.index_opt line ':' with
          | Some k when String.lowercase_ascii (String.sub line 0 k) = "content-length" ->
              headers (int_of_string_opt (String.trim (String.sub line (k + 1) (String.length line - k - 1))))
          | _ -> headers length
  in
  match headers None with
  | None -> None
  | Some n -> ( match really_input_string stdin n with s -> Some (try json_parse s with _ -> J_null) | exception End_of_file -> None)

let lsp_send (j : json) =
  let body = json_text j in
  printf "Content-Length: %d\r\n\r\n%s" (String.length body) body;
  flush stdout

(* "file:///a%20b/main.vex" is "/a b/main.vex", and back. *)
let path_of_uri uri =
  let s = if String.length uri >= 7 && String.sub uri 0 7 = "file://" then String.sub uri 7 (String.length uri - 7) else uri in
  let b = Buffer.create (String.length s) in
  let i = ref 0 in
  while !i < String.length s do
    (match s.[!i] with
     | '%' when !i + 2 < String.length s ->
         (match int_of_string_opt ("0x" ^ String.sub s (!i + 1) 2) with
          | Some c -> Buffer.add_char b (Char.chr c); i := !i + 2
          | None -> Buffer.add_char b '%')
     | c -> Buffer.add_char b c);
    incr i
  done;
  normalize_path (Buffer.contents b)

let uris : (string, string) Hashtbl.t = Hashtbl.create 8

let uri_of_path path =
  match Hashtbl.find_opt uris path with
  | Some u -> u
  | None ->
      let b = Buffer.create (String.length path + 8) in
      Buffer.add_string b "file://";
      String.iter
        (fun c ->
          match c with
          | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '.' | '_' | '~' | '/' -> Buffer.add_char b c
          | c -> Buffer.add_string b (sprintf "%%%02X" (Char.code c)))
        path;
      Buffer.contents b

(* Columns count bytes in vexc, and UTF-16 units in editors: 😇 is 4 bytes, but 2 units. *)
let utf16_units (line : string) (bytes : int) =
  let units = ref 0 in
  for k = 0 to min bytes (String.length line) - 1 do
    let c = Char.code line.[k] in
    if c land 0xC0 <> 0x80 then units := !units + if c >= 0xF0 then 2 else 1
  done;
  !units

(* Code that can go, which the editor grays out: the whole line of an import never used, the
   name of a value an arm never uses, or the statements after a return or a yield. *)
let unused_import message = String.ends_with ~suffix:"is imported but never used. Remove this import." message
let unused_name message =
  match String.split_on_char '"' message with
  | "" :: _ :: rest -> String.starts_with ~prefix:" is never used in this arm. " (String.concat "\"" rest)
  | _ -> false
let dead_code message =
  String.starts_with ~prefix:"This code comes after a " message
  && String.ends_with ~suffix:", so it never runs. Remove it." message

let diagnostic (src : string) ((pos : pos), message) =
  let lines = String.split_on_char '\n' src in
  let fade = unused_import message || unused_name message || dead_code message in
  let pos = if unused_import message then whole_line pos.file src pos.line else pos in
  (* Lines and columns count from 0 in editors. *)
  let at line col =
    let line = max 0 (line - 1) in
    let text = Option.value ~default:"" (List.nth_opt lines line) in
    J_obj [ ("line", num line); ("character", num (utf16_units text (col - 1))) ]
  in
  J_obj
    ([
       ("range", J_obj [ ("start", at pos.line pos.col); ("end", at pos.end_line pos.end_col) ]);
       ("severity", num 1);
       ("source", J_str "vex");
       ("message", J_str message);
     ]
    @ if fade then [ ("tags", J_arr [ num 1 ]) ] else [])

(* The first line that starts with [prefix], without it. *)
let line_after prefix (src : string) =
  List.find_map
    (fun l ->
      let p = String.length prefix in
      if String.length l > p && String.sub l 0 p = prefix then Some (String.trim (String.sub l p (String.length l - p)))
      else None)
    (String.split_on_char '\n' src)

(* The programs a file is checked through: itself when it is a program without a module,
   or every program of its project, found in the project's folder and those below it. *)
let programs_for (path : string) (src : string) =
  match line_after "module " src with
  | None -> if line_after "platform " src <> None then [ path ] else []
  | Some m ->
      let depth = List.length (String.split_on_char '.' m) - 1 in
      let root = ref (Filename.dirname path) in
      for _ = 1 to depth do root := Filename.dirname !root done;
      let found = ref [] in
      let rec scan dir =
        match Sys.readdir dir with
        | exception Sys_error _ -> ()
        | entries ->
            Array.sort compare entries;
            Array.iter
              (fun e ->
                let p = Filename.concat dir e in
                if e <> "" && e.[0] <> '.' && e <> "node_modules" then
                  if Sys.is_directory p then scan p
                  else if Filename.check_suffix e ".vex" then
                    match read_file p with
                    | src when line_after "platform " src <> None && line_after "module " src <> None -> found := p :: !found
                    | _ -> ()
                    | exception Sys_error _ -> ())
              entries
      in
      scan !root;
      let open_programs =
        Hashtbl.fold (fun p s acc -> if String.length p > String.length !root && String.sub p 0 (String.length !root) = !root
                                      && line_after "platform " s <> None && not (List.mem p !found) then p :: acc else acc)
          open_documents []
      in
      List.rev !found @ open_programs

(* Every error of one program, and the files it read. *)
let check_program (main : string) : (pos * string) list * string list =
  todos := [];
  errors := [];
  let found =
    try
      let prog = load main in
      recover () (fun () ->
          let c = check prog in
          evaluate_constructors prog c);
      List.iter
        (fun path ->
          recover () (fun () ->
              let src = read_file path in
              let out = formatted path src in
              if out <> src then
                let line, expected = first_difference src out in
                not_formatted path src line expected "format the document to rewrite it"))
        !loaded_files;
      let l = !unused_names @ !errors in
      errors := [];
      l
    with
    | Compile_error (p, m) -> [ (p, m) ]
    | Compile_errors l -> l
    | Sys_error m -> [ ({ no_pos with file = main }, m) ]
    | Stack_overflow -> [ ({ no_pos with file = main }, "This program is nested too deeply for the compiler.") ]
    | e -> [ ({ no_pos with file = main }, "The compiler failed unexpectedly: " ^ Printexc.to_string e) ]
  in
  (List.map (fun ((p : pos), m) -> ({ p with file = normalize_path (if p.file = "" then main else p.file) }, m)) found,
   main :: List.map normalize_path !loaded_files)

(* What the last check of each program found, and the files it read. An editor may have
   unrelated programs open: checking one says nothing about the errors of the others. *)
let checked_programs : (string, (pos * string) list * string list) Hashtbl.t = Hashtbl.create 8

(* The syntax errors of the files no program reads. *)
let checked_alone : (string, (pos * string) list) Hashtbl.t = Hashtbl.create 8

(* Checks what [path] belongs to, then sends the errors of every file involved: those the
   programs read, and those that had errors these programs no longer give. *)
let lsp_check (path : string) =
  let read file = try Some (read_file file) with Sys_error _ -> None in
  let src = Option.value ~default:"" (read path) in
  let cleared = ref [] in
  let forget table errors_of file =
    Option.iter
      (fun last -> cleared := List.map (fun ((p : pos), _) -> p.file) (errors_of last) @ !cleared)
      (Hashtbl.find_opt table file);
    Hashtbl.remove table file
  in
  let keys table = Hashtbl.fold (fun file _ acc -> file :: acc) table [] in
  (* A program may be deleted, or not be one anymore. *)
  List.iter
    (fun main ->
      match read main with
      | Some src when line_after "platform " src <> None -> ()
      | _ -> forget checked_programs fst main)
    (keys checked_programs);
  let readers = Hashtbl.fold (fun main (_, files) acc -> if List.mem path files then main :: acc else acc) checked_programs [] in
  let results = List.map (fun main -> (main, check_program main)) (List.sort_uniq compare (programs_for path src @ readers)) in
  List.iter
    (fun (main, result) ->
      forget checked_programs fst main;
      Hashtbl.replace checked_programs main result)
    results;
  let seen = List.concat_map (fun (_, (_, files)) -> files) results in
  List.iter
    (fun file -> if file = path || List.mem file seen || read file = None then forget checked_alone Fun.id file)
    (keys checked_alone);
  (* A file no program reads is still read on its own, for its syntax, unless it is deleted. *)
  if not (List.mem path seen) && read path <> None then (
    match parse (lex path src) with
    | _ -> ()
    | exception Compile_error (p, m) -> Hashtbl.replace checked_alone path [ ({ p with file = path }, m) ]);
  (* A file shared by several programs has the errors of all of them. *)
  let found =
    sorted_errors
      (Hashtbl.fold (fun _ (errors, _) acc -> errors @ acc) checked_programs []
      @ Hashtbl.fold (fun _ errors acc -> errors @ acc) checked_alone [])
  in
  let failing = List.concat_map (fun (_, (errors, _)) -> List.map (fun ((p : pos), _) -> p.file) errors) results in
  List.iter
    (fun file ->
      let mine = List.filter (fun ((p : pos), _) -> p.file = file) found in
      let text = Option.value ~default:"" (read file) in
      lsp_send
        (J_obj
           [
             ("jsonrpc", J_str "2.0");
             ("method", J_str "textDocument/publishDiagnostics");
             ("params", J_obj [ ("uri", J_str (uri_of_path file)); ("diagnostics", J_arr (List.map (diagnostic text) mine)) ]);
           ]))
    (List.sort_uniq compare ((path :: seen) @ failing @ !cleared))

(* The edits that put a file in its one layout: none when it is already, or does not read. *)
let lsp_format (path : string) =
  match read_file path with
  | exception Sys_error _ -> J_arr []
  | src -> (
      let saved = !todos in
      match formatted path src with
      | out when out <> src ->
          todos := saved;
          let last = List.length (String.split_on_char '\n' src) in
          J_arr
            [
              J_obj
                [
                  ( "range",
                    J_obj
                      [
                        ("start", J_obj [ ("line", num 0); ("character", num 0) ]);
                        ("end", J_obj [ ("line", num last); ("character", num 0) ]);
                      ] );
                  ("newText", J_str out);
                ];
            ]
      | _ -> todos := saved; J_arr []
      | exception _ -> todos := saved; J_arr [])

let lsp () =
  set_binary_mode_in stdin true;
  set_binary_mode_out stdout true;
  let shut_down = ref false in
  let reply id result = lsp_send (J_obj [ ("jsonrpc", J_str "2.0"); ("id", id); ("result", result) ]) in
  let document params =
    let uri = json_string (member "uri" (member "textDocument" params)) in
    let path = path_of_uri uri in
    Hashtbl.replace uris path uri;
    path
  in
  let rec serve () =
    match lsp_read () with
    | None -> exit (if !shut_down then 0 else 1)
    | Some message ->
        let id = member "id" message and params = member "params" message in
        (match json_string (member "method" message) with
         | "initialize" ->
             reply id
               (J_obj
                  [
                    ( "capabilities",
                      J_obj
                        [
                          ("textDocumentSync", J_obj [ ("openClose", J_bool true); ("change", num 1); ("save", J_bool true) ]);
                          ("documentFormattingProvider", J_bool true);
                        ] );
                    ("serverInfo", J_obj [ ("name", J_str "vexc") ]);
                  ])
         | "shutdown" -> shut_down := true; reply id J_null
         | "exit" -> exit (if !shut_down then 0 else 1)
         | "textDocument/didOpen" ->
             let path = document params in
             Hashtbl.replace open_documents path (json_string (member "text" (member "textDocument" params)));
             lsp_check path
         | "textDocument/didChange" -> (
             let path = document params in
             match member "contentChanges" params with
             | J_arr changes when changes <> [] ->
                 Hashtbl.replace open_documents path (json_string (member "text" (List.nth changes (List.length changes - 1))));
                 lsp_check path
             | _ -> ())
         | "textDocument/didSave" -> lsp_check (document params)
         | "textDocument/didClose" ->
             let path = document params in
             Hashtbl.remove open_documents path;
             lsp_check path
         | "textDocument/formatting" -> reply id (lsp_format (document params))
         | _ when id <> J_null ->
             lsp_send
               (J_obj
                  [
                    ("jsonrpc", J_str "2.0");
                    ("id", id);
                    ("error", J_obj [ ("code", num (-32601)); ("message", J_str "This request is not supported.") ]);
                  ])
         | _ -> ());
        serve ()
  in
  serve ()

let main () =
  match Sys.argv with
  | [| _; "--lsp" |] -> lsp ()
  | [| _; "--format"; file |] -> format_files file
  | [| _; "--run"; file |] -> run_file file
  | [| _; "--todos"; file |] -> list_todos file ~fail_if_any:false
  | [| _; "--todos"; "--fail"; file |] | [| _; "--fail"; "--todos"; file |] -> list_todos file ~fail_if_any:true
  | [| _; file |] -> (
      try
        let c_code = compile file in
        let base = Filename.remove_extension file in
        let c_file = base ^ ".c" in
        let oc = open_out_bin c_file in
        output_string oc c_code;
        close_out oc;
        exit (Sys.command (sprintf "cc -std=gnu11 -O2 %s-o %s %s -lm" (match Sys.getenv_opt "VEX_CFLAGS" with Some f when f <> "" -> f ^ " " | _ -> "") (Filename.quote base) (Filename.quote c_file)))
      with
      | Compile_error (pos, msg) ->
          print_errors file [ (pos, msg) ];
          exit 1
      | Compile_errors found ->
          print_errors file found;
          exit 1
      | Sys_error msg ->
          prerr_endline msg;
          exit 1)
  | _ ->
      prerr_endline "usage: vexc <file.vex>\n       vexc --format <file.vex>\n       vexc --run <file.vex>\n       vexc --todos [--fail] <file.vex>\n       vexc --lsp";
      exit 2

(* In the browser, the playground calls check_source instead. *)
let () = match Sys.backend_type with Sys.Native | Sys.Bytecode -> main () | Sys.Other _ -> ()
