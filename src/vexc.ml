(* vexc.ml - minimal Vex compiler: Vex source -> C -> native binary.

   Build:  ocaml src/build.ml (see there; the C runtime is in src/runtime)
   Use:    ./vexc main.vex && ./main
           ./vexc --quick main.vex compiles sooner a program that runs slower (see cc_level)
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
   text.to_bytes() (UTF-8), Bytes.from_integers, text.parse_hex() or text.parse_base64(format =)
   (a Result), with length, is_empty, get, append, equals, to_integers, to_hex, to_base64
   (format =), where a Base64Format says which form, and to_string (UTF-8, a Result). For
   protocols and file formats, integer_at reads a number on 2, 4 or 8 bytes, as an
   IntegerFormat and a ByteOrder say, and number.to_bytes writes one (a ConversionError when it
   does not fit); slice takes a part and position_of finds one (Maybe.None when it is not all
   there), and xor needs two of the same length (DifferentLengthsError). to_sha256 gives the 32
   bytes that stand for any, and to_hmac_sha256 those that only someone with the key can make.
   equals always reads to the end, so its time says nothing. Not in "${...}".
   Secret<T>, a value that must not leak: Secret(value = password), whose reveal() is the only way
   to read it. It has no text, no JSON and no field, and Assert.equal shows Secret(value = ...).
   equals reads both to the end (see same_fn), so a Map or a Set inside is not compared. In C,
   it points to a block of its own; making one hides every block it holds (hide_fn), and
   vex_free fills those with zeros after their last use (see vex_hide in memory.c).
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
   value.to_json() writes one, without spaces. For each type, the compiler writes a table that
   tells the runtime how to read it, straight from the text (json_reader, json.c), and a
   function that writes it (json_writer); vexc --run has json_parse_text, json_read and
   json_write: String, Integer, Float, Decimal (its digits as written), Boolean, enumerables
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
   (NegativeFileSizeError or OverflowError): its microseconds, or bytes, fit in 64 bits. A
   Duration has to_microseconds, equals, is_less_than and is_greater_than, comparing lengths
   whatever their units, and plus and minus, which give the smaller of both units; a FileSize
   has byte_count. Both have to_string, so they go in "${...}". await Clock.sleep(duration =)
   waits at least that long, through the event loop (a timer of vex_loop, the scheduler of
   vexc --run, setTimeout in the playground), so the other tasks go on; it gives Nothing.
   Clock.stopwatch() gives a Stopwatch, whose elapsed() is the Duration since then, on the
   clock of the sleeps, which never goes back.
   Tls, which certificates a safe connection trusts: Tls.system(), those of the computer, or
   Tls.trusting(certificates =), those of a text in the PEM form (a Result,
   InvalidCertificateError). HttpRequest(method =, url =, body =, tls =) uses it for https://,
   and WebSocketRequest for wss://: their tls may be left out, and is then Tls.system() (see
   system_tls). Both go through tls_secure, here and in src/runtime/tls_tasks.c. OpenSSL does
   the work, and only programs that send a request, open a WebSocketRequest, connect a Tcp or
   read certificates are linked with it (see with_runtime).
   Tcp(host =, port =).connect(within =) gives a TcpConnection, to speak any protocol in bytes:
   send, receive (what came, or Maybe.None once the other side ended), receive_exactly(length =)
   and receive_until(byte =, max_size =), each with its limit and a TcpError. One task receives
   at a time, a second one gets a ConnectionBusyError, and those that send take turns.
   secure(tls =, within =) starts TLS and gives the connection to use from there. It is closed
   after its last use (see src/runtime/tcp.c).
   Dates and times (see there): Clock.now() gives an Instant, a point in time in
   microseconds, whose to_date_time(timezone =) gives a DateTime, a Date and a Time as clocks
   show them there; to_instant(timezone =) goes back, with a LocalTimeError for a time the
   clocks jump over (SkippedTimeError) or show twice (RepeatedTimeError). A Date moves by a
   Period of days, weeks, months or years, with a PeriodError when the month has no such day
   (MissingDayError) or the year is not from 1 to 9999. Date(...), Time(...) and Period(...)
   are checked like quantities. Their texts, in "${...}", to_string, to_date and the others,
   and in JSON, are ISO 8601. Timezone is an enumerable of the places of the IANA database,
   from src/timezones.txt, and a program holds the clocks of those it names.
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
   vexc --run and the playground (chan, times, run_tasks).
   Stopping: a program that runs until it is stopped is a return again await loop. Ctrl-C
   (SIGINT), SIGTERM or SIGHUP stops every task at its next await, or its next round of
   return again in an async function, the top level included; no arm runs for it and
   nothing is returned. Each task frees what it holds, and the tasks it spawned and has
   not awaited (vex_cancel_task), then the program ends by the signal: 130, 143 or 129. A
   second signal ends it at once; one ignored when the program started stays ignored.
   Generics: type Page<T> { ... }, with functions written once for every instance,
   (page: Page<T>) and function Page<T>.empty(), and functions with their own type
   parameters, map<U>(...), also on built-in types and for new. Type arguments come from
   the arguments or the expected type, or are written: Page<Book>.empty(). A T has no
   functions and cannot be compared until constraints exist. Only types are generic. The C
   code has one copy per instance.
   Built-in errors: OverflowError, DivisionByZeroError, DivisionError (both),
   AssertionError, ConversionError, DuplicateValueError, DuplicateKeyError, EmptyRangeError,
   NegativeLengthError, DifferentLengthsError, NegativeDurationError, TimeoutError (its
   message says the limit), RandomDecimalError (EmptyRangeError or OverflowError),
   DurationError (NegativeDurationError or OverflowError), FileSizeError
   (NegativeFileSizeError or OverflowError), InvalidDateError, InvalidTimeError, NegativePeriodError, PeriodError and
   LocalTimeError (both above), InvalidCertificateError, TlsError (CertificateError,
   TlsProtocolError, ConnectionLostError, ConnectionBusyError or TimeoutError),
   TcpConnectError, TcpError, and OutputError: a built-in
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

(* By a text. Unlike with Hashtbl, whose hash is known, whoever chooses the texts, like the
   client of a server, cannot make it slow. *)
module Names = Map.Make (String)

module Name_set = Set.Make (String)

(* Gives each name of [pairs] what it has there, like List.assoc_opt. Past a few, they go in a
   table first: a program may have a call, or a type, with thousands of them. *)
let found_in (pairs : (string * 'a) list) : string -> 'a option =
  if List.compare_length_with pairs 16 <= 0 then fun name -> List.assoc_opt name pairs
  else
    let table = List.fold_left (fun table (name, x) -> if Names.mem name table then table else Names.add name x table) Names.empty pairs in
    fun name -> Names.find_opt name table

(* The names closest to a mistyped one, several when they are as close: none when more than
   a third of its letters differ, as it is then likely another name, or when the name is one
   of them, as the mistake is then elsewhere. What differs is the letters to add, remove,
   replace or swap with the next one, whatever their case. *)
let closest_names name names =
  let most = String.length name / 3 and typed = String.lowercase_ascii name in
  let distance n = String.edit_distance ~limit:(most + 1) typed (String.lowercase_ascii n) in
  let near =
    if List.mem name names then [] else List.filter (fun (d, _) -> d <= most) (List.map (fun n -> (distance n, n)) (List.sort_uniq compare names))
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
  let[@tail_mod_cons] rec once = function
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

(* The imports never used, the values an arm names and never uses, and the variables and arms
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
  (* Most texts: a visible ASCII character before another ASCII one, or at the end. *)
  if s.[i] >= ' ' && s.[i] < '\127' && (i + 1 = n || s.[i + 1] < '\128') then i + 1
  else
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

(* How many there are. *)
let symbol_count s =
  let n = String.length s in
  let rec go i count = if i >= n then count else go (symbol_end s i) (count + 1) in
  go 0 0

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

(* The error about the character at byte i, which no Vex code has there: where the character
   starts and ends, and what is said. It is named as the reader sees it, so an accent apart
   from its letter, "e" then U+0301, is shown with it; or by its number when nothing shows. *)
let unexpected_character (src : string) i =
  let c, after = utf8_decode src i in
  let within = List.exists (fun (first, last) -> c >= first && c <= last) in
  let gb = grapheme_value c land 15 in
  if within [ (0xA0, 0xA0); (0x1680, 0x1680); (0x2000, 0x200A); (0x202F, 0x202F); (0x205F, 0x205F); (0x2800, 0x2800); (0x3000, 0x3000) ] then
    (i, after, sprintf "Unexpected character U+%04X: it looks like a space, but it is another character. Write a space instead." c)
  else if
    gb = gb_control || gb = gb_cr || gb = gb_lf
    || within
         [ (0x034F, 0x034F); (0x115F, 0x1160); (0x17B4, 0x17B5); (0x180B, 0x180F); (0x200B, 0x200F); (0x3164, 0x3164);
           (0xFE00, 0xFE0F); (0xFFA0, 0xFFA0); (0xE0000, 0xE0FFF) ]
  then (i, after, sprintf "Unexpected character U+%04X, which does not show. Remove it." c)
  else
    let joins = gb = gb_extend || gb = gb_spacing in
    let start = if joins && i > 0 && src.[i - 1] > ' ' && src.[i - 1] < '\127' then i - 1 else i in
    if joins && start = i then (i, after, sprintf "Unexpected character U+%04X, which does not show on its own. Remove it." c)
    else
      let stop = symbol_end src start in
      (start, stop, sprintf "Unexpected character '%s'." (String.sub src start (stop - start)))

(* ---------- Lexer ---------- *)

(* ${name} or ${name.field.field}. The value is any type with to_string(): String,
   built-ins included; it is written with it. *)
type interp = { var : string; fields : string list; ipos : pos }

and text_part = Lit of string | Interp of interp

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
                parts := Interp { var; fields = List.rev !fields; ipos = span name_start !k } :: !parts;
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
            Interp { var; fields = List.rev !fields; ipos = span name_start !i }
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
    else
      let start, stop, message = unexpected_character src !i in
      fail (span start stop) message
  done;
  push Eof n n;
  Array.of_list (List.rev !tokens)

(* ---------- AST ---------- *)

(* The built-in types a project can add functions to: function (count: Integer) is_even(). *)
let extensible_names = [ "Integer"; "Float"; "Decimal"; "Symbol"; "String"; "Boolean" ]

(* A type as written. A function type, function (clicks: Integer): Result<...>, has the
   name "function" and its parts in [tfunc]: async, parameters, result. *)
type type_expr = { tname : string; targs : type_expr list; tpos : pos; tfunc : func_type option }

and func_type = bool * (string * pos * type_expr) list * type_expr

(* [pos] is what an error about the expression underlines, and [range] all of its code,
   from its first token to the end of its last one. They are the same, except when the
   expression holds a block, the arms of a match or the body of a function: [pos] then stops
   before it, so an error never underlines a whole block. *)
type expr = { desc : desc; pos : pos; range : pos }

and desc =
  | Int of int64
  | Float of float * string  (* the value, and the digits as written: Decimal(value = 2.50) reads them *)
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
  | Map_lit of (pos * expr * expr) list  (* ["apple": 1.20]: where each entry is, its key and its value *)
  | Lambda of lambda  (* function (n: Integer): Integer { ... }, given to a list function *)
  | Empty_set of type_expr  (* List<Book>(), Map<String, Decimal>(), Set<String>(): empty, the type says what it will hold *)
  | Static_of of type_expr * string * arg list option
      (* a generic type's function, with its type arguments written: Page<Book>.empty() *)
  | Method_of of expr * string * type_expr list * arg list
      (* a value's function with its type arguments written: text.parse_json<Book>() *)

(* An anonymous function. It can use the values around it. *)
and lambda = {
  l_async : bool;
  l_params : (string * pos * type_expr) list;
  l_ret : type_expr;
  l_body : stmt list;
  l_end : pos;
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
  uparams : (string * pos) list;  (* union Tree<T>: its type parameters *)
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

(* A type, the parameters of a function and the way it starts, as they are written: messages
   that give code to write show them whole, so that what they say compiles. *)
let rec written_type (t : type_expr) =
  match t.tfunc with
  | Some (a, params, ret) -> sprintf "%sfunction (%s): %s" (if a then "async " else "") (written_params params) (written_type ret)
  | None -> if t.targs = [] then t.tname else sprintf "%s<%s>" t.tname (String.concat ", " (List.map written_type t.targs))

and written_params params = String.concat ", " (List.map (fun (n, _, t) -> sprintf "%s: %s" n (written_type t)) params)

(* "async function (page: Page<T>) load<K>", or "function Page<T>.empty". *)
let written_start is_async owner owner_params fname tparams =
  let between = function [] -> "" | ps -> sprintf "<%s>" (String.concat ", " (List.map fst ps)) in
  sprintf "%sfunction %s%s%s" (if is_async then "async " else "")
    (match owner with
     | Receiver (n, _, t) -> sprintf "(%s: %s) " n (written_type t)
     | Constructor (n, _) -> n ^ between owner_params ^ "."
     | Free -> "")
    fname (between tparams)

(* Whether a type is built in, and whether one can be given functions. The checker, which
   knows them, sets both. *)
let built_in_type : (string -> bool) ref = ref (fun _ -> false)
let takes_functions : (string -> bool) ref = ref (fun _ -> true)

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
  let peek3 () = if !p + 2 < Array.length toks then fst toks.(!p + 2) else Eof in
  let here () = snd toks.(!p) in
  let advance () = if peek () <> Eof then incr p in
  (* From the start of [first] to the end of the last token read. *)
  let through (first : pos) = up_to first (snd toks.(!p - 1)) in
  let holds_block (e : expr) = up_to e.range e.pos <> e.range in
  (* What an error about an expression underlines: all of it, from [first] to the last token
     read, or when one of its [parts] holds a block, only up to the end of [head], its name. *)
  let underlined ?head ?(parts = []) (first : pos) =
    if List.exists holds_block parts then up_to first (Option.value ~default:first head) else through first
  in
  let node ?head ?parts (first : pos) desc : expr = { desc; pos = underlined ?head ?parts first; range = through first } in
  let values = List.map (fun a -> a.value) in
  (* Where errors say an arm is out of its match: whether what is read is the value of a
     match, and whether the steps read are the body of a function given in that value. *)
  let in_matched = ref false and in_given = ref false in
  (* Reads steps with both set for them, then as they were. *)
  let within ~given read =
    let matched = !in_matched and before = !in_given in
    in_matched := false;
    in_given := given;
    let x = read () in
    in_matched := matched;
    in_given := before;
    x
  in
  (* The end of the arm's head starting at the token i, when an arrow follows it, or another
     head sharing its arm on the next line: Result.Ok(value: Integer) -> *)
  let rec arm_at i =
    let tok k = if k < Array.length toks then fst toks.(k) else Eof in
    match tok i with
    | Ident name when is_upper name.[0] ->
        let j = match (tok (i + 1), tok (i + 2)) with Sym ".", Ident _ -> i + 3 | _ -> i + 1 in
        let rec closed k depth =
          match tok k with
          | Eof -> None
          | Sym "(" -> closed (k + 1) (depth + 1)
          | Sym ")" -> if depth = 1 then Some (k + 1) else closed (k + 1) (depth - 1)
          | _ -> closed (k + 1) depth
        in
        let after =
          match (tok j, tok (j + 1), tok (j + 2)) with
          | Sym "(", Ident _, (Sym ":" | Sym ")") -> closed j 0
          | _ -> Some j
        in
        (match after with
         | Some k when tok k = Sym "->" -> Some j
         | Some k when k < Array.length toks && (snd toks.(k)).line > (snd toks.(k - 1)).line && arm_at k <> None -> Some j
         | _ -> None)
    | _ -> None
  in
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
        let matched = !in_matched in
        in_matched := true;
        let scrutinee = expr () in
        in_matched := matched;
        expect_sym "{";
        let arms = ref [] in
        while peek () <> Sym "}" do arms := List.rev_append (arms_sharing ()) !arms done;
        expect_sym "}";
        { desc = Match (scrutinee, List.rev !arms); pos; range = through pos }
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
      fail (here ())
        (sprintf "An anonymous function needs a return type. Write: %sfunction (...): Type { ... }" (if is_async then "async " else ""));
    advance ();
    let l_ret = type_expr () in
    expect_sym "{";
    let body = ref [] in
    within ~given:!in_matched (fun () -> while peek () <> Sym "}" && peek () <> Eof do body := stmt () :: !body done);
    let l_end = here () in
    expect_sym "}";
    { desc = Lambda { l_async = is_async; l_params = params; l_ret; l_body = List.rev !body; l_end }; pos; range = through first }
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
       says what to write instead: List<String>(). *)
    | Sym "[" when peek2 () = Sym ":" ->
        advance ();
        advance ();
        expect_sym "]";
        mk (Map_lit [])
    | Sym "[" ->
        advance ();
        (* The values read, those of the entries too, and the entries. *)
        let items = ref [] and entries = ref [] in
        while peek () <> Sym "]" do
          let item = expr () in
          (if peek () = Sym ":" then begin
             if !items <> [] && !entries = [] then
               fail (here ()) "A list holds values, and a map holds keys with their values: this one mixes both.";
             advance ();
             let value = expr () in
             entries := (underlined ~head:item.pos ~parts:[ item; value ] item.range, item, value) :: !entries;
             items := value :: item :: !items
           end
           else begin
             if !entries <> [] then
               fail item.pos "In a map, each key is followed by its value, like [\"apple\": 1.20, \"pear\": 2.10].";
             items := item :: !items
           end);
          if peek () <> Sym "]" then expect_sym ","
        done;
        expect_sym "]";
        mk ~parts:!items (if !entries <> [] then Map_lit (List.rev !entries) else List_lit (List.rev !items))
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
                 | Ident _, Sym ":" ->
                     fail (here ()) (sprintf "Named arguments use '=', because ':' means \"has type\". Write: %s.%s(value = ...)" name member)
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
      else if peek () = Sym "<" then
        fail (here ()) (sprintf "An arm names a type alone, since the value matched already says what its type parameters are. Write: %s -> ..." name)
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
        within ~given:false (fun () -> while peek () <> Sym "}" && peek () <> Eof do stmts := stmt () :: !stmts done);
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
               name name (written_type t));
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
    | _ ->
        (match arm_at !p with
         | Some last ->
             let head = String.concat "" (List.init (last - !p) (fun k -> match fst toks.(!p + k) with Ident s | Sym s -> s | _ -> "")) in
             fail (up_to pos (snd toks.(last - 1)))
               (if !in_given then
                  sprintf
                    "An arm goes between the braces of its 'match', and these are the braces of a function: they hold the steps it runs when it is called.\n\
                     Close the function and the call it is given to, then open the braces of the match: match ...(... { steps }) { %s -> ... }"
                    head
                else sprintf "An arm goes between the braces of a 'match', after the value it looks at. Write: match value { %s -> ... }" head)
         | None -> ());
        Expr_stmt (expr ())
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
        (sprintf "The function \"%s\" needs a return type. Write: %s(...): Type {" fname
           (written_start is_async owner !owner_params fname tparams));
    advance ();
    let ret = type_expr () in
    (* Every function belongs to a type: what it works on comes first, as its receiver. *)
    if owner = Free then begin
      let own = List.map fst tparams in
      let declared_as keyword n =
        List.exists (fun i -> fst toks.(i) = Ident keyword && fst toks.(i + 1) = Ident n) (List.init (Array.length toks - 1) Fun.id)
      in
      (* Why a function cannot be one of this type, or None when it can. *)
      let refusal (t : type_expr) =
        let names = List.map (fun (a : type_expr) -> a.tname) t.targs in
        if t.tfunc <> None then Some "A function has no functions of its own."
        else if List.mem t.tname own then Some (sprintf "%s can be any type, so it has no functions of its own." t.tname)
        else if not (!takes_functions t.tname) then
          Some (sprintf "%s cannot have functions of your own yet: hold the value in a type of yours." t.tname)
        else if declared_as "union" t.tname then Some (sprintf "%s is a union, so it has no functions of its own." t.tname)
        else if declared_as "contract" t.tname then
          Some (sprintf "%s is a contract, so its functions are written by each type that implements it." t.tname)
        else if List.exists (fun n -> not (List.mem n own)) names || List.length (List.sort_uniq compare names) < List.length names then
          Some (sprintf "A function of %s works for every %s, not only for %s." t.tname t.tname (written_type t))
        else None
      in
      (* The type parameters left to the function, once its type has taken its own. *)
      let left (t : type_expr) = List.filter (fun (p, _) -> not (List.exists (fun (a : type_expr) -> a.tname = p) t.targs)) tparams in
      let write ?(ret = written_type ret) start params = sprintf "%s(%s): %s { ... }" start (written_params params) ret in
      let params = List.rev !params in
      fail fpos
        ("Every function belongs to a type. "
        ^
        match params with
        | _ when fname = "new" ->
            let made = match (ret.tname, ret.targs) with "Result", [ t; _ ] -> t | _ -> ret in
            let start n args own = written_start false (Constructor (n, fpos)) (List.map (fun (a : type_expr) -> (a.tname, a.tpos)) args) fname own in
            let written, n =
              if refusal made <> None || !built_in_type made.tname || declared_as "enumerable" made.tname then
                (write ~ret:"Type" (start "Type" [] tparams) params, "Type")
              else (write (start made.tname made.targs (left made)) params, made.tname)
            in
            sprintf "new builds a value of a type, so write this type before it:\n%s\nand call it %s(...)." written n
        | (p, ppos, t) :: rest when refusal t = None ->
            sprintf "Make %s the receiver of \"%s\":\n%s\nand call it %s.%s(...).%s" p fname
              (write (written_start is_async (Receiver (p, ppos, t)) [] fname (left t)) rest)
              p fname
              (if List.mem t.tname extensible_names then
                 sprintf "\nIn a module, the functions of %s go in their own file: %s.vex." t.tname t.tname
               else "")
        | _ ->
            let taken n = List.exists (fun (p, _, _) -> p = n) params in
            let receiver = if taken "value" then if taken "owner" then "receiver" else "owner" else "value" in
            let its_type = { tname = "Type"; targs = []; tpos = fpos; tfunc = None } in
            sprintf "Give \"%s\" a receiver, the value it works on:\n%s%s" fname
              (write (written_start is_async (Receiver (receiver, fpos, its_type)) [] fname tparams) params)
              (match params with (_, _, t) :: _ -> "\n" ^ Option.value ~default:"" (refusal t) | [] -> ""))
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
    if uparams <> [] && keyword = "enumerable" then
      fail upos "An enumerable takes no type parameters: its variants are only names, so they hold no value. Only a type or a union can be generic, like type Page<T> { ... }.";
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
      { uname; upos; uparams; members = List.rev !members; variants = []; uimplements }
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
      { uname; upos; uparams; members = []; variants = List.rev !variants; uimplements }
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
      (* first_name: String json "firstName": the field's key in JSON. With json: String, it is
         the next field, named json. *)
      (if peek () = Ident "json" then
         match peek2 () with
         | Sym ":" when (match peek3 () with Text_lit _ -> false | _ -> true) -> ()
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
        fail (here ()) (sprintf "The function \"%s\" needs a return type. Write: %s%s(...): Type" s_name (if s_async then "async " else "") s_name);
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

(* ---------- The typed tree ----------

   What the checker makes of the parser's tree. Each expression has its type, and each call
   says what it calls: a function of the program, one a value holds, one a contract
   promises, or a built-in one. What the checker adds is there too, like a value given as
   its contract, and what only served to check is gone.

   The parser's tree never changes, and neither does this one: a pass rewriting it gives
   another. Only the body of a function comes after it, since functions call each other. *)
(* A type, as the checker sees it. *)
type ty =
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
  | T_instant  (* a point in time, the same everywhere: microseconds since 1970 in UTC *)
  | T_stopwatch  (* when it started: microseconds on a clock that never goes back *)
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
  | T_tls  (* which certificates a safe connection trusts: Tls.system(), Tls.trusting(certificates = ...) *)
  | T_tcp_connection  (* a connection of Tcp(...).connect(...), closed after its last use: send, receive, secure *)
  | T_string
  | T_boolean
  | T_nothing
  | T_exit_code
  | T_error of string  (* an error that holds no other error: built-in, or a type implementing Error *)
  | T_user of string * ty list  (* a declared type that is not an error, with its type arguments: Page<Book> *)
  | T_union of string  (* a declared union of errors *)
  | T_oneof of string * ty list  (* a declared union of other types, with its type arguments: union Color { Rgb  Rgba }, Tree<Book> *)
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
  | T_secret of ty  (* a value that only reveal() shows: Secret(value = password) *)
  | T_contract of string  (* any value whose type implements the contract: contract Logger { ... } *)
  | T_func of bool * (string * ty) list * ty  (* a field's function: async, named parameters, result *)

module Typed = struct
  type declaration = func  (* a function as the parser read it *)

  type expr = {
    desc : desc;
    ty : ty;
    pos : pos;
    last_use : bool;  (* of a variable, or of a field of one: nothing reads it afterwards (see Last uses) *)
  }

  and desc =
    | Int of int64
    | Float of float
    | Decimal_lit of int64 * int  (* Decimal(value = 2.50): digits 250, scale 2 *)
    | Symbol_lit of string  (* Symbol(value = "é"): its UTF-8 text *)
    | Bytes_lit of string  (* Bytes(value = [104, 105]): the bytes themselves *)
    | Text of part list
    | Nothing_value  (* what an arm with nothing to do gives *)
    | List_lit of expr list
    | Map_lit of expr list  (* its entries *)
    | Empty  (* a List, a Map or a Set, as its type says *)
    | Variant of string * string * expr option  (* Result.Ok(value = 1), InvoiceStatus.Paid *)
    | Record of string * arg list  (* a value of the type with this name, from its fields *)
    | Make of string * arg list  (* of a built-in type: Duration(value = 2, unit = DurationUnit.Seconds), Entry(...), Stop() *)
    | Channel of int64  (* a new one, which holds up to so many values *)
    | Var of string
    | Field of expr * string
    | Call of call  (* a function of the program: age.plus(value = 1), Page.empty() *)
    | New of call  (* a type's new. When the compiler ran it, this has the type of the value, not of the Result *)
    (* A function a parameter or a field holds, then one a contract promises, each with its
       type, a T_func. *)
    | Call_variable of string * ty * arg list
    | Call_field of expr * string * ty * arg list
    | Call_contract of expr * string * ty * arg list
    | Static of string * string * arg list  (* a built-in function of a type: Output.log(...) *)
    | Method of expr * string * arg list  (* a built-in function of a value: text.length() *)
    | Lambda of lambda
    | Boxed of expr * string  (* a value given where its contract is expected *)
    | Widened of expr * string  (* a value given where its union is expected *)
    | Match of expr * arm list
    | Try of expr
    | Await of awaited
    | Spawn of expr
    | Again of expr  (* only the value of a return: the call, awaited in an async function *)

  and awaited =
    | Async_call of expr
    | Task of expr  (* await page: a variable *)
    | Task_within of expr * expr  (* await page(within = ...) *)
    | All_tasks of expr  (* await pages.all() *)

  (* A part of a text: Shown is ${name.first}, a variable or a field of one. *)
  and part = Lit of string | Shown of expr

  and arg = { arg_name : string; value : expr }

  and call = {
    callee : func;
    targs : (string * ty) list;  (* what each of its type parameters stands for here *)
    receiver : expr option;  (* the value it is called on *)
    args : arg list;  (* in the order they are written *)
  }

  and lambda = {
    l_async : bool;
    l_params : (string * ty) list;
    l_ret : ty;
    l_body : stmt list;
    l_captures : (string * ty) list;  (* the variables around it that it uses *)
  }

  (* P_type: the type an arm names, and the names of the types it stands for: its own, or
     those of its union. *)
  and pattern = P_variant of string * string | P_type of ty * string list

  and arm = { pattern : pattern; binding : (string * ty) option; body : body }
  and body = Value of expr | Block of stmt list

  and stmt =
    | Variable of string * pos * expr  (* its name, and where it is *)
    | Return of pos * expr
    | Yield of expr
    | Expr_stmt of expr

  and func = {
    decl : declaration;
    of_type : string;  (* the type it belongs to *)
    type_params : string list;  (* those of its type, then its own *)
    on : (string * ty) option;  (* a function of a value: its receiver *)
    params : (string * ty) list;
    ret : ty;
    mutable steps : stmt list;  (* its body, there once the program is checked *)
  }

  (* The expressions e is made of, in the order they are written. Those in the arms of a
     match, and in an anonymous function, are not among them. *)
  let parts (e : expr) : expr list =
    let values = List.map (fun a -> a.value) in
    match e.desc with
    | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Text _ | Nothing_value | Empty | Variant (_, _, None) | Channel _ | Var _
    | Lambda _ ->
        []
    | List_lit items | Map_lit items -> items
    | Record (_, args) | Make (_, args) | Call_variable (_, _, args) | Static (_, _, args) -> values args
    | Call c | New c -> Option.to_list c.receiver @ values c.args
    | Call_field (x, _, _, args) | Call_contract (x, _, _, args) | Method (x, _, args) -> x :: values args
    | Await (Task_within (x, limit)) -> [ x; limit ]
    | Variant (_, _, Some x) | Field (x, _) | Boxed (x, _) | Widened (x, _) | Match (x, _) | Try x | Spawn x | Again x
    | Await (Async_call x | Task x | All_tasks x) ->
        [ x ]

  (* The same expression made of [parts] instead. *)
  let with_parts (e : expr) (parts : expr list) : expr =
    let filled = List.map2 (fun a value -> { a with value }) in
    let desc =
      match (e.desc, parts) with
      | desc, [] -> desc
      | List_lit _, items -> List_lit items
      | Map_lit _, items -> Map_lit items
      | Record (n, args), values -> Record (n, filled args values)
      | Make (n, args), values -> Make (n, filled args values)
      | Call_variable (n, t, args), values -> Call_variable (n, t, filled args values)
      | Static (n, m, args), values -> Static (n, m, filled args values)
      | Call ({ receiver = None; _ } as c), values -> Call { c with args = filled c.args values }
      | New c, values -> New { c with args = filled c.args values }
      | Call c, x :: values -> Call { c with receiver = Some x; args = filled c.args values }
      | Call_field (_, f, t, args), x :: values -> Call_field (x, f, t, filled args values)
      | Call_contract (_, m, t, args), x :: values -> Call_contract (x, m, t, filled args values)
      | Method (_, m, args), x :: values -> Method (x, m, filled args values)
      | Await (Task_within _), [ x; limit ] -> Await (Task_within (x, limit))
      | Await (Async_call _), [ x ] -> Await (Async_call x)
      | Await (Task _), [ x ] -> Await (Task x)
      | Await (All_tasks _), [ x ] -> Await (All_tasks x)
      | Variant (n, v, _), [ x ] -> Variant (n, v, Some x)
      | Field (_, f), [ x ] -> Field (x, f)
      | Boxed (_, n), [ x ] -> Boxed (x, n)
      | Widened (_, n), [ x ] -> Widened (x, n)
      | Match (_, arms), [ x ] -> Match (x, arms)
      | Try _, [ x ] -> Try x
      | Spawn _, [ x ] -> Spawn x
      | Again _, [ x ] -> Again x
      | _ -> invalid_arg "with_parts"
    in
    { e with desc }

  (* The value of a statement, and the same statement with another one. *)
  let value_of = function Variable (_, _, e) | Return (_, e) | Yield e | Expr_stmt e -> e

  let with_value s e =
    match s with
    | Variable (n, p, _) -> Variable (n, p, e)
    | Return (p, _) -> Return (p, e)
    | Yield _ -> Yield e
    | Expr_stmt _ -> Expr_stmt e

  (* The expressions of an arm: its value, or those of its statements. *)
  let values_of_arm (a : arm) = match a.body with Value e -> [ e ] | Block ss -> List.map value_of ss

  (* The same arm, f being applied to each of them. *)
  let map_arm f (a : arm) =
    { a with body = (match a.body with Value e -> Value (f e) | Block ss -> Block (List.map (fun s -> with_value s (f (value_of s))) ss)) }

  (* Whether test is true of e, or of an expression inside it, those of the arms of a match
     too. An anonymous function is another function: what is in it does not count. *)
  let rec holds test (e : expr) =
    test e
    || List.exists (holds test) (parts e)
    || match e.desc with Match (_, arms) -> List.exists (fun a -> List.exists (holds test) (values_of_arm a)) arms | _ -> false

  (* Every name statements use, in anonymous functions too. *)
  let rec names_in_stmts acc ss = List.fold_left (fun acc s -> names_in acc (value_of s)) acc ss

  and names_in acc (e : expr) =
    match e.desc with
    | Var n -> n :: acc
    | Call_variable (n, _, _) -> List.fold_left names_in (n :: acc) (parts e)
    | Text parts -> List.fold_left (fun acc -> function Shown x -> names_in acc x | Lit _ -> acc) acc parts
    | Lambda l -> names_in_stmts acc l.l_body
    | Match (x, arms) -> List.fold_left (fun acc a -> List.fold_left names_in acc (values_of_arm a)) (names_in acc x) arms
    | _ -> List.fold_left names_in acc (parts e)
end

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
  | T_instant -> "Instant"
  | T_stopwatch -> "Stopwatch"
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
  | T_tls -> "Tls"
  | T_tcp_connection -> "TcpConnection"
  | T_string -> "String"
  | T_boolean -> "Boolean"
  | T_nothing -> "Nothing"
  | T_exit_code -> "an exit code"
  | T_error n | T_union n -> n
  | T_user (n, []) | T_oneof (n, []) | T_enum n | T_param n -> n
  | T_user (n, args) | T_oneof (n, args) -> sprintf "%s<%s>" n (String.concat ", " (List.map show_ty args))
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
  | T_secret t -> sprintf "Secret<%s>" (show_ty t)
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
   ConnectionResetError, shared with the output, and a client's limit a TimeoutError. A
   ResponseTooLargeError carries its message, with the limit, and a RedirectError why a
   redirect was not followed. An AddressError carries one only for a Tcp, which does not
   listen. *)
let response_too_large = ("ResponseTooLargeError", "The server's answer has a body larger than the limit.")
let redirect_error = ("RedirectError", "The server redirects, and this cannot be followed.")
let http_errors =
  [
    ("PortInUseError", "The port is already used by another program.");
    ("PortPermissionError", "The program is not allowed to listen on this port: on most systems, ports below 1024 need special rights.");
    ("AddressError", "The server cannot listen there: the port is not from 1 to 65535, or the address cannot be used.");
    ( "InvalidHeaderError",
      "The header is not valid: its value holds a line break or another control character." );
    ("InvalidUrlError", "The URL is not valid: it is written like https://example.com/books, or http://localhost:8080/books.");
    ("HostNotFoundError", "The host was not found.");
    ("ConnectionRefusedError", "The connection was refused: no server listens at this address.");
    ("InvalidResponseError", "The server's answer is not valid HTTP.");
    response_too_large;
    redirect_error;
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
    ("InvalidWebSocketUrlError", "The URL is not valid: it is written like wss://example.com/chat, or ws://localhost:8080/chat.");
    websocket_refused;
  ]

(* Why certificates cannot be trusted, then why a connection is not safe, each value carrying
   its message. *)
let tls_errors =
  [
    ("InvalidCertificateError", "The certificates are not valid.");
    ("CertificateError", "The certificate of the server is not trusted.");
    ("TlsProtocolError", "The server does not speak TLS as it should.");
  ]

(* Why a TcpConnection does nothing for a task: another one uses it. *)
let connection_busy = ("ConnectionBusyError", "Another task uses this connection.")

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
let message_errors = "AssertionError" :: "TimeoutError" :: "JsonContentTypeError" :: List.map fst json_errors @ List.map fst websocket_errors @ List.map fst tls_errors @ [ fst websocket_refused; fst response_too_large; fst redirect_error; fst connection_busy; "AddressError" ]

(* Built-in errors that hold no other error. *)
let error_types =
  "OverflowError" :: "DivisionByZeroError" :: "AssertionError" :: "ConversionError"
  :: "DuplicateValueError" :: "DuplicateKeyError" :: "EmptyRangeError" :: "NegativeLengthError" :: "DifferentLengthsError" :: "NegativeDurationError" :: "NegativeFileSizeError" :: "TimeoutError"
  :: "InvalidDateError" :: "InvalidTimeError" :: "NegativePeriodError" :: List.map fst output_errors
  @ List.map fst file_errors @ List.map fst input_errors @ List.map fst json_errors @ List.map fst json_body_errors @ List.map fst http_errors
  @ List.map fst websocket_errors @ List.map fst websocket_connect_errors @ List.map fst tls_errors @ [ fst connection_busy ]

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
    ("DifferentLengthsError", "The lengths are different: both must have as many bytes.");
    ("NegativeDurationError", "The duration is negative: a duration counts time, from 0.");
    ("NegativeFileSizeError", "The size is negative: a size counts bytes, from 0.");
    ("TimeoutError", "The wait took longer than its limit.");
    ("InvalidDateError", "The date does not exist: its month has no such day, or its year is not from 1 to 9999.");
    ("InvalidTimeError", "The time does not exist: a time goes from 00:00:00 to 23:59:59.999999.");
    ("NegativePeriodError", "The period is negative: a period counts days, weeks, months or years, from 0.");
    ("ConversionError", "The value cannot be converted: a text that is not a number, a date, a time, a timezone, hexadecimal digits or base64, a number that does not fit, codes that do not make one symbol, or bytes that are not a text.");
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
  @ file_errors @ input_errors @ json_errors @ json_body_errors @ http_errors @ websocket_errors @ websocket_connect_errors @ tls_errors @ [ connection_busy ]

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
  &&
  let rec no_empty_part i = i >= n - 1 || ((p.[i] <> '/' || p.[i + 1] <> '/') && no_empty_part (i + 1)) in
  no_empty_part 0

(* A part added to a path: not empty, and without "/". *)
let path_part_valid p = p <> "" && not (String.contains p '/')

(* A path from parts, or None when one is not valid. *)
let path_of_parts parts = if parts <> [] && List.for_all path_part_valid parts then Some (String.concat "/" parts) else None

let path_join base part = if not (path_part_valid part) then None else Some (if base = "/" then "/" ^ part else base ^ "/" ^ part)

(* ---------- Dates and times ----------

   The usual calendar, for every year from 1 to 9999, like ISO 8601: also before 1582, when
   it was not in use yet. A day is a number, 0 for 1 January 1970, and a time is in
   microseconds. There are no leap seconds. The C runtime takes the same steps: see
   src/runtime/dates.c and timezones.c. *)

let months = [ "January"; "February"; "March"; "April"; "May"; "June"; "July"; "August"; "September"; "October"; "November"; "December" ]
let weekdays = [ "Monday"; "Tuesday"; "Wednesday"; "Thursday"; "Friday"; "Saturday"; "Sunday" ]
let period_units = [ "Days"; "Weeks"; "Months"; "Years" ]

let days_in_month year month =
  match month with
  | 2 -> if year mod 4 = 0 && (year mod 100 <> 0 || year mod 400 = 0) then 29 else 28
  | 4 | 6 | 9 | 11 -> 30
  | _ -> 31

(* Years are counted from 1 March here, so the day added every four years is their last one.
   719468 is the number of days from 1 March of the year 0 to 1 January 1970. *)
let day_number (year, month, day) =
  let y = if month <= 2 then year - 1 else year in
  let since_march = (month + 9) mod 12 in
  (365 * y) + (y / 4) - (y / 100) + (y / 400) + (((153 * since_march) + 2) / 5) + day - 1 - 719468

let date_of_day n =
  let n = n + 719468 in
  let era = n / 146097 and day = n mod 146097 in
  let y = (day - (day / 1460) + (day / 36524) - (day / 146096)) / 365 in
  let day = day - ((365 * y) + (y / 4) - (y / 100)) in
  let since_march = ((5 * day) + 2) / 153 in
  let month = if since_march < 10 then since_march + 3 else since_march - 9 in
  ((400 * era) + y + (if month <= 2 then 1 else 0), month, day - (((153 * since_march) + 2) / 5) + 1)

let first_day = day_number (1, 1, 1)
let last_day = day_number (9999, 12, 31)

(* From 0, Monday. *)
let weekday_of n = (n + 719470) mod 7

(* The date a period after another one, or before it when [sign] is -1. A month with no such
   day gives its last day and the first one of the next month. *)
let date_plus ~sign (year, month, day) (value : int64) unit =
  (* That many days are more than there are, so the date is then too far, whatever the unit. *)
  let n = sign * Int64.to_int (min value 4_000_000L) in
  let to_day n = if n < first_day || n > last_day then `Too_far else `Date (date_of_day n) in
  match unit with
  | "Days" -> to_day (day_number (year, month, day) + n)
  | "Weeks" -> to_day (day_number (year, month, day) + (7 * n))
  | _ ->
      let all = (12 * year) + month - 1 + if unit = "Years" then 12 * n else n in
      if all < 12 || all >= 12 * 10000 then `Too_far
      else
        let year = all / 12 and month = (all mod 12) + 1 in
        let last = days_in_month year month in
        if day <= last then `Date (year, month, day) else `Missing ((year, month, last), (year, month + 1, 1))

let day_length = 86_400_000_000L

(* The microseconds since 1970 of a date and a time, as if the clocks showed UTC. *)
let clock_number date (hour, minute, second, microsecond) =
  let seconds = Int64.of_int ((3600 * hour) + (60 * minute) + second) in
  Int64.add (Int64.mul (Int64.of_int (day_number date)) day_length) (Int64.add (Int64.mul seconds 1_000_000L) (Int64.of_int microsecond))

(* Rounded down, also below 0. *)
let floor_div a b = if a < 0L then Int64.sub (Int64.div (Int64.add a 1L) b) 1L else Int64.div a b

let of_clock_number n =
  let day = floor_div n day_length in
  let left = Int64.sub n (Int64.mul day day_length) in
  let second = Int64.to_int (Int64.div left 1_000_000L) and microsecond = Int64.to_int (Int64.rem left 1_000_000L) in
  (date_of_day (Int64.to_int day), (second / 3600, second / 60 mod 60, second mod 60, microsecond))

(* An instant stops one day before both ends of the calendar, so its date is one in every
   timezone. *)
let first_instant = clock_number (1, 1, 2) (0, 0, 0, 0)
let last_instant = clock_number (9999, 12, 30) (23, 59, 59, 999_999)
let instant_valid n = n >= first_instant && n <= last_instant

(* ISO 8601 texts. *)
let date_text (year, month, day) = sprintf "%04d-%02d-%02d" year month day

let time_text (hour, minute, second, microsecond) =
  sprintf "%02d:%02d:%02d%s" hour minute second (if microsecond = 0 then "" else sprintf ".%06d" microsecond)

let date_time_text (date, time) = date_text date ^ "T" ^ time_text time
let instant_text n = date_time_text (of_clock_number n) ^ "Z"

(* The number that [n] digits of a text make, or -1 when they are not all digits. *)
let digits_at text at n =
  let rec go i number =
    if i = n then number
    else match text.[at + i] with '0' .. '9' as c -> go (i + 1) ((10 * number) + Char.code c - 48) | _ -> -1
  in
  go 0 0

let read_date text =
  if String.length text <> 10 || text.[4] <> '-' || text.[7] <> '-' then None
  else
    let year = digits_at text 0 4 and month = digits_at text 5 2 and day = digits_at text 8 2 in
    if year >= 1 && month >= 1 && month <= 12 && day >= 1 && day <= days_in_month year month then Some (year, month, day) else None

(* 09:30:00, then maybe a dot and one to six digits: more would be dropped. *)
let read_time text =
  let n = String.length text in
  if n < 8 || n = 9 || n > 15 || text.[2] <> ':' || text.[5] <> ':' || (n > 8 && text.[8] <> '.') then None
  else
    let hour = digits_at text 0 2 and minute = digits_at text 3 2 and second = digits_at text 6 2 in
    let microsecond = if n = 8 then 0 else digits_at (text ^ String.make (15 - n) '0') 9 6 in
    if hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59 && second >= 0 && second <= 59 && microsecond >= 0 then
      Some (hour, minute, second, microsecond)
    else None

let read_date_time text =
  let n = String.length text in
  if n < 19 || text.[10] <> 'T' then None
  else match (read_date (String.sub text 0 10), read_time (String.sub text 11 (n - 11))) with Some d, Some t -> Some (d, t) | _ -> None

(* A date and a time, then Z or how far from UTC they are: +01:00. *)
let read_instant text =
  let n = String.length text in
  let at length ~minutes =
    match read_date_time (String.sub text 0 length) with
    | None -> None
    | Some (d, t) ->
        let instant = Int64.sub (clock_number d t) (Int64.mul (Int64.of_int minutes) 60_000_000L) in
        if instant_valid instant then Some instant else None
  in
  if n > 0 && text.[n - 1] = 'Z' then at (n - 1) ~minutes:0
  else if n > 6 && (text.[n - 6] = '+' || text.[n - 6] = '-') && text.[n - 3] = ':' then
    let hours = digits_at text (n - 5) 2 and minutes = digits_at text (n - 2) 2 in
    if hours < 0 || hours > 23 || minutes < 0 || minutes > 59 then None
    else at (n - 6) ~minutes:((if text.[n - 6] = '-' then -1 else 1) * ((60 * hours) + minutes))
  else None

(* A place of the IANA database, or UTC: the variant of Timezone, Europe/Paris, and what its
   clocks did, as src/timezones.txt writes it (see tools/timezones.py). *)
type timezone = { z_variant : string; z_name : string; z_clocks : string }

let timezones : timezone list Lazy.t =
  lazy
    (List.tl (String.split_on_char '\n' (String.trim Runtime.timezone_clocks))
    |> List.concat_map (fun line ->
           let end_ = String.index line ';' in
           let z_clocks = String.sub line (end_ + 1) (String.length line - end_ - 1) in
           List.map
             (fun z_name ->
               let z_variant =
                 if z_name = "UTC" then "Utc"
                 else String.concat "" (String.split_on_char '/' z_name |> List.concat_map (String.split_on_char '_') |> List.concat_map (String.split_on_char '-'))
               in
               { z_variant; z_name; z_clocks })
             (String.split_on_char ' ' (String.sub line 0 end_)))
    |> List.sort (fun a b -> compare a.z_name b.z_name))

(* What the clocks of a timezone did, in seconds: the distance from UTC before any change,
   each change with the distance from then on, and the two changes of every year after them
   when there are some: the usual distance, the summer one, then when each starts. *)
type year_day = { y_month : int; y_week : int; y_weekday : int; y_after : int }

type clocks = {
  c_first : int;
  c_at : int64 array;
  c_distance : int array;
  c_yearly : (int * int * year_day * year_day) option;
}

let read_clocks text =
  let numbers s = List.map int_of_string (String.split_on_char ',' s) in
  match String.split_on_char ';' text with
  | [ distances; changes; yearly ] ->
      let distances = Array.of_list (numbers distances) in
      let at = ref (-5364662400L) and number = ref 0L and found = ref [] in
      String.iter
        (fun c ->
          match c with
          | '0' .. '9' -> number := Int64.add (Int64.mul !number 36L) (Int64.of_int (Char.code c - 48))
          | 'a' .. 'z' -> number := Int64.add (Int64.mul !number 36L) (Int64.of_int (Char.code c - 87))
          | c ->
              at := Int64.add !at !number;
              number := 0L;
              found := (!at, distances.(Char.code c - 65)) :: !found)
        changes;
      let found = Array.of_list (List.rev !found) in
      {
        c_first = distances.(0);
        c_at = Array.map fst found;
        c_distance = Array.map snd found;
        c_yearly =
          (if yearly = "" then None
           else
             match numbers yearly with
             | [ usual; summer; m; w; d; a; m'; w'; d'; a' ] ->
                 Some
                   ( distances.(usual), distances.(summer), { y_month = m; y_week = w; y_weekday = d; y_after = a },
                     { y_month = m'; y_week = w'; y_weekday = d'; y_after = a' } )
             | _ -> failwith "timezones.txt")
      }
  | _ -> failwith "timezones.txt"

(* The clocks of a timezone, read once. *)
let clocks_of : string -> clocks =
  let read = Hashtbl.create 4 in
  fun variant ->
    match Hashtbl.find_opt read variant with
    | Some clocks -> clocks
    | None ->
        let clocks = read_clocks (List.find (fun z -> z.z_variant = variant) (Lazy.force timezones)).z_clocks in
        Hashtbl.add read variant clocks;
        clocks

(* The seconds since 1970 of a day like the last Sunday of March, on the clocks there. *)
let year_day_at year { y_month = month; y_week = week; y_weekday = weekday; y_after = after } =
  let first = day_number (year, month, 1) in
  (* 0 is Sunday here. *)
  let day = 1 + ((weekday - ((weekday_of first + 1) mod 7) + 7) mod 7) + (7 * (week - 1)) in
  let day = if day > days_in_month year month then day - 7 else day in
  Int64.add (Int64.mul (Int64.of_int (first + day - 1)) 86400L) (Int64.of_int after)

(* The time around [at], in seconds, when the clocks did not change: from when, until when,
   and how far from UTC they are. *)
let clocks_at clocks (at : int64) =
  let n = Array.length clocks.c_at in
  (* How many changes there are up to then. *)
  let rec passed low high =
    if low = high then low else let middle = (low + high) / 2 in if clocks.c_at.(middle) <= at then passed (middle + 1) high else passed low middle
  in
  let k = passed 0 n in
  let from, distance = if k = 0 then (Int64.min_int, clocks.c_first) else (clocks.c_at.(k - 1), clocks.c_distance.(k - 1)) in
  if k < n then (from, clocks.c_at.(k), distance)
  else
    match clocks.c_yearly with
    | None -> (from, Int64.max_int, distance)
    | Some (usual, summer, starts, ends) ->
        let (year, _, _), _ = of_clock_number (Int64.mul at 1_000_000L) in
        let changes year =
          let start = (Int64.sub (year_day_at year starts) (Int64.of_int usual), summer) and end_ = (Int64.sub (year_day_at year ends) (Int64.of_int summer), usual) in
          if fst start < fst end_ then [ start; end_ ] else [ end_; start ]
        in
        List.fold_left
          (fun (from, until, distance) (change, after) ->
            if change <= from then (from, until, distance)
            else if change <= at then (change, until, after)
            else (from, min until change, distance))
          (from, Int64.max_int, distance)
          (List.concat_map changes [ year - 1; year; year + 1 ])

(* What the clocks of a timezone show at an instant, as a clock number. *)
let local_of_instant variant instant =
  let _, _, distance = clocks_at (clocks_of variant) (floor_div instant 1_000_000L) in
  Int64.add instant (Int64.mul (Int64.of_int distance) 1_000_000L)

(* The instants when the clocks of a timezone show this, one in general. They show it twice
   when they went back, and never when they jumped over it: then, when they did. *)
let instants_of_local variant (local : int64) =
  let clocks = clocks_of variant in
  let second = floor_div local 1_000_000L in
  let part = Int64.sub local (Int64.mul second 1_000_000L) in
  let micros seconds = Int64.mul seconds 1_000_000L in
  (* Clocks are less than a day from UTC. *)
  let rec go at found jump =
    let from, until, distance = clocks_at clocks at in
    let shown = Int64.sub second (Int64.of_int distance) in
    let found = if shown >= from && shown < until then Int64.add (micros shown) part :: found else found in
    let jump = if shown < from && jump = None then Some from else jump in
    if until > Int64.add second 86400L then (List.rev found, jump) else go until found jump
  in
  match go (Int64.sub second 86400L) [] None with
  | [ instant ], _ -> if instant_valid instant then `Instant instant else `Too_far
  | first :: second :: _, _ -> `Repeated (first, second)
  | [], Some jump -> `Skipped (micros jump)
  | [], None -> `Too_far

(* A number and its unit: each unit, with how many of the smallest one it holds. The
   total, in the smallest unit, is never below 0 and fits in 64 bits. *)
let quantities =
  [
    ("Duration", [ ("Microseconds", 1L); ("Milliseconds", 1000L); ("Seconds", 1_000_000L); ("Minutes", 60_000_000L); ("Hours", 3_600_000_000L) ]);
    (* By powers of 1000, like FileSize's to_string. *)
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

(* A length of time, in microseconds, from the largest unit it has to the smallest, so
   nothing is dropped: "1 min 30 s", "2 h 0 min 5 s". *)
let duration_text (total : int64) =
  let rec parts left = function
    | [] -> []
    | _ when left = 0L -> []
    | (name, unit) :: smaller -> (Int64.div left unit, name) :: parts (Int64.rem left unit) smaller
  in
  let rec from_largest = function (0L, _) :: rest -> from_largest rest | parts -> parts in
  let units = List.rev (List.map2 (fun name (_, unit) -> (name, unit)) [ "µs"; "ms"; "s"; "min"; "h" ] (List.assoc "Duration" quantities)) in
  if total = 0L then "0 s" else String.concat " " (List.map (fun (n, name) -> sprintf "%Ld %s" n name) (from_largest (parts total units)))

let quantity_text name value unit = (if name = "Duration" then duration_text else file_size_text) (quantity_total name value unit)

(* How a number is written in bytes: on how many, and whether it can be negative. A number on
   8 bytes is always signed, like an Integer, and one on a single byte has no order. *)
let integer_formats = [ ("Unsigned16", (2, false)); ("Signed16", (2, true)); ("Unsigned32", (4, false)); ("Signed32", (4, true)); ("Signed64", (8, true)) ]
let byte_orders = [ "BigEndian"; "LittleEndian" ]

(* The 64 digits of each form of base64. Standard also ends with =, to have groups of four. *)
let base64_formats =
  [
    ("Standard", "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/");
    ("Url", "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_");
  ]

(* Built-in unions, available everywhere like the built-in errors. *)
let builtin_unions =
  [ ("OutputError", List.map fst output_errors); ("DivisionError", [ "DivisionByZeroError"; "OverflowError" ]);
    ("RandomDecimalError", [ "EmptyRangeError"; "OverflowError" ]);
    ("DurationError", [ "NegativeDurationError"; "OverflowError" ]);
    ("PeriodError", [ "MissingDayError"; "OverflowError" ]);
    ("LocalTimeError", [ "SkippedTimeError"; "RepeatedTimeError"; "OverflowError" ]);
    ("FileSizeError", [ "NegativeFileSizeError"; "OverflowError" ]); ("InputError", [ "NotUtf8TextError"; "UnknownInputError" ]);
    ("JsonError", List.map fst json_errors);
    ("JsonBodyError", List.map fst (json_errors @ json_body_errors));
    ("ServeError", [ "PortInUseError"; "PortPermissionError"; "AddressError" ]);
    ( "HttpError",
      [ "InvalidUrlError"; "HostNotFoundError"; "ConnectionRefusedError"; "ConnectionResetError"; "ConnectionLostError"; "CertificateError"; "TlsProtocolError";
        "InvalidResponseError"; "ResponseTooLargeError"; "RedirectError"; "TimeoutError" ] );
    ("WebSocketError", List.map fst websocket_errors @ [ "TimeoutError" ]);
    ( "WebSocketConnectError",
      [ "InvalidWebSocketUrlError"; "HostNotFoundError"; "ConnectionRefusedError"; "ConnectionResetError"; "ConnectionLostError"; "CertificateError"; "TlsProtocolError";
        "InvalidResponseError"; "WebSocketRefusedError"; "TimeoutError" ] );
    ("TlsError", [ "CertificateError"; "TlsProtocolError"; "ConnectionLostError"; "ConnectionBusyError"; "TimeoutError" ]);
    ("TcpConnectError", [ "AddressError"; "HostNotFoundError"; "ConnectionRefusedError"; "TimeoutError" ]);
    ("TcpError", [ "ConnectionLostError"; "ConnectionBusyError"; "ResponseTooLargeError"; "NegativeLengthError"; "ConversionError"; "TimeoutError" ]) ]
  @ file_unions

(* The names of dates and times: see Dates and times. *)
let date_names =
  [ "Date"; "Time"; "DateTime"; "Period"; "Instant"; "Month"; "Weekday"; "PeriodUnit"; "Timezone"; "MissingDayError"; "SkippedTimeError"; "RepeatedTimeError" ]

let builtin_types =
  [ "Integer"; "Float"; "Decimal"; "Rounding"; "Symbol"; "Bytes"; "IntegerFormat"; "ByteOrder"; "Base64Format"; "Path"; "File"; "Directory"; "FileSize"; "FileSizeUnit"; "Duration"; "DurationUnit"; "Stopwatch"; "LineReader"; "Line"; "FileWriter"; "InputReader"; "InputLine"; "HttpServer"; "HttpRequest"; "HttpResponse"; "HttpMethod"; "HttpStatus"; "HttpHeader"; "Stop"; "WebSocket"; "WebSocketMessage"; "WebSocketText"; "WebSocketBytes"; "WebSocketClose"; "WebSocketRequest"; "WebSocketRoom"; "Tls"; "Tcp"; "TcpConnection"; "String"; "Boolean"; "Nothing"; "Result"; "Async"; "Task"; "Channel"; "Sender"; "Error"; "List"; "Map"; "Entry"; "Set"; "Test"; "Assert"; "Maybe"; "Secret" ]
  @ date_names @ error_types @ List.map fst builtin_unions

let importable =
  [ "Output"; "Input"; "Random"; "Clock"; "Integer"; "Float"; "Decimal"; "Rounding"; "Symbol"; "Bytes"; "IntegerFormat"; "ByteOrder"; "Base64Format"; "Path"; "File"; "Directory"; "FileSize"; "FileSizeUnit"; "Duration"; "DurationUnit"; "Stopwatch"; "LineReader"; "Line"; "FileWriter"; "InputReader"; "InputLine"; "HttpServer"; "HttpRequest"; "HttpResponse"; "HttpMethod"; "HttpStatus"; "HttpHeader"; "Stop"; "WebSocket"; "WebSocketMessage"; "WebSocketText"; "WebSocketBytes"; "WebSocketClose"; "WebSocketRequest"; "WebSocketRoom"; "Tls"; "Tcp"; "TcpConnection"; "String"; "Boolean"; "Nothing"; "Result"; "Task"; "Channel"; "Sender"; "Error"; "List"; "Map"; "Entry"; "Set"; "Test"; "Assert"; "Maybe"; "Secret" ]
  @ date_names @ error_types @ List.map fst builtin_unions

(* These are declared like a program's own types, so it can add functions to them. *)
let () =
  let declared =
    [ "Rounding"; "IntegerFormat"; "ByteOrder"; "Base64Format"; "FileSizeUnit"; "DurationUnit"; "HttpMethod"; "HttpStatus"; "HttpHeader"; "WebSocketText"; "WebSocketBytes"; "WebSocketClose"; "WebSocketRequest"; "Tcp" ]
    @ List.filter (fun n -> n <> "Instant") date_names
  in
  built_in_type := (fun n -> List.mem n builtin_types || List.mem n importable);
  takes_functions := fun n -> List.mem n extensible_names || List.mem n declared || not (!built_in_type n)

let field t n = (n, no_pos, { tname = t; targs = []; tpos = no_pos; tfunc = None })

(* What WebSockets add to the program importing them, like types it would declare itself:
   a message is a text or bytes, a server's handler ends with a WebSocketClose, and a
   client starts with a WebSocketRequest. *)
let websocket_types : type_decl list =
  List.map
    (fun (n, fields) -> { tdname = n; tdpos = no_pos; tparams_decl = []; implements = []; fields; json_keys = [] })
    [
      ("WebSocketText", [ field "String" "text" ]);
      ("WebSocketBytes", [ field "Bytes" "bytes" ]);
      ("WebSocketClose", [ field "Integer" "code"; field "String" "reason" ]);
      ("WebSocketRequest", [ field "String" "url"; field "FileSize" "max_message_size"; field "Duration" "ping_every"; field "Tls" "tls" ]);
    ]

let websocket_message : union_decl =
  {
    uname = "WebSocketMessage";
    uparams = [];
    upos = no_pos;
    members = List.map (fun n -> { tname = n; targs = []; tpos = no_pos; tfunc = None }) [ "WebSocketText"; "WebSocketBytes" ];
    variants = [];
    uimplements = [];
  }

(* The same for a Tcp, where to connect. *)
let tcp_types : type_decl list =
  [ { tdname = "Tcp"; tdpos = no_pos; tparams_decl = []; implements = []; fields = [ field "String" "host"; field "Integer" "port" ]; json_keys = [] } ]

(* Whether a program imports one of the built-in names starting like this. *)
let imports_some prefix imports = List.exists (fun (m, n, _) -> m = "vex" && String.starts_with ~prefix n) imports

(* What dates and times add to every program, like types it would declare itself: a text gives
   a date without importing any of their names. The C of those not used is left out. Dates,
   times and periods are checked when they are made (see infer_desc). *)
let date_types : type_decl list =
  List.map
    (fun (n, implements, fields) -> { tdname = n; tdpos = no_pos; tparams_decl = []; implements; fields; json_keys = [] })
    [
      ("Date", [], [ field "Integer" "year"; field "Month" "month"; field "Integer" "day" ]);
      ("Time", [], [ field "Integer" "hour"; field "Integer" "minute"; field "Integer" "second"; field "Integer" "microsecond" ]);
      ("DateTime", [], [ field "Date" "date"; field "Time" "time" ]);
      ("Period", [], [ field "Integer" "value"; field "PeriodUnit" "unit" ]);
      ("MissingDayError", [ ("Error", no_pos) ], [ field "Date" "last_of_month"; field "Date" "first_of_next_month" ]);
      ("SkippedTimeError", [ ("Error", no_pos) ], [ field "Instant" "clock_change" ]);
      ("RepeatedTimeError", [ ("Error", no_pos) ], [ field "Instant" "first"; field "Instant" "second" ]);
    ]

let is_date_type n = List.exists (fun d -> d.tdname = n) date_types

(* The message() of those that are errors: a text, with fields of the error inside. *)
let date_messages : func list =
  let named tname = { tname; targs = []; tpos = no_pos; tfunc = None } in
  List.map
    (fun (n, parts) ->
      let text = Text (List.map (function `Text t -> Lit t | `Field f -> Interp { var = "error"; fields = [ f ]; ipos = no_pos }) parts) in
      {
        owner = Receiver ("error", no_pos, named n);
        owner_params = [];
        tparams = [];
        fname = "message";
        fpos = no_pos;
        is_async = false;
        params = [];
        ret = named "String";
        body = [ Return (no_pos, { desc = text; pos = no_pos; range = no_pos }) ];
        fend = no_pos;
      })
    [
      ("MissingDayError", [ `Text "The month has no such day: it ends on "; `Field "last_of_month"; `Text ", and the next one starts on "; `Field "first_of_next_month"; `Text "." ]);
      ("SkippedTimeError", [ `Text "The clocks jump over this time: they change at "; `Field "clock_change"; `Text "." ]);
      ("RepeatedTimeError", [ `Text "The clocks show this time twice: at "; `Field "first"; `Text ", then at "; `Field "second"; `Text "." ]);
    ]

(* A checked program with the types built in like declared ones: those of dates and times,
   and those of WebSockets and of Tcp when it imports them. *)
let with_built_in_types (p : program) =
  let p = { p with types = p.types @ date_types; funcs = p.funcs @ date_messages } in
  let p = if imports_some "Tcp" p.imports then { p with types = p.types @ tcp_types } else p in
  if imports_some "WebSocket" p.imports then { p with unions = p.unions @ [ websocket_message ]; types = p.types @ websocket_types } else p

let t_date = T_user ("Date", [])
let t_time = T_user ("Time", [])
let t_date_time = T_user ("DateTime", [])
let t_period = T_user ("Period", [])

let websocket_request = T_user ("WebSocketRequest", [])

let tcp_client = T_user ("Tcp", [])

let websocket_handler = T_func (true, [ ("socket", T_web_socket) ], T_user ("WebSocketClose", []))

(* What a room's join gives each text to: how to close the socket, or None to go on. *)
let room_on_message = T_func (true, [ ("text", T_string) ], T_maybe (T_user ("WebSocketClose", [])))

(* Declared unions, each one flattened to the errors it can hold, and declared types
   with their resolved fields. *)
type unions = {
  decls : (string, union_decl) Hashtbl.t;
  leaves_of : (string, string list) Hashtbl.t;
  oneof : (string, unit) Hashtbl.t;  (* the unions of types that are not errors *)
  joined : (string, ty list) Hashtbl.t;  (* the types each of these joins, as it writes them: Leaf<T>, Branch<T> *)
  enums : (string, union_decl) Hashtbl.t;  (* enumerables, with their variants *)
  types : (string, type_decl) Hashtbl.t;
  fields_of : (string, (string * ty) list) Hashtbl.t;
  contracts : (string, contract_decl) Hashtbl.t;
  (* each contract's functions, resolved: name -> (async, parameters, result) *)
  sigs_of : (string, (string * (bool * (string * ty) list * ty)) list) Hashtbl.t;
  params_of : (string, string list) Hashtbl.t;  (* the type parameters of a generic type or union *)
  (* Made once asked for: the tags of an enumerable (see variant_tags), what a union holds (see held_by). *)
  tags_of : (string, (string, int) Hashtbl.t) Hashtbl.t;
  held_of : (string, Name_set.t) Hashtbl.t;
}

let params_of u n = Option.value ~default:[] (Hashtbl.find_opt u.params_of n)

(* A type with f applied to each type written in it: Map<K, V> gives Map<f K, f V>. What
   looks for type parameters goes through it, and it lists every type, with no last case for
   the rest: OCaml asks for a type added later here, so its parameters cannot be missed. *)
let map_inside (f : ty -> ty) = function
  | T_user (n, a) -> T_user (n, List.map f a)
  | T_oneof (n, a) -> T_oneof (n, List.map f a)
  | T_result (a, b) -> let a = f a in T_result (a, f b)
  | T_async a -> T_async (f a)
  | T_task a -> T_task (f a)
  | T_channel a -> T_channel (f a)
  | T_sender a -> T_sender (f a)
  | T_list a -> T_list (f a)
  | T_set a -> T_set (f a)
  | T_maybe a -> T_maybe (f a)
  | T_secret a -> T_secret (f a)
  | T_map (a, b) -> let a = f a in T_map (a, f b)
  | T_entry (a, b) -> let a = f a in T_entry (a, f b)
  | T_func (x, ps, r) -> let ps = List.map (fun (n, t) -> (n, f t)) ps in T_func (x, ps, f r)
  | ( T_integer | T_float | T_decimal | T_symbol | T_bytes | T_path | T_file | T_directory | T_file_size | T_duration | T_instant
    | T_stopwatch | T_line_reader | T_line | T_file_writer | T_input_reader | T_input_line | T_http_server | T_http_request | T_http_response
    | T_stop | T_web_socket | T_web_socket_room | T_tls | T_tcp_connection | T_string | T_boolean | T_nothing | T_exit_code | T_error _ | T_union _
    | T_enum _ | T_param _ | T_test | T_contract _ ) as t -> t

(* The types written in a type, in order: K, then V, in Map<K, V>. *)
let types_inside t =
  let found = ref [] in
  ignore (map_inside (fun a -> found := a :: !found; a) t);
  List.rev !found

(* A type with its type parameters replaced: List<T> with T = Book is List<Book>. *)
let rec subst (s : (string * ty) list) t =
  if s = [] then t
  else match t with T_param p -> Option.value ~default:t (List.assoc_opt p s) | t -> map_inside (subst s) t

(* Whether a type still names the type parameter p. *)
let rec mentions p = function T_param q -> p = q | t -> List.exists (mentions p) (types_inside t)

(* The type arguments of Page<Book>, by parameter: [T = Book]. *)
let bind u n args =
  let ps = params_of u n in
  if List.length ps = List.length args then List.combine ps args else []

let fields_of_t u n args =
  let fields = Hashtbl.find u.fields_of n in
  match bind u n args with [] -> fields | bound -> List.map (fun (f, t) -> (f, subst bound t)) fields

(* The types a union of types joins, with its type arguments: a Leaf<Book> and a Branch<Book>
   for a Tree<Book>. Each has its own name, since a union holds a generic type once. *)
let joined_by u n args =
  let joined = Hashtbl.find u.joined n in
  match bind u n args with [] -> joined | bound -> List.map (subst bound) joined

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

(* The types written as an ISO 8601 text: "2026-12-28", "09:30:00"... *)
let is_iso t = t = t_date || t = t_time || t = t_date_time || t = T_instant

(* Why a type has no JSON form, or None when it has one: String, Integer, Float, Decimal,
   Boolean, enumerables (their variant's name), List, Maybe (null), Map<String, ...>
   (an object), and declared types made of them (an object of their fields). With [any], a
   type parameter may stand for a type that has one: what is told is true of every type. *)
let json_refusal ?(any = false) (u : unions) (top : ty) : string option =
  (* The type with no JSON form, where it is, and why when its name does not say it. *)
  let says subject whole detail =
    match (subject, detail) with
    | None, "" -> Some (sprintf "%s has no JSON form." (show_ty top))
    | None, d -> Some (sprintf "%s has no JSON form: %s." (show_ty top) d)
    | Some s, d ->
        Some
          (sprintf "%s has no JSON form: %s is %s%s." (show_ty top) s (with_article (show_ty whole)) (if d = "" then "" else ", and " ^ d))
  in
  (* Each type is looked at once, however many fields have it. *)
  let seen = Hashtbl.create 8 in
  let rec go subject whole t =
    match t with
    | T_string | T_integer | T_float | T_decimal | T_boolean | T_enum _ -> None
    (* Their ISO texts. A Period is a number and its unit, like a Duration. *)
    | T_instant -> None
    | T_user _ when is_iso t -> None
    | T_user _ when t = t_period -> says subject whole ""
    | T_param _ when any -> None
    | T_list i -> go subject whole i
    | T_maybe (T_maybe _) ->
        says subject whole "in JSON, null would be both Maybe.None and Maybe.Some(value = Maybe.None), so a Maybe cannot hold a Maybe"
    | T_maybe i -> go subject whole i
    | T_map (T_string, v) -> go subject whole v
    | T_map _ -> says subject whole "the keys of a JSON object are texts, so only a Map<String, ...> has a JSON form"
    | T_user (n, args) ->
        if Hashtbl.mem seen t then None
        else begin
          Hashtbl.add seen t ();
          List.find_map
            (fun (f, ft) -> go (Some (sprintf "the field \"%s\" of %s" f (show_ty t))) ft ft)
            (fields_of_t u n args)
        end
    | T_oneof (n, _) -> says subject whole (if subject = None then "unions have none yet" else sprintf "%s is a union: unions have no JSON form yet" n)
    | T_param p -> says subject whole (sprintf "%s stands for any type: JSON needs the type itself" p)
    | T_secret _ -> says subject whole "JSON would show what it hides"
    | _ -> says subject whole ""
  in
  go None top top

(* What a type with no JSON form is told: what JSON holds. *)
let json_hint =
  "JSON holds String, Integer, Float, Decimal, Boolean, Date, Time, DateTime, Instant, enumerables, List, Maybe, Map<String, ...>, and types made of them."

let leaves (u : unions) = function
  | T_error n -> [ n ]
  | T_union n | T_oneof (n, _) -> Hashtbl.find u.leaves_of n
  | _ -> []

(* The same as a set, to look for some in a union of any size. *)
let held_by (u : unions) = function
  | T_error n -> Name_set.singleton n
  | T_union n | T_oneof (n, _) -> (
      match Hashtbl.find_opt u.held_of n with
      | Some held -> held
      | None ->
          let held = Name_set.of_list (Hashtbl.find u.leaves_of n) in
          Hashtbl.add u.held_of n held;
          held)
  | _ -> Name_set.empty

(* The types a pattern of a match on types stands for: a type, or every type of a union. *)
let type_leaves (u : unions) = function
  | T_user (n, _) | T_enum n -> [ n ]
  | t -> leaves u t

let subset a b = List.for_all (fun x -> List.mem x b) a
let all_in (held : Name_set.t) names = List.for_all (fun x -> Name_set.mem x held) names
let minus a b = List.filter (fun x -> not (List.mem x b)) a

(* Whether a value of type t can be given as this union of types: t is one of them, or a
   union of some of them. The names tell it, then the type arguments of the generic ones. *)
let joins u union t =
  match (union, type_leaves u t) with
  | T_oneof (n, args), (_ :: _ as names) when all_in (held_by u union) names ->
      let same = function T_user (_, _ :: _) as t -> List.mem t (joined_by u n args) | _ -> true in
      List.for_all same (match t with T_oneof (m, a) -> joined_by u m a | t -> [ t ])
  | _ -> false

(* "AppError (OutputError, OverflowError)": a union shown with what it is declared with. *)
let show_full u t =
  match t with
  | T_union n when List.mem_assoc n builtin_unions || n = "Error" -> n
  | T_union n | T_oneof (n, _) ->
      sprintf "%s (%s)" (show_ty t)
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
  | _ when is_error a && is_error b -> all_in (held_by u b) (leaves u a)
  | T_result (v1, e1), T_result (v2, e2) -> subtype u v1 v2 && subtype u e1 e2
  (* Lists never change, so a list of narrower values is a list of wider ones. *)
  | T_list a, T_list b -> subtype u a b
  (* A key is found by being equal, so keys must be of the same type. *)
  | T_map (k1, v1), T_map (k2, v2) | T_entry (k1, v1), T_entry (k2, v2) -> k1 = k2 && subtype u v1 v2
  | T_set a, T_set b -> a = b
  | T_maybe a, T_maybe b | T_secret a, T_secret b -> subtype u a b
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
    (* Every built-in reads as a text with to_string(), and so goes inside "${...}". *)
    (T_integer, "to_string", [], T_string);
    (T_float, "to_string", [], T_string);
    (T_boolean, "to_string", [], T_string);
    (T_string, "to_string", [], T_string);
    (* Exact up to 2^53, the nearest Float above. *)
    (T_integer, "to_float", [], T_float);
    (* Conversions say in their type when they can fail. Text is read like a Vex literal:
       "-12" or "2.5", without spaces, exponents or a leading "+". *)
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
    (* What to_hex and to_base64 write: a ConversionError for anything else. *)
    (T_string, "parse_hex", [], T_result (T_bytes, T_error "ConversionError"));
    (T_string, "parse_base64", [ ("format", T_enum "Base64Format") ], T_result (T_bytes, T_error "ConversionError"));
    (T_bytes, "length", [], T_integer);
    (T_bytes, "is_empty", [], T_boolean);
    (T_bytes, "get", [ ("index", T_integer) ], T_maybe T_integer);
    (* A number on several bytes, and a part: Maybe.None unless they are all there. *)
    (T_bytes, "integer_at", [ ("index", T_integer); ("format", T_enum "IntegerFormat"); ("order", T_enum "ByteOrder") ], T_maybe T_integer);
    (T_bytes, "slice", [ ("start", T_integer); ("length", T_integer) ], T_maybe T_bytes);
    (* Where the value is first, from start, counted from the first byte. *)
    (T_bytes, "position_of", [ ("value", T_bytes); ("start", T_integer) ], T_maybe T_integer);
    (T_bytes, "xor", [ ("value", T_bytes) ], T_result (T_bytes, T_error "DifferentLengthsError"));
    ( T_integer,
      "to_bytes",
      [ ("format", T_enum "IntegerFormat"); ("order", T_enum "ByteOrder") ],
      T_result (T_bytes, T_error "ConversionError") );
    (* The bytes of the value, after these ones. *)
    (T_bytes, "append", [ ("value", T_bytes) ], T_bytes);
    (T_bytes, "equals", [ ("value", T_bytes) ], T_boolean);
    (T_bytes, "to_integers", [], T_list T_integer);
    (* Two lowercase digits a byte: [104, 105] is "6869". *)
    (T_bytes, "to_hex", [], T_string);
    (* Four digits for each three bytes. *)
    (T_bytes, "to_base64", [ ("format", T_enum "Base64Format") ], T_string);
    (* 32 bytes that stand for these ones. *)
    (T_bytes, "to_sha256", [], T_bytes);
    (* The same, but only someone who knows the key can make them. *)
    (T_bytes, "to_hmac_sha256", [ ("key", T_bytes) ], T_bytes);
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
    (T_file_size, "to_string", [], T_string);
    (* Durations are compared by their lengths, whatever their units. *)
    (T_duration, "to_microseconds", [], T_integer);
    (T_duration, "equals", [ ("value", T_duration) ], T_boolean);
    (T_duration, "is_less_than", [ ("value", T_duration) ], T_boolean);
    (T_duration, "is_greater_than", [ ("value", T_duration) ], T_boolean);
    (* In the smaller of both units, so nothing is dropped. *)
    (T_duration, "plus", [ ("value", T_duration) ], T_result (T_duration, T_error "OverflowError"));
    (T_duration, "minus", [ ("value", T_duration) ], T_result (T_duration, T_error "NegativeDurationError"));
    (* The whole length, not rounded: "1 min 30 s". *)
    (T_duration, "to_string", [], T_string);
    (* Since Clock.stopwatch() made it. *)
    (T_stopwatch, "elapsed", [], T_duration);
    (* Dates and times. An Instant is a point in time; a Date, a Time and a DateTime are what
       a calendar and a clock show somewhere, so the timezone is always given between them.
       A limit of the calendar is an OverflowError: years go from 1 to 9999. *)
    (T_instant, "to_date_time", [ ("timezone", T_enum "Timezone") ], t_date_time);
    (T_instant, "plus", [ ("value", T_duration) ], T_result (T_instant, T_error "OverflowError"));
    (T_instant, "minus", [ ("value", T_duration) ], T_result (T_instant, T_error "OverflowError"));
    (T_instant, "duration_since", [ ("value", T_instant) ], T_result (T_duration, T_error "NegativeDurationError"));
    (T_instant, "equals", [ ("value", T_instant) ], T_boolean);
    (T_instant, "is_before", [ ("value", T_instant) ], T_boolean);
    (T_instant, "is_after", [ ("value", T_instant) ], T_boolean);
    (T_instant, "to_string", [], T_string);
    (* When the clocks change, a time can come twice, or not at all. *)
    (t_date_time, "to_instant", [ ("timezone", T_enum "Timezone") ], T_result (T_instant, T_union "LocalTimeError"));
    (t_date_time, "to_string", [], T_string);
    (t_date, "weekday", [], T_enum "Weekday");
    (* One month after 31 January is no date: a MissingDayError holds the two around it. *)
    (t_date, "plus", [ ("value", t_period) ], T_result (t_date, T_union "PeriodError"));
    (t_date, "minus", [ ("value", t_period) ], T_result (t_date, T_union "PeriodError"));
    (t_date, "is_before", [ ("value", t_date) ], T_boolean);
    (t_date, "is_after", [ ("value", t_date) ], T_boolean);
    (t_date, "to_string", [], T_string);
    (t_time, "is_before", [ ("value", t_time) ], T_boolean);
    (t_time, "is_after", [ ("value", t_time) ], T_boolean);
    (t_time, "to_string", [], T_string);
    (T_enum "Month", "to_number", [], T_integer);
    (T_integer, "to_month", [], T_result (T_enum "Month", T_error "ConversionError"));
    (* As the IANA database writes it: Europe/Paris. *)
    (T_enum "Timezone", "name", [], T_string);
    (* ISO 8601: "2026-12-28", "09:30:00.250000", and with both, "2026-12-28T09:30:00", which
       is an instant once followed by Z or by an offset like +01:00. *)
    (T_string, "to_date", [], T_result (t_date, T_error "ConversionError"));
    (T_string, "to_time", [], T_result (t_time, T_error "ConversionError"));
    (T_string, "to_date_time", [], T_result (t_date_time, T_error "ConversionError"));
    (T_string, "to_instant", [], T_result (T_instant, T_error "ConversionError"));
    (T_string, "to_timezone", [], T_result (T_enum "Timezone", T_error "ConversionError"));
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
    (* The same request, which follows the redirects of the servers, up to so many. *)
    (T_http_request, "with_redirects", [ ("maximum", T_integer) ], T_http_request);
    (* Sent to the server of its URL, http or https, waiting at most for the limit, and
       reading a body of at most max_body_size. *)
    (T_http_request, "send", [ ("within", T_duration); ("max_body_size", T_file_size) ], T_async (T_result (T_http_response, T_union "HttpError")));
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
    (T_web_socket, "receive", [ ("within", T_duration) ], T_async (T_result (T_oneof ("WebSocketMessage", []), T_union "WebSocketError")));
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
    (* A connection, shared by the tasks that use it: one receives at a time, and those that
       send take turns. A send that did not leave in time cuts it. What came and was not given
       stays for the next call. secure gives the connection to use once TLS started. *)
    (tcp_client, "connect", [ ("within", T_duration) ], T_async (T_result (T_tcp_connection, T_union "TcpConnectError")));
    (T_tcp_connection, "send", [ ("bytes", T_bytes); ("within", T_duration) ], T_async (T_result (T_nothing, T_union "TcpError")));
    (T_tcp_connection, "receive", [ ("within", T_duration) ], T_async (T_result (T_maybe T_bytes, T_union "TcpError")));
    (T_tcp_connection, "receive_exactly", [ ("length", T_integer); ("within", T_duration) ], T_async (T_result (T_bytes, T_union "TcpError")));
    ( T_tcp_connection,
      "receive_until",
      [ ("byte", T_integer); ("within", T_duration); ("max_size", T_file_size) ],
      T_async (T_result (T_bytes, T_union "TcpError")) );
    (T_tcp_connection, "secure", [ ("tls", T_tls); ("within", T_duration) ], T_async (T_result (T_tcp_connection, T_union "TlsError")));
  ]

(* The functions called on the name of a built-in type, or of a built-in like Output. *)
let static_functions = function
  | "Output" -> [ "log" ]
  | "Input" -> [ "line"; "lines" ]
  | "Clock" -> [ "now"; "sleep"; "stopwatch" ]
  | "HttpResponse" -> [ "text"; "html"; "json"; "bytes"; "websocket" ]
  | "Stop" -> [ "on_signal" ]
  | "Random" -> [ "integer"; "decimal"; "boolean"; "bytes"; "pick"; "shuffle" ]
  | "Test" -> [ "run" ]
  | "Assert" -> [ "true"; "false"; "equal"; "fail" ]
  | "Path" -> [ "from_parts" ]
  | "Bytes" -> [ "from_integers" ]
  | "Symbol" -> [ "from_codes" ]
  | "Tls" -> [ "system"; "trusting" ]
  | _ -> []

(* The functions of the values of a built-in type, by its name. *)
let value_functions_of = function
  | "List" -> [ "length"; "is_empty"; "equals"; "get"; "first"; "last"; "append"; "map"; "filter"; "find"; "aggregate"; "sum"; "join"; "unique"; "to_map"; "to_set"; "to_json" ]
  | "Map" -> [ "length"; "is_empty"; "equals"; "get"; "has"; "with"; "without"; "keys"; "values"; "entries"; "to_json" ]
  | "Set" -> [ "length"; "is_empty"; "equals"; "has"; "with"; "without"; "union"; "intersection"; "difference"; "values"; "to_json" ]
  | "Channel" -> [ "receive"; "sender" ]
  | "Sender" -> [ "send" ]
  | "Secret" -> [ "reveal"; "equals" ]
  | n when List.mem n error_types || List.mem_assoc n builtin_unions -> [ "message" ]
  | n -> List.filter_map (fun (t, m, _, _) -> if show_ty t = n then Some m else None) methods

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

(* The status codes of HttpStatus, with the text written after the code: every final one
   of IANA's registry. A client treats any other like the first of its class, so each class
   has its first here: 200, 300, 400 and 500. *)
let http_statuses =
  [
    ("Ok", 200, "OK"); ("Created", 201, "Created"); ("Accepted", 202, "Accepted");
    ("NonAuthoritativeInformation", 203, "Non-Authoritative Information"); ("NoContent", 204, "No Content"); ("ResetContent", 205, "Reset Content");
    ("PartialContent", 206, "Partial Content"); ("MultiStatus", 207, "Multi-Status"); ("AlreadyReported", 208, "Already Reported"); ("ImUsed", 226, "IM Used");
    ("MultipleChoices", 300, "Multiple Choices"); ("MovedPermanently", 301, "Moved Permanently"); ("Found", 302, "Found"); ("SeeOther", 303, "See Other");
    ("NotModified", 304, "Not Modified"); ("UseProxy", 305, "Use Proxy"); ("TemporaryRedirect", 307, "Temporary Redirect"); ("PermanentRedirect", 308, "Permanent Redirect");
    ("BadRequest", 400, "Bad Request"); ("Unauthorized", 401, "Unauthorized"); ("PaymentRequired", 402, "Payment Required"); ("Forbidden", 403, "Forbidden");
    ("NotFound", 404, "Not Found"); ("MethodNotAllowed", 405, "Method Not Allowed"); ("NotAcceptable", 406, "Not Acceptable");
    ("ProxyAuthenticationRequired", 407, "Proxy Authentication Required"); ("RequestTimeout", 408, "Request Timeout"); ("Conflict", 409, "Conflict"); ("Gone", 410, "Gone");
    ("LengthRequired", 411, "Length Required"); ("PreconditionFailed", 412, "Precondition Failed"); ("ContentTooLarge", 413, "Content Too Large"); ("UriTooLong", 414, "URI Too Long");
    ("UnsupportedMediaType", 415, "Unsupported Media Type"); ("RangeNotSatisfiable", 416, "Range Not Satisfiable"); ("ExpectationFailed", 417, "Expectation Failed");
    ("ImATeapot", 418, "I'm a teapot"); ("MisdirectedRequest", 421, "Misdirected Request"); ("UnprocessableContent", 422, "Unprocessable Content"); ("Locked", 423, "Locked");
    ("FailedDependency", 424, "Failed Dependency"); ("TooEarly", 425, "Too Early"); ("UpgradeRequired", 426, "Upgrade Required"); ("PreconditionRequired", 428, "Precondition Required");
    ("TooManyRequests", 429, "Too Many Requests"); ("RequestHeaderFieldsTooLarge", 431, "Request Header Fields Too Large"); ("UnavailableForLegalReasons", 451, "Unavailable For Legal Reasons");
    ("InternalServerError", 500, "Internal Server Error"); ("NotImplemented", 501, "Not Implemented"); ("BadGateway", 502, "Bad Gateway");
    ("ServiceUnavailable", 503, "Service Unavailable"); ("GatewayTimeout", 504, "Gateway Timeout"); ("HttpVersionNotSupported", 505, "HTTP Version Not Supported");
    ("VariantAlsoNegotiates", 506, "Variant Also Negotiates"); ("InsufficientStorage", 507, "Insufficient Storage"); ("LoopDetected", 508, "Loop Detected");
    ("NotExtended", 510, "Not Extended"); ("NetworkAuthenticationRequired", 511, "Network Authentication Required");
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
  | T_async a | T_list a | T_set a | T_maybe a | T_secret a -> has_task a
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
  | T_async a | T_task a | T_sender a | T_list a | T_set a | T_maybe a | T_secret a -> has_channel a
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
  (* The two places a function type is allowed in are resolved by field_type_of. *)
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
  | "Instant" -> arity 0; T_instant
  | "Stopwatch" -> arity 0; T_stopwatch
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
  | "Tls" -> arity 0; T_tls
  | "TcpConnection" -> arity 0; T_tcp_connection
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
  | "Secret" -> (
      arity 1;
      match resolve u (List.hd t.targs) with
      | T_nothing -> fail t.tpos "Secret<Nothing> would hide nothing. Name what it holds, like Secret<String>."
      | v -> T_secret v)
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
  | n when Hashtbl.mem u.decls n ->
      arity (List.length (params_of u n));
      if Hashtbl.mem u.oneof n then T_oneof (n, List.map (resolve u) t.targs) else T_union n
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
  | n when List.mem n importable && static_functions n <> [] ->
      fail t.tpos
        (sprintf "%s is a name for functions, not a type. Call one of its functions, like %s.%s(...)." n n
           (List.hd (static_functions n)))
  | n when String.length n > 5 && String.sub n (String.length n - 5) 5 = "Error" ->
      fail t.tpos
        (did_you_mean n (type_names u) (sprintf "Unknown type '%s'. To group errors, declare:\nunion %s {\n    OutputError\n    OverflowError\n}" n n))
  | n -> fail t.tpos (did_you_mean n (type_names u) (sprintf "Unknown type '%s'." n))

(* A field's type, which may be a function: its parameters are named like any
   function's, and none of its parts is a function itself. *)
let field_type_of (u : unions) (t : type_expr) : ty =
  match t.tfunc with
  | None -> resolve u t
  | Some (is_async, params, ret) ->
      let seen = ref Name_set.empty in
      let params =
        List.map
          (fun (n, ppos, te) ->
            if Name_set.mem n !seen then fail ppos (sprintf "The parameter \"%s\" is declared twice." n);
            seen := Name_set.add n !seen;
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

(* How the type n, declared [at], promises the contract c too, besides those it keeps. A
   built-in one is not the program's to change. *)
let to_promise kind n at kept c =
  if at == no_pos then sprintf "%s is built in, so it cannot promise it: hold it in a type of yours that implements %s." n c
  else sprintf "To promise it, write: %s %s implements %s { ... }" kind n (String.concat ", " (List.map fst kept @ [ c ]))

(* Names one per line, each once, like the members of a union. *)
let listed_once names =
  String.concat "" (List.rev_map (sprintf "    %s\n") (List.fold_left (fun l n -> if List.mem n l then l else n :: l) [] names))

(* The same type, written in two places. *)
let rec same_type_expr (a : type_expr) (b : type_expr) =
  a.tname = b.tname && List.length a.targs = List.length b.targs && List.for_all2 same_type_expr a.targs b.targs

let once_in_union n union =
  sprintf "The union \"%s\" holds %s twice, with other types: an arm names %s alone, so it could not tell one from the other.\n\
           Put each one in a type with its own name, like type SomeName { value: %s<...> }." union n n n

let check_unions (decls : union_decl list) (types : type_decl list) (contracts : contract_decl list) : unions =
  let u =
    {
      decls = Hashtbl.create 8;
      leaves_of = Hashtbl.create 8;
      oneof = Hashtbl.create 8;
      joined = Hashtbl.create 8;
      enums = Hashtbl.create 8;
      types = Hashtbl.create 8;
      fields_of = Hashtbl.create 8;
      contracts = Hashtbl.create 8;
      sigs_of = Hashtbl.create 8;
      params_of = Hashtbl.create 8;
      tags_of = Hashtbl.create 8;
      held_of = Hashtbl.create 8;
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
                 (if is_pascal i then sprintf "There is no contract named %s. Declare it: contract %s { ... }" i i
                  else sprintf "There is no contract named %s. %s" i (pascal_message "Contracts" Fun.id i))))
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
          uparams = [];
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
      uparams = [];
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
      (match (d.uparams, d.uimplements) with
       | _ :: _, (c, ipos) :: _ ->
           fail ipos (sprintf "A generic union cannot implement %s yet: that comes with constraints on type parameters." c)
       | _ -> ());
      Hashtbl.add u.params_of d.uname (List.map fst d.uparams);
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
  List.iter (fun d -> fresh_params d.uparams) decls;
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
        let seen = ref Name_set.empty and acc = ref [] and held = ref Name_set.empty and kinds = ref [] in
        List.iter
          (fun (m : type_expr) ->
            if List.mem_assoc m.tname d.uparams then
              fail m.tpos
                (sprintf "%s is a type parameter, so it cannot be in a union itself: an arm would have no type to name.\n\
                          Hold it in a type, like type Found<%s> { value: %s }, and write Found<%s> here."
                   m.tname m.tname m.tname m.tname))
          d.members;
        List.iter
          (fun (m : type_expr) ->
            (* No member is a type at all: these were meant as variants. *)
            if not (List.exists known d.members) then
              fail m.tpos
                (did_you_mean m.tname (type_names u)
                   (sprintf "%s is not a type. A union joins existing types.\nTo declare your own variants, write: enumerable %s {\n%s%s}"
                      m.tname d.uname (listed_once (List.map (fun (m : type_expr) -> m.tname) d.members))
                      (if List.for_all (fun (o : type_expr) -> o.tname = m.tname) d.members then "    ...\n" else "")));
            if Name_set.mem m.tname !seen then
              fail m.tpos
                (if m.targs = [] || List.exists (fun (o : type_expr) -> o != m && same_type_expr o m) d.members then
                   sprintf "%s is listed twice in the union \"%s\"." m.tname name
                 else once_in_union m.tname name);
            seen := Name_set.add m.tname !seen;
            let is_error_member, l =
              if Hashtbl.mem u.decls m.tname then begin
                let l = flatten (name :: path) m.tname in
                (not (Hashtbl.mem u.oneof m.tname), l)
              end
              else
                match with_type_params (List.map fst d.uparams) (fun () -> resolve u m) with
                | t when is_error t -> (true, [ m.tname ])
                | T_user (n, _) | T_enum n -> (false, [ n ])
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
            List.iter
              (fun x ->
                if not (Name_set.mem x !held) then begin
                  held := Name_set.add x !held;
                  acc := x :: !acc
                end)
              l)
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
  (* The types each union of types joins, now that every name is known to be one or not. *)
  let rec join name =
    if not (Hashtbl.mem u.joined name) then begin
      let d = Hashtbl.find u.decls name in
      let found = Hashtbl.create 8 and acc = ref [] in
      with_type_params (List.map fst d.uparams) (fun () ->
        List.iter
          (fun (m : type_expr) ->
            let types = match resolve u m with T_oneof (n, args) -> join n; joined_by u n args | t -> [ t ] in
            List.iter
              (fun t ->
                let n = match t with T_user (n, _) | T_enum n -> n | _ -> assert false in
                match Hashtbl.find_opt found n with
                | None -> Hashtbl.add found n t; acc := t :: !acc
                | Some other when other = t -> ()
                | Some _ -> fail m.tpos (once_in_union n name))
              types)
          d.members);
      Hashtbl.add u.joined name (List.rev !acc)
    end
  in
  List.iter
    (fun d ->
      if Hashtbl.mem u.oneof d.uname then begin
        join d.uname;
        List.iter
          (fun (p, ppos) ->
            if not (List.exists (mentions p) (Hashtbl.find u.joined d.uname)) then
              fail ppos (sprintf "No type of the union \"%s\" uses %s, so it would mean nothing. Remove it, or use it, like SomeType<%s>." d.uname p p))
          d.uparams
      end
      else if d.uparams <> [] then
        fail d.upos (sprintf "An error cannot be generic, so a union of errors takes no type parameters: declare %s without them." d.uname))
    decls;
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
                  let kept, kind, at =
                    match Hashtbl.find_opt u.types leaf with
                    | Some t -> (t.implements, "type", t.tdpos)
                    | None -> (
                        let e = Hashtbl.find u.enums leaf in
                        (e.uimplements, "enumerable", e.upos))
                  in
                  if not (List.mem_assoc c kept) then
                    fail ipos
                      (sprintf "%s implements %s, so each of its types must too, but %s does not.\n%s" d.uname c leaf
                         (to_promise kind leaf at kept c)))
                (Hashtbl.find u.leaves_of d.uname))
            promises)
    decls;
  (* Variants: capitalized, each once, at least two. *)
  List.iter
    (fun d ->
      let seen = ref Name_set.empty in
      List.iter
        (fun (v, vpos) ->
          if not (is_pascal v) then fail vpos (pascal_message "Variants" Fun.id v);
          if Name_set.mem v !seen then fail vpos (sprintf "The variant \"%s\" is declared twice in %s." v d.uname);
          seen := Name_set.add v !seen;
          let is_type v = List.mem v builtin_types || Hashtbl.mem u.types v || Hashtbl.mem u.decls v in
          if is_type v then begin
            let names = List.sort_uniq compare (List.map fst d.variants) in
            (* A union holds declared types, enumerables, errors and other unions. *)
            let joins v =
              v <> d.uname
              && (List.mem v error_types || Hashtbl.mem u.enums v || Hashtbl.mem u.decls v
                 || match Hashtbl.find_opt u.types v with Some t -> t.tparams_decl = [] | None -> false)
            in
            let others = List.filter (fun v -> not (is_type v || Hashtbl.mem u.enums v)) names in
            fail vpos
              (sprintf "%s is a type, so it cannot be a variant here. %s" v
                 (if List.length names < 2 || not (List.for_all (fun v -> joins v || List.mem v others) names) then "Choose another name for this variant."
                  else
                    sprintf "To join existing types, write: union %s {\n%s}%s" d.uname (listed_once (List.map fst d.variants))
                      (match others with
                       | [] -> ""
                       | first :: _ ->
                           sprintf "\nEach one must be a type, so declare %s too, like: type %s { ... }" (and_list others) first)))
          end)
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
      uparams = [];
      members = [];
      variants = List.map (fun v -> (v, no_pos)) rounding_variants;
      uimplements = [];
    };
  (* The units of quantities, how a number is written in bytes, and HttpMethod, HttpStatus and
     HttpHeader for the HTTP server and client. *)
  List.iter
    (fun (n, vs) -> Hashtbl.add u.enums n { uname = n; upos = no_pos; uparams = []; members = []; variants = List.map (fun v -> (v, no_pos)) vs; uimplements = [] })
    (List.map (fun (n, units) -> (n ^ "Unit", List.map fst units)) quantities
    @ [ ("IntegerFormat", List.map fst integer_formats); ("ByteOrder", byte_orders); ("Base64Format", List.map fst base64_formats); ("HttpMethod", List.map fst http_methods); ("HttpStatus", List.map (fun (v, _, _) -> v) http_statuses); ("HttpHeader", List.map fst http_headers);
        ("Month", months); ("Weekday", weekdays); ("PeriodUnit", period_units); ("Timezone", List.map (fun z -> z.z_variant) (Lazy.force timezones)) ]);
  u

(* Generic code: a declared type, or a function, with its type parameters. *)
type generic = {
  g_pos : pos;  (* where it is declared: no other is there *)
  g_params : string list;  (* for a function, those of its type, then its own *)
  g_show : ty list -> string;  (* how messages write it with these type arguments: only its name with none *)
}

(* A place in generic code that uses other generic code, or itself, with these type
   arguments, written with the type parameters of the code it is in. *)
type generic_use = { g_in : generic; g_of : generic; g_args : ty list; g_at : pos }

(* Generic code is compiled once for each list of types it is used with. When it comes back
   to itself with a type parameter inside another type, like type Nested<T> { deeper:
   Maybe<Nested<List<T>>> }, each one asks for a larger one, without end: Nested<List<T>>,
   Nested<List<List<T>>>... This finds the uses to blame, each with the way back to the code
   it is in, itself first. It is exact: a use links each type parameter to those it is given
   to, as it is or inside another type, and the types compiled have an end unless a circle
   of links has one of the second kind. *)
let growing_uses (uses : generic_use list) : (generic_use * generic_use list) list =
  let links use =
    List.concat
      (List.map2
         (fun q arg ->
           List.filter_map
             (fun p -> if mentions p arg then Some ((use.g_in.g_pos, p), (use.g_of.g_pos, q), arg <> T_param p) else None)
             use.g_in.g_params)
         use.g_of.g_params use.g_args)
  in
  let next = Hashtbl.create 16 in
  List.iter (fun use -> List.iter (fun (a, b, _) -> Hashtbl.add next a (b, use)) (links use)) uses;
  (* The shortest way from the places in the queue to goal, each with the uses that led there. *)
  let rec way seen goal = function
    | [] -> None
    | (place, path) :: _ when place = goal -> Some (List.rev path)
    | (place, _) :: rest when Hashtbl.mem seen place -> way seen goal rest
    | (place, path) :: rest ->
        Hashtbl.add seen place ();
        way seen goal (rest @ List.map (fun (b, use) -> (b, use :: path)) (Hashtbl.find_all next place))
  in
  List.filter_map
    (fun use ->
      List.find_map
        (fun (a, b, grows) -> if grows then way (Hashtbl.create 16) a [ (b, []) ] else None)
        (links use)
      |> Option.map (fun back -> (use, use :: back)))
    uses

(* Refuses generic code that comes back to itself with a larger type each time. [problem]
   says it from its name and the way it does, and [fix] from what to write here, and what
   is written. A use already refused, like an again with other types, is not told twice. *)
let check_growth (uses : generic_use list) problem fix =
  let refused = List.map fst !errors in
  List.iter
    (fun (use, circle) ->
      if not (List.mem use.g_at refused) then
      recover () @@ fun () ->
      let own = List.map (fun p -> T_param p) use.g_in.g_params in
      (* Nested<T> -> Nested<List<T>>: each use, with the types those before it give. *)
      let _, shown =
        List.fold_left
          (fun (args, shown) step ->
            let args = List.map (subst (List.combine step.g_in.g_params args)) step.g_args in
            (args, step.g_of.g_show args :: shown))
          (own, [ use.g_in.g_show own ])
          circle
      in
      (* What to write here: the type parameter itself where it is inside another type. *)
      let kept arg =
        match List.find_opt (fun p -> mentions p arg) use.g_in.g_params with Some p -> T_param p | None -> arg
      in
      fail use.g_at
        (sprintf "%s\n%s"
           (problem (use.g_in.g_show []) (String.concat " -> " (List.rev shown)))
           (fix (use.g_of.g_show (List.map kept use.g_args)) (use.g_of.g_show use.g_args))))
    (growing_uses uses)

(* Resolves every field, then refuses a type that holds itself: it could never be built. *)
let check_types (u : unions) (types : type_decl list) (decls : union_decl list) : unit =
  List.iter
    (fun d ->
      recover () @@ fun () ->
      let seen = ref Name_set.empty in
      let fields =
        List.map
          (fun (f, fpos, te) ->
            check_lowercase fpos "Field" f;
            if Name_set.mem f !seen then fail fpos (sprintf "The field \"%s\" is declared twice." f);
            seen := Name_set.add f !seen;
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
      let taken = ref Names.empty and key_of = found_in (List.map (fun (f, key, kpos) -> (f, (key, kpos))) d.json_keys) in
      List.iter
        (fun (f, fpos, _) ->
          let key, kpos = Option.value ~default:(f, fpos) (key_of f) in
          (match Names.find_opt key !taken with
           | Some other ->
               fail kpos (sprintf "The fields \"%s\" and \"%s\" of %s have the same JSON key, \"%s\". Give each its own." other f d.tdname key)
           | None -> ());
          taken := Names.add key f !taken)
        d.fields)
    types;
  stop_on_errors ();
  let own d = List.map (fun (p, _) -> T_param p) d.tparams_decl in
  let generic d =
    { g_pos = d.tdpos; g_params = List.map fst d.tparams_decl; g_show = (fun args -> show_ty (T_user (d.tdname, args))) }
  in
  let generic_union (d : union_decl) =
    { g_pos = d.upos; g_params = List.map fst d.uparams; g_show = (fun args -> show_ty (T_oneof (d.uname, args))) }
  in
  let generic_named n =
    match Hashtbl.find_opt u.types n with Some d -> generic d | None -> generic_union (Hashtbl.find u.decls n)
  in
  (* The generic types and unions that the fields of a generic type name, or the types of a
     generic union, at any depth. *)
  let uses = ref [] in
  let look_in g_in written =
    let rec look (te : type_expr) =
      match te.tfunc with
      | Some (_, params, ret) -> List.iter (fun (_, _, p) -> look p) params; look ret
      | None ->
          List.iter look te.targs;
          if params_of u te.tname <> [] then
            uses := { g_in; g_of = generic_named te.tname; g_args = List.map (resolve u) te.targs; g_at = te.tpos } :: !uses
    in
    if g_in.g_params <> [] then with_type_params g_in.g_params (fun () -> List.iter look written)
  in
  List.iter (fun d -> look_in (generic d) (List.map (fun (_, _, te) -> te) d.fields)) types;
  List.iter (fun (d : union_decl) -> look_in (generic_union d) d.members) decls;
  check_growth !uses
    (sprintf "The type \"%s\" holds itself with a larger type each time (%s), so there would be no end of types to compile.")
    (sprintf "Keep the same type each time: write %s, not %s.");
  stop_on_errors ();
  (* A value is kept inside another one when it is a field's, an Entry's, or what a Result
     gives. So is a Secret's: it always holds one, wherever it is kept. The others, like a
     List's, a Maybe's or a Result's error, are kept elsewhere, if there is one. Generic types are followed with their type arguments: Box<Node> holds a
     Node. The key of an Entry never holds one: see map_key. *)
  let ends = Hashtbl.create 16 in
  let rec holds path t =
    match t with
    | (T_user (n, _) | T_error n) when not (Hashtbl.mem ends t) && Hashtbl.mem u.types n ->
        if List.mem t path then
          fail (Hashtbl.find u.types n).tdpos
            (sprintf "The type \"%s\" holds itself (%s), so it could never be built." n
               (String.concat " -> " (List.rev_map show_ty (t :: path))));
        let args = match t with T_user (_, args) -> args | _ -> [] in
        List.iter (fun (_, ft) -> holds (t :: path) ft) (fields_of_t u n args);
        Hashtbl.add ends t ()
    | T_result (v, _) | T_entry (_, v) | T_secret v -> holds (t :: path) v
    | _ -> ()
  in
  List.iter (fun d -> holds [] (if is_error_decl d then T_error d.tdname else T_user (d.tdname, own d))) types;
  (* The keys given with json "..." in a type that has no JSON form: nothing would use them. *)
  List.iter
    (fun d ->
      recover () @@ fun () ->
      match d.json_keys with
      | [] -> ()
      | (_, _, kpos) :: _ ->
          Option.iter
            (fun why ->
              fail kpos
                (sprintf "%s\nIts fields are never written in JSON, so remove %s." why
                   (String.concat ", " (List.map (fun (_, key, _) -> sprintf "json \"%s\"" key) d.json_keys))))
            (json_refusal ~any:true u (T_user (d.tdname, own d))))
    types

(* Resolves the functions each contract promises. *)
let check_contracts (u : unions) (contracts : contract_decl list) : unit =
  List.iter
    (fun c ->
      recover () @@ fun () ->
      let seen = ref Name_set.empty in
      let sigs =
        List.map
          (fun sg ->
            check_lowercase sg.s_pos "Function" sg.s_name;
            if Name_set.mem sg.s_name !seen then
              fail sg.s_pos (sprintf "The contract %s lists \"%s\" twice." c.cname sg.s_name);
            seen := Name_set.add sg.s_name !seen;
            if sg.s_name = "new" then
              fail sg.s_pos "A contract promises functions of values. new builds a value, so it cannot be in a contract.";
            if sg.s_name = "equals" then
              fail sg.s_pos "Every type already compares its values with equals, so a contract cannot promise it.";
            if sg.s_name = "to_json" then
              fail sg.s_pos
                "Every type with a JSON form already has to_json, so a contract cannot promise it.\n\
                 Promise a function with another name, like as_json(): String, which each type writes: return label.to_json()";
            let pseen = ref Name_set.empty in
            let params =
              List.map
                (fun (n, ppos, te) ->
                  check_lowercase ppos "Parameter" n;
                  if Name_set.mem n !pseen then fail ppos (sprintf "The parameter \"%s\" is declared twice." n);
                  pseen := Name_set.add n !pseen;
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
  | T_oneof (n, _) when Hashtbl.mem u.decls n -> List.mem_assoc c (Hashtbl.find u.decls n).uimplements
  | _ -> false

(* Why values of type t cannot be compared, or None when they can: two values are equal
   when they are the same variant, or hold the same fields, with equal values inside. *)
let not_comparable u t =
  (* Each type is looked at once, however many fields have it. One in a secret is compared in
     another way (see same), so it is looked at apart. *)
  let seen = Hashtbl.create 8 in
  let rec look hidden t =
    let go = look hidden and t_seen = (hidden, t) in
    match t with
    | T_secret i -> look true i
    (* Looking for a key takes a time that depends on the others, so it says which are there. *)
    | (T_map _ | T_set _) when hidden -> Some (sprintf "%s in a Secret" (match t with T_map _ -> "Map" | _ -> "Set"))
    | T_integer | T_float | T_decimal | T_symbol | T_bytes | T_string | T_boolean | T_nothing | T_duration | T_instant -> None
    | T_func _ -> Some "function"
    | T_list i | T_maybe i | T_map (_, i) | T_entry (_, i) -> go i
    | T_set _ -> None
    | T_enum _ -> None
    | (T_oneof _ | T_user _) when Hashtbl.mem seen t_seen -> None
    | T_oneof (n, args) ->
        Hashtbl.add seen t_seen ();
        List.find_map go (joined_by u n args)
    | T_user (n, args) ->
        Hashtbl.add seen t_seen ();
        List.find_map (fun (_, ft) -> go ft) (fields_of_t u n args)
    | T_param p -> Some p
    | t -> Some (show_ty t)
  in
  look false t

(* The variants of an enumerable, in order: a variant's tag is its place, from 1. *)
let variants_of u n = List.map fst (Hashtbl.find u.enums n).variants

let variant_tags u n =
  match Hashtbl.find_opt u.tags_of n with
  | Some tags -> tags
  | None ->
      let tags = Hashtbl.create 16 in
      List.iteri (fun i v -> Hashtbl.replace tags v (i + 1)) (variants_of u n);
      Hashtbl.add u.tags_of n tags;
      tags

let variant_tag u n v = Hashtbl.find (variant_tags u n) v
let has_variant u n v = Hashtbl.mem (variant_tags u n) v

let field_type u pos t f =
  match t with
  | T_enum n ->
      fail pos (sprintf "%s is an enumerable: its variants are only names, so it has no field \"%s\"." n f)
  | T_oneof (n, _) ->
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
  | T_secret _ -> fail pos (sprintf "A Secret hides what it holds, so it has no field \"%s\". reveal() is the only way to read it." f)
  | (T_duration | T_file_size) when f = "value" -> T_integer
  | (T_duration | T_file_size) when f = "unit" -> T_enum (show_ty t ^ "Unit")
  | T_duration | T_file_size -> 
      fail pos (did_you_mean f [ "value"; "unit" ] (sprintf "%s has no field \"%s\". Its fields are: value, unit." (show_ty t) f))
  | _ ->
  match declared u t with
  | Some n -> (
      let fields = Hashtbl.find u.fields_of n in
      match List.assoc_opt f fields with
      | Some ft -> (
          match match t with T_user (_, args) -> subst (bind u n args) ft | _ -> ft with
          | T_nothing -> fail pos (sprintf "The field \"%s\" of %s is Nothing, so there is nothing to read." f (with_article (show_ty t)))
          | ft -> ft)
      | None ->
          fail pos
            (if fields = [] then sprintf "%s has no fields." n
             else
               did_you_mean f (List.map fst fields)
                 (sprintf "%s has no field \"%s\". Its fields are: %s." n f (String.concat ", " (List.map fst fields)))))
  | None -> fail pos (sprintf "%s has no fields." (with_article (show_ty t)) |> String.capitalize_ascii)

let is_result = function T_result _ -> true | _ -> false

(* A value written in the code: a constructor given only these is checked at compile time.
   What holds others, like a list, an Entry or a Result, is one when they all are. Some can
   change later, like a Stop or a WebSocketRoom, but every run makes the same new one, and
   new, which is not async, can call none of their functions: it always answers the same. *)
let rec is_literal (e : expr) =
  match e.desc with
  | Int _ | Float _ | Empty_set _ -> true
  | Text parts -> List.for_all (function Lit _ -> true | Interp _ -> false) parts
  | List_lit items -> List.for_all is_literal items
  | Map_lit entries -> List.for_all (fun (_, key, value) -> is_literal key && is_literal value) entries
  | Variant (_, _, held) -> Option.fold ~none:true ~some:is_literal held
  (* A value of a type, built from literals: Size(width = 1) or Size { width = 1 }. A Test
     holds a function. *)
  | (Call (n, args) | Construct (n, args)) when is_upper n.[0] && n <> "Test" ->
      List.for_all (fun a -> is_literal a.value) args
  | _ -> false

(* The call of a new that could fail, but gives its value without a Result, since the
   compiler runs it: what to say where a Result is expected. *)
let checked_already (e : Typed.expr) =
  match e.desc with
  | Typed.New call when is_result call.callee.ret && not (is_result e.ty) ->
      Some (call.callee.of_type, "Every argument is written in the code, so the compiler already checked this value: it cannot fail.")
  | _ -> None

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

(* await match ... { ... } waits for what each arm gives: it is the same match, with an await
   in each arm. One written there starts before its call, and one put there, where it does. *)
let awaiting_arms (matched : expr) =
  let awaited e = { e with desc = Await e } in
  let arm (a : arm) =
    { a with
      body =
        (match a.body with
         | Value e -> Value (awaited e)
         | Block (ss, close) -> Block (List.map (function Yield (p, e) -> Yield (p, awaited e) | s -> s) ss, close)) }
  in
  match matched.desc with Match (x, arms) -> { matched with desc = Match (x, List.map arm arms) } | _ -> matched

(* The expressions of the parser's tree, each one its own, however alike two are. *)
module Exprs = Hashtbl.Make (struct
  type t = expr

  let equal = ( == )
  let hash (e : expr) = Hashtbl.hash ((e.pos.line * 1000) + e.pos.col)
end)

(* An argument read alone, to find what a type parameter stands for: see ask. *)
type asked = {
  read : Typed.expr;
  mistakes : (pos * string) list;  (* those listed while reading it, each once *)
  constructs : (pos * Typed.call) list;  (* what it adds to pending *)
  calls_generic : generic_use list;  (* what it adds to generic_uses *)
}

type ctx = {
  unions : unions;
  methods_tbl : (string * string, Typed.func) Hashtbl.t;  (* (type, name): functions of values *)
  ctors : (string, Typed.func) Hashtbl.t;  (* type: its new *)
  statics : (string * string, Typed.func) Hashtbl.t;  (* (type, name): functions of the type itself *)
  self_type : string option;  (* the type whose function is being checked *)
  pending : (pos * Typed.call) list ref;  (* constructor calls to evaluate at compile time *)
  current : func option;  (* None at the top level *)
  within : func option;  (* the function with a name the code is in, also inside an anonymous one *)
  generic_uses : generic_use list ref;  (* the calls of generic functions in generic functions *)
  asked : asked Exprs.t;  (* the arguments of generic calls already read alone, in the function being checked *)
  ret_ty : ty;  (* expected return type; T_exit_code at the top level *)
  returned : expr list;  (* the matches whose value the return being checked gives: its own, and those its arms give *)
  async_ok : bool;  (* await is allowed: async functions and the console top level *)
  no_spawn : bool;  (* in what an arm gives a variable for tasks: no spawn can be there *)
  has_output : bool;
}

(* Whether a value of this type may be an error, or hold one. *)
let rec fails = function
  | T_result _ -> true
  | T_list t | T_set t | T_maybe t | T_secret t -> fails t
  | T_map (k, v) | T_entry (k, v) -> fails k || fails v
  | _ -> false

(* A variable whose type is to_handle, and that nothing reads. *)
let never_read ctx name t =
  match t with
  | T_result _ ->
      sprintf "\"%s\" is never read, so its error would be lost. %s\nAn arm with nothing to do gives Nothing: Result.Error -> Nothing" name
        (if is_result ctx.ret_ty then "Use 'try' to pass the error on, or 'match' to handle it." else "Handle it with 'match'.")
  | T_maybe _ -> sprintf "\"%s\" is never read, so nothing handles its absence. Handle it with 'match', or remove this variable." name
  | t when fails t -> sprintf "\"%s\" is never read, so the errors it holds would be lost. Look for one, for example with find, and match it." name
  | _ -> sprintf "\"%s\" is never read. Use it, or remove this variable." name

(* The built-in functions of a value's type, as they are called: plus(value = <Period>). *)
let shown_functions t =
  let show (_, name, params, _) =
    sprintf "%s(%s)" name (String.concat ", " (List.map (fun (p, pt) -> sprintf "%s = <%s>" p (show_ty pt)) params))
  in
  String.concat ", " (List.filter_map (fun ((rt, _, _, _) as m) -> if rt = t then Some (show m) else None) methods)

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

(* The names of the variables usable at one place of the program, with their types. A name
   added again hides the first one: the variable matched, inside an arm that names its type.
   Finding one takes about as long in a program of a thousand variables as in one of ten. *)
module Scope = struct
  type t = { found : (int * ty) Names.t; count : int }  (* each name's place, from the first one added, and its type *)

  let empty = { found = Names.empty; count = 0 }
  let add name ty scope = { found = Names.add name (scope.count, ty) scope.found; count = scope.count + 1 }
  let with_all names scope = List.fold_left (fun scope (name, ty) -> add name ty scope) scope names
  let has name scope = Names.mem name scope.found
  let find name scope = Option.map snd (Names.find_opt name scope.found)
  let names scope = List.map fst (Names.bindings scope.found)

  (* Those of [names] that are in the scope, with their types, each once, the latest added first. *)
  let among names scope =
    Name_set.of_list names |> Name_set.elements
    |> List.filter_map (fun name -> Option.map (fun (place, ty) -> (place, (name, ty))) (Names.find_opt name scope.found))
    |> List.sort (fun (a, _) (b, _) -> Int.compare b a)
    |> List.map snd
end

(* Whether a type, or a built-in like Output, has this name. *)
let exists u n =
  List.mem n importable || Hashtbl.mem u.types n || Hashtbl.mem u.enums n || Hashtbl.mem u.decls n || Hashtbl.mem u.contracts n

(* How a value of the type n is made, for who looked for one where there is none. *)
let how_made u n =
  let error = "\nTo fail with an error of yours, declare one: type NotFoundError implements Error { ... }" in
  match n with
  | "Integer" -> "An Integer is written directly, like 12, or read from a text: text.to_integer()."
  | "Float" -> "A Float is written directly, like 2.5, or read from a text: text.to_float()."
  | "Decimal" -> "A Decimal is built with Decimal(value = 2.50), or read from a text: text.to_decimal()."
  | "String" -> "A String is written directly, like \"Ada\"."
  | "Symbol" -> "A Symbol is built with Symbol(value = \"é\")."
  | "Bytes" -> "Bytes are built with Bytes(value = [104, 105])."
  | "Path" -> "A Path is built with Path(value = \"src/main.vex\")."
  | "Boolean" -> "Write Boolean.True or Boolean.False."
  | "Instant" -> "The clock gives one: Clock.now(). A text too: \"2026-12-28T09:30:00Z\".to_instant()."
  | "Stopwatch" -> "The clock starts one: Clock.stopwatch()."
  | "Tls" -> "Tls.system() trusts the certificates that the computer trusts, and Tls.trusting(certificates = ...) only those of a text."
  | "TcpConnection" -> "A Tcp opens one: Tcp(host = \"localhost\", port = 6379).connect(within = ...)."
  | "Maybe" -> "Write Maybe.Some(value = ...) or Maybe.None."
  | "Result" -> "Write Result.Ok(value = ...) or Result.Error(value = ...)."
  | "List" -> "A list is written with its items, like [1, 2], or List<Integer>() when it is empty."
  | "Map" -> "A map is written with its keys and values, like [\"apple\": 1.20], or Map<String, Float>() when it is empty."
  | "Set" -> "A set is made from a list, like [1, 2].to_set(), or written Set<Integer>() when it is empty."
  | "Entry" -> "An entry is made with Entry(key = ..., value = ...)."
  | "Secret" -> "A secret is made with Secret(value = ...)."
  | "Task" -> "A task is started by spawn: variable page: Task<...> = spawn ..."
  | "Channel" -> "A channel is made with the type of its values, like Channel<String>(capacity = 64)."
  | "Sender" -> "A sender comes from its channel: channel.sender()."
  | "LineReader" -> "A file gives one: file.lines()."
  | "Line" -> "A LineReader gives them: reader.next()."
  | "FileWriter" -> "A file gives one: file.writer()."
  | "InputReader" -> "The console gives one: Input.lines()."
  | "InputLine" -> "An InputReader gives them: reader.next()."
  | "WebSocket" -> "It is given to the handler of HttpResponse.websocket(...) or of WebSocketRequest(...).open(...)."
  | "Error" -> "It is a contract, which error types implement." ^ error
  | "Nothing" -> "It is no value: a function with nothing to give returns Result<Nothing, ...>, and succeeds with Result.Ok."
  | "File" | "Directory" | "FileSize" | "Duration" | "HttpServer" | "HttpRequest" | "WebSocketRoom" -> sprintf "Build one with %s(...)." n
  | _ when Hashtbl.mem u.types n -> sprintf "Build one with %s(...)." n
  | _ when Hashtbl.mem u.enums n -> sprintf "Write one of its variants, like %s.%s." n (List.hd (variants_of u n))
  | _ when Hashtbl.mem u.contracts n -> sprintf "Its values are those of the types that implement it: type Name implements %s { ... }" n
  | _ when List.mem n error_types -> sprintf "Only built-in functions give %s.%s" (with_article n) error
  | _ when Hashtbl.mem u.decls n -> (
      match List.find_opt (fun leaf -> not (List.mem leaf error_types)) (leaves u (T_oneof (n, []))) with
      | Some leaf when Hashtbl.mem u.enums leaf -> sprintf "Its values are those of its types, like %s.%s." leaf (List.hd (variants_of u leaf))
      | Some leaf -> sprintf "Its values are those of its types, like %s(...)." leaf
      | None -> "Only built-in functions give its errors." ^ error)
  | _ when static_functions n <> [] -> sprintf "Call one of its functions, like %s.%s(...)." n (List.hd (static_functions n))
  | _ -> ""

(* A mistyped keyword before a value, like retrun 0, reads as a variable. *)
let unknown_variable u env pos name =
  unknown_names := name :: !unknown_names;
  if List.mem name !failed_names then raise Already_reported
  else if name = "Ok" || name = "Error" then
    fail pos (sprintf "Variants are qualified. Write Result.%s." name)
  else if List.mem name [ "True"; "False"; "true"; "false" ] then
    fail pos (sprintf "Booleans are written Boolean.%s." (String.capitalize_ascii name))
  else if exists u name || List.mem name !type_params then
    let what = if List.mem name importable && not (List.mem name builtin_types) then "a name for functions" else "a type" in
    fail pos (String.trim (sprintf "%s is %s, not a value. %s" name what (how_made u name)))
  else if name <> "" && is_upper name.[0] then
    fail pos (did_you_mean name (static_names u) (sprintf "'%s' is not imported or does not exist." name))
  else
    fail pos
      (did_you_mean name
         ([ "return"; "yield"; "await"; "match"; "spawn" ] @ Scope.names env)
         (sprintf "There is no variable named \"%s\"." name))

let never_awaited pos =
  fail pos "This call is async and is never awaited, so it never runs. Add 'await' before it."

(* A text as it is written between two quotes, when it can be. *)
let quoted text = if String.exists (fun c -> c = '"' || c = '\n') text then None else Some (sprintf "\"%s\"" text)

(* A value as it is written, to use it in code to write: "label.load()", "site.read(...)". *)
let rec written_value (e : expr) =
  let given args = if args = [] then "()" else "(...)" in
  match e.desc with
  | Var x -> x
  | Field (x, f) -> sprintf "%s.%s" (written_value x) f
  | Method (x, m, args) -> sprintf "%s.%s%s" (written_value x) m (given args)
  | Method_of (x, m, targs, args) ->
      sprintf "%s.%s<%s>%s" (written_value x) m (String.concat ", " (List.map written_type targs)) (given args)
  | Call (n, args) -> n ^ given args
  | Static (n, m, args) -> sprintf "%s.%s%s" n m (given args)
  | Static_of (t, m, Some args) -> sprintf "%s.%s%s" (written_type t) m (given args)
  | Text [ Lit text ] -> Option.value ~default:"value" (quoted text)
  | _ -> "value"

(* How to start as one task what the arms of a match call. *)
let match_in_a_function =
  "Put the match in an async function, where each arm\n\
   awaits its call, and start that one: variable page: Task<...> = spawn ..."

(* An async call giving [t] where a task, or a list of tasks, is [expected]. *)
let never_spawned ctx (call : expr) t expected =
  fail call.pos
    (if ctx.no_spawn then
       "This call is async, and no task can start in an arm of a match. " ^ match_in_a_function
     else
       match expected with
       | T_task _ -> "This call is async and is never started, so it never runs. Add 'spawn' before it, to start it as a task."
       | T_list (T_task item) when item = t ->
           sprintf "This call is async and gives one value, so it is one task of the list. Write: [spawn %s]" (written_value call)
       | _ -> "This call is async and is never started, so it never runs. A list of tasks starts each one: [spawn ..., spawn ...]")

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
  let snake = Buffer.contents b in
  if List.mem snake keywords then "value" else snake

(* The type n as its functions name it, with the type parameters it declares: "Box<T>". *)
let with_params u n = show_ty (T_user (n, List.map (fun p -> T_param p) (params_of u n)))

(* The receiver of a function of the type n, to suggest one: "box: Box<T>". *)
let receiver_of u n = sprintf "%s: %s" (snake_of n) (with_params u n)

(* "next_year" -> "NextYearError", to suggest a union name that nothing has yet. *)
let union_name_for (u : unions) (f : func) =
  let name = String.concat "" (List.map String.capitalize_ascii (String.split_on_char '_' (if f.fname = "anonymous" then "total" else f.fname))) in
  let owner = match f.owner with Receiver (_, _, t) -> t.tname | Constructor (n, _) -> n | Free -> "Any" in
  let taken n =
    List.mem n builtin_types || Hashtbl.mem u.types n || Hashtbl.mem u.decls n || Hashtbl.mem u.enums n || Hashtbl.mem u.contracts n
  in
  let rec free = function [ n ] -> n | n :: rest -> if taken n then free rest else n | [] -> assert false in
  free [ name ^ "Error"; owner ^ name ^ "Error"; "Any" ^ owner ^ name ^ "Error" ]

(* A function named as asked, or as names are written when it is not: "toText" -> "to_text".
   A keyword names nothing. *)
let function_name m =
  let m = if is_snake m then m else to_snake m in
  if List.mem m keywords then "name" else m

(* Why values of the type n are never built with new, or None when they can be. *)
let no_new u n =
  if n = "Decimal" then Some "Decimal is built with Decimal(value = 2.50), so it has no new."
  else if n = "Symbol" then Some "Symbol is built with Symbol(value = \"é\"), so it has no new."
  else if List.mem_assoc n extensible then Some (sprintf "%s values are written directly, so %s has no new." n n)
  else if Hashtbl.mem u.enums n then
    Some (sprintf "An enumerable is built from its variants, like %s.%s, so it has no new." n (List.hd (variants_of u n)))
  else None

(* Why a program cannot declare a new for the type n, or None when it can. Those WebSockets
   add are built from their fields, here and by the runtime, which calls no new. [f] is the
   function declared. *)
let no_own_new u n (f : func) =
  match (no_new u n, Hashtbl.find_opt u.types n) with
  | None, Some d when d.tdpos == no_pos ->
      Some
        (sprintf "%s is built in: %s(%s) builds it from its fields, and a program cannot change how.\n\
                  Give this function another name, like %s(...), or hold the value in a type of yours, which can have its own new." n n
           (String.concat ", " (List.map (fun (field, _, _) -> field ^ " = ...") d.fields))
           (written_start f.is_async f.owner f.owner_params "made" f.tparams))
  | why, _ -> why

let through_its_type n = sprintf "new is called through the type's name: %s(...)." n

(* An async call whose value is used at once. An await before it would wait for the whole
   chain, so the value goes in a variable first, under a name nothing has yet. *)
let await_first env (call : expr) given =
  let name =
    match given with T_list _ -> "items" | T_user (n, _) | T_oneof (n, _) | T_error n | T_enum n | T_contract n -> snake_of n | _ -> "value"
  in
  let free n = Scope.find n env = None in
  let name = match List.find_opt free [ name; "value"; "loaded" ] with Some n -> n | None -> name in
  fail call.pos
    (sprintf "This call is async and is never awaited, so it never runs. Keep what it gives in a variable first:\nvariable %s: %s = await %s"
       name (show_ty given) (written_value call))

(* Every name an expression or statements use, in nested functions too. *)
let rec names_in_expr acc (e : expr) =
  match e.desc with
  | Int _ | Float _ | Nothing_value | Variant (_, _, None) | Empty_set _ | Static_of (_, _, None) -> acc
  | Static_of (_, _, Some args) -> List.fold_left (fun acc a -> names_in_expr acc a.value) acc args
  | Text parts -> List.fold_left (fun acc -> function Interp it -> it.var :: acc | Lit _ -> acc) acc parts
  | Var n -> n :: acc
  | Call (n, args) -> List.fold_left (fun acc a -> names_in_expr acc a.value) (n :: acc) args
  | Construct (_, args) | Static (_, _, args) ->
      List.fold_left (fun acc a -> names_in_expr acc a.value) acc args
  | Method (r, _, args) | Method_of (r, _, _, args) -> List.fold_left (fun acc a -> names_in_expr acc a.value) (names_in_expr acc r) args
  | Field (inner, _) | Await inner | Spawn inner | Again inner | Try inner | Variant (_, _, Some inner) -> names_in_expr acc inner
  | Match (s, arms) ->
      List.fold_left
        (fun acc (a : arm) ->
          match a.body with Value b -> names_in_expr acc b | Block (stmts, _) -> names_in_stmts acc stmts)
        (names_in_expr acc s) arms
  | List_lit items -> List.fold_left names_in_expr acc items
  | Map_lit entries -> List.fold_left (fun acc (_, key, value) -> names_in_expr (names_in_expr acc key) value) acc entries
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
  | T_list t | T_set t | T_secret t -> to_handle t
  | T_map (k, v) | T_entry (k, v) -> to_handle k || to_handle v
  | _ -> false

(* What an arm like Result.Ok holds, whose type is to_handle, when the arm does not name it, or
   names it and never uses it: the arm would hide an error, or an absence. *)
let unhandled_value name pattern t =
  let lost =
    match t with
    | T_result _ -> "so its error would be lost"
    | T_maybe _ -> "so nothing handles its absence"
    | t when fails t -> "so the errors it holds would be lost"
    | _ -> "so nothing handles what may be absent in it"
  in
  let handle =
    match t with
    | T_result _ | T_maybe _ -> "match it"
    | T_list _ when fails t -> "look for one, for example with find"
    | _ -> "read what it holds"
  in
  let rec body value = function
    | T_secret t -> body (value ^ ".reveal()") t
    | T_result _ | T_maybe _ -> sprintf "match %s { ... }" value
    | _ -> "..."
  in
  let shown = Option.value ~default:"<name>" name in
  sprintf "%s:\n%s(%s: %s) -> %s"
    (match name with
     | Some b -> sprintf "\"%s\" is never used in this arm, %s. %s" b lost (String.capitalize_ascii handle)
     | None ->
         sprintf "%s holds %s here, %s. Name it, and %s" pattern
           (match t with T_result _ -> "a Result" | T_maybe _ -> "a Maybe" | t -> with_article (show_ty t))
           lost handle)
    pattern shown (show_ty t) (body shown t)

(* How messages name a function: the function "greet", or this anonymous function. *)
let fn_label (f : func) =
  if f.fname = "anonymous" then "this anonymous function" else sprintf "the function \"%s\"" f.fname

(* Whether call calls f itself, the way again can: the same function, on any value of the
   same type, with the same type arguments. *)
let calls_itself (f : func) (call : Typed.expr) =
  match call.desc with
  | Typed.Call c -> c.callee.decl == f && List.for_all (fun (p, t) -> t = T_param p) c.targs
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
let distinct_keys (entries : Typed.expr list) =
  let seen = Hashtbl.create 8 in
  List.iter
    (fun (entry : Typed.expr) ->
      let key = match Typed.parts entry with [ key; _ ] -> key | _ -> assert false in
      let rec strip d scale = if scale > 0 && Int64.rem d 10L = 0L then strip (Int64.div d 10L) (scale - 1) else (d, scale) in
      let id, shown =
        match key.desc with
        | Typed.Int n -> (sprintf "i%Ld" n, Int64.to_string n)
        | Typed.Text parts when List.for_all (function Typed.Lit _ -> true | Typed.Shown _ -> false) parts ->
            let t = String.concat "" (List.map (function Typed.Lit l -> l | Typed.Shown _ -> "") parts) in
            ("s" ^ t, sprintf "\"%s\"" t)
        | Typed.Decimal_lit (d, scale) ->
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
        | Typed.Symbol_lit t -> ("y" ^ t, sprintf "Symbol(value = \"%s\")" t)
        | Typed.Variant (n, c, None) -> (sprintf "v%s.%s" n c, n ^ "." ^ c)
        | _ ->
            fail key.pos
              "The keys of a map written with [ ] are values written here, like \"apple\" or 3, so the compiler can check that none is there twice.\n\
               For keys known only when the program runs, make a List<Entry<K, V>> and use to_map(), which gives a Result."
      in
      match Hashtbl.find_opt seen id with
      | Some (first : pos) ->
          fail key.pos (sprintf "The key %s is already in this map, at line %d." shown first.line)
      | None -> Hashtbl.add seen id key.pos)
    entries

(* Where the value being checked goes, so the type it must have there. A generic call can take
   its type parameters from it: in variable page: Page<Book> = Page.empty(), T is Book. *)
type place = {
  placed : expr;
  wants : ty;
  first : bool;  (* whether it says what a type parameter is before the arguments do, or after them *)
}

let place : place option ref = ref None

(* The value e is what await, try, spawn or again makes of a call: the place of e says what
   the call must give, from what e must be. The arguments of the call are asked first. *)
let place_call (e : expr) (call : expr) wants =
  match !place with
  | Some p when p.placed == e -> Option.iter (fun t -> place := Some { placed = call; wants = t; first = false }) (wants p.wants)
  | _ -> ()

(* Matches a type written with parameters against a known one, adding what each
   parameter stands for: List<T> against List<Book> gives T = Book. *)
let rec unify (u : unions) (ps : string list) sol pt at =
  let pairs sol = List.fold_left2 (unify u ps) sol in
  match (pt, at) with
  | T_param p, _ when List.mem p ps -> if List.mem_assoc p sol then sol else (p, at) :: sol
  (* The names of a function's parameters, and async, are checked with the argument. *)
  | T_func (_, xs, r), T_func (_, ys, r') when List.length xs = List.length ys ->
      unify u ps (pairs sol (List.map snd xs) (List.map snd ys)) r r'
  (* A type and a union that joins it, or two unions: the types they share, by their names.
     A Leaf<T> given as a Tree<Book> says T, and so does a Leaf<Book> given as a Tree<T>. *)
  | (T_user (n, _) | T_oneof (n, _)), (T_user (m, _) | T_oneof (m, _)) when n <> m ->
      let types = function T_oneof (n, args) -> joined_by u n args | t -> [ t ] in
      let name = function T_user (n, _) | T_enum n -> n | _ -> "" in
      let given = types at in
      List.fold_left
        (fun sol t -> match List.find_opt (fun g -> name g = name t) given with Some g -> unify u ps sol t g | None -> sol)
        sol (types pt)
  | _ ->
      (* The same type, whatever is written in it. *)
      let bare = map_inside (fun _ -> T_nothing) in
      if bare pt = bare at then pairs sol (types_inside pt) (types_inside at) else sol

(* What the place would say of a call giving [ret] once a mistake is mended: a try, a match, an
   await or a spawn forgotten, or one too many. A Result<List<T>, LoadError> given where a
   List<Integer> is expected gives T = Integer, as it does behind the try it needs. *)
let rec once_mended u ps sol ret wants =
  match (ret, wants) with
  | _, T_task w -> once_mended u ps sol ret w
  (* None of these goes inside another type, so none is what a type parameter stands for. *)
  | _, T_exit_code -> sol
  | _ when has_channel wants -> sol
  | T_param p, _ when List.mem p ps -> unify u ps sol ret wants
  | T_result (r, _), T_result (w, _) | T_maybe r, T_maybe w -> once_mended u ps sol r w
  | T_result (r, _), w | r, T_result (w, _) | T_maybe r, w | r, T_maybe w -> once_mended u ps sol r w
  | _ -> unify u ps sol ret wants

(* The type parameters of a function: those of its type, then its own. *)
let func_type_params (u : unions) (f : func) =
  (match f.owner with
   | Receiver (_, _, rty) when params_of u rty.tname <> [] -> List.map (fun (a : type_expr) -> a.tname) rty.targs
   | _ -> List.map fst f.owner_params)
  @ List.map fst f.tparams

(* Notes that the code being checked calls f, each of its type parameters standing for a
   type: check_growth reads it once every function is checked. *)
let note_generic_use ctx (f : func) (targs : (string * ty) list) at =
  let generic f =
    let own = List.length f.tparams in
    let show args =
      let of_type = List.filteri (fun i _ -> i < List.length args - own) args in
      let n = match f.owner with Receiver (_, _, rty) -> rty.tname | Constructor (n, _) -> n | Free -> "" in
      show_ty (T_user (n, of_type)) ^ "."
      ^ show_ty (T_user (f.fname, List.filteri (fun i _ -> i >= List.length args - own) args))
    in
    { g_pos = f.fpos; g_params = func_type_params ctx.unions f; g_show = show }
  in
  match ctx.within with
  | Some caller when func_type_params ctx.unions caller <> [] ->
      let g_of = generic f in
      let g_args = List.map (fun p -> List.assoc p targs) g_of.g_params in
      ctx.generic_uses := { g_in = generic caller; g_of; g_args; g_at = at } :: !(ctx.generic_uses)
  | _ -> ()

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

let check_redirects args =
  List.iter
    (fun a ->
      match a.value.desc with
      | Int n when n >= 1L -> ()
      | Int n -> fail a.value.pos (sprintf "A request that follows redirects follows at least 1, so maximum cannot be %Ld.\nWithout with_redirects, it follows none." n)
      | _ ->
          fail a.value.pos
            "maximum is a number written in the code, like with_redirects(maximum = 5):\n\
             it says how many redirects are followed, one after the other, before giving up.")
    args

(* A port written in the code. One known only while running is checked when it is used. *)
let check_port args =
  List.iter
    (fun a ->
      match (a.arg_name, a.value.desc) with
      | "port", Int n when n < 1L || n > 65535L -> fail a.value.pos (sprintf "%Ld is not a port: a port is from 1 to 65535." n)
      | _ -> ())
    args

(* What a TcpConnection waits for, when it is written in the code. *)
let check_received args =
  List.iter
    (fun a ->
      match (a.arg_name, a.value.desc) with
      | "length", Int n when n < 0L -> fail a.value.pos (sprintf "length is how many bytes to wait for, so it cannot be %Ld." n)
      | "byte", Int n when n < 0L || n > 255L -> fail a.value.pos (sprintf "%Ld is not a byte: a byte is from 0 to 255." n)
      | "max_size", Call ("FileSize", q) when List.exists (fun a -> a.arg_name = "value" && a.value.desc = Int 0L) q ->
          fail a.value.pos "max_size is how many bytes can come up to the one that is waited for, itself included, so it cannot be 0."
      | _ -> ())
    args

let quantity_example n value =
  sprintf "%s(value = %Ld, unit = %sUnit.%s)" n value n (if n = "Duration" then "Seconds" else "Bytes")

(* Whether a value is written with its fields, like Size { width = 1 }, not by a call. *)
let in_braces (e : expr) = match e.desc with Construct _ -> true | _ -> false

let typed pos ty desc : Typed.expr = { desc; ty; pos; last_use = false }

(* What an HttpRequest or a WebSocketRequest trusts when it does not say it: the certificates
   that the computer trusts. *)
let system_tls pos = [ ("tls", typed pos T_tls (Typed.Static ("Tls", "system", []))) ]

(* The arguments of a call as they are written, from what each one is. They may be checked in
   another order. *)
let as_written (args : arg list) (values : (string * Typed.expr) list) : Typed.arg list =
  List.map (fun (a : arg) : Typed.arg -> { arg_name = a.arg_name; value = List.assoc a.arg_name values }) args

(* The checker proper: from an expression of the parser's tree, the typed one. infer finds
   its type, and check is told the one it must have. *)
let rec infer (ctx : ctx) (env : Scope.t) (e : expr) : Typed.expr =
  let desc, t = infer_desc ctx env e in
  (* A value holding a channel's receiving end, like [inbox] or Maybe.Some(value = inbox). *)
  if channel_inside t then fail e.pos channel_refusal;
  typed e.pos t desc

(* The same, for a value read now: an async call is not one. *)
and infer_value ctx env (e : expr) : Typed.expr =
  let x = infer ctx env e in
  match x.ty with T_async _ -> never_awaited e.pos | _ -> x

(* What is inside "${...}", a variable or a field of one. *)
and shown_value ctx env (it : interp) : Typed.expr =
  let start = match Scope.find it.var env with Some t -> t | None -> unknown_variable ctx.unions env it.ipos it.var in
  let x =
    List.fold_left
      (fun (x : Typed.expr) f -> typed it.ipos (field_type ctx.unions it.ipos x.ty f) (Typed.Field (x, f)))
      (typed it.ipos start (Typed.Var it.var))
      it.fields
  in
  let shown = String.concat "." (it.var :: it.fields) in
  (match x.ty with
   | T_integer | T_string | T_float | T_decimal | T_symbol | T_boolean | T_path | T_instant | T_duration | T_file_size -> ()
   | T_user _ when List.exists (fun (r, name, _, _) -> r = x.ty && name = "to_string") methods -> ()
   | T_file | T_directory ->
       fail it.ipos
         (sprintf "\"%s\" is a %s, which cannot go inside \"${...}\" itself. Its path can: put it in a variable first,\n\
                   variable path: Path = %s.path(), then write ${path}." shown (show_ty x.ty) shown)
   | T_contract c -> (
       match List.assoc_opt "to_string" (Hashtbl.find ctx.unions.sigs_of c) with
       | Some (false, [], T_string) -> ()
       | _ ->
           fail it.ipos
             (sprintf "\"%s\" is %s, which does not promise to_string(), so it cannot go inside \"${...}\".\n\
                       To promise it, add to the contract: to_string(): String" shown (with_article c)))
   | T_bytes ->
       fail it.ipos
         (sprintf "\"%s\" is Bytes, which may not be a text, so it cannot go inside \"${...}\".\n\
                   Write its bytes as hexadecimal digits with %s.to_hex(), or read them as UTF-8 with\n\
                   %s.to_string(), which gives a Result." shown shown shown)
   (* What it holds needs a name first, so a review sees reveal() where the text is made. *)
   | T_secret t ->
       fail it.ipos
         (sprintf "\"%s\" is a %s, so it cannot go inside \"${...}\": a secret in a text ends in a log by accident.\n\
                   When this text needs it, reveal it first: variable revealed: %s = %s.reveal()" shown (show_ty x.ty) (show_ty t) shown)
   | T_oneof (n, _)
     when List.exists
            (fun (c, _) -> List.assoc_opt "to_string" (Hashtbl.find ctx.unions.sigs_of c) = Some (false, [], T_string))
            (Hashtbl.find ctx.unions.decls n).uimplements ->
       ()
   | t -> (
       match declared ctx.unions t with
       | Some n -> (
           match Hashtbl.find_opt ctx.methods_tbl (n, "to_string") with
           | Some ({ params = []; ret = T_string; _ } as f) when not f.decl.is_async -> (
               match t with
               | T_user (_, (_ :: _ as args)) -> note_generic_use ctx f.decl (List.combine f.type_params args) it.ipos
               | _ -> ())
           | Some _ ->
               fail it.ipos
                 (sprintf "\"%s\" is %s, whose to_string() cannot write it inside \"${...}\". It must be:\n\
                           function (%s) to_string(): String { ... }"
                    shown (with_article n) (receiver_of ctx.unions n))
           | None ->
               unless_broken n "to_string";
               fail it.ipos
                 (sprintf "\"%s\" is %s, which has no to_string(), so it cannot go inside \"${...}\".\n\
                           To choose how it reads, write:\n\
                           function (%s) to_string(): String { ... }"
                    shown (with_article n) (receiver_of ctx.unions n)))
       | None ->
           fail it.ipos
             (sprintf "Only values with a to_string() function can go inside \"${...}\", but \"%s\" is %s."
                shown (show_ty t))));
  x

(* The key and the value of an entry, the first of its map: they give their types. *)
and infer_entry ctx env pos (key : expr) value : Typed.expr =
  let k = infer_value ctx env key in
  map_key key.pos k.ty;
  let v = infer_value ctx env value in
  let t = T_entry (k.ty, v.ty) in
  if channel_inside t then fail pos channel_refusal;
  entry pos t k v

and entry pos t key value = typed pos t (Typed.Make ("Entry", [ { arg_name = "key"; value = key }; { arg_name = "value"; value } ]))

and check_entries ctx env entries k v =
  List.map
    (fun (pos, key, value) ->
      let key = check ctx env key k in
      entry pos (T_entry (k, v)) key (check ctx env value v))
    entries

(* What an expression is, and its type. *)
and infer_desc ctx env e : Typed.desc * ty =
  match e.desc with
  | Int n -> (Typed.Int n, T_integer)
  | Float (f, _) -> (Typed.Float f, T_float)
  | Nothing_value ->
      fail e.pos
        "Nothing is not a value, so it cannot be used here. It is what an arm with nothing to do gives, in a match that stands alone:\n\
         match printed {\n    Result.Ok -> Nothing\n    Result.Error -> Nothing\n}"
  | Text parts -> (Typed.Text (List.map (function Lit s -> Typed.Lit s | Interp it -> Typed.Shown (shown_value ctx env it)) parts), T_string)
  | Var name -> (
      match Scope.find name env with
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
      | Some t -> (Typed.Var name, t)
      | None -> unknown_variable ctx.unions env e.pos name)
  | Lambda _ -> not_a_value_function e.pos
  | List_lit [] ->
      fail e.pos "An empty list is written with what it will hold, like List<String>()."
  | List_lit (first :: rest) ->
      let first = infer_value ctx env first in
      let rest = List.map (fun item -> check ctx env item first.ty) rest in
      (Typed.List_lit (first :: rest), T_list first.ty)
  | Call ("Test", args) ->
      let arg = named_args e.pos "Test" [ "name"; "run" ] args in
      let name = check ctx env (arg "name") T_string in
      let f = arg "run" in
      (match f.desc with
       | Lambda { l_params = _ :: _; _ } -> fail f.pos "A test's function takes no parameters: Test.run calls it with nothing."
       | _ -> ());
      let run, ret, _ = callback ctx env f [] in
      (match ret with
       | T_result (T_nothing, err) when is_error err -> ()
       | t ->
           fail f.pos
             (sprintf "A test's function returns Result<Nothing, ...> with the errors it can fail with, like\nResult<Nothing, AssertionError>: Result.Ok when it passes, an error when it fails.\nThis one returns %s."
                (show_ty t)));
      (Typed.Make ("Test", as_written args [ ("name", name); ("run", run) ]), T_test)
  (* Only a text written in the code, holding exactly one symbol. *)
  | Call ("Symbol", args) -> (
      let v = (named_args e.pos "Symbol" [ "value" ] args) "value" in
      match v.desc with
      | Text [ Lit text ] -> (
          match symbols_of text with
          | [ _ ] -> (Typed.Symbol_lit text, T_symbol)
          | symbols ->
              fail v.pos
                (sprintf "Symbol(value = ...) takes one character, but \"%s\" holds %d: %s.\n\
                          To cut a text into symbols, write: %s.to_symbols()"
                   text (List.length symbols) (String.concat ", " symbols) (Option.value ~default:"text" (quoted text))))
      | Text [] -> fail v.pos "Symbol(value = \"\") holds no character. A symbol is one character, like Symbol(value = \"é\")."
      | _ ->
          let shown = match v.desc with Var x -> x | _ -> "text" in
          fail v.pos
            (sprintf "Symbol(value = ...) takes a text written in the code, like Symbol(value = \"é\").\n%s"
               (match (infer ctx env v).ty with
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
          (Typed.Bytes_lit (Buffer.contents b), T_bytes)
      | _ ->
          let shown = match v.desc with Var x -> x | _ -> "value" in
          fail v.pos
            (sprintf "Bytes(value = ...) takes a list written in the code, like Bytes(value = [104, 105]).\n%s"
               (match (infer ctx env v).ty with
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
          (Typed.Make ("Path", as_written args [ ("value", typed v.pos T_string (Typed.Text [ Typed.Lit text ])) ]), T_path)
      | _ ->
          let shown = match v.desc with Var x -> x | _ -> "value" in
          fail v.pos
            (sprintf "Path(value = ...) takes a text written in the code, like Path(value = \"src/main.vex\").\n%s"
               (match (infer ctx env v).ty with
                | T_string -> sprintf "For a text known only when the program runs, write: %s.to_path(), which gives a Result." shown
                | T_list T_string -> sprintf "For parts known only when the program runs, write: %s.to_path(), which gives a Result." shown
                | T_path -> sprintf "%s is already a Path: use it directly." shown
                | t -> sprintf "This is %s." (with_article (show_ty t)))))
  (* A file or a folder, named by its path. Nothing is read: making one never fails. *)
  | Call ((("File" | "Directory") as n), args) -> (
      let v = (named_args e.pos n [ "path" ] args) "path" in
      let path = infer ctx env v in
      match path.ty with
      | T_path -> (Typed.Make (n, as_written args [ ("path", path) ]), if n = "File" then T_file else T_directory)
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
      let made = Typed.Make (n, check_args ctx env e.pos n [ ("value", T_integer); ("unit", T_enum (n ^ "Unit")) ] args) in
      match (List.find (fun a -> a.arg_name = "value") args, List.find (fun a -> a.arg_name = "unit") args) with
      | { value = { desc = Int value; _ }; _ }, { value = { desc = Variant (_, unit, None); _ }; _ } -> (
          let written = sprintf "%s(value = %Ld, unit = %sUnit.%s)" n value n unit in
          match quantity_error n value unit with
          | None -> (made, t)
          | Some "OverflowError" ->
              fail e.pos
                (sprintf "%s is too %s, which holds up to %Ld %s." written
                   (if n = "Duration" then "long for a Duration" else "large for a FileSize")
                   Int64.max_int
                   (if n = "Duration" then "microseconds (about 292,000 years)" else "bytes (about 9 million terabytes)"))
          | Some _ ->
              fail e.pos (sprintf "%s is negative: a %s, from 0." written (if n = "Duration" then "duration counts time" else "size counts bytes")))
      | _ -> (made, T_result (t, T_union (n ^ "Error"))))
  | Construct ((("Duration" | "FileSize") as n), _) ->
      fail e.pos (sprintf "%s checks its values, so build it with %s(...), like %s." n n (quantity_example n 10L))
  (* A date, a time or a period: the same. *)
  | Call ((("Date" | "Time" | "Period") as n), args) -> (
      let t = T_user (n, []) in
      let given = check_args ctx env e.pos n (Hashtbl.find ctx.unions.fields_of n) args in
      let written = List.filter_map (fun a -> match a.value.desc with Int v -> Some (a.arg_name, v) | Variant (_, v, None) -> Some (a.arg_name, Int64.of_int (variant_tag ctx.unions (match a.arg_name with "month" -> "Month" | _ -> "PeriodUnit") v)) | _ -> None) args in
      if List.length written < List.length args then
        (Typed.Make (n, given), T_result (t, T_error (match n with "Date" -> "InvalidDateError" | "Time" -> "InvalidTimeError" | _ -> "NegativePeriodError")))
      else
        let field f = List.assoc f written in
        let at f = (List.find (fun a -> a.arg_name = f) args).value.pos in
        let within f least most why = if field f < least || field f > most then fail (at f) (sprintf "%Ld is not %s." (field f) why) in
        (match n with
         | "Date" ->
             within "year" 1L 9999L "a year of a Date, which goes from 1 to 9999";
             let year = Int64.to_int (field "year") and month = Int64.to_int (field "month") in
             let last = days_in_month year month in
             if field "day" < 1L || field "day" > Int64.of_int last then
               fail (at "day") (sprintf "%s %d has no day %Ld: its days go from 1 to %d." (List.nth months (month - 1)) year (field "day") last)
         | "Time" ->
             within "hour" 0L 23L "an hour, which goes from 0 to 23";
             within "minute" 0L 59L "a minute, which goes from 0 to 59";
             within "second" 0L 59L "a second, which goes from 0 to 59";
             within "microsecond" 0L 999_999L "a microsecond of a Time, which goes from 0 to 999999"
         | _ -> if field "value" < 0L then fail (at "value") (sprintf "%Ld is negative: a period counts days, weeks, months or years, from 0." (field "value")));
        (Typed.Record (n, given), t))
  | Construct ((("Date" | "Time" | "Period") as n), _) ->
      fail e.pos
        (sprintf "%s checks its values, so build it with %s(...), like %s." n n
           (match n with
            | "Date" -> "Date(year = 2026, month = Month.December, day = 28)"
            | "Time" -> "Time(hour = 9, minute = 30, second = 0, microsecond = 0)"
            | _ -> "Period(value = 1, unit = PeriodUnit.Months)"))
  | Call ("Instant", _) -> fail e.pos ("An Instant is not made from numbers. " ^ how_made ctx.unions "Instant")
  | Call ("Stopwatch", _) -> fail e.pos ("A Stopwatch is not made with values. " ^ how_made ctx.unions "Stopwatch")
  | Call ("Tls", _) -> fail e.pos ("A Tls says which certificates are trusted. " ^ how_made ctx.unions "Tls")
  | Call ("TcpConnection", _) -> fail e.pos ("A TcpConnection is not made with values. " ^ how_made ctx.unions "TcpConnection")
  (* Where to connect. *)
  | (Call ("Tcp", args) | Construct ("Tcp", args)) when Hashtbl.mem ctx.unions.types "Tcp" ->
      let fields = check_args ~braces:(in_braces e) ctx env e.pos "Tcp" [ ("host", T_string); ("port", T_integer) ] args in
      check_port args;
      (Typed.Record ("Tcp", fields), tcp_client)
  (* An HTTP server's settings. A port written in the code is checked here; one
     known only while running is checked when the server starts. *)
  | Call ("HttpServer", args) ->
      let settings =
        check_args ctx env e.pos "HttpServer"
          [ ("port", T_integer); ("max_connections", T_integer); ("max_body_size", T_file_size); ("header_timeout", T_duration); ("stop_timeout", T_duration) ]
          args
      in
      check_port args;
      List.iter
        (fun a ->
          match (a.arg_name, a.value.desc) with
          | "max_connections", Int n when n >= 1L -> ()
          | "max_connections", Int n -> fail a.value.pos (sprintf "A server holds at least 1 connection, so max_connections cannot be %Ld." n)
          | "max_connections", _ ->
              fail a.value.pos
                "max_connections is a number written in the code, like max_connections = 1000:\n\
                 it says how many connections the server holds at once, before new ones wait for a place."
          | _ -> ())
        args;
      (Typed.Make ("HttpServer", settings), T_http_server)
  (* A request to send: its URL is read when it is sent, which gives an InvalidUrlError for
     one that is not an address of the web. *)
  | Call ("HttpRequest", args) ->
      let params = [ ("method", T_enum "HttpMethod"); ("url", T_string); ("body", T_bytes); ("tls", T_tls) ] in
      (Typed.Make ("HttpRequest", check_args ~default:(system_tls e.pos) ctx env e.pos "HttpRequest" params args), T_http_request)
  | Call ("Stop", args) ->
      (Typed.Make ("Stop", check_args ctx env e.pos "Stop" [] args), T_stop)
  (* How a WebSocket's handler ends: a code and a reason for the other side. *)
  | (Call ("WebSocketClose", args) | Construct ("WebSocketClose", args)) when Hashtbl.mem ctx.unions.types "WebSocketClose" ->
      let fields = check_args ~braces:(in_braces e) ctx env e.pos "WebSocketClose" [ ("code", T_integer); ("reason", T_string) ] args in
      check_close_args args;
      (Typed.Record ("WebSocketClose", fields), T_user ("WebSocketClose", []))
  (* A client's side: where, and the socket's settings. *)
  | (Call ("WebSocketRequest", args) | Construct ("WebSocketRequest", args)) when Hashtbl.mem ctx.unions.types "WebSocketRequest" ->
      let params = [ ("url", T_string); ("max_message_size", T_file_size); ("ping_every", T_duration); ("tls", T_tls) ] in
      let fields = check_args ~braces:(in_braces e) ~default:(system_tls e.pos) ctx env e.pos "WebSocketRequest" params args in
      check_socket_settings args;
      (Typed.Record ("WebSocketRequest", fields), websocket_request)
  (* The WebSockets that hear each other: how many texts may wait in all. *)
  | Call ("WebSocketRoom", args) -> (
      let given = check_args ctx env e.pos "WebSocketRoom" [ ("capacity", T_integer) ] args in
      match args with
      | [ { value = { desc = Int n; _ }; _ } ] when n >= 1L -> (Typed.Make ("WebSocketRoom", given), T_web_socket_room)
      | [ { value = { desc = Int n; _ }; _ } ] ->
          fail e.pos (sprintf "A room lets at least 1 text wait for the WebSockets that read slowly, so its capacity cannot be %Ld." n)
      | [ a ] ->
          fail a.value.pos
            "A room's capacity is a number written in the code, like WebSocketRoom(capacity = 64):\n\
             it says how many texts can wait in the room for the WebSockets that read slowly."
      | _ -> assert false)
  | Call ("WebSocket", _) ->
      fail e.pos "A WebSocket is not made, it is given to a handler: HttpResponse.websocket(...) opens one on a server, and WebSocketRequest(...).open(...) one to a server."
  (* Only a number written in the code: its digits are read as written, so 2.50 keeps its
     0 and 0.1 is exactly 0.1. A Float value may already have lost digits. *)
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
                 (match (infer ctx env v).ty with
                  | T_float ->
                      sprintf "A Float may already have lost digits, so converting one says how to round:\n\
                               %s.to_decimal(scale = 2, rounding = Rounding.HalfEven)" shown
                  | T_integer -> sprintf "To convert an Integer, write: %s.to_decimal()" shown
                  | T_string -> sprintf "To read a text, write: %s.to_decimal(), which gives a Result." shown
                  | T_decimal -> sprintf "%s is already a Decimal: use it directly." shown
                  | t -> sprintf "This is %s." (with_article (show_ty t))))
      in
      match decimal_of_text text with
      | Ok (d, scale) -> (Typed.Decimal_lit (d, scale), T_decimal)
      | Error msg -> fail v.pos msg)
  (* ["apple": 1.20]: the types come from the entries. *)
  | Map_lit [] -> fail e.pos "An empty map is written with what it will hold, like Map<String, Decimal>()."
  | Map_lit ((pos, key, value) :: rest) -> (
      let first = infer_entry ctx env pos key value in
      match first.ty with
      | T_entry (k, v) ->
          let entries = first :: check_entries ctx env rest k v in
          distinct_keys entries;
          (Typed.Map_lit entries, T_map (k, v))
      | _ -> assert false)
  | Method ({ desc = List_lit []; _ }, "to_set", _) ->
      fail e.pos "An empty set is written with what it will hold, like Set<String>()."
  | Empty_set t -> (
      match resolve ctx.unions t with
      | (T_set _ | T_list _ | T_map _) as t -> (Typed.Empty, t)
      | r -> fail e.pos (sprintf "Only a List, a Map or a Set is written empty with (), not %s." (with_article (show_ty r))))
  | Call ("Map", _) ->
      fail e.pos
        "A map is written with its keys and values, like [\"apple\": 1.20], or Map<String, Decimal>() when empty.\n\
         To make one from a List<Entry<K, V>>, write: entries.to_map()"
  | Call ("Entry", args) ->
      let arg = named_args e.pos "Entry" [ "key"; "value" ] args in
      let k = infer_value ctx env (arg "key") in
      map_key (arg "key").pos k.ty;
      let v = infer_value ctx env (arg "value") in
      (Typed.Make ("Entry", as_written args [ ("key", k); ("value", v) ]), T_entry (k.ty, v.ty))
  | Call ("Secret", args) ->
      let v = infer_value ctx env ((named_args e.pos "Secret" [ "value" ] args) "value") in
      (Typed.Make ("Secret", as_written args [ ("value", v) ]), T_secret v.ty)
  | Call (name, args) when is_upper name.[0] -> (
      let u = ctx.unions in
      match Hashtbl.find_opt u.types name with
      | None when Hashtbl.mem u.contracts name ->
          fail e.pos
            (sprintf "%s is a contract, so it has no values of its own. Build a value of a type that implements it: type Name implements %s { ... }"
               name name)
      | None ->
          if exists u name then fail e.pos (String.trim (sprintf "There is no %s(...). %s" name (how_made u name)))
          else fail e.pos (did_you_mean name (type_names ctx.unions) (sprintf "There is no type named %s." name))
      | Some _ -> (
          unless_broken name "new";
          match Hashtbl.find_opt ctx.ctors name with
          | Some f ->
              (match ctx.current with
               | Some { owner = Constructor (t, _); fname = "new"; _ } when t = name ->
                   fail e.pos
                     (sprintf
                        "Inside %s.new, %s(...) would call new again, forever. Build the value with its fields: %s { ... }"
                        name name name)
               | _ -> ());
              (* With literals only, the compiler runs new itself: it either fails to compile
                 or proves the value valid, so the call gives the value, not a Result. *)
              let run_now = List.for_all (fun a -> is_literal a.value) args in
              (* The place it goes to is then a Page<Book>, not a Result, and says what T is. *)
              let known =
                match (!place, f.ret) with
                | Some p, T_result (v, _) when run_now && p.placed == e && p.first -> unify ctx.unions f.type_params [] v p.wants
                | _ -> []
              in
              let call, ret = call_function ctx env e f name ~known args in
              if run_now then begin
                ctx.pending := (e.pos, call) :: !(ctx.pending);
                (Typed.New call, match ret with T_result (v, _) -> v | _ -> ret)
              end
              else (Typed.New call, ret)
          (* No new: the type cannot reject a value, so building it cannot fail. *)
          | None -> from_fields ctx env e name args))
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
      from_fields ctx env e name args
  | Field (inner, f) -> (
      let infer_value ctx env (e : expr) =
        let x = infer ctx env e in
        match x.ty with T_async t -> await_first env e t | _ -> x
      in
      let x = infer_value ctx env inner in
      match field_type ctx.unions e.pos x.ty f with
      | T_func (_, params, _) ->
          let target = match inner.desc with Var v -> v | _ -> "value" in
          fail e.pos
            (sprintf "\"%s\" holds a function, which is only called, never read: %s.%s(%s)" f target f
               (String.concat ", " (List.map (fun (n, _) -> n ^ " = ...") params)))
      | ft -> (Typed.Field (x, f), ft))
  | Call (name, args) when (match Scope.find name env with Some (T_func _) -> true | _ -> false) -> (
      match Option.get (Scope.find name env) with
      | T_func (is_async, params, ret) as t ->
          let args = check_args ctx env e.pos name params args in
          (Typed.Call_variable (name, t, args), if is_async then T_async ret else ret)
      | _ -> assert false)
  | Call (name, _) ->
      if Scope.has name env then fail e.pos (sprintf "\"%s\" is a variable, not a function." name)
      else
        let functions = List.filter (fun n -> match Scope.find n env with Some (T_func _) -> true | _ -> false) (Scope.names env) in
        fail e.pos (did_you_mean name functions (sprintf "There is no function named \"%s\"." name))
  | Variant (n, v, None) when Hashtbl.mem ctx.unions.enums n ->
      if not (has_variant ctx.unions n v) then no_variant ctx.unions e.pos n v;
      (Typed.Variant (n, v, None), T_enum n)
  | Static (n, m, args) when Hashtbl.mem ctx.statics (n, m) ->
      let f = Hashtbl.find ctx.statics (n, m) in
      if List.mem_assoc n extensible then check_extension_visible e.pos f.decl (n ^ "." ^ m);
      let call, ret = call_function ctx env e f (n ^ "." ^ m) args in
      (Typed.Call call, ret)
  (* Channel<RoomMessage>(capacity = 64): a channel holding up to that many values not
     received yet, the number written in the code. *)
  | Static_of (te, "", args) when te.tname = "Channel" -> (
      let t = allowing_channel (fun () -> resolve ctx.unions te) in
      let args = Option.value ~default:[] args in
      ignore (check_args ctx env e.pos "Channel" [ ("capacity", T_integer) ] args);
      match args with
      | [ { value = { desc = Int n; _ }; _ } ] when n >= 1L -> (Typed.Channel n, t)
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
          let f = Hashtbl.find ctx.statics (n, m) in
          match args with
          | None -> fail e.pos (sprintf "%s.%s is a function: call it with (...)." shown m)
          | Some args ->
              let known = List.combine (List.map fst f.decl.owner_params) targs in
              let call, ret = call_function ctx env e f (shown ^ "." ^ m) ~known args in
              (Typed.Call call, ret))
      | T_user _ when m = "new" -> fail e.pos (through_its_type te.tname)
      | T_user _ | T_enum _ ->
          unless_broken te.tname m;
          fail e.pos
            (if Hashtbl.mem ctx.methods_tbl (te.tname, m) then
               sprintf "%s is a function of %s values, so it is called on a value: value.%s(...)." m shown m
             else
               did_you_mean m (functions_of ctx.statics te.tname)
                 (sprintf "%s has no function \"%s\". To add one, write:\nfunction %s.%s(...): Type { ... }" shown m (with_params u te.tname)
                    (function_name m)))
      | (T_list _ | T_map _ | T_set _) when m = "empty" ->
          fail e.pos (sprintf "An empty %s is written with what it will hold: %s()" (String.lowercase_ascii te.tname) shown)
      | T_list _ | T_map _ | T_set _ ->
          fail e.pos
            (sprintf "%s has no function \"%s\" written this way. An empty %s is written with what it will hold: %s()" shown m
               (String.lowercase_ascii te.tname) shown)
      | _ -> fail e.pos (sprintf "%s has no function \"%s\" written this way." shown m))
  | Static (n, "new", _) when Hashtbl.mem ctx.unions.types n ->
      fail e.pos (through_its_type n)
  | Static (n, "new", _) when Hashtbl.mem ctx.unions.enums n -> fail e.pos (Option.get (no_new ctx.unions n))
  | Static (n, m, _) when (Hashtbl.mem ctx.unions.types n || Hashtbl.mem ctx.unions.enums n) && not (is_upper m.[0]) ->
      unless_broken n m;
      fail e.pos
        (if Hashtbl.mem ctx.methods_tbl (n, m) || List.exists (fun (t, name, _, _) -> show_ty t = n && name = m) methods then
           sprintf "%s is a function of %s values, so it is called on a value: value.%s(...)." m n m
         else
           did_you_mean m (functions_of ctx.statics n)
             (if not (is_date_type n) then
                sprintf "%s has no function \"%s\". To add one, write:\nfunction %s.%s(...): Type { ... }" n m (with_params ctx.unions n) (function_name m)
              else if List.mem n [ "Date"; "Time"; "DateTime" ] then
                sprintf "%s has no function \"%s\". The date and the time of now are not the same everywhere, so they are asked for a timezone:\n\
                         Clock.now().to_date_time(timezone = Timezone.EuropeParis)" n m
              else sprintf "%s has no function \"%s\"." n m))
  | Static (n, v, _) when Hashtbl.mem ctx.unions.enums n ->
      if not (has_variant ctx.unions n v) then no_variant ctx.unions e.pos n v;
      fail e.pos
        (sprintf "%s.%s holds no value: the variants of an enumerable are only names. Write: %s.%s\n\
                  To give each case its own values, declare a type for each one and join them with a union."
           n v n v)
  | Variant (n, m, _) when not (List.mem n [ "Result"; "Boolean"; "Maybe" ]) -> nothing_named ctx e.pos n m ~called:false
  | Static ("Output", "log", args) ->
      if not ctx.has_output then fail e.pos "'Output' is not imported. Add: from vex import Output";
      built_in ctx env e "Output" "log" [ ("message", T_string) ] args (T_async (T_result (T_nothing, T_union "OutputError")))
  | Static ("Output", m, _) ->
      fail e.pos (did_you_mean m (static_functions "Output") (sprintf "Output has no function \"%s\". Available: Output.log(message = <String>)." m))
  (* The console's input, a line at a time: Maybe.None once it ended. *)
  | Static ("Input", "line", args) -> built_in ctx env e "Input" "line" [] args (T_async (T_result (T_maybe T_string, T_union "InputError")))
  | Static ("Input", "lines", args) -> built_in ctx env e "Input" "lines" [] args T_input_reader
  | Static ("Input", m, _) -> fail e.pos (did_you_mean m (static_functions "Input") (sprintf "Input has no function \"%s\". Available: Input.line(), Input.lines()." m))
  | Static ((("Duration" | "FileSize") as n), m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> show_ty t = n && name = m) methods then
           sprintf "%s is a function of %s values, so it is called on a value: %s.%s(...)." m n (if n = "Duration" then "duration" else "size") m
         else sprintf "%s has no function \"%s\". Make one with its value and its unit: %s." n m (quantity_example n 10L))
  (* Waits for a duration, while the other tasks go on. It cannot fail. *)
  | Static ("Clock", "sleep", args) -> built_in ctx env e "Clock" "sleep" [ ("duration", T_duration) ] args (T_async T_nothing)
  (* The time the computer's clock says, which never fails and waits for nothing. *)
  | Static ("Clock", "now", args) -> built_in ctx env e "Clock" "now" [] args T_instant
  (* Started now, on the clock of the sleeps, which never goes back. *)
  | Static ("Clock", "stopwatch", args) -> built_in ctx env e "Clock" "stopwatch" [] args T_stopwatch
  | Static ("Clock", m, _) -> fail e.pos (did_you_mean m (static_functions "Clock") (sprintf "Clock has no function \"%s\". Available: Clock.now(), Clock.sleep(duration = <Duration>), Clock.stopwatch()." m))
  | Static ((("Instant" | "Stopwatch") as n), m, _) ->
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> show_ty t = n && name = m) methods then
           sprintf "%s is a function of %s values, so it is called on a value: %s.%s(...)." m n (snake_of n) m
         else sprintf "%s has no function \"%s\". %s" n m (how_made ctx.unions n))
  (* Which certificates are trusted: those of the computer, or only those of a text. It is read
     while running, like what a file holds, so it always gives a Result. *)
  | Static ("Tls", "system", args) -> built_in ctx env e "Tls" "system" [] args T_tls
  | Static ("Tls", "trusting", args) ->
      built_in1 ctx env e "Tls" "trusting" ("certificates", T_string) args (T_result (T_tls, T_error "InvalidCertificateError"))
  | Static ("Tls", m, _) ->
      fail e.pos (did_you_mean m (static_functions "Tls") (sprintf "Tls has no function \"%s\". Available: Tls.system(), Tls.trusting(certificates = <String>)." m))
  (* A handler's answer: a text, a page, a value written as JSON, or bytes of a type it names. *)
  | Static ("HttpResponse", (("text" | "html") as m), args) ->
      built_in ctx env e "HttpResponse" m [ ("status", T_enum "HttpStatus"); ("content", T_string) ] args T_http_response
  | Static ("HttpResponse", "json", args) ->
      let arg = named_args e.pos "HttpResponse.json" [ "status"; "content" ] args in
      let status = check ctx env (arg "status") (T_enum "HttpStatus") in
      let content = infer_value ctx env (arg "content") in
      (match json_refusal ctx.unions content.ty with Some why -> fail (arg "content").pos (why ^ "\n" ^ json_hint) | None -> ());
      (Typed.Static ("HttpResponse", "json", as_written args [ ("status", status); ("content", content) ]), T_http_response)
  | Static ("HttpResponse", "bytes", args) ->
      let made = built_in ctx env e "HttpResponse" "bytes" [ ("status", T_enum "HttpStatus"); ("content", T_bytes); ("content_type", T_string) ] args T_http_response in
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
      made
  (* Takes the connection over for a WebSocket, given to its handler, once the request asked
     for one from an origin of the list. *)
  | Static ("HttpResponse", "websocket", args) ->
      if not (Hashtbl.mem ctx.unions.types "WebSocketClose") then
        fail e.pos
          "HttpResponse.websocket(...) takes a handler, an async function given the WebSocket, which ends with a WebSocketClose.\n\
           Import them: from vex import WebSocket, then from vex import WebSocketClose";
      let made =
        built_in ctx env e "HttpResponse" "websocket"
          [ ("origins", T_list T_string); ("max_message_size", T_file_size); ("ping_every", T_duration); ("handler", websocket_handler) ]
          args T_http_response
      in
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
      made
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
           did_you_mean m (static_functions "HttpResponse") (sprintf
             "HttpResponse has no function \"%s\". Available: HttpResponse.text(status =, content =), HttpResponse.html(status =, content =),\n\
              HttpResponse.json(status =, content =), HttpResponse.bytes(status =, content =, content_type =),\n\
              HttpResponse.websocket(origins =, max_message_size =, ping_every =, handler =)." m))
  | Static ("Stop", "on_signal", args) -> built_in ctx env e "Stop" "on_signal" [] args T_stop
  | Static ((("Stop" | "HttpServer" | "HttpRequest") as n), m, _) ->
      let t = List.assoc n [ ("Stop", T_stop); ("HttpServer", T_http_server); ("HttpRequest", T_http_request) ] in
      fail e.pos
        (if List.exists (fun (t', name, _, _) -> t' = t && name = m) methods then
           sprintf "%s is a function of %s values, so it is called on a value: %s.%s(...)." m n (snake_of n) m
         else
           match n with
           | "Stop" -> did_you_mean m (static_functions "Stop") (sprintf "Stop has no function \"%s\". Available: Stop.on_signal(), or Stop() for a test to call stop.now()." m)
           | "HttpServer" -> sprintf "HttpServer has no function \"%s\". Make one with HttpServer(port =, max_connections =, max_body_size =, header_timeout =, stop_timeout =)." m
           | _ -> sprintf "HttpRequest has no function \"%s\". Make one with HttpRequest(method =, url =, body =), and tls = for the certificates it trusts." m)
  (* Random: the system's secure source. Each call gives a new value, so none is known
     while compiling. *)
  | Static ("Random", "integer", args) ->
      built_in ctx env e "Random" "integer" [ ("minimum", T_integer); ("maximum", T_integer) ] args (T_result (T_integer, T_error "EmptyRangeError"))
  | Static ("Random", "decimal", args) ->
      built_in ctx env e "Random" "decimal" [ ("minimum", T_decimal); ("maximum", T_decimal); ("scale", T_integer) ] args
        (T_result (T_decimal, T_union "RandomDecimalError"))
  | Static ("Random", "boolean", args) -> built_in ctx env e "Random" "boolean" [] args T_boolean
  (* Secure random bytes, for tokens and keys: a NegativeLengthError for a length below 0. *)
  | Static ("Random", "bytes", args) ->
      built_in ctx env e "Random" "bytes" [ ("length", T_integer) ] args (T_result (T_bytes, T_error "NegativeLengthError"))
  | Static ("Random", (("pick" | "shuffle") as m), args) -> (
      let l = named_args e.pos ("Random." ^ m) [ "list" ] args "list" in
      let list = infer ctx env l in
      match list.ty with
      | T_list t -> (Typed.Static ("Random", m, as_written args [ ("list", list) ]), if m = "pick" then T_maybe t else T_list t)
      | t -> fail l.pos (sprintf "Random.%s takes a List, but this is %s." m (with_article (show_ty t))))
  | Static ("Random", m, _) ->
      fail e.pos
        (did_you_mean m (static_functions "Random") (sprintf
           "Random has no function \"%s\". Available: Random.integer(minimum =, maximum =), Random.decimal(minimum =, maximum =, scale =),\n\
            Random.boolean(), Random.bytes(length =), Random.pick(list =), Random.shuffle(list =)." m))
  | Static ("Test", "run", args) ->
      (* It prints each test, then gives the exit code: 0 when every test passed. *)
      built_in1 ctx env e "Test" "run" ("tests", T_list T_test) args (T_async T_exit_code)
  | Static ("Test", m, _) -> fail e.pos (did_you_mean m (static_functions "Test") (sprintf "Test has no function \"%s\". Available: Test.run(tests = <List<Test>>)." m))
  | Static ("Assert", (("true" | "false") as m), args) ->
      built_in1 ctx env e "Assert" m ("value", T_boolean) args (T_result (T_nothing, T_error "AssertionError"))
  | Static ("Assert", "fail", args) ->
      built_in1 ctx env e "Assert" "fail" ("message", T_string) args (T_result (T_nothing, T_error "AssertionError"))
  | Static ("Assert", "equal", args) ->
      let arg = named_args e.pos "Assert.equal" [ "actual"; "expected" ] args in
      let actual = infer ctx env (arg "actual") in
      let t = actual.ty in
      (match t with
       | T_integer | T_float | T_decimal | T_symbol | T_bytes | T_string | T_boolean | T_duration | T_instant -> ()
       | T_enum _ | T_user _ | T_oneof _ | T_list _ | T_maybe _ | T_map _ | T_entry _ | T_set _ | T_secret _ -> comparable ctx.unions (arg "actual").pos t
       | T_async _ -> never_awaited (arg "actual").pos
       | t ->
           fail (arg "actual").pos
             (sprintf "Assert.equal compares Integer, Float, Decimal, Symbol, Bytes, String, Boolean, Duration, Instant, lists, maps, sets, Maybe, Secret, declared types or enumerable values, not %s." (show_ty t)));
      let expected = check ctx env (arg "expected") t in
      (Typed.Static ("Assert", "equal", as_written args [ ("actual", actual); ("expected", expected) ]), T_result (T_nothing, T_error "AssertionError"))
  | Static ("Assert", m, _) ->
      fail e.pos
        (did_you_mean m (static_functions "Assert") (sprintf "Assert has no function \"%s\". Available: Assert.true(value =), Assert.false(value =), Assert.equal(actual =, expected =), Assert.fail(message =)." m))
  (* A symbol from its code points: 🇫🇷 is [127467, 127479]. *)
  | Static ("Symbol", "from_codes", args) ->
      built_in1 ctx env e "Symbol" "from_codes" ("codes", T_list T_integer) args (T_result (T_symbol, T_error "ConversionError"))
  (* Bytes from numbers known when the program runs: a ConversionError for one that is not
     from 0 to 255. *)
  | Static ("Bytes", "from_integers", args) ->
      built_in1 ctx env e "Bytes" "from_integers" ("integers", T_list T_integer) args (T_result (T_bytes, T_error "ConversionError"))
  (* A path from its parts: ["tests", "a.txt"] is tests/a.txt. *)
  | Static ("Path", "from_parts", args) ->
      built_in1 ctx env e "Path" "from_parts" ("parts", T_list T_string) args (T_result (T_path, T_error "InvalidPathError"))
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
           | "Path" -> did_you_mean m (static_functions "Path") (sprintf "Path has no function \"%s\". Available: Path.from_parts(parts = <List<String>>), or Path(value = \"src/main.vex\")." m)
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
         else did_you_mean m (static_functions "Bytes") (sprintf "Bytes has no function \"%s\". Available: Bytes.from_integers(integers = <List<Integer>>), or Bytes(value = [104, 105]).\n\
                            To read a text, write: text.to_bytes(), text.parse_hex() or text.parse_base64(format = <Base64Format>)." m))
  | Static ("Symbol", m, _) ->
      unless_broken "Symbol" m;
      fail e.pos
        (if List.exists (fun (t, name, _, _) -> t = T_symbol && name = m) methods then
           sprintf "%s is a function of Symbol values, so it is called on a value: symbol.%s(...)." m m
         else did_you_mean m (static_functions "Symbol") (sprintf "Symbol has no function \"%s\". Available: Symbol.from_codes(codes = <List<Integer>>), or Symbol(value = \"é\")." m))
  | Static (target, m, _) ->
      unless_broken target m;
      nothing_named ctx e.pos target m ~called:true
  (* text.parse_json<Book>(): the text read as JSON into the type written, and
     request.json<Book>() or response.json<Book>(), the body read the same way, once its
     content type says it is JSON. Once checked, its type, like Result<Book, JsonError>,
     says which type to read. *)
  | Method_of (receiver, (("parse_json" | "json") as m), targs, args) -> (
      let example = if m = "json" then "request.json<Book>()" else "text.parse_json<Book>()" in
      let read = infer ctx env receiver in
      (match (read.ty, m) with
       | T_string, "parse_json" | (T_http_request | T_http_response), "json" -> ()
       | T_async t, _ -> await_first env receiver t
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
          (Typed.Method (read, m, []), T_result (t, T_union (if m = "json" then "JsonBodyError" else "JsonError")))
      | _ -> fail e.pos (sprintf "%s reads one type, written after its name: %s" m example))
  | Method_of (_, m, _, _) ->
      fail e.pos
        (did_you_mean m [ "parse_json"; "json" ] @@ sprintf "%s takes no type written after its name: only parse_json<Type>() and json<Type>() do. The types of other functions come from their arguments, or from where the value goes." m)
  | Method (receiver, m, args) -> (
      let before = !place in
      let value = infer ctx env receiver in
      (* The arguments of the receiver had places of their own. *)
      (match before with
       | Some p when p.placed == e && !place != before -> place := Some { p with first = false }
       | _ -> ());
      (match value.ty with
       | T_async t -> await_first env receiver t
       | _ -> ());
      let target = match receiver.desc with Var v -> v | _ -> show_ty value.ty in
      (* A union that keeps a contract has its functions: the value is given as the
         contract, which runs the function of the type it really is. *)
      let value =
        match value.ty with
        | T_oneof (n, _) when m <> "equals" -> (
            let promised =
              List.find_opt
                (fun (c, _) -> List.mem_assoc m (Hashtbl.find ctx.unions.sigs_of c))
                (Hashtbl.find ctx.unions.decls n).uimplements
            in
            match promised with
            | Some (c, _) -> typed receiver.pos (T_contract c) (Typed.Boxed (value, c))
            | None -> value)
        | _ -> value
      in
      let t = value.ty in
      (* A built-in function of the value, from its arguments, and what it gives. *)
      let on_value (args, ret) = (Typed.Method (value, m, args), ret) in
      match t with
      | T_param p ->
          fail e.pos
            (sprintf "%s stands for any type, so its values have no functions here: they can be stored, passed and given back.\n\
                      Constraints on type parameters, to say what %s must have, come later." p p)
      (* Every type with a JSON form has to_json(), written in one line, with no spaces. *)
      | _ when m = "to_json" ->
          let (_ : string -> expr) = named_args e.pos (target ^ ".to_json") [] args in
          (match json_refusal ctx.unions t with Some why -> fail e.pos (why ^ "\n" ^ json_hint) | None -> ());
          on_value ([], T_string)
      | T_string when m = "parse_json" ->
          fail e.pos "parse_json reads the text into a type, written after its name: text.parse_json<Book>()"
      | T_http_request when m = "json" -> fail e.pos "json reads the body into a type, written after its name: request.json<Book>()"
      | T_http_response when m = "json" -> fail e.pos "json reads the body into a type, written after its name: response.json<Book>()"
      | (T_enum _ | T_user _ | T_oneof _ | T_list _ | T_map _ | T_entry _ | T_set _ | T_secret _) when m = "equals" ->
          let other = check ctx env ((named_args e.pos (target ^ ".equals") [ "value" ] args) "value") t in
          comparable ctx.unions e.pos t;
          on_value (as_written args [ ("value", other) ], T_boolean)
      | T_contract n -> (
          let sigs = Hashtbl.find ctx.unions.sigs_of n in
          match List.assoc_opt m sigs with
          | Some (is_async, params, ret) ->
              let args = check_args ctx env e.pos (target ^ "." ^ m) params args in
              (Typed.Call_contract (value, m, T_func (is_async, params, ret), args), if is_async then T_async ret else ret)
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
              let limit = check ctx env ((named_args e.pos (target ^ ".receive") [ "within" ] args) "within") T_duration in
              on_value (as_written args [ ("within", limit) ], T_async (T_result (item, T_error "TimeoutError")))
          | "sender" ->
              let (_ : string -> expr) = named_args e.pos (target ^ ".sender") [] args in
              on_value ([], T_sender item)
          | _ ->
              fail e.pos
                (did_you_mean m (value_functions_of "Channel") (sprintf "A Channel has no function \"%s\". It has: receive(within = ...), to wait for the next value, and sender(), to give others a Sender." m)))
      (* Waits while the channel is full, up to its limit, then puts the value in it. *)
      | T_sender item -> (
          match m with
          | "send" ->
              let arg = named_args e.pos (target ^ ".send") [ "value"; "within" ] args in
              let sent = check ctx env (arg "value") item in
              let limit = check ctx env (arg "within") T_duration in
              on_value (as_written args [ ("value", sent); ("within", limit) ], T_async (T_result (T_nothing, T_error "TimeoutError")))
          | _ -> fail e.pos (did_you_mean m (value_functions_of "Sender") (sprintf "A Sender has no function \"%s\". It has: send(value = ..., within = ...)." m)))
      | T_list item -> on_value (list_method ctx env e (target ^ "." ^ m) item m args)
      | T_map (k, v) -> on_value (map_method ctx env e (target ^ "." ^ m) k v m args)
      | T_set t -> on_value (set_method ctx env e (target ^ "." ^ m) t m args)
      | T_secret inner -> (
          match m with
          | "reveal" ->
              let (_ : string -> expr) = named_args e.pos (target ^ ".reveal") [] args in
              on_value ([], inner)
          | _ ->
              fail e.pos
                (did_you_mean m (value_functions_of "Secret")
                   (sprintf "A Secret has no function \"%s\". It has: reveal(), which gives what it holds, and equals(value = <%s>)." m (show_ty t))))
      (* A Maybe is read with a match, never unwrapped or compared by a function. *)
      | T_maybe inner ->
          fail e.pos
            (did_you_mean m [ "to_json" ]
               (sprintf "A Maybe has no function \"%s\".\nTo see what it holds, match it: Maybe.Some(value: %s) -> ... Maybe.None -> ..." m (show_ty inner)))
      | t when is_error t && m = "message" && declared ctx.unions t = None ->
          (* Every error describes itself: built-in ones with a built-in text. *)
          let (_ : string -> expr) = named_args e.pos (target ^ ".message") [] args in
          on_value ([], T_string)
      (* The functions built in for these types, like status.code() or date.weekday(). *)
      | T_enum _ | T_user _ when List.exists (fun (r, name, _, _) -> r = t && name = m) methods ->
          let _, _, params, ret = List.find (fun (r, name, _, _) -> r = t && name = m) methods in
          on_value (check_args ctx env e.pos (target ^ "." ^ m) params args, ret)
      (* Opens a WebSocket, given to a handler, whose result open gives. *)
      | t when t = websocket_request && not (Hashtbl.mem ctx.methods_tbl ("WebSocketRequest", m)) ->
          if m <> "open" then
            fail e.pos (did_you_mean m [ "open" ] (sprintf "A WebSocketRequest has no function \"%s\". It has: open(within = <Duration>, handler = async function (socket: WebSocket): ... { ... })." m));
          let arg = named_args e.pos (target ^ ".open") [ "within"; "handler" ] args in
          let limit = check ctx env (arg "within") T_duration in
          let handler = arg "handler" in
          let ret =
            match handler.desc with
            | Lambda l -> resolve ctx.unions l.l_ret
            | _ -> (
                match (infer ctx env handler).ty with
                | T_func (_, _, ret) -> ret
                | t -> fail handler.pos (sprintf "open takes a handler, an async function given the WebSocket, but this is %s." (with_article (show_ty t))))
          in
          let handler = check ctx env handler (T_func (true, [ ("socket", T_web_socket) ], ret)) in
          on_value (as_written args [ ("within", limit); ("handler", handler) ], T_async (T_result (ret, T_union "WebSocketConnectError")))
      | _ ->
      match declared ctx.unions t with
      | Some n when Hashtbl.mem ctx.methods_tbl (n, m) ->
          let f = Hashtbl.find ctx.methods_tbl (n, m) in
          let targs = match t with T_user (_, a) -> a | _ -> [] in
          let of_type = List.filteri (fun i _ -> i < List.length targs) f.type_params in
          let call, ret = call_function ctx env e f (target ^ "." ^ m) ~known:(List.combine of_type targs) args in
          (Typed.Call { call with receiver = Some value }, ret)
      | Some n -> (
          let fields = match t with T_user (_, a) -> fields_of_t ctx.unions n a | _ -> Option.value ~default:[] (Hashtbl.find_opt ctx.unions.fields_of n) in
          match List.assoc_opt m fields with
          | Some (T_func (is_async, params, ret) as ft) ->
              let args = check_args ctx env e.pos (target ^ "." ^ m) params args in
              (Typed.Call_field (value, m, ft, args), if is_async then T_async ret else ret)
          | Some _ -> fail e.pos (sprintf "\"%s\" is a field, not a function. Write it without (): %s.%s" m (written_value receiver) m)
          | None when m = "new" -> fail e.pos (Option.value ~default:(through_its_type n) (no_new ctx.unions n))
          | None ->
              unless_broken n m;
              fail e.pos
                (did_you_mean m (value_functions ctx t)
                   (if is_date_type n then
                      sprintf "%s has no function \"%s\". It has: %s, equals(value = <%s>)." (String.capitalize_ascii (with_article n)) m (shown_functions t) n
                    else sprintf "%s has no function \"%s\". Add one: function (%s) %s(...): Type { ... }" n m (receiver_of ctx.unions n) (function_name m))))
      | None when (match extended_name t with Some n -> Hashtbl.mem ctx.methods_tbl (n, m) | None -> false) ->
          let n = Option.get (extended_name t) in
          let f = Hashtbl.find ctx.methods_tbl (n, m) in
          check_extension_visible e.pos f.decl m;
          let call, ret = call_function ctx env e f (target ^ "." ^ m) args in
          (Typed.Call { call with receiver = Some value }, ret)
      | None ->
      let available = List.filter (fun (rt, _, _, _) -> rt = t) methods in
      match List.find_opt (fun (_, name, _, _) -> name = m) available with
      | Some (_, _, params, result) ->
          let given = check_args ctx env e.pos (target ^ "." ^ m) params args in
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
          if t = T_http_request && m = "with_redirects" then check_redirects args;
          if t = T_tcp_connection then check_received args;
          on_value (given, result)
      | None when available = [] -> (
          match t with
          | T_oneof (n, _) ->
              let promised = List.concat_map (fun (c, _) -> Hashtbl.find ctx.unions.sigs_of c) (Hashtbl.find ctx.unions.decls n).uimplements in
              fail e.pos
                (if promised = [] then
                   sprintf "%s is a union, so it has no functions of its own: match it on its types first.%s" n
                     (if (Hashtbl.find ctx.unions.decls n).upos == no_pos || params_of ctx.unions n <> [] then ""
                      else sprintf "\nTo call the same function on each of its types, make them implement a contract, then: union %s implements Contract { ... }" n)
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
          fail e.pos
            (did_you_mean m (value_functions ctx t)
            @@ sprintf "%s has no function \"%s\". It has: %s.%s"
               (String.capitalize_ascii (with_article (show_ty t)))
               m
               (shown_functions t)
               (match extended_name t with
                | Some n when m = "new" -> "\n" ^ Option.get (no_new ctx.unions n)
                | Some n ->
                    sprintf "\nTo add one, write in %s.vex: function (%s) %s(...): Type { ... }" n (receiver_of ctx.unions n) (function_name m)
                | None -> "")))
  | Variant ("Boolean", v, payload) ->
      if v <> "True" && v <> "False" then
        fail e.pos (did_you_mean v [ "True"; "False" ] (sprintf "'Boolean.%s' does not exist. Use Boolean.True or Boolean.False." v));
      (match payload with
       | Some p -> fail p.pos (sprintf "Boolean.%s takes no value." v)
       | None -> ());
      (Typed.Variant ("Boolean", v, None), T_boolean)
  | Variant ("Maybe", "Some", Some p) ->
      let x = infer_value ctx env p in
      (Typed.Variant ("Maybe", "Some", Some x), T_maybe x.ty)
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
           | Some { fname = "new"; owner = Constructor (n, _); _ } ->
               sprintf "'await' can only be used inside an async function, and new cannot be one: it must be able to run at compile time.\n\
                        Await before calling %s(...), and give it the value." n
           | Some f -> (
               let start = if f.fname = "anonymous" then "async function " else written_start true f.owner f.owner_params f.fname f.tparams in
               let can_only = "'await' can only be used inside an async function" in
               let u = ctx.unions in
               let promises =
                 match f.owner with
                 | Receiver (_, _, { tname; _ }) -> (
                     match (Hashtbl.find_opt u.types tname, Hashtbl.find_opt u.enums tname) with
                     | Some d, _ -> d.implements
                     | None, Some d -> d.uimplements
                     | None, None -> [])
                 | _ -> []
               in
               let promised (c, _) =
                 match List.assoc_opt f.fname (Option.value ~default:[] (Hashtbl.find_opt u.sigs_of c)) with
                 | Some (false, _, _) -> true
                 | _ -> c = "Error" && f.fname = "message"
               in
               match List.find_opt promised promises with
               | Some ("Error", _) ->
                   can_only ^ ", and the message() of an error cannot be one.\nAwait before making the error, and keep the value in a field."
               | Some (c, _) -> sprintf "%s. Declare it: %s(...)\n%s promises it, so declare it there too: async %s(...)" can_only start c f.fname
               | None -> sprintf "%s. Declare it: %s(...)" can_only start)
           | None -> "'await' cannot be used here.");
      let of_match = "The await before the match waits for what each arm gives. Write it only in the arms that need it: ... -> await ..." in
      match inner.desc with
      | Match _ ->
          let each = infer ctx env (awaiting_arms inner) in
          (each.desc, each.ty)
      | Nothing_value when e.pos = inner.pos -> fail e.pos ("Only an async call can be awaited, and Nothing is not one.\n" ^ of_match)
      (* A task, or a list of tasks all at once: what the tasks give. *)
      | Var x when (match Scope.find x env with Some (T_task _) -> true | _ -> false) -> (
          match Option.get (Scope.find x env) with
          | T_task t as tt -> (Typed.Await (Task (typed inner.pos tt (Typed.Var x))), t)
          | _ -> assert false)
      (* A task with a limit: what it gives, or a TimeoutError once the limit is over, the
         task then cancelled. It is written like a call: task(within = ...). *)
      | (Call (x, args) | Method ({ desc = Var x; _ }, "within", args))
        when (match Scope.find x env with Some (T_task _) -> true | _ -> false) -> (
          match Option.get (Scope.find x env) with
          | T_task t as tt ->
              let limit = check ctx env ((named_args inner.pos (x ^ "(...)") [ "within" ] args) "within") T_duration in
              (Typed.Await (Task_within (typed inner.pos tt (Typed.Var x), limit)), T_result (t, T_error "TimeoutError"))
          | _ -> assert false)
      | Method ({ desc = Var x; pos; _ }, m, args) when (match Scope.find x env with Some (T_list (T_task _)) -> true | _ -> false) -> (
          if m <> "all" || args <> [] then
            fail inner.pos (sprintf "A list of tasks can only be awaited all at once, with await %s.all()." x);
          match Option.get (Scope.find x env) with
          | T_list (T_task t) as lt -> (Typed.Await (All_tasks (typed pos lt (Typed.Var x))), T_list t)
          | _ -> assert false)
      | _ -> (
          place_call e inner Option.some;
          let call = infer ctx env inner in
          match call.ty with
          | T_async t -> (Typed.Await (Async_call call), t)
          | t ->
              fail inner.pos
                (sprintf "Only an async call can be awaited, but this is %s.%s" (show_ty t)
                   (if e.pos = inner.pos then "\n" ^ of_match else ""))))
  | Spawn inner -> (
      (* Where no task goes, the call is still told what it would give without spawn. *)
      place_call e inner (function T_task t | t -> Some t);
      let call = infer ctx env inner in
      match call.ty with
      | T_async _ when (match inner.desc with Match _ -> true | _ -> false) ->
          fail inner.pos
            ("spawn starts an async call as a task, but this is a match. "
             ^ match ctx.ret_ty with
               (* What the function given to map returns: a spawn in each arm (see check_tasks). *)
               | T_task _ -> "Start the call of each arm instead: ... -> spawn ..."
               | _ -> match_in_a_function)
      | T_async t -> (Typed.Spawn call, T_task t)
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
      place_call e inner Option.some;
      let next = infer ctx env inner in
      if not (calls_itself f (match next.desc with Typed.Await (Async_call call) -> call | _ -> next)) then
        fail call.pos
          (sprintf
             "'again' runs %s again, as a loop, so it can only call that function itself, on a value of the same type%s."
             (fn_label f)
             (if f.tparams <> [] || f.owner_params <> [] then " and with the same types" else ""));
      (Typed.Again next, next.ty)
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
      (* A Result of that value. Its error, not known here, has no type parameter to find. *)
      place_call e inner (fun t -> Some (T_result (t, T_nothing)));
      let tried = infer ctx env inner in
      match tried.ty with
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
                  let name = union_name_for u f in
                  sprintf "Handle this error with 'match', or declare a union that holds both and return Result<..., %s>:\nunion %s {\n%s}"
                    name name
                    (String.concat "" (List.map (fun m -> "    " ^ m ^ "\n") (show_ty caller_err :: missing)))
            in
            fail e.pos
              (sprintf "This 'try' can pass on %s, but %s can only fail with %s.\n%s"
                 (and_list missing) (fn_label f) (show_full u caller_err) fix)
          end;
          (Typed.Try tried, v)
      | T_async _ ->
          fail inner.pos "This call is async and is never awaited, so it never runs. Write: try await ..."
      | t ->
          let checked = match checked_already tried with Some (_, why) -> "\n" ^ why ^ " Remove 'try'." | None -> "" in
          fail inner.pos (sprintf "Only a Result can be tried, but this is %s.%s" (show_ty t) checked))
  | Match (scrutinee, arms) ->
      let x = check_match ctx env e scrutinee arms None in
      (x.desc, x.ty)

(* A value of the type with this name, from its fields. *)
and from_fields ctx env (e : expr) name args : Typed.desc * ty =
  let u = ctx.unions in
  let fields = Hashtbl.find u.fields_of name in
  match params_of u name with
  | [] ->
      let args = check_args ~braces:(in_braces e) ctx env e.pos name fields args in
      (Typed.Record (name, args), resolve u { tname = name; targs = []; tpos = e.pos; tfunc = None })
  | ps ->
      let args, _, t = generic_call ctx env e None name ps [] fields (T_user (name, List.map (fun p -> T_param p) ps)) args in
      (Typed.Record (name, args), t)

(* A call of a function of the program, and the type it gives. Its type parameters are to
   be found, those [known] already having their types. *)
and call_function ctx env (e : expr) (f : Typed.func) ?(known = []) callee args : Typed.call * ty =
  let args, targs, ret =
    match f.type_params with
    | [] -> (check_args ctx env e.pos callee f.params args, [], f.ret)
    | ps -> generic_call ctx env e (Some f.decl) callee ps known f.params f.ret args
  in
  ({ callee = f; targs; receiver = None; args }, if f.decl.is_async then T_async ret else ret)

(* A built-in function of the type n, its parameters and what it gives. *)
and built_in ctx env (e : expr) n m params args ret : Typed.desc * ty =
  (Typed.Static (n, m, check_args ctx env e.pos (n ^ "." ^ m) params args), ret)

(* The same with one parameter, whose value is checked once every name is right. *)
and built_in1 ctx env (e : expr) n m (param, t) args ret : Typed.desc * ty =
  let value = check ctx env (named_args e.pos (n ^ "." ^ m) [ param ] args param) t in
  (Typed.Static (n, m, as_written args [ (param, value) ]), ret)

and check (ctx : ctx) env (e : expr) (expected : ty) : Typed.expr =
  let given = typed e.pos expected in
  match (e.desc, expected) with
  | Map_lit [], T_map _ -> fail e.pos (sprintf "An empty map is written with what it will hold: %s()" (show_ty expected))
  | Map_lit entries, T_map (k, v) ->
      let entries = check_entries ctx env entries k v in
      distinct_keys entries;
      given (Typed.Map_lit entries)
  | Call ("Entry", args), T_entry (k, v) ->
      let arg = named_args e.pos "Entry" [ "key"; "value" ] args in
      let key = check ctx env (arg "key") k in
      let value = check ctx env (arg "value") v in
      given (Typed.Make ("Entry", as_written args [ ("key", key); ("value", value) ]))
  | Call ("Secret", args), T_secret t ->
      let value = check ctx env ((named_args e.pos "Secret" [ "value" ] args) "value") t in
      given (Typed.Make ("Secret", as_written args [ ("value", value) ]))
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
           let f, _, _ = callback ctx env e (List.map snd params) in
           given f.desc
       | Var n when (match Scope.find n env with Some (T_func _) -> true | _ -> false) -> (
           match Option.get (Scope.find n env) with
           | T_func (a, ps, r) ->
               compare ps r a;
               given (Typed.Var n)
           | _ -> assert false)
       | _ ->
           fail e.pos
             (sprintf "Expected %s: give a function written here, like %s { ... }" shown
                shown))
  | Int n, T_exit_code ->
      if n < 0L || n > 255L then
        fail e.pos (sprintf "%Ld is not a valid exit code. It must be between 0 and 255." n);
      given (Typed.Int n)
  | Variant ("Result", variant, payload), T_result (vt, et) -> (
      match (variant, payload) with
      | "Ok", None ->
          if vt <> T_nothing then
            fail e.pos (sprintf "Result.Ok needs %s value here. Write: Result.Ok(value = ...)" (with_article (show_ty vt)));
          given (Typed.Variant ("Result", "Ok", None))
      | "Ok", Some p ->
          if vt = T_nothing then
            fail p.pos "This Result carries Nothing, so Result.Ok takes no value. Write: Result.Ok";
          given (Typed.Variant ("Result", "Ok", Some (check ctx env p vt)))
      | "Error", Some p -> given (Typed.Variant ("Result", "Error", Some (check ctx env p et)))
      | "Error", None ->
          fail e.pos
            "Result.Error needs an error value, for example one bound in a match arm: Result.Error(value = error)"
      | v, _ ->
          fail e.pos (did_you_mean v [ "Ok"; "Error" ] (sprintf "'Result.%s' does not exist. Use Result.Ok or Result.Error." v)))
  | Variant ("Result", _, _), t ->
      fail e.pos (sprintf "Expected %s, but this is a Result." (show_ty t))
  | Variant ("Maybe", "Some", Some p), T_maybe t -> given (Typed.Variant ("Maybe", "Some", Some (check ctx env p t)))
  | Variant ("Maybe", "None", None), T_maybe _ -> given (Typed.Variant ("Maybe", "None", None))
  | Nothing_value, T_maybe _ -> fail e.pos "Nothing is not a value. For a value that is absent, write: Maybe.None"
  | Variant ("Maybe", _, _), T_maybe _ -> infer ctx env e
  | Variant ("Maybe", _, _), t -> fail e.pos (sprintf "Expected %s, but this is a Maybe." (show_ty t))
  | Variant (enum, variant, _), _ when enum = "Result" ->
      fail e.pos (sprintf "'%s.%s' is not a variant of Result." enum variant)
  | Match (scrutinee, arms), _ -> given (check_match ctx env e scrutinee arms (Some expected)).desc
  | Await ({ desc = Match _; _ } as matched), _ when ctx.async_ok -> given (check ctx env (awaiting_arms matched) expected).desc
  | List_lit [], T_list _ -> fail e.pos (sprintf "An empty list is written with what it will hold: %s()" (show_ty expected))
  | List_lit items, T_list t -> given (Typed.List_lit (List.map (fun item -> check ctx env item t) items))
  | List_lit [], t -> fail e.pos (sprintf "Expected %s, but this is an empty list." (show_full ctx.unions t))
  | _ -> (
      place := Some { placed = e; wants = expected; first = true };
      let x = infer ctx env e in
      let t = x.ty and u = ctx.unions in
      match (t, expected) with
      (* The value keeps its own type inside, so a match finds it again. *)
      | _, T_oneof (n, _) when t <> expected && joins u expected t ->
          given (Typed.Widened (x, n))
      (* The value keeps its own type inside, so its functions are found when called. *)
      | _, T_contract c when implements u t c -> given (Typed.Boxed (x, c))
      | _ when subtype u t expected -> given x.desc
      | T_async t, _ when has_task expected -> never_spawned ctx e t expected
      | T_async _, _ -> never_awaited e.pos
      | (T_user (n, _) | T_error n), T_contract c when Hashtbl.mem u.types n ->
          fail e.pos
            (sprintf "Expected %s, but this is %s, which does not implement it.\n%s" c n
               (let d = Hashtbl.find u.types n in
                if d.tparams_decl <> [] then sprintf "A generic type cannot implement a contract yet: hold it in a type of yours that implements %s." c
                else to_promise "type" n d.tdpos d.implements c))
      | T_enum n, T_contract c when Hashtbl.mem u.enums n ->
          fail e.pos
            (sprintf "Expected %s, but this is %s, which does not implement it.\n%s" c n
               (let d = Hashtbl.find u.enums n in
                to_promise "enumerable" n d.upos d.uimplements c))
      | T_oneof (n, _), T_contract c ->
          fail e.pos
            (sprintf "Expected %s, but this is %s, which does not implement it.\n%s" c n
               (let d = Hashtbl.find u.decls n in
                if d.uparams <> [] then sprintf "A generic union cannot implement a contract yet: hold it in a type of yours that implements %s." c
                else
                to_promise "union" n d.upos d.uimplements c
                ^ if d.upos == no_pos then "" else sprintf "\nEach of its types must implement %s too." c))
      | (T_list a, T_list (T_contract c) | T_maybe a, T_maybe (T_contract c)) when implements u a c ->
          fail e.pos
            (sprintf "Expected %s, but this is %s. Only a single value is given as its contract.\nGive this one the type %s where it is made."
               (show_ty expected) (show_ty t) (show_ty expected))
      | (T_list a, T_list (T_oneof _ as union) | T_maybe a, T_maybe (T_oneof _ as union)) when joins u union a ->
          fail e.pos
            (sprintf "Expected %s, but this is %s. Only a single value is given as its union.\nGive this one the type %s where it is made."
               (show_ty expected) (show_ty t) (show_ty expected))
      | _, T_exit_code ->
          fail e.pos
            "The console platform requires the program to return an exit code: a number from 0 to 255, written directly."
      | T_string, T_symbol when (match e.desc with Text [ Lit _ ] -> true | _ -> false) ->
          fail e.pos
            (let text = match e.desc with Text [ Lit l ] -> l | _ -> "" in
             let written = quoted text in
             match symbols_of text with
             | [ _ ] -> sprintf "Expected Symbol, but this is a String. Texts are never converted: write Symbol(value = %s)" (Option.value ~default:"..." written)
             | symbols ->
                 sprintf "Expected Symbol, but this is a String of %d characters. To cut a text into symbols, write: %s.to_symbols()" (List.length symbols)
                   (Option.value ~default:"text" written))
      | (T_integer | T_float), T_decimal when (match e.desc with Int _ | Float _ -> true | _ -> false) ->
          fail e.pos
            (sprintf "Expected Decimal, but this is %s. Numbers are never converted: write Decimal(value = %s)"
               (with_article (show_ty t))
               (match e.desc with Int n -> Int64.to_string n | Float (_, text) -> text | _ -> ""))
      | T_secret inner, _ when subtype u inner expected ->
          fail e.pos
            (sprintf "Expected %s, but this is a %s. Only reveal() gives what it holds: %s.reveal()" (show_full u expected) (show_ty t)
               (written_value e))
      | _, T_secret inner when subtype u t inner ->
          fail e.pos (sprintf "Expected %s, but this is %s. Write: Secret(value = %s)" (show_ty expected) (with_article (show_ty t)) (written_value e))
      | T_integer, (T_duration | T_file_size) ->
          fail e.pos
            (sprintf "Expected %s, but this is an Integer. A number alone does not say its unit, so write it too: %s" (show_ty expected)
               (match e.desc with
                | Int n when quantity_error (show_ty expected) n (if expected = T_duration then "Seconds" else "Bytes") = None ->
                    quantity_example (show_ty expected) n
                | _ -> sprintf "%s(value = ..., unit = %sUnit.%s)" (show_ty expected) (show_ty expected) (if expected = T_duration then "Seconds" else "Bytes")))
      | T_integer, T_enum "Month" ->
          fail e.pos
            (match e.desc with
             | Int n when n >= 1L && n <= 12L -> sprintf "Expected Month, but this is an Integer. Write the month: Month.%s" (List.nth months (Int64.to_int n - 1))
             | _ -> "Expected Month, but this is an Integer. number.to_month() gives the month, or an error when the number is not from 1 to 12.")
      | T_string, _ when is_iso expected || expected = T_enum "Timezone" ->
          let read = match expected with T_user ("DateTime", _) -> "to_date_time" | t -> "to_" ^ String.lowercase_ascii (show_ty t) in
          fail e.pos
            (sprintf "Expected %s, but this is a String. Texts are never converted: text.%s() reads one, or gives an error." (show_ty expected) read)
      | T_integer, T_float when (match e.desc with Int _ -> true | _ -> false) ->
          fail e.pos
            (sprintf "Expected Float, but this is an Integer. Numbers are never converted: write %s.0"
               (match e.desc with Int n -> Int64.to_string n | _ -> ""))
      | _, T_result (v, _) when subtype u t v && checked_already x <> None ->
          let n, why = Option.get (checked_already x) in
          fail e.pos
            (sprintf "Expected %s, but this is %s.\n%s Write the type %s, and use it without 'match' or 'try'.\nWhere a Result is needed, write: Result.Ok(value = %s(...))"
               (show_full u expected) (show_full u t) why (show_full u t) n)
      | _, T_result (v, _)
        when subtype u t v && (match e.desc with Call (n, _) -> is_upper n.[0] && not (List.mem n [ "Symbol"; "Bytes"; "Decimal" ]) | _ -> false) ->
          fail e.pos
            (sprintf "Expected %s, but this is %s.\nEvery argument is a literal, so the compiler already checked this value: it cannot fail. Write the type %s."
               (show_full u expected) (show_full u t) (show_full u t))
      | T_result (v, _), _ when subtype u v expected ->
          fail e.pos
            (sprintf "Expected %s, but this is %s: it can fail.\nHandle the failure first, with 'try' inside a function or with 'match'."
               (show_full u expected) (show_full u t))
      | _ ->
          fail e.pos
            (sprintf "Expected %s, but this is %s." (show_full u expected) (show_full u t)))

(* Arms of a discriminated union (Result, Boolean). [variants] gives each variant the
   type its binding gets. Returns each arm with that type. *)
and variant_arms match_pos enum (variants : (string * ty) list) arms : (arm * ty) list =
  let names = List.map fst variants and type_of = found_in variants in
  let use = String.concat " and " (List.map (fun v -> enum ^ "." ^ v) names) in
  let seen = ref Name_set.empty in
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
              match type_of variant with
              | Some t -> t
              | None ->
                  fail a.arm_pos
                    (did_you_mean variant names
                       (sprintf "'%s.%s' does not exist. Use %s." enum variant
                          (String.concat " or " (List.map (fun v -> enum ^ "." ^ v) names))))
            in
            if Name_set.mem variant !seen then
              fail a.arm_pos (sprintf "'%s.%s' is matched twice." enum variant);
            seen := Name_set.add variant !seen;
            if a.binding <> None && t = T_nothing then
              fail a.arm_pos
                (sprintf "%s.%s carries nothing here, so there is nothing to bind. Write: %s.%s ->" enum
                   variant enum variant);
            (a, t))
      arms
  in
  List.iter
    (fun v ->
      if not (Name_set.mem v !seen) then
        fail match_pos (sprintf "This match is not exhaustive: %s.%s is missing." enum v))
    names;
  typed

(* Arms of a match on types: an error, or a union of types. Each arm names a type, or
   a union of some of them, and the arms cover every type the value can be. *)
and error_arms ctx match_pos arms st : (arm * ty) list =
  let u = ctx.unions in
  let errors = is_error st in
  let all = leaves u st in
  let covered = ref Name_set.empty in
  let is_covered x = Name_set.mem x !covered in
  let left names = List.filter (fun x -> not (is_covered x)) names in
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
                   (String.concat ", " (name_errors u st (left all))));
            let t =
              match params_of u n with
              | [] -> resolve u { tname = n; targs = []; tpos = a.arm_pos; tfunc = None }
              (* A generic type or union: the value matched says what its type parameters are. *)
              | ps ->
                  let own = List.map (fun p -> T_param p) ps in
                  let named = if Hashtbl.mem u.decls n then T_oneof (n, own) else T_user (n, own) in
                  subst (unify u ps [] named st) named
            in
            if errors && not (is_error t) then
              fail a.arm_pos (sprintf "%s is not an error type, so it cannot match an error." n);
            if (not errors) && type_leaves u t = [] then
              fail a.arm_pos (sprintf "%s can never be here, because this value is %s." n (show_full u st));
            let l = type_leaves u t in
            if not (if errors then all_in (held_by u st) l else joins u st t) then
              fail a.arm_pos
                (sprintf "%s can never be here, because this value is %s." n (show_full u st));
            if all_in !covered l then
              fail a.arm_pos (sprintf "This arm never runs: %s is already matched above." n);
            (* A union whose members were partly matched above would stand for the rest. *)
            (match List.filter is_covered l with
             | [] -> ()
             | matched ->
                 fail a.arm_pos
                   (sprintf "%s holds %s, already matched above, so here it would stand for the rest.\nName each one left instead: %s."
                      n (and_list matched) (String.concat ", " (left l))));
            covered := List.fold_left (fun covered x -> Name_set.add x covered) !covered l;
            (a, t))
      arms
  in
  (match left all with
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

and check_match ctx env e scrutinee arms expected : Typed.expr =
  (* A call that is never awaited still says what it gives: the error is listed, and the
     arms are checked against that. *)
  let value = infer ctx env scrutinee in
  let st =
    match value.ty with
    | T_async t ->
        errors := (scrutinee.pos, "This call is async and is never awaited, so it never runs. Write: match await ...") :: !errors;
        t
    | t -> t
  in
  (match checked_already value with
   | Some (n, why) when List.exists (fun a -> match a.pattern with P_variant ("Result", _) -> true | _ -> false) arms ->
       fail scrutinee.pos
         (sprintf "This is %s, not a Result, so Result.Ok and Result.Error cannot match it.\n%s Use it without 'match', like: variable %s: %s = %s(...)"
            (show_ty st) why (snake_of n) (show_ty st) n)
   | _ -> ());
  let arms_with_types =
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
    | Var x, P_type _ when t <> st -> (
        match type_leaves ctx.unions t with
        | _ :: _ as l when all_in (held_by ctx.unions st) l -> Some (x, t)
        | _ -> None)
    | _ -> None
  in
  let arm_env (a, t) =
    let env = match narrowed (a, t) with Some (x, t) -> Scope.add x t env | None -> env in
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
         | None -> fail bpos (sprintf "Write the type of \"%s\", like a variable's: %s(%s: %s) ->" b shown b (show_ty t))
         | Some te ->
             let written = resolve ctx.unions te in
             if written <> t then
               fail te.tpos
                 (sprintf "\"%s\" is %s here, not %s. Write: %s(%s: %s) ->" b (show_ty t) (show_ty written) shown b
                    (show_ty t)));
        if Scope.has b env then
          fail bpos
            (sprintf "\"%s\" already exists. Names cannot be reused, so pick another one." b);
        Scope.add b t env
  in
  (* An arm naming a value it never uses leaves the name out, unless the value may be an error,
     or absent: the arm names it and reads it, or it would hide that. An expression can be
     checked several times: each mistake is listed once. *)
  let check_used ((a : arm), t) =
    let add mistake = if not (List.mem mistake !unused_names) then unused_names := mistake :: !unused_names in
    match (a.binding, a.pattern) with
    | Some (b, bpos, _), P_variant (n, v) ->
        let used = match a.body with Value e -> names_in_expr [] e | Block (stmts, _) -> names_in_stmts [] stmts in
        let pattern = n ^ "." ^ v in
        if not (List.mem b used) then add (bpos, if to_handle t then unhandled_value (Some b) pattern t else unused_value b pattern)
    | None, P_variant (n, v) when to_handle t -> add (a.arm_pos, unhandled_value None (n ^ "." ^ v) t)
    | _ -> ()
  in
  (* The values given by the arms of a match that stands alone, though nothing uses them. *)
  let unused = ref [] in
  (* What an arm runs, and the type it gives, or None when its block ends with return instead. *)
  let checked_body ((a, _) as at) expected : Typed.body * ty option =
    let env = arm_env at in
    match a.body with
    | Value b ->
        let x = check_given ctx env ~unused b expected in
        (Value x, Some x.ty)
    | Block (stmts, close) ->
        let stmts, gives = check_block ctx env ~unused stmts close expected in
        (Block stmts, gives)
  in
  let checked_arm ((a : arm), t) body : Typed.arm =
    let pattern =
      match a.pattern with
      | P_variant (n, v) -> Typed.P_variant (n, v)
      | P_type n -> Typed.P_type (t, match type_leaves ctx.unions t with [] -> [ n ] | names -> names)
    in
    { pattern; binding = Option.map (fun (b, _, _) -> (b, t)) a.binding; body }
  in
  (* With no expected type, the first arm that gives a value sets it, and the arms after
     it must match. A match whose every arm returns would never give a value. *)
  let found = ref expected and gives = ref 0 and failed = ref false in
  let checked_arms =
    List.filter_map
      (fun at ->
        let before = List.length !errors in
        (* An arm with an error is listed, and the next arms are still checked. *)
        let checked = recover None (fun () -> Some (checked_body at !found)) in
        (* With an error in the arm, like a name mistyped, the value may be meant to be used. *)
        if checked <> None && List.length !errors = before then check_used at;
        match checked with
        | None ->
            failed := true;
            None
        | Some (body, gave) ->
            if gave <> None then incr gives;
            if !found = None then found := gave;
            Some (checked_arm at body))
      arms_with_types
  in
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
  typed e.pos result (Typed.Match (value, checked_arms))

(* The value an arm gives, directly or with yield. In a match that stands alone, it is
   Nothing, another match like this one, or a call giving Nothing, like
   await Clock.sleep(...); any other value is added to [unused], with its type. *)
and check_given ctx env ~unused (e : expr) (expected : ty option) : Typed.expr =
  let nothing = typed e.pos T_nothing Typed.Nothing_value in
  (* It is refused in the end: what it gives here does not matter. *)
  let add t =
    unused := (e.pos, t) :: !unused;
    nothing
  in
  match (expected, e.desc) with
  | None, _ -> infer ctx env e
  | Some T_nothing, Nothing_value -> nothing
  | Some T_nothing, Match _ -> check ctx env e T_nothing
  (* Its type would come from the place it goes to, and it goes nowhere. *)
  | Some T_nothing, Variant ("Result", _, _) -> add (T_result (T_nothing, T_error "Error"))
  | Some T_nothing, Variant ("Maybe", "None", None) -> add (T_maybe T_nothing)
  | Some T_nothing, _ -> (
      let x = infer ctx env e in
      match x.ty with
      | T_nothing -> x
      | (T_async _ | T_task _) as t -> never_used ctx e.pos t
      | t -> add t)
  (* Only the function given to map can spawn in an arm: see check_tasks. *)
  | Some ((T_task _ | T_list (T_task _)) as t), desc when (match (desc, ctx.ret_ty) with Match _, _ | _, T_task _ -> false | _ -> true) ->
      check { ctx with no_spawn = true } env e t
  | Some t, _ -> check ctx env e t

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

and comparable u pos t =
  match not_comparable u t with
  | None -> ()
  | Some p when List.mem p !type_params ->
      fail pos
        (sprintf "%s cannot be compared: %s stands for any type, and some types cannot be compared.\n\
                  Constraints on type parameters, to say what %s must allow, come later." (show_ty t) p p)
  | Some (("Map in a Secret" | "Set in a Secret") as what) ->
      fail pos
        (sprintf "%s cannot be compared, because it can hold %s: the time to look for a key would tell which ones are there.\n\
                  Compare what reveal() gives, if this time does not matter." (show_ty t) (with_article what))
  | Some what ->
      fail pos (sprintf "%s cannot be compared, because it can hold %s, which cannot be compared." (show_ty t) (with_article what))

(* An argument of a generic call read alone, to find what a type parameter stands for: its
   type. Each is read once, though the call it is in may be read alone, then checked: reading
   it again would take twice as long at each level of calls inside each other. Its errors are
   listed each time, and what it leaves for later, constructors to run and uses of generic
   code, only once it is given: see give. *)
and ask ctx env (x : expr) : ty =
  let asked =
    match Exprs.find_opt ctx.asked x with
    | Some asked ->
        errors := asked.mistakes @ !errors;
        asked
    | None ->
        let listed = !errors and pending = !(ctx.pending) and uses = !(ctx.generic_uses) in
        let put_back () =
          ctx.pending := pending;
          ctx.generic_uses := uses
        in
        let read = try infer_value ctx env x with failed -> put_back (); raise failed in
        (* These lists only grow, from their start. *)
        let rec added before l = match l with x :: rest when l != before -> x :: added before rest | _ -> [] in
        let asked =
          { read; mistakes = List.sort_uniq compare (added listed !errors); constructs = added pending !(ctx.pending);
            calls_generic = added uses !(ctx.generic_uses) }
        in
        put_back ();
        Exprs.add ctx.asked x asked;
        asked
  in
  asked.read.ty

(* An argument of a generic call, checked against the type found for it. Already read alone
   as that very type, it is right as it is. *)
and give ctx env (x : expr) (t : ty) : Typed.expr =
  match Exprs.find_opt ctx.asked x with
  | Some asked when asked.mistakes = [] && asked.read.ty = t ->
      ctx.pending := asked.constructs @ !(ctx.pending);
      ctx.generic_uses := asked.calls_generic @ !(ctx.generic_uses);
      (* As check does, which a function called on what this call gives relies on: see Method. *)
      place := Some { placed = x; wants = t; first = true };
      asked.read
  | _ -> check ctx env x t

(* A call to generic code: finds each type parameter from the expected type and the
   arguments, then checks the arguments against what the parameters stand for. [f] is the
   function called, None when only the fields of a type are given. Gives the arguments, what
   each type parameter stands for, and what the call gives: when that cannot go where the
   call is, whatever they stand for, the caller of this says so, as for any other call. *)
and generic_call ctx env (e : expr) (f : func option) callee (tparams : string list) known (params : (string * ty) list) ret (args : arg list) :
    Typed.arg list * (string * ty) list * ty =
  let sol = ref known in
  let unsolved t = List.exists (fun p -> (not (List.mem_assoc p !sol)) && mentions p t) tparams in
  let goes_to =
    match (!place, f) with
    (* Spawned, as it must be, the call gives a task of what it returns. *)
    | Some ({ wants = T_task t; _ } as p), Some { is_async = true; _ } when p.placed == e && unsolved ret -> Some { p with wants = t }
    | Some p, _ when p.placed == e && unsolved ret -> Some p
    | _ -> None
  in
  (* A value that takes its type from where it goes: [] or [:]. *)
  let needs_expected (x : expr) = match x.desc with List_lit [] | Map_lit [] -> true | _ -> false in
  let type_of = found_in params in
  let ask_args () =
    List.iter
      (fun a ->
        match type_of a.arg_name with
        | Some pt when unsolved pt && not (needs_expected a.value) ->
            let at =
              match a.value.desc with
              | Lambda l ->
                  T_func
                    ( l.l_async,
                      List.map (fun (n, _, te) -> (n, resolve ctx.unions te)) l.l_params,
                      resolve ctx.unions l.l_ret )
              | _ -> ask ctx env a.value
            in
            sol := unify ctx.unions tparams !sol pt at
        | _ -> ())
      args
  in
  (match goes_to with
   | None -> ask_args ()
   | Some { wants; first; _ } ->
       if first then sol := unify ctx.unions tparams !sol ret wants;
       if not (unsolved ret) then ask_args ()
       else begin
         let before = !sol and listed = !errors in
         let failed =
           match ask_args () with
           | () -> None
           | exception ((Compile_error _ | Compile_errors _ | Already_reported) as failed) -> Some failed
         in
         if Option.is_none failed && !errors == listed then sol := unify ctx.unions tparams !sol ret wants
         else begin
           (* An argument may itself take its type from where it goes, like Maybe.None or another
              generic call: the place says it, then the arguments are asked again. *)
           let found = unify ctx.unions tparams before ret wants in
           let found = if found == before && Option.is_some failed then once_mended ctx.unions tparams before ret wants else found in
           if found == before then Option.iter raise failed
           else begin
             errors := listed;
             sol := found;
             ask_args ()
           end
         end;
         if unsolved ret then sol := once_mended ctx.unions tparams !sol ret wants
       end);
  match List.filter (fun p -> not (List.mem_assoc p !sol)) tparams with
  | [] ->
      let params = List.map (fun (n, t) -> (n, subst !sol t)) params in
      (* A field that is Nothing has no value to give: SqlCommit() is an SqlCommit<Nothing>. *)
      let default =
        if Option.is_some f then []
        else List.filter_map (fun (n, t) -> if t = T_nothing then Some (n, typed e.pos T_nothing Typed.Nothing_value) else None) params
      in
      List.iter
        (fun a ->
          if List.mem_assoc a.arg_name default then
            fail a.arg_pos (sprintf "\"%s\" is Nothing in this %s, so there is no value to give. Leave it out." a.arg_name (show_ty (subst !sol ret))))
        args;
      let args = check_args ~give ~default ~braces:(in_braces e) ctx env e.pos callee params args in
      Option.iter (fun f -> note_generic_use ctx f !sol e.pos) f;
      (args, !sol, subst !sol ret)
  | p :: _ as left ->
      (* Either nothing says what p stands for, or what should have cannot: an argument that is
         missing or of another type, or the place, when the call gives something else. An error
         says so, with "..." for each type parameter not found: List<...>. *)
      let shown = List.map (fun p -> (p, T_param "...")) left @ !sol in
      let checked () =
        let give ctx env (x : expr) t =
          if needs_expected x && mentions "..." t then typed x.pos t Typed.Nothing_value else check ctx env x t
        in
        check_args ~give ~braces:(in_braces e) ctx env e.pos callee (List.map (fun (n, t) -> (n, subst shown t)) params) args
      in
      let should_say (n, t) =
        unsolved t && match List.find_opt (fun a -> a.arg_name = n) args with Some a -> not (needs_expected a.value) | None -> true
      in
      if Option.is_some goes_to && unsolved ret then (checked (), shown, subst shown ret)
      else begin
        if List.exists should_say params then ignore (checked ());
        fail e.pos
          (sprintf "The compiler cannot tell what %s stands for in this call to %s. Give the value its type where it goes, like:\n\
                    variable name: Type<...> = ..." p callee)
      end

(* n.m, or n.m(...) when it is [called], where n has no such function nor variant. *)
and nothing_named : 'a. ctx -> pos -> string -> string -> called:bool -> 'a =
 fun ctx pos n m ~called ->
  let u = ctx.unions in
  let how = how_made u n and variant = is_upper m.[0] in
  let fields = Option.value ~default:[] (Hashtbl.find_opt u.fields_of n) in
  fail pos @@ String.trim
    (if List.mem n !type_params then sprintf "%s can be any type, so it has no functions of its own." n
     else if not (exists u n) then did_you_mean n (static_names u) (sprintf "'%s' is not imported or does not exist." n)
     else if Hashtbl.mem u.contracts n && (called || not variant) then
       sprintf "%s is a contract, so its functions are called on a value: give %s as a parameter, then call value.%s(...)." n (with_article n) m
     else if Hashtbl.mem u.decls n && n <> "Error" && variant && List.mem m (leaves u (T_oneof (n, []))) then
       sprintf "%s is a union, and the values of its types are written without it. %s" n (how_made u m)
     else if variant then sprintf "'%s.%s' does not exist: %s is not an enumerable, so it has no variants. %s" n m n how
     else if List.mem m (value_functions_of n) || Hashtbl.mem ctx.methods_tbl (n, m) then
       sprintf "%s is a function of %s values, so it is called on a value: %s.%s(...)." m n (snake_of n) m
     else if Hashtbl.mem u.decls n && n <> "Error" then sprintf "%s is a union, so it has no functions of its own. %s" n how
     else if called then
       match no_new u n with
       | Some why when m = "new" -> why
       | _ ->
           did_you_mean m (functions_of ctx.statics n)
             (sprintf "%s has no function \"%s\". %s%s" n m how
                (if List.mem_assoc n extensible then sprintf "\nTo add it, write:\nfunction %s.%s(...): Type { ... }" n (function_name m) else ""))
     else if Hashtbl.mem ctx.statics (n, m) || List.mem m (static_functions n) then sprintf "%s.%s is a function: call it with (...)." n m
     else if List.mem_assoc m fields then sprintf "%s is a field of %s values, so it is read on a value: %s.%s" m n (snake_of n) m
     else sprintf "'%s.%s' does not exist: %s has functions, called with (...), but holds no values." n m n)

and no_variant u pos n v =
  fail pos
    (did_you_mean v (variants_of u n)
       (if n = "Timezone" then
          sprintf "'Timezone.%s' does not exist. A timezone is a place of the IANA database, without / _ and -, like Timezone.EuropeParis, or Timezone.Utc." v
        else sprintf "'%s.%s' does not exist. The variants of %s are: %s." n v n (String.concat ", " (variants_of u n))))

(* The arguments of a call must be exactly [names]; gives each name its value. *)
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
   one after the other; given an async function, they are async too. This gives the
   arguments and the type of the call, like map_method and set_method. *)
and list_method ctx env e callee item m args : Typed.arg list * ty =
  let u = ctx.unions in
  let arg = named_args e.pos callee in
  let async_if is_async t = if is_async then T_async t else t in
  let none t = let (_ : string -> expr) = arg [] args in ([], t) in
  let one name expected t = let x = check ctx env (arg [ name ] args name) expected in (as_written args [ (name, x) ], t) in
  match m with
  | "length" -> none T_integer
  | "is_empty" -> none T_boolean
  | "get" ->
      (* An index outside the list is not a failure: there is simply no item there. *)
      one "index" T_integer (T_maybe item)
  | "first" | "last" -> none (T_maybe item)
  | "find" ->
      let f = arg [ "with" ] args "with" in
      let given, r, is_async = callback ctx env f [ item ] in
      if r <> T_boolean then
        fail f.pos (sprintf "find gives the first item for which its function gives Boolean.True, but this function returns %s." (show_ty r));
      (as_written args [ ("with", given) ], async_if is_async (T_maybe item))
  | "append" -> one "value" item (T_list item)
  | "sum" -> (
      match none (T_result (item, T_error "OverflowError")) with
      | sum when List.mem item [ T_integer; T_float; T_decimal ] -> sum
      | _ ->
          fail e.pos
            (sprintf "Only a List<Integer>, a List<Float> or a List<Decimal> can be summed, but this is a List<%s>." (show_ty item)))
  (* A value there twice is a DuplicateValueError: unique() drops the repeats first. *)
  | "to_set" ->
      let set = none (T_result (T_set item, T_error "DuplicateValueError")) in
      map_key ~what:"The values of a Set" e.pos item;
      set
  | "unique" ->
      let list = none (T_list item) in
      map_key ~what:"The values unique() compares" e.pos item;
      list
  | "to_map" -> (
      let (_ : string -> expr) = arg [] args in
      match item with
      | T_entry (k, v) -> ([], T_result (T_map (k, v), T_error "DuplicateKeyError"))
      | t ->
          fail e.pos
            (sprintf "Only a List<Entry<K, V>> becomes a Map, but this is a List<%s>. Make entries first, with map:\n\
                      items.map(with = function (item: %s): Entry<K, V> { return Entry(key = ..., value = ...) })"
               (show_ty t) (show_ty t)))
  (* A path from its parts: ["tests", "a.txt"].to_path() is tests/a.txt. *)
  | "to_path" -> (
      let (_ : string -> expr) = arg [] args in
      match item with
      | T_string -> ([], T_result (T_path, T_error "InvalidPathError"))
      | t -> fail e.pos (sprintf "Only a List<String> becomes a Path, but this is a List<%s>." (show_ty t)))
  | "join" -> (
      let joined = one "separator" T_string T_string in
      match item with
      | T_string -> joined
      | t ->
          fail e.pos
            (sprintf "Only a List<String> can be joined, but this is a List<%s>. Make texts first, with map." (show_ty t)))
  | "map" ->
      let given, r, is_async = callback ctx env (arg [ "with" ] args "with") [ item ] in
      (as_written args [ ("with", given) ], async_if is_async (T_list r))
  | "filter" ->
      let f = arg [ "with" ] args "with" in
      let given, r, is_async = callback ctx env f [ item ] in
      if r <> T_boolean then
        fail f.pos (sprintf "filter keeps the items for which its function gives Boolean.True, but this function returns %s." (show_ty r));
      (as_written args [ ("with", given) ], async_if is_async (T_list item))
  | "aggregate" ->
      (* with gets each item and the total so far, and gives the next total. A total that
         can fail is a Result: aggregate stops at the first error, which it gives back. *)
      let get = arg [ "start"; "with" ] args in
      let f = get "with" in
      let total_of r = match r with T_result (v, _) -> v | r -> r in
      let given, r, is_async =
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
      let start = check ctx env (get "start") total in
      (as_written args [ ("start", start); ("with", given) ], async_if is_async r)
  | _ ->
      fail e.pos
        (did_you_mean m (value_functions_of "List") (sprintf
           "A List has no function \"%s\". It has: length(), is_empty(), equals(value = <List>), get(index = <Integer>), first(), last(), append(value = <item>),\n\
            map(with = <function>), filter(with = <function>), find(with = <function>), aggregate(start = <total>, with = <function>),\n\
            sum(), join(separator = <String>), unique(), to_map(), to_set()."
           m))

(* The functions of a Map. A map never changes: with and without give a new one. *)
and map_method ctx env e callee k v m args : Typed.arg list * ty =
  let arg = named_args e.pos callee in
  let none t = let (_ : string -> expr) = arg [] args in ([], t) in
  let key t = let x = check ctx env (arg [ "key" ] args "key") k in (as_written args [ ("key", x) ], t) in
  match m with
  | "length" -> none T_integer
  | "is_empty" -> none T_boolean
  (* A missing key is not a failure: there is simply no value for it. *)
  | "get" -> key (T_maybe v)
  | "has" -> key T_boolean
  | "with" ->
      let get = arg [ "key"; "value" ] args in
      let key = check ctx env (get "key") k in
      let value = check ctx env (get "value") v in
      (as_written args [ ("key", key); ("value", value) ], T_map (k, v))
  | "without" -> key (T_map (k, v))
  | "keys" -> none (T_list k)
  | "values" -> none (T_list v)
  | "entries" -> none (T_list (T_entry (k, v)))
  | _ ->
      fail e.pos
        (did_you_mean m (value_functions_of "Map") (sprintf
           "A Map has no function \"%s\". It has: length(), is_empty(), equals(value = <Map>), get(key = <key>), has(key = <key>),\n\
            with(key = <key>, value = <value>), without(key = <key>), keys(), values(), entries()."
           m))

(* The functions of a Set. A set never changes: with, without and the others give a new one. *)
and set_method ctx env e callee t m args : Typed.arg list * ty =
  let arg = named_args e.pos callee in
  let none t = let (_ : string -> expr) = arg [] args in ([], t) in
  let value expected t = let x = check ctx env (arg [ "value" ] args "value") expected in (as_written args [ ("value", x) ], t) in
  match m with
  | "length" -> none T_integer
  | "is_empty" -> none T_boolean
  | "has" -> value t T_boolean
  | "with" | "without" -> value t (T_set t)
  | "union" | "intersection" | "difference" -> value (T_set t) (T_set t)
  | "values" -> none (T_list t)
  | _ ->
      fail e.pos
        (did_you_mean m (value_functions_of "Set") (sprintf
           "A Set has no function \"%s\". It has: length(), is_empty(), equals(value = <Set>), has(value = <value>),\n\
            with(value = <value>), without(value = <value>), union(value = <Set>), intersection(value = <Set>),\n\
            difference(value = <Set>), values()."
           m))

(* An anonymous function given to a list function, a Test, a field or a parameter.
   It receives [inputs] in order. Gives it, what it returns, and whether it is async. *)
and callback ctx env (f : expr) (inputs : ty list) : Typed.expr * ty * bool =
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
            if Scope.has n env then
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
      let inner = { ctx with current = Some pseudo; ret_ty = ret; returned = []; async_ok = l.l_async; no_spawn = false } in
      let l_body = check_stmts inner (Scope.with_all (List.map (fun (n, _, t) -> (n, t)) params) env) l.l_body l.l_end in
      (* Inside an arm naming a type, the variable matched has the arm's type: it hides the
         union's, so only it is captured. *)
      let l_captures = Scope.among (names_in_stmts [] l.l_body) env in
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
        l_captures;
      let l_params = List.map (fun (n, _, t) -> (n, t)) params in
      let t = T_func (l.l_async, l_params, ret) in
      (typed f.pos t (Typed.Lambda { l_async = l.l_async; l_params; l_ret = ret; l_body; l_captures }), ret, l.l_async)
  | Var n when Scope.has n env ->
      fail f.pos (sprintf "\"%s\" is a variable, not a function." n)
  | _ ->
      fail f.pos "Expected a function without a name, like with = function (item: Type): Type { ... }"

(* default holds the values of the arguments that may be left out. *)
and check_args ?(give = check) ?(braces = false) ?(default = []) ctx env pos callee (params : (string * ty) list) (args : arg list) : Typed.arg list =
  let given = ref Name_set.empty and type_of = found_in params in
  let names () = String.concat ", " (List.map fst params) in
  let checked =
    List.map
      (fun (a : arg) : Typed.arg ->
        if Name_set.mem a.arg_name !given then
          fail a.arg_pos (sprintf "The %s \"%s\" is given twice." (if braces then "field" else "argument") a.arg_name);
        given := Name_set.add a.arg_name !given;
        match type_of a.arg_name with
        | None ->
            fail a.arg_pos
              (if params = [] then sprintf (if braces then "%s has no fields." else "\"%s\" takes no arguments.") callee
               else
                 did_you_mean a.arg_name (List.map fst params)
                   (if braces then sprintf "%s has no field \"%s\". Its fields are: %s." callee a.arg_name (names ())
                    else sprintf "\"%s\" has no argument named \"%s\". Its arguments are: %s." callee a.arg_name (names ())))
        | Some t -> { arg_name = a.arg_name; value = give ctx env a.value t })
      args
  in
  List.iter
    (fun (n, _) ->
      if not (Name_set.mem n !given || List.mem_assoc n default) then
        fail pos
          (if braces then sprintf "%s { ... } is missing the field \"%s\"." callee n
           else sprintf "The call to \"%s\" is missing the argument \"%s\"." callee n))
    params;
  checked @ List.filter_map (fun (n, value) -> if Name_set.mem n !given then None else Some ({ arg_name = n; value } : Typed.arg)) default

(* One statement that is not the last of its block, and the scope after it. *)
and check_stmt ctx env (st : stmt) : Typed.stmt * Scope.t =
  match st with
  | Variable (_, name, npos, te, e) ->
      check_lowercase npos "Variable" name;
      if Scope.has name env then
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
      (Typed.Variable (name, npos, check ctx env e t), Scope.add name t env)
  (* A match that stands alone: its arms do something, or Nothing, and give no value. *)
  | Expr_stmt ({ desc = Match _; _ } as e) -> (Typed.Expr_stmt (check ctx env e T_nothing), env)
  | Expr_stmt { desc = Nothing_value; pos; _ } -> fail pos "Nothing does nothing here. Remove it."
  | Expr_stmt e -> (
      let x = infer ctx env e in
      match x.ty with T_nothing -> (Typed.Expr_stmt x, env) | t -> never_used ctx e.pos t)
  | Return _ | Yield _ -> assert false

(* A function whose last step calls itself is a loop: it must say so with again, so every
   loop shows in the code. The last steps are the value returned, and the value of each
   arm of a match returned. *)
and no_hidden_loop ctx (e : Typed.expr) =
  match ctx.current with
  | None -> ()
  | Some f ->
      let again = if f.is_async then "return again await" else "return again" in
      let rec last_step where (e : Typed.expr) =
        match e.desc with
        | Typed.Match (_, arms) ->
            List.iter
              (fun (a : Typed.arm) ->
                match a.body with
                | Typed.Value b -> last_step `Arm b
                | Typed.Block ss -> (match List.rev ss with Typed.Yield y :: _ -> last_step `Yield y | _ -> ()))
              arms
        | _ ->
            if calls_itself f (match e.desc with Typed.Await (Async_call call) -> call | _ -> e) then
              let loop = sprintf "This last step calls %s again, so the function is a loop." (fn_label f) in
              fail e.pos
                (match where with
                 | `Return -> sprintf "%s Say so with again: %s ..." loop again
                 | `Yield -> sprintf "%s Say so: leave the function with %s ... instead of yield." loop again
                 | `Arm -> sprintf "%s Say so: make the arm a block that leaves with again, like:\n... -> { %s ... }" loop again)
      in
      last_step `Return e

(* The body of a function or of the program: it must end with return. *)
and check_stmts ctx env (stmts : stmt list) (end_pos : pos) : Typed.stmt list =
  let steps, env, end_ = steps_before ctx env stmts in
  steps
    (match end_ with
     | [ (Return _ as st) ] -> recover [] (fun () -> [ check_return ctx env st ])
     | (Return _ as st) :: (_ :: _ as dead) -> unreachable_after st dead
     | Yield (p, _) :: _ ->
         fail p
           "'yield' can only end a block arm, to give the arm its value. To leave the function, use return."
     | _ ->
         fail end_pos
           (match ctx.current with
            | Some f -> sprintf "%s must end with a return." (String.capitalize_ascii (fn_label f))
            | None ->
                "The console platform requires the program to end with: return <exit code from 0 to 255>."))

and check_return ctx env = function
  | Return (p, e) ->
      let x = check { ctx with returned = returned_matches e } env e ctx.ret_ty in
      no_hidden_loop ctx x;
      Typed.Return (p, x)
  | _ -> assert false

(* The statements of a block before its return or its yield, one after the other: a block may
   have any number of them. Gives the names after them, what is left from its return or its
   yield, and what to give that part to once it is checked too, to get the whole block.

   A variable that may hold an error, or no value, is read by a statement after it: stored and
   never read, a Result would hide its error. When its own statement has an error, that one
   comes first. When a statement after it reads a variable that does not exist, it may be this
   one, mistyped. So this waits for the whole block. *)
and steps_before ctx env stmts : (Typed.stmt list -> Typed.stmt list) * Scope.t * stmt list =
  let rec go env checked stored = function
    | ((Variable _ | Expr_stmt _) as st) :: rest ->
        let before = !errors in
        let step, env = checked_stmt ctx env st in
        let stored =
          match st with
          | Variable (_, name, npos, _, _) when !errors == before -> (
              match Scope.find name env with
              | Some t when to_handle t -> (name, npos, t, !unknown_names, rest) :: stored
              | _ -> stored)
          | _ -> stored
        in
        go env (List.rev_append step checked) stored rest
    | end_ -> (env, checked, stored, end_)
  in
  let env, checked, stored, end_ = go env [] [] stmts in
  let whole last =
    List.iter
      (fun (name, npos, t, unknown, rest) ->
        (* It is often read soon after, so the statements are looked at one by one. *)
        if !unknown_names == unknown && not (List.exists (fun st -> List.mem name (names_in_stmts [] [ st ])) rest) then
          let unread = (npos, never_read ctx name t) in
          if not (List.mem unread !unused_names) then unused_names := unread :: !unused_names)
      stored;
    List.rev_append checked last
  in
  (whole, env, end_)

(* A statement, then the names after it. When it has an error, the error is listed and the
   statements after it are still checked: a variable it declares keeps its declared type,
   or, when that type is wrong too, its uses are not reported again. *)
and checked_stmt ctx env (st : stmt) : Typed.stmt list * Scope.t =
  let after_failure () =
    match st with
    | Variable (_, name, _, te, _) when not (Scope.has name env) -> (
        match allowing_task (fun () -> allowing_channel (fun () -> resolve ctx.unions te)) with
        | t -> Scope.add name t env
        | exception (Compile_error _ | Already_reported) ->
            failed_names := name :: !failed_names;
            env)
    | _ -> env
  in
  match check_stmt ctx env st with
  | st, env -> ([ st ], env)
  | exception Compile_error (p, m) -> errors := (p, m) :: !errors; ([], after_failure ())
  | exception Compile_errors l -> errors := l @ !errors; ([], after_failure ())
  | exception Already_reported -> ([], after_failure ())

(* The block of an arm: it ends with yield, giving the arm its value, or with return,
   leaving the function (then it gives no value: None). Its names stay inside it. *)
and check_block ctx env ~unused (stmts : stmt list) (close : pos) (expected : ty option) : Typed.stmt list * ty option =
  let steps, env, end_ = steps_before ctx env stmts in
  match end_ with
  | [ Yield (_, e) ] ->
      let x = check_given ctx env ~unused e expected in
      (steps [ Typed.Yield x ], Some x.ty)
  | [ (Return _ as st) ] -> let last = check_return ctx env st in (steps [ last ], None)
  | ((Yield _ | Return _) as st) :: (_ :: _ as dead) -> unreachable_after st dead
  | _ ->
      fail close
        "This arm block must end with 'yield <value>' to give the arm its value, or with 'return' to leave the function."

(* Tasks: each task a function spawns is awaited there, once, on every path, and no try
   runs between its spawn and its await, since leaving early would lose its result. A
   spawn is the whole value of a variable, an item of a list that is, or what the function
   given to map returns, for a list of tasks; a task is used only by its await (see infer).
   The body is walked in the order it runs, with the tasks not awaited yet: those a list has
   started, while its next items are worked out, have no name yet, "". Anonymous functions
   are their own functions, walked apart. *)
let rec check_tasks (body : Typed.stmt list) =
  let task_ty (e : Typed.expr) = match e.ty with T_task _ | T_list (T_task _) -> true | _ -> false in
  let awaited = ref [] in
  let quoted names = String.concat ", " (List.map (fun (n, _) -> "\"" ^ n ^ "\"") names) in
  let plural l one many = if List.length l = 1 then one else many in
  let named = List.filter (fun (n, _) -> n <> "") in
  let started l =
    sprintf "once the %s, and %s would be lost"
      (plural l "task before it in this list has started" "tasks before it in this list have started")
      (plural l "its result" "their results")
  in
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
    | Typed.Variable (name, npos, e) ->
        let p = value pending e in
        Some (if task_ty e then p @ [ (name, npos) ] else p)
    | Typed.Expr_stmt e | Typed.Yield e -> Some (expr pending e)
    | Typed.Return (p, e) ->
        let all = expr pending e in
        let left = named all in
        if all <> [] && left = [] then fail p (sprintf "This return leaves %s.\nPut the match in a variable above the list." (started all));
        if left <> [] then
          fail p
            (sprintf "This return leaves before the %s %s %s awaited, and %s result would be lost. Await %s first."
               (plural left "task" "tasks") (quoted left) (plural left "is" "are") (plural left "its" "their")
               (plural left "it" "them"));
        None
  (* A variable's whole value, where a spawn can be. *)
  and value pending (e : Typed.expr) =
    match e.desc with
    | Typed.Spawn call -> expr pending call
    | Typed.List_lit items when task_ty e ->
        named (List.fold_left (fun p (i : Typed.expr) -> match i.desc with Typed.Spawn call -> ("", i.pos) :: expr p call | _ -> spawn_place i.pos) pending items)
    | Typed.Method (r, "map", [ { value = { desc = Typed.Lambda l; _ }; _ } ]) when task_ty e ->
        let p = expr pending r in
        spawning l.l_body;
        p
    | _ -> expr pending e
  and expr pending (e : Typed.expr) =
    match e.desc with
    | Typed.Spawn _ -> spawn_place e.pos
    | (Typed.List_lit _ | Typed.Method _) when task_ty e ->
        fail e.pos
          "A list of tasks is the whole value of a variable, written [spawn ..., spawn ...] or made by map, so it is awaited there:\n\
           variable pages: List<Task<...>> = [spawn ..., spawn ...], then await pages.all()."
    (* No function is given a task, nor can return one, so one giving T never gives a task. *)
    | Typed.Call c when List.exists (fun (_, t) -> has_task t) c.targs ->
        ignore (List.fold_left expr pending (Typed.parts e));
        let p, t = List.find (fun (_, t) -> has_task t) c.targs in
        fail e.pos (sprintf "%s stands for %s in this call, but no function gives a task.\n%s" p (show_ty t) task_refusal)
    | Typed.Await (Task { desc = Typed.Var x; _ } | All_tasks { desc = Typed.Var x; _ } | Task_within ({ desc = Typed.Var x; _ }, _) as awaited_tasks)
      when List.mem_assoc x pending || List.mem x !awaited ->
        (* The limit of await page(within = ...) is computed while the task still runs. *)
        let pending = match awaited_tasks with Task_within (_, limit) -> expr pending limit | _ -> pending in
        if not (List.mem_assoc x pending) then
          fail e.pos
            (sprintf "\"%s\" was already awaited: a task gives its result once. Keep the result in a variable to use it again." x);
        awaited := x :: !awaited;
        List.remove_assoc x pending
    | Typed.Try inner ->
        let all = expr pending inner in
        let p = named all in
        if all <> [] && p = [] then
          fail e.pos
            (sprintf "This try could leave the function %s.\n\
                      Put what it gives in a variable above the list, or match the error by hand here instead."
               (started all));
        if p <> [] then
          fail e.pos
            (sprintf "This try could leave the function before the %s %s %s awaited, and %s result would be lost.\n\
                      Match the error by hand here instead, or await %s before."
               (plural p "task" "tasks") (quoted p) (plural p "is" "are") (plural p "its" "their") (plural p "it" "them"));
        all
    | Typed.Match (s, arms) -> (
        let p = expr pending s in
        let outs =
          List.filter_map
            (fun (a : Typed.arm) -> match a.body with Typed.Value b -> Some (expr p b) | Typed.Block ss -> block p ss)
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
    | Typed.Lambda l ->
        check_tasks l.l_body;
        pending
    | _ -> List.fold_left expr pending (Typed.parts e)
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
    let rec given pending (e : Typed.expr) =
      match e.desc with
      | Typed.Spawn call -> expr pending call
      | Typed.Match (s, arms) ->
          let p = expr pending s in
          List.iter (fun (a : Typed.arm) -> match a.body with Typed.Value b -> ignore (given p b) | Typed.Block ss -> go p ss) arms;
          p
      | _ -> expr pending e
    and go pending = function
      | [] -> ()
      | Typed.Return (p, e) :: _ -> ignore (stmt (given pending e) (Typed.Return (p, { e with desc = Typed.Int 0L })))
      | Typed.Yield e :: _ -> ignore (given pending e)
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

(* A program without mistakes: its declarations, as the parser read them, and the rest as
   the checker made it. *)
type checked = {
  prog : program;
  u : unions;
  funcs : Typed.func list;  (* in the order they are declared *)
  main : Typed.stmt list;
  methods_tbl : (string * string, Typed.func) Hashtbl.t;  (* (type, name): functions of values *)
  pending : (pos * Typed.call) list;  (* the calls of a new that the compiler runs: see evaluate_constructors *)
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
  errors := [];
  failed_names := [];
  broken_functions := [];
  let unions = check_unions prog.unions prog.types prog.contracts in
  check_types unions prog.types prog.unions;
  check_contracts unions prog.contracts;
  let methods_tbl : (string * string, Typed.func) Hashtbl.t = Hashtbl.create 16
  and ctors : (string, Typed.func) Hashtbl.t = Hashtbl.create 8
  and statics : (string * string, Typed.func) Hashtbl.t = Hashtbl.create 8 in
  let only_declared n =
    sprintf "Functions can only be added to declared types, enumerables, %s, and %s is not one of them." (and_list extensible_names) n
  in
  let declared_type pos (te : type_expr) =
    match declared unions (resolve unions te) with
    (* Declared by vexc, for every program: they take no functions, like Duration. *)
    | Some n when pos <> no_pos && is_date_type n -> fail pos (only_declared n)
    | Some n -> n
    | None when te.targs = [] && List.mem_assoc te.tname extensible -> te.tname
    | None ->
        fail pos
          (match resolve unions te with
           | T_contract c ->
               sprintf "%s is a contract, so its functions are written by each type that implements it:\nfunction (value: SomeType) name(...): Type { ... }" c
           | T_oneof (n, []) when (Hashtbl.find unions.decls n).upos != no_pos ->
               sprintf "%s is a union, so it has no functions of its own. Functions can be added to declared types and enumerables.\n\
                        To call the same function on each of its types, make them implement a contract, then: union %s implements Contract { ... }" te.tname te.tname
           | T_union _ | T_oneof _ ->
               sprintf "%s is a union, so it has no functions of its own. Functions can be added to declared types and enumerables." te.tname
           | _ ->
               only_declared te.tname)
  in
  let signature f : Typed.func =
    check_lowercase f.fpos "Function" f.fname;
    let seen = ref (match f.owner with Receiver (r, _, _) -> Name_set.singleton r | _ -> Name_set.empty) in
    let params =
      List.map
        (fun (n, ppos, te) ->
          check_lowercase ppos "Parameter" n;
          if Name_set.mem n !seen then fail ppos (sprintf "The parameter \"%s\" is declared twice." n);
          seen := Name_set.add n !seen;
          (* A parameter can be a channel's receiving end, like a variable. *)
          (n, if te.tfunc = None then allowing_channel (fun () -> field_type_of unions te) else field_type_of unions te))
        f.params
    in
    let ret = resolve unions f.ret in
    if ret = T_nothing then
      fail f.ret.tpos
        "A function returning Nothing could do nothing useful, because every effect can fail.\n\
         Return Result<Nothing, ...> instead.";
    { decl = f; of_type = ""; type_params = func_type_params unions f; on = None; params; ret; steps = [] }
  in
  (* The type parameters a function names: those of its type, written again, then its own. *)
  let fresh_param (p, ppos) =
    if List.mem p builtin_types || List.mem p importable || Hashtbl.mem unions.types p || Hashtbl.mem unions.decls p
       || Hashtbl.mem unions.enums p || Hashtbl.mem unions.contracts p
    then fail ppos (sprintf "%s is already a type, so it cannot name a type parameter. Choose another name, like T or Item." p)
  in
  let check_type_params f =
    let tps n = params_of unions n in
    let shape = with_params unions in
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
     | (Receiver (_, _, { tname = n; targs = []; tpos; _ }) | Constructor (n, tpos))
       when List.mem n [ "List"; "Map"; "Entry"; "Set"; "Maybe"; "Result"; "Task"; "Channel"; "Sender"; "Secret" ] ->
         fail tpos (only_declared n)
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
  (* How the type n writes a function of its values, like the ones a contract promises. *)
  let written n m (is_async, params, ret) =
    sprintf "%sfunction (%s) %s" (if is_async then "async " else "") (receiver_of unions n) (show_sig m (false, params, ret))
  and error_message n = sprintf "function (error: %s) message(): String" n in
  (* Each call finds what a function's own type parameters stand for, from its arguments or
     from where its result goes: one that is in neither can never be found. *)
  let check_own_params (f : Typed.func) =
    let own = f.decl.tparams and n = f.of_type and m = f.decl.fname and is_async = f.decl.is_async in
    match List.filter (fun (p, _) -> not (List.exists (mentions p) (f.ret :: List.map snd f.params))) own with
    | [] -> ()
    | (_, ppos) :: _ as lost -> (
        let names ps = and_list (List.map fst ps) and one_or ps one several = if List.length ps = 1 then one else several in
        (* A contract's function, an error's message and the to_string of a text are called
           where nothing names them: they have one form, without type parameters. *)
        let one_form why caller write =
          fail (snd (List.hd own))
            (sprintf "%s, so %s cannot have type parameters of its own: %s does not say what %s %s. Write:\n%s { ... }" why m caller (names own)
               (one_or own "is" "are") write)
        in
        let implemented =
          match (Hashtbl.find_opt unions.types n, Hashtbl.find_opt unions.enums n) with
          | _ when f.on = None -> []
          | Some d, _ -> d.implements
          | None, Some d -> d.uimplements
          | None, None -> []
        in
        let promised (c, _) =
          let through what write = Some (sprintf "%s implements %s" n c, "a call through " ^ what, write) in
          if c = "Error" then if m = "message" then through "a union of errors" (error_message n) else None
          else Option.bind (List.assoc_opt m (Hashtbl.find unions.sigs_of c)) (fun s -> through c (written n m s))
        in
        match List.find_map promised implemented with
        | Some (why, caller, write) -> one_form why caller write
        | None when f.on <> None && m = "to_string" && (is_async, f.params, f.ret) = (false, [], T_string) ->
            one_form (sprintf "A text calls to_string for \"${%s}\"" (snake_of n)) "a text" (written n m (false, [], T_string))
        | None ->
            let it = one_or lost "it" "them" in
            let nowhere, where =
              if m = "new" then (sprintf "in no parameter of %s.new()" n, "in a parameter")
              else (sprintf "in no parameter of %s(), nor in its result" (if f.on = None then n ^ "." ^ m else m), "in a parameter or in the result")
            in
            fail ppos
              (sprintf "%s %s, so no call can tell what %s for.\nUse %s %s, or remove %s." (names lost)
                 (one_or lost "appears " "appear " ^ nowhere) (one_or lost "it stands" "they stand") it where it))
  in
  (* A function whose signature is wrong is listed once: its body is not checked, and
     calling it is not reported again. *)
  let funcs = ref [] in
  let declare tbl key (f : Typed.func) =
    check_own_params f;
    Hashtbl.add tbl key f;
    funcs := f :: !funcs
  in
  List.iter
    (fun f ->
      let before = List.length !errors in
      recover () (fun () ->
      check_type_params f;
      with_type_params (func_type_params unions f) @@ fun () ->
      let sig_ = signature f in
      match f.owner with
      (* The parser refuses a function without a receiver. *)
      | Free -> assert false
      | Receiver (_, _, rty) when f.fname = "new" ->
          let n = declared_type rty.tpos rty in
          fail f.fpos
            (match no_own_new unions n f with
             | Some why -> why
             | None -> sprintf "new builds %s from nothing, so it has no receiver. Write: function %s.new(...): ..." (with_article n) (with_params unions n))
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
          (* Declared again, one of the two would never be called, and nothing would say so. *)
          let value = resolve unions rty in
          if List.exists (fun (t, name, _, _) -> t = value && name = f.fname) methods || (value = websocket_request && f.fname = "open") then
            fail f.fpos
              (sprintf "%s already has a built-in function named \"%s\", so it cannot be declared again. Choose another name." n f.fname);
          (* A project declares each function once, whichever file adds it. *)
          (match Hashtbl.find_opt methods_tbl (n, f.fname) with
           | Some other when List.mem_assoc n extensible && other.decl.fpos.file <> f.fpos.file ->
               fail f.fpos
                 (sprintf "%s already has a function named \"%s\", declared in %s. A function is declared once in a project."
                    n f.fname other.decl.fpos.file)
           | _ -> ());
          if Hashtbl.mem methods_tbl (n, f.fname) then
            fail f.fpos (sprintf "%s already has a function named \"%s\"." n f.fname);
          (match List.assoc_opt f.fname (Option.value ~default:[] (Hashtbl.find_opt unions.fields_of n)) with
           | Some (T_func _) ->
               fail f.fpos
                 (sprintf "%s already has a field \"%s\" holding a function, called like this one would be. Choose another name."
                    n f.fname)
           | _ -> ());
          declare methods_tbl (n, f.fname) { sig_ with of_type = n; on = Some (rname, value) }
      (* A function of the type itself: function Receipt.from_text(text: String): ... *)
      | Constructor (tname, tpos) when f.fname <> "new" ->
          let n = declared_type tpos { tname; targs = List.map (fun (p, ppos) -> { tname = p; targs = []; tpos = ppos; tfunc = None }) f.owner_params; tpos; tfunc = None } in
          (match Hashtbl.find_opt statics (n, f.fname) with
           | Some other when other.decl.fpos.file <> f.fpos.file ->
               fail f.fpos
                 (sprintf "%s.%s is already declared in %s. A function is declared once in a project." n f.fname other.decl.fpos.file)
           | _ -> ());
          if Hashtbl.mem statics (n, f.fname) then fail f.fpos (sprintf "%s.%s is declared twice." n f.fname);
          if n = "Symbol" && f.fname = "from_codes" then
            fail f.fpos "Symbol already has a built-in function named \"from_codes\", so it cannot be declared again. Choose another name.";
          declare statics (n, f.fname) { sig_ with of_type = n }
      | Constructor (n, tpos) ->
          let owner_targs = List.map (fun (p, ppos) -> { tname = p; targs = []; tpos = ppos; tfunc = None }) f.owner_params in
          ignore (declared_type tpos { tname = n; targs = owner_targs; tpos; tfunc = None });
          Option.iter (fail tpos) (no_own_new unions n f);
          if Hashtbl.mem ctors n then fail f.fpos (sprintf "%s.new is declared twice." n);
          if f.is_async then
            fail f.fpos
              (sprintf "%s.new cannot be async: a constructor must be able to run at compile time." n);
          let self = resolve unions { tname = n; targs = owner_targs; tpos; tfunc = None } in
          (match sig_.ret with
           | t when t = self -> ()
           | T_result (t, _) when t = self -> ()
           | _ ->
               fail f.ret.tpos
                 (sprintf "%s.new must return %s, or Result<%s, SomeError> when it can reject a value." n n n));
          declare ctors n { sig_ with of_type = n });
      if List.length !errors > before then begin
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
        | Some { decl; params = []; ret = T_string; _ } when not decl.is_async -> ()
        | _ ->
            fail d.tdpos
              (sprintf "%s implements Error, so it needs a function that describes it:\n%s { ... }" d.tdname (error_message d.tdname)))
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
                match Hashtbl.find_opt methods_tbl (name, m) with
                | None ->
                    fail ipos
                      (sprintf "%s implements %s, so it needs the function \"%s\":\n%s { ... }" name c m (written name m promised))
                | Some { decl = f; params = given; ret = fret; _ } ->
                    (* subtype only widens errors, which all share one representation. *)
                    let fits = subtype unions fret ret in
                    if f.is_async <> is_async || given <> params || not fits then
                      fail f.fpos
                        (sprintf "%s implements %s, which promises:\n%s\nbut this function is:\n%s"
                           name c (show_sig m promised) (written name m (f.is_async, given, fret))
                         |> fun msg -> if f.is_async <> is_async then
                             msg ^ (if is_async then "\nThe contract's function is async, so this one must be too." else "\nThe contract's function is not async, so this one cannot be.")
                           else msg))
              (Hashtbl.find unions.sigs_of c))
        implements)
    keepers;
  let pending = ref [] and generic_uses = ref [] in
  (* The steps of a function, or of the program when it is None. *)
  let checked_steps f ret owner env steps close =
    let ctx =
      { unions; methods_tbl; ctors; statics; self_type = owner; pending; current = f; within = f; generic_uses;
        asked = Exprs.create 8; ret_ty = ret; returned = [];
        async_ok = (match f with Some f -> f.is_async | None -> true); no_spawn = false; has_output }
    in
    failed_names := [];
    recover [] @@ fun () ->
    let before = List.length !errors in
    let steps = check_stmts ctx env steps close in
    if List.length !errors = before then check_tasks steps;
    steps
  in
  let funcs = List.rev !funcs in
  List.iter
    (fun (f : Typed.func) ->
      f.steps <-
        (with_type_params f.type_params @@ fun () ->
         checked_steps (Some f.decl) f.ret (Some f.of_type) (Scope.with_all (Option.to_list f.on @ f.params) Scope.empty) f.decl.body f.decl.fend))
    funcs;
  let main = checked_steps None T_exit_code None Scope.empty prog.main prog.main_end in
  check_growth !generic_uses
    (sprintf "The function \"%s\" calls itself with a larger type each time (%s), so there would be no end of functions to compile.")
    (sprintf "Keep the same type each time: call %s here, not %s.");
  stop_on_errors ();
  { prog; u = unions; funcs; main; methods_tbl; pending = List.rev !pending }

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
    | Int _ | Float _ | Text _ | Var _ -> ()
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
    | Field (i, _) | Await i | Spawn i | Again i | Try i -> expr i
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
    | Map_lit entries -> List.iter (fun (_, key, value) -> expr key; expr value) entries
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
  (* Output, Input, Random and Clock are no types, so a project may declare a type with such a
     name: it is then the only thing of that name. *)
  let ours n = Hashtbl.mem owner n && not (List.mem n builtin_types) in
  (* The names imported, each with the modules it comes from. *)
  let seen = Hashtbl.create 16 in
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
      (match if m = "vex" && ours name then Hashtbl.find_opt owner name else None with
       | Some (q : program) ->
           fail ipos
             (sprintf "%s is declared in %s, and a name stands for one thing in a project, so the built-in %s cannot be imported too.\n\
                       Remove this import, or give yours another name." name
                (if q.file = p.file then "this file" else Filename.basename q.file) name)
       | None -> ());
      let extension = List.mem_assoc name extensible in
      (* Integer from app is the built-in Integer with the project's functions. *)
      if extension && m = "vex" && List.exists (fun (m', n', _) -> n' = name && m' <> "vex") p.imports then
        fail ipos
          (sprintf "from app import %s gives the built-in %s with the functions of %s.vex, so it replaces from vex import %s.\n\
                    Keep only: from app import %s" name name name name name);
      let already = Hashtbl.find_all seen name in
      if List.mem m already || ((not extension) && already <> []) then
        fail ipos (sprintf "'%s' is imported twice." name);
      Hashtbl.add seen name m);
      if List.length !errors > before then wrong := ipos :: !wrong)
    p.imports;
  let mine =
    declared_names p
    @ List.filter (fun n -> Filename.basename p.file = n ^ ".vex" && p.platform = "") (List.map fst extensible)
  in
  let used = names_used p in
  (* The names the file may use, then those it lacks: a name that is not imported is reported
     once, where the file first uses it. *)
  let known = Hashtbl.create 64 in
  List.iter (fun (_, n, _) -> Hashtbl.replace known n ()) p.imports;
  List.iter (fun n -> Hashtbl.replace known n ()) mine;
  List.iter
    (fun (n, pos) ->
      recover () @@ fun () ->
      if Hashtbl.mem known n then ()
      else begin
      Hashtbl.replace known n ();
      if n = "Output" && not (ours n) then fail pos "'Output' is not imported. Add: from vex import Output"
      else if List.mem n importable && not (ours n) then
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
  let named = Hashtbl.create 64 in
  List.iter (fun (n, _) -> Hashtbl.replace named n ()) used;
  List.iter
    (fun (m, n, ipos) ->
      (* Functions added to a built-in are called on values, which may never name the type. *)
      let extension = m <> "vex" && List.mem_assoc n extensible in
      if (not extension) && (not (List.memq ipos !wrong)) && not (Hashtbl.mem named n) then
        unused_names := (ipos, sprintf "%s is imported but never used. Remove this import." n) :: !unused_names)
    p.imports

(* The files the last load read, the program first. *)
let loaded_files : string list ref = ref []

(* Reads the program and every file it imports, directly or not, and gives them as one
   program to check. *)
let load (main_path : string) : program =
  loaded_files := [];
  (* The editor server loads programs again and again: nothing is left of the last one. *)
  Hashtbl.reset extension_imports;
  Hashtbl.reset extension_module;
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
  (* What each folder holds, read once however many files come from it. *)
  let folders = Hashtbl.create 8 in
  let files_in folder =
    match Hashtbl.find_opt folders folder with
    | Some held -> held
    | None ->
        let held = if Sys.file_exists folder then Name_set.of_list (Array.to_list (Sys.readdir folder)) else Name_set.empty in
        Hashtbl.add folders folder held;
        held
  in
  let rec visit (p : program) =
    let declared = Name_set.of_list (declared_names p) in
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
          if Name_set.mem name declared then
            fail ipos (sprintf "%s is declared in this file, so it needs no import." name);
          if not (Hashtbl.mem files (m, name)) then begin
            (* Exactly this name: a file system that ignores case must not find longitude.vex. *)
            let held = files_in (folder_of m) in
            if not (Name_set.mem (name ^ ".vex") held) then
              fail ipos
                (did_you_mean name
                   (List.filter_map
                      (fun f -> if Filename.check_suffix f ".vex" && is_upper f.[0] then Some (Filename.chop_suffix f ".vex") else None)
                      (Name_set.elements held))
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
  with_built_in_types
  {
    main with
    imports = List.concat_map (fun (p : program) -> List.filter (fun (m, _, _) -> m = "vex") p.imports) all;
    unions = List.concat_map (fun (p : program) -> p.unions) all;
    types = List.concat_map (fun (p : program) -> p.types) all;
    contracts = List.concat_map (fun (p : program) -> p.contracts) all;
    funcs = List.concat_map (fun (p : program) -> p.funcs) all;
  }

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
   - < and >, which only ever hold types, keep them on one line: Map<String, Integer>.
     Only a comment between two types puts them one per line, like the items of ( and [.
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
  let closer_of = function "(" -> ")" | "[" -> "]" | "{" -> "}" | "<" -> ">" | _ -> "" in
  let closers = [ ")"; "]"; "}"; ">" ] in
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
    (* Statement after statement, without using the stack: a file may have any number. *)
    let[@tail_mod_cons] rec walk = function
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
        let broken =
          (opener <> "<" && match level with first :: _ -> (at first).nl > 0 | [] -> false)
          || List.exists (fun k -> comment (at k)) level
        in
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
          | first :: _, top :: _ when first.fkind = F_sym && List.mem first.ftext closers -> top
          | _, top :: _ -> top + indent_size
          | _, [] -> 0
        in
        (* A chain of calls, one per line, goes one level further. *)
        let indent = match line with first :: _ when first.fkind = F_sym && first.ftext = "." -> indent + indent_size | _ -> indent in
        List.iter
          (fun t ->
            if t.fkind = F_sym then
              if closer_of t.ftext <> "" then stack := indent :: !stack
              else if List.mem t.ftext closers then (match !stack with _ :: r -> stack := r | [] -> ()))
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
  let[@tail_mod_cons] rec drop = function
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

(* The same for a file nothing parsed yet, like one being typed: it must read as Vex
   first, since a bracket too many, or missing, would put the lines after it anywhere. *)
let parsed_and_formatted (file : string) (src : string) : string =
  let saved = !todos in
  Fun.protect ~finally:(fun () -> todos := saved) (fun () -> ignore (parse (lex file src)));
  formatted file src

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

(* From here on, the program is read through what the checker made of it. *)
open Typed

(* ---------- Values of running code ----------

   What the interpreter works on (see Running Vex code). *)

(* The certificates that TLS trusts, and a safe connection: blocks of src/tls.c. *)
type tls_trust
type tls_link

type input_node = { mutable state : input_state }

and input_state =
  | Unread
  | Read of string * input_node  (* the line's text, and the node of the line after it *)
  | Ended
  | Failed of string  (* the error's name *)

(* Tasks by a number that only grows, like when each started waiting: adding one, taking the
   first one or any other out costs little, however many there are. A float counts to 2^53,
   also in the browser, where an int has 32 bits. *)
module By_order = Map.Make (Float)

(* A spawned task: what it gave, once it ended, what cancels it, and what it calls as it
   ends, for the task awaiting it to go on. *)
type task_cell = { mutable task_result : value option; mutable task_cancel : unit -> unit; task_ended : (unit -> unit) ref }

(* A channel, in vexc --run and the playground: the values sent and not received yet, and
   the tasks waiting on it, to receive or to send while it is full, each parked with what
   resumes it. OCaml frees it once no task holds it. See Tasks below. *)
and chan = {
  items : value Queue.t;
  capacity : int64;
  mutable receivers : parked By_order.t;
  mutable senders : parked By_order.t;
}

(* A task waiting on a channel, to receive or to send, until a time on steady_time. *)
and parked = {
  on : chan;
  receiving : bool;
  handed : bool;  (* what comes, a value or room, goes to the next one waiting when this one is cancelled before it takes it: not on a WebSocket, which gives turns itself *)
  until : float;
  gone : unit -> bool;  (* its task was cancelled *)
  mutable go_on : unit -> unit;  (* what it waits for came: it leaves the channel, and is ready *)
  mutable timed_out : bool;  (* its limit was over first *)
}

(* HTTP, in vexc --run: a request (the method as its variant's name; one built to send has a
   URL, the certificates it trusts, or None for those of the computer, and how many redirects
   it follows), a response, and a Stop, which servers look at while they wait. *)
and http_request = {
  r_method : string;
  r_url : string option;
  r_path : string;
  r_query : (string * string) list;
  r_headers : (string * string) list;
  r_body : string;
  r_tls : tls_trust option;
  r_redirects : int64;
}
and http_response = { s_status : string; s_broken : bool; s_headers : (string * string) list; s_body : string; s_open : ws_open option }

(* A response taking the connection over for a WebSocket: its settings, and what runs its handler. *)
and ws_open = { o_origins : string list; o_max : int64; o_ping : int64; o_handler : web_socket -> int * string }

(* A WebSocket: see WebSockets below, and the C runtime's vex_WsCell. *)
and web_socket = {
  mutable w_fd : Unix.file_descr option;
  mutable w_link : tls_link option;  (* TLS on it, for a client of wss:// *)
  mutable w_reads_out : bool;  (* TLS has something to send before it reads, or the other way round *)
  mutable w_writes_in : bool;
  mutable w_tied : int;  (* how many bytes TLS was given and did not send: it wants the same ones again *)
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
  mutable w_rest : string;  (* what came and was not looked at yet, from w_rest_at *)
  mutable w_rest_at : int;
  mutable w_ready : value option;
  w_frames : ws_out Queue.t;  (* the frames that wait to be written, after those of w_first *)
  mutable w_first : ws_out list;  (* a ping and a pong, after the frame being written when there is one *)
  mutable w_at : int;  (* how much of the first one is written *)
  mutable w_sends : int;  (* how many messages of sends were ever put there, and written *)
  mutable w_sent : int;
  mutable w_pinged : float option;  (* when a ping was sent, with nothing heard since *)
  mutable w_heard : float;
  mutable w_close_sent : bool;
  mutable w_close_got : bool;
  mutable w_failing : bool;
  mutable w_broken : bool;
  mutable w_close_by : float;
  mutable w_why : (string * string) option;
  mutable w_behind : room_behind list;  (* the rooms whose texts wait in w_frames *)
  mutable w_told : int;  (* the last broadcast that reached it, or left it out *)
}

(* A TcpConnection: see tcp.c in the C runtime. *)
and tcp_connection = {
  t_host : string;  (* whom it was opened to, for the certificate *)
  mutable t_open : (Unix.file_descr * tls_link option) option;  (* None once TLS took it over, or closed it *)
  mutable t_in : Bytes.t;  (* what came and was not given yet: t_length bytes from t_first *)
  mutable t_first : int;
  mutable t_length : int;
  mutable t_receiving : bool;
  mutable t_sending : bool;  (* a task sends, or was given its turn to *)
  mutable t_ended : bool;  (* the other side said that nothing more comes *)
  mutable t_over : bool;  (* nothing more is read *)
  mutable t_why : string option;  (* why it was lost: nothing more is sent *)
  mutable t_turn : parked option;  (* the task given its turn to send, until it goes on *)
  t_gate : chan;  (* the tasks waiting to send *)
  mutable t_users : int;  (* the calls that use it now *)
}

(* A frame to write: its head, ending with the mask of a client's, and its payload as it is,
   the same text for each socket of a room. *)
and ws_out = { f_head : string; f_data : string; f_kind : ws_kind }
and ws_kind = Plain | Own  (* the message of a send *) | Said of room_said

(* A WebSocketRoom: the socket of each join, in the order they came; the texts that wait for a
   socket at least, held of them, the oldest first; and the sockets they wait for. *)
and room = {
  room_capacity : int;
  mutable members : web_socket By_order.t;
  mutable held : int;
  mutable texts : room_said By_order.t;
  mutable behind : web_socket By_order.t;
}

(* A text that waits, and how many frames hold it, with the broadcast sending it. *)
and room_said = { s_room : room; s_place : float; mutable s_users : int }

(* A socket that texts of a room wait for: how many, and its place in behind. *)
and room_behind = { b_room : room; b_place : float; mutable b_texts : int }

(* servers: what wakes each server serving until it, when it is full. *)
and stop = { mutable fired : bool; on_signal : bool; mutable servers : (unit -> unit) ref list }

(* Bytes: the first h_length of a block. append adds the new ones after them, where nothing is
   written yet, and in a longer block otherwise, so adding many small parts copies each byte a
   few times at most. The bytes of a value never change, although several share the block. *)
and held = { h_block : block; h_length : int }
and block = { b_data : Bytes.t; mutable b_used : int }

and value =
  | V_int of int64
  | V_float of float
  | V_decimal of int64 * int  (* digits and scale: 2.50 is (250, 2) *)
  | V_symbol of string  (* its UTF-8 text *)
  | V_bytes of held
  | V_path of string
  | V_file of string  (* its path *)
  | V_directory of string  (* its path *)
  | V_quantity of string * int64 * string  (* a Duration or a FileSize: its type, its number and its unit *)
  | V_instant of int64  (* its microseconds since 1970 *)
  | V_stopwatch of int64  (* when it started: see steady_now *)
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
  | V_list of value array * int  (* its items, and how many: see Lists, maps and sets of running code *)
  | V_lambda of lambda * (string * value) list  (* with the values it was created among *)
  | V_some of value
  | V_none
  | V_secret of value
  | V_enum of string * string  (* an enumerable, and its variant *)
  (* In the order the keys came: each key then its value, or each value of a set; how many
     were placed, those gone since included; and where each key is. *)
  | V_map of { entries : value array; placed : int; mutable index : index }
  | V_set of { values : value array; placed : int; mutable index : index }
  | V_group of value array  (* 32 items of a longer list, or 32 groups of them *)
  | V_unused  (* no item: a place not used yet, or one whose key is gone *)
  | V_test of string * value  (* a test's name and function *)
  | V_message_error of string * string  (* an AssertionError or a JSON error: its kind, and its message *)
  | V_task of task_cell  (* a spawned task: what it gave, once it ended *)
  | V_channel of chan  (* a channel's receiving end *)
  | V_sender of chan
  | V_http_server of int64 * int64 * int64 * int64 * int64  (* port, most connections, largest body, header and stop limits in microseconds *)
  | V_http_request of http_request
  | V_http_response of http_response
  | V_stop of stop
  | V_web_socket of web_socket
  | V_web_socket_room of room
  | V_tls of tls_trust option  (* the certificates trusted, or None for those of the computer *)
  | V_tcp_connection of tcp_connection
  | V_socket of Unix.file_descr  (* a server already listening, spawned: see Spawn *)

(* Where the keys of a map or a set are: none while there are few, or before the first
   search. gone counts the keys placed then taken out. *)
and index = No_index | Index of { gone : int; slots : slots }

(* A slot is 32 bits: 0, or 1 more than the place of a key, in the first slot that was free
   from the one its hash gives. filled: how many keys were placed there. *)
and slots = { places : Bytes.t; mutable filled : int }

(* Duration(value =, unit =) or FileSize(value =, unit =), from its arguments' values: the
   value itself when it was checked while compiling, and a Result otherwise. *)
let make_quantity name args ~checked =
  let unit = match List.assoc "unit" args with V_enum (_, u) -> u | _ -> failwith name in
  let value = match List.assoc "value" args with V_int n -> n | _ -> failwith name in
  if checked then V_quantity (name, value, unit)
  else
    match quantity_error name value unit with
    | None -> V_ok (V_quantity (name, value, unit))
    | Some error -> V_error (V_builtin_error error)

(* The microseconds of a Duration, or the bytes of a FileSize. *)
let total_of = function V_quantity (n, value, unit) -> quantity_total n value unit | _ -> failwith "a quantity"

(* Dates and times as values, and what they hold. *)
let number_field fields f = match List.assoc f fields with V_int n -> Int64.to_int n | _ -> failwith f
let rec place_of v = function [] -> failwith v | w :: rest -> if v = w then 0 else 1 + place_of v rest
let v_number n = V_int (Int64.of_int n)
let v_month month = V_enum ("Month", List.nth months (month - 1))
let v_date (year, month, day) = V_record ("Date", [ ("year", v_number year); ("month", v_month month); ("day", v_number day) ])

let v_time (hour, minute, second, microsecond) =
  V_record ("Time", [ ("hour", v_number hour); ("minute", v_number minute); ("second", v_number second); ("microsecond", v_number microsecond) ])

let v_date_time (date, time) = V_record ("DateTime", [ ("date", v_date date); ("time", v_time time) ])

let date_of = function
  | V_record ("Date", fs) ->
      let month = match List.assoc "month" fs with V_enum (_, m) -> 1 + place_of m months | _ -> failwith "month" in
      (number_field fs "year", month, number_field fs "day")
  | _ -> failwith "a Date"

let time_of = function
  | V_record ("Time", fs) -> (number_field fs "hour", number_field fs "minute", number_field fs "second", number_field fs "microsecond")
  | _ -> failwith "a Time"

let date_time_of = function V_record ("DateTime", fs) -> (date_of (List.assoc "date" fs), time_of (List.assoc "time" fs)) | _ -> failwith "a DateTime"

(* The text of a date, a time, both or an instant, or None for any other value. *)
let iso_text = function
  | V_record ("Date", _) as v -> Some (date_text (date_of v))
  | V_record ("Time", _) as v -> Some (time_text (time_of v))
  | V_record ("DateTime", _) as v -> Some (date_time_text (date_time_of v))
  | V_instant n -> Some (instant_text n)
  | _ -> None

(* The value of one of these types that a text is, if it is one. *)
let read_iso name text =
  match name with
  | "Date" -> Option.map v_date (read_date text)
  | "Time" -> Option.map v_time (read_time text)
  | "DateTime" -> Option.map v_date_time (read_date_time text)
  | _ -> Option.map (fun n -> V_instant n) (read_instant text)

(* Date(...), Time(...) or Period(...) with numbers known only while running. *)
let make_checked name fields =
  let within f least most = match List.assoc f fields with V_int n -> n >= Int64.of_int least && n <= Int64.of_int most | _ -> failwith f in
  let valid, error =
    match name with
    | "Date" ->
        ( within "year" 1 9999 && within "day" 1 31
          && (let year, month, day = date_of (V_record ("Date", fields)) in day <= days_in_month year month),
          "InvalidDateError" )
    | "Time" -> (within "hour" 0 23 && within "minute" 0 59 && within "second" 0 59 && within "microsecond" 0 999_999, "InvalidTimeError")
    | _ -> ((match List.assoc "value" fields with V_int n -> n >= 0L | _ -> failwith "value"), "NegativePeriodError")
  in
  if valid then V_ok (V_record (name, fields)) else V_error (V_builtin_error error)

(* ---------- Lists, maps and sets of running code ----------

   Values never change in Vex, so a list with one more item is another list. Copying the
   first one each time would make building a list slower and slower: both share its items.

   A list is an array with room for more items than it has, and how many it has. The item
   after its last one goes in the next place when nothing is there yet: the first list does
   not look that far, so it stays the same. When something is there, another list was made
   from the same one before, and the items are copied.

   An array holds 32 items at most. A longer list is an array of groups, each an array of 32
   items, then of groups of groups: five bits of an item's place say where it is at each
   level. So an item is found in 7 steps at most, and what is copied stays small. Only the
   first array may have less than 32 places. *)

module Items = struct
  let group = function V_group a -> a | _ -> failwith "a group of items"

  (* How many bits of a place are for the groups under the first array, for n items. *)
  let bits_under n =
    let rec go bits = if (n - 1) lsr (bits + 5) = 0 then bits else go (bits + 5) in
    if n <= 32 then 0 else go 5

  let rec under a bits i = if bits = 0 then a.(i land 31) else under (group a.((i lsr bits) land 31)) (bits - 5) i

  (* The item at i, of the n items of a. *)
  let get a n i = if n <= 32 then a.(i) else under a (bits_under n) i

  let rec append_under a bits i x =
    let k = (i lsr bits) land 31 in
    let was = if k < Array.length a then a.(k) else V_unused in
    let now =
      if bits = 0 then x
      else
        match was with
        | V_group inner ->
            let longer = append_under inner (bits - 5) i x in
            if longer == inner then was else V_group longer
        | _ -> V_group (append_under (Array.make 32 V_unused) (bits - 5) i x)
    in
    if now == was then a
    else if was == V_unused && k < Array.length a then begin
      a.(k) <- now;
      a
    end
    else begin
      (* About three times the places, so items added one by one are copied a few times at
         most, and an even number of them, for the keys and values of a map. What another
         list placed from k on is left out. *)
      let places = if k = 0 then 1 else min 32 (((3 * k) + 1) land lnot 1) in
      let copy = Array.make (max places (Array.length a)) V_unused in
      Array.blit a 0 copy 0 k;
      copy.(k) <- now;
      copy
    end

  (* Few items, then those of more, in one array: faster than filling it item by item. *)
  let joined a n more = Array.append (if n = Array.length a then a else Array.sub a 0 n) more

  (* The n items of a, then x. The shortest lists, by far the most common, come first. *)
  let append a n x =
    if n < Array.length a && a.(n) == V_unused then begin
      a.(n) <- x;
      a
    end
    else
      match n with
      | 0 -> [| x |]
      | 1 -> [| a.(0); x; V_unused; V_unused |]
      | 2 -> [| a.(0); a.(1); x; V_unused; V_unused; V_unused |]
      | _ when n <= 24 -> joined a n [| x; V_unused; V_unused; V_unused; V_unused; V_unused; V_unused; V_unused |]
      | _ ->
          let bits = bits_under (n + 1) in
          append_under (if bits > bits_under n then [| V_group a |] else a) bits n x

  (* The same with two, for a key and its value. *)
  let append_two a n x y =
    if n + 1 < Array.length a && a.(n) == V_unused then begin
      a.(n) <- x;
      a.(n + 1) <- y;
      a
    end
    else
      match n with
      | 0 -> [| x; y |]
      | 2 -> [| a.(0); a.(1); x; y; V_unused; V_unused |]
      | _ when n <= 24 -> joined a n [| x; y; V_unused; V_unused; V_unused; V_unused; V_unused; V_unused |]
      | _ -> append (append a n x) (n + 1) y

  (* The n items that f gives, called in order. *)
  let rec make n f =
    if n <= 32 then begin
      let a = Array.make n V_unused in
      for i = 0 to n - 1 do a.(i) <- f i done;
      a
    end
    else
      make ((n + 31) / 32) (fun g ->
          let a = Array.make 32 V_unused in
          for k = 0 to min 31 (n - 1 - (32 * g)) do a.(k) <- f ((32 * g) + k) done;
          V_group a)

  let rec iter_under f a bits n =
    if bits = 0 then for k = 0 to n - 1 do f a.(k) done
    else
      for k = 0 to (n - 1) lsr bits do
        iter_under f (group a.(k)) (bits - 5) (min (1 lsl bits) (n - (k lsl bits)))
      done

  let iter f a n = iter_under f a (bits_under n) n

  (* Whether f says yes for each of the places before n, asked in order until it says no. *)
  let rec all_from i n f = i = n || (f i && all_from (i + 1) n f)

  let rec change_under a bits i change =
    let copy = Array.copy a and k = (i lsr bits) land 31 in
    if bits = 0 then change copy k else copy.(k) <- V_group (change_under (group a.(k)) (bits - 5) i change);
    copy

  (* The same n items, but what change does to the array of the one at i, given with its
     place there. Only the arrays leading to it are copied. *)
  let change a n i change = change_under a (bits_under n) i change

  let to_list a n = List.init n (get a n)
end

let list_from n f = V_list (Items.make n f, n)

(* The list of what f gives for each value of an OCaml list, in order. *)
let list_of f = function
  | [] -> V_list ([||], 0)
  | [ x ] -> V_list ([| f x |], 1)
  | [ x; y ] ->
      let x = f x in
      V_list ([| x; f y |], 2)
  | [ x; y; z ] ->
      let x = f x in
      let y = f y in
      V_list ([| x; y; f z |], 3)
  | l ->
      let left = ref l in
      let next _ =
        match !left with
        | x :: rest ->
            left := rest;
            f x
        | [] -> assert false
      in
      list_from (List.length l) next

(* The list of the items that fill gives to the function it is called with. *)
let list_filled fill =
  let a = ref [||] and n = ref 0 in
  fill (fun x ->
      a := Items.append !a !n x;
      incr n);
  V_list (!a, !n)

(* The map of these keys, each there once, and values. *)
let map_of pairs =
  let left = ref pairs and placed = List.length pairs in
  let next i =
    match !left with
    | (k, _) :: _ when i land 1 = 0 -> k
    | (_, v) :: rest ->
        left := rest;
        v
    | [] -> assert false
  in
  V_map { entries = Items.make (2 * placed) next; placed; index = No_index }

(* The set of the items of a list, each there once. *)
let set_of = function V_list (values, placed) -> V_set { values; placed; index = No_index } | _ -> failwith "a list"

(* Few keys are searched without an index: see find. *)
let few_keys = 16

(* The slots of an index: how many there are, always a power of 2, the place of the key in
   one, or -1 when it is free, and a key put in one. *)
let slot_count slots = Bytes.length slots.places / 4
let slot_place slots slot = Int32.to_int (Bytes.get_int32_ne slots.places (4 * slot)) - 1
let slot_fill slots slot place = Bytes.set_int32_ne slots.places (4 * slot) (Int32.of_int (place + 1))

(* The index of a map or a set, made by find when it needs one. *)
let index_now = function V_map { index; _ } | V_set { index; _ } -> index | _ -> failwith "a map or a set"
let gone_from = function No_index -> 0 | Index { gone; _ } -> gone

(* How many items a list or a set has, or keys a map. *)
let count_items = function
  | V_list (_, n) -> n
  | V_map { placed; index; _ } | V_set { placed; index; _ } -> placed - gone_from index
  | _ -> failwith "a list, a map or a set"

(* Calls f with each key of a map and its value, in order. *)
let each_entry f = function
  | V_map { entries; placed; _ } ->
      let key = ref V_unused in
      Items.iter
        (fun x ->
          if !key == V_unused then key := x
          else begin
            let k = !key in
            key := V_unused;
            f k x
          end)
        entries (2 * placed)
  | _ -> failwith "a map"

(* Calls f with each value of a set, in order. *)
let each_value f = function
  | V_set { values; placed; _ } -> Items.iter (fun x -> if x != V_unused then f x) values placed
  | _ -> failwith "a set"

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

(* Bytes: see held. A text gives its own, never written again since the block is full. *)
let held_byte h i = Char.code (Bytes.get h.h_block.b_data i)
let held_part h start length = Bytes.sub_string h.h_block.b_data start length

(* The bytes of a text, which nothing writes. *)
let held_of_text s =
  let length = String.length s in
  { h_block = { b_data = Bytes.unsafe_of_string s; b_used = length }; h_length = length }

let v_bytes s = V_bytes (held_of_text s)

(* All of them. A full block is never written again, so it is given as it is. *)
let held_text h = if h.h_length = Bytes.length h.h_block.b_data then Bytes.unsafe_to_string h.h_block.b_data else held_part h 0 h.h_length

(* It reads them to the end, also when the first byte differs, as vex_Bytes_equals does and for the
   same reason. *)
let held_equal a b =
  a.h_length = b.h_length
  && begin
       let x = a.h_block.b_data and y = b.h_block.b_data and different = ref 0l and rest = a.h_length land 3 in
       for i = 0 to (a.h_length / 4) - 1 do
         different := Int32.logor !different (Int32.logxor (Bytes.get_int32_ne x (4 * i)) (Bytes.get_int32_ne y (4 * i)))
       done;
       for i = a.h_length - rest to a.h_length - 1 do
         different := Int32.logor !different (Int32.of_int (held_byte a i lxor held_byte b i))
       done;
       Int32.equal !different 0l
     end

let held_append a b =
  if b.h_length = 0 then a
  else begin
    let length = a.h_length + b.h_length in
    let block =
      if a.h_block.b_used = a.h_length && Bytes.length a.h_block.b_data >= length then a.h_block
      else begin
        let data = Bytes.create (max length (a.h_length + (a.h_length / 2) + 4)) in
        Bytes.blit a.h_block.b_data 0 data 0 a.h_length;
        { b_data = data; b_used = a.h_length }
      end
    in
    Bytes.blit b.h_block.b_data 0 block.b_data a.h_length b.h_length;
    block.b_used <- length;
    { h_block = block; h_length = length }
  end

(* Bytes from numbers, each from 0 to 255, or a ConversionError. *)
let bytes_of_integers a n =
  let wrong = ref false in
  let byte i = match Items.get a n i with V_int n when n >= 0L && n <= 255L -> Char.chr (Int64.to_int n) | _ -> wrong := true; '\000' in
  let bytes = String.init n byte in
  if !wrong then V_error (V_builtin_error "ConversionError") else V_ok (v_bytes bytes)

(* The bytes that a text writes with two hexadecimal digits each, in lowercase or in capitals,
   or a ConversionError when it holds anything else. *)
let bytes_of_hex text =
  let digit i = match text.[i] with '0' .. '9' as c -> Char.code c - 48 | 'a' .. 'f' as c -> Char.code c - 87 | 'A' .. 'F' as c -> Char.code c - 55 | _ -> raise Exit in
  match if String.length text land 1 = 1 then raise Exit else String.init (String.length text / 2) (fun i -> Char.chr ((digit (2 * i) lsl 4) lor digit ((2 * i) + 1))) with
  | bytes -> V_ok (v_bytes bytes)
  | exception Exit -> V_error (V_builtin_error "ConversionError")

(* Base64, as in the C runtime (see src/runtime/base64.c). *)
let base64_of format bytes =
  let digits = List.assoc format base64_formats and length = String.length bytes in
  let text = Buffer.create ((length + 2) / 3 * 4) in
  let byte i = if i < length then Char.code bytes.[i] else 0 in
  for group = 0 to ((length + 2) / 3) - 1 do
    let i = 3 * group in
    let v = (byte i lsl 16) lor (byte (i + 1) lsl 8) lor byte (i + 2) in
    let digit shift = Buffer.add_char text digits.[(v lsr shift) land 63] in
    let digit_of i shift = if i < length then digit shift else if format = "Standard" then Buffer.add_char text '=' in
    digit 18;
    digit 12;
    digit_of (i + 1) 6;
    digit_of (i + 2) 0
  done;
  Buffer.contents text

(* The bytes that a text writes this way, or none when it holds anything else. *)
let base64_read format text =
  let worth = Array.make 256 64 in
  String.iteri (fun i c -> worth.(Char.code c) <- i) (List.assoc format base64_formats);
  let digit i = match worth.(Char.code text.[i]) with 64 -> raise Exit | n -> n in
  let rec without_end most length = if most > 0 && length > 0 && text.[length - 1] = '=' then without_end (most - 1) (length - 1) else length in
  let read () =
    let length = String.length text in
    if format = "Standard" && length land 3 <> 0 then raise Exit;
    let digits = if format = "Standard" then without_end 2 length else length in
    let rest = digits land 3 in
    if rest = 1 then raise Exit;
    let count = (digits / 4 * 3) + max 0 (rest - 1) in
    let bytes = Bytes.create count in
    for group = 0 to ((digits + 3) / 4) - 1 do
      let digit k = let i = (4 * group) + k in if i < digits then digit i else 0 in
      let v = (digit 0 lsl 18) lor (digit 1 lsl 12) lor (digit 2 lsl 6) lor digit 3 in
      for k = 0 to 2 do
        let i = (3 * group) + k and byte = (v lsr (16 - (8 * k))) land 255 in
        (* Bits that no byte takes are always 0, or two texts would give the same bytes. *)
        if i < count then Bytes.set bytes i (Char.chr byte) else if byte <> 0 then raise Exit
      done
    done;
    Bytes.unsafe_to_string bytes
  in
  match read () with bytes -> Some bytes | exception Exit -> None

(* SHA-256, as in the C runtime (see src/runtime/sha256.c). An int has 63 bits on a computer and
   32 in a browser, so it counts with Int32, which is the same in both. *)
let sha256_constants =
  [|
     0x428a2f98l; 0x71374491l; 0xb5c0fbcfl; 0xe9b5dba5l; 0x3956c25bl; 0x59f111f1l;
     0x923f82a4l; 0xab1c5ed5l; 0xd807aa98l; 0x12835b01l; 0x243185bel; 0x550c7dc3l;
     0x72be5d74l; 0x80deb1fel; 0x9bdc06a7l; 0xc19bf174l; 0xe49b69c1l; 0xefbe4786l;
     0x0fc19dc6l; 0x240ca1ccl; 0x2de92c6fl; 0x4a7484aal; 0x5cb0a9dcl; 0x76f988dal;
     0x983e5152l; 0xa831c66dl; 0xb00327c8l; 0xbf597fc7l; 0xc6e00bf3l; 0xd5a79147l;
     0x06ca6351l; 0x14292967l; 0x27b70a85l; 0x2e1b2138l; 0x4d2c6dfcl; 0x53380d13l;
     0x650a7354l; 0x766a0abbl; 0x81c2c92el; 0x92722c85l; 0xa2bfe8a1l; 0xa81a664bl;
     0xc24b8b70l; 0xc76c51a3l; 0xd192e819l; 0xd6990624l; 0xf40e3585l; 0x106aa070l;
     0x19a4c116l; 0x1e376c08l; 0x2748774cl; 0x34b0bcb5l; 0x391c0cb3l; 0x4ed8aa4al;
     0x5b9cca4fl; 0x682e6ff3l; 0x748f82eel; 0x78a5636fl; 0x84c87814l; 0x8cc70208l;
     0x90befffal; 0xa4506cebl; 0xbef9a3f7l; 0xc67178f2l;
  |]

let turned x bits = Int32.logor (Int32.shift_right_logical x bits) (Int32.shift_left x (32 - bits))

(* Mixes whole blocks of 64 bytes, the first ones of data, into the state. *)
let sha256_blocks state data blocks =
  let ( + ) = Int32.add and ( ^ ) = Int32.logxor and ( & ) = Int32.logand in
  let w = Bytes.create 256 in
  for block = 0 to blocks - 1 do
    for i = 0 to 15 do
      Bytes.set_int32_ne w (4 * i) (Bytes.get_int32_be data (Int.add (64 * block) (4 * i)))
    done;
    for i = 16 to 63 do
      let x = Bytes.get_int32_ne w (4 * (i - 15)) and y = Bytes.get_int32_ne w (4 * (i - 2)) in
      Bytes.set_int32_ne w (4 * i)
        (Bytes.get_int32_ne w (4 * (i - 16))
        + (turned x 7 ^ turned x 18 ^ Int32.shift_right_logical x 3)
        + Bytes.get_int32_ne w (4 * (i - 7))
        + (turned y 17 ^ turned y 19 ^ Int32.shift_right_logical y 10))
    done;
    let a = ref state.(0) and b = ref state.(1) and c = ref state.(2) and d = ref state.(3) in
    let e = ref state.(4) and f = ref state.(5) and g = ref state.(6) and h = ref state.(7) in
    for i = 0 to 63 do
      let s = !h + (turned !e 6 ^ turned !e 11 ^ turned !e 25) + ((!e & !f) ^ (Int32.lognot !e & !g)) + sha256_constants.(i) + Bytes.get_int32_ne w (4 * i) in
      let t = (turned !a 2 ^ turned !a 13 ^ turned !a 22) + ((!a & !b) ^ (!a & !c) ^ (!b & !c)) in
      h := !g; g := !f; f := !e; e := !d + s; d := !c; c := !b; b := !a; a := s + t
    done;
    List.iteri (fun i v -> state.(i) <- state.(i) + v) [ !a; !b; !c; !d; !e; !f; !g; !h ]
  done

let sha256_start () = [| 0x6a09e667l; 0xbb67ae85l; 0x3c6ef372l; 0xa54ff53al; 0x510e527fl; 0x9b05688cl; 0x1f83d9abl; 0x5be0cd19l |]

(* Mixes the first length bytes of data, after the whole blocks that the state already holds:
   before is how many bytes these have. *)
let sha256_end state ~before data length =
  sha256_blocks state data (length / 64);
  let rest = length mod 64 in
  let size = if rest < 56 then 64 else 128 in
  let last = Bytes.make size '\000' in
  Bytes.blit data (length - rest) last 0 rest;
  Bytes.set last rest '\x80';
  Bytes.set_int64_be last (size - 8) (Int64.mul (Int64.of_int (before + length)) 8L);
  sha256_blocks state last (size / 64);
  let out = Bytes.create 32 in
  Array.iteri (fun i v -> Bytes.set_int32_be out (4 * i) v) state;
  out

(* The 32 bytes of the first length bytes of data. *)
let sha256 data length = sha256_end (sha256_start ()) ~before:0 data length

(* Their HMAC: see src/runtime/sha256.c. *)
let hmac_sha256 ~key data length =
  let block = Bytes.make 64 '\000' in
  if key.h_length > 64 then Bytes.blit (sha256 key.h_block.b_data key.h_length) 0 block 0 32
  else Bytes.blit key.h_block.b_data 0 block 0 key.h_length;
  let mixed_with n =
    let state = sha256_start () in
    sha256_blocks state (Bytes.map (fun c -> Char.chr (Char.code c lxor n)) block) 1;
    state
  in
  sha256_end (mixed_with 0x5c) ~before:64 (sha256_end (mixed_with 0x36) ~before:64 data length) 32

(* The number on several bytes from the place i, as an IntegerFormat and a ByteOrder say, or
   none when they are not all there. *)
let integer_in h i format order =
  let size, signed = List.assoc format integer_formats in
  if i < 0L || i > Int64.of_int (h.h_length - size) then None
  else begin
    let from = Int64.to_int i and n = ref 0L in
    for k = 0 to size - 1 do
      n := Int64.logor (Int64.shift_left !n 8) (Int64.of_int (held_byte h (from + if order = "BigEndian" then k else size - 1 - k)))
    done;
    let unused = 64 - (8 * size) in
    Some (if signed then Int64.shift_right (Int64.shift_left !n unused) unused else !n)
  end

(* A number written that way, or none when it does not fit. *)
let bytes_of_integer n format order =
  let size, signed = List.assoc format integer_formats in
  let unused = 64 - (8 * size) in
  let back = if signed then Int64.shift_right else Int64.shift_right_logical in
  if back (Int64.shift_left n unused) unused <> n then None
  else
    let byte k = Char.chr (Int64.to_int (Int64.logand (Int64.shift_right n (8 * if order = "BigEndian" then size - 1 - k else k)) 0xFFL)) in
    Some (String.init size byte)

(* Bytes as Vex writes them: Bytes(value = [104, 105]). *)
let bytes_text b =
  "Bytes(value = [" ^ String.concat ", " (List.init (String.length b) (fun i -> string_of_int (Char.code b.[i]))) ^ "])"

(* Finding a text, or bytes, inside others. No byte is read again after a partial match (Knuth,
   Morris and Pratt), so what repeats itself takes no longer: borders.(k) is how many of the
   first k bytes to find also end them. *)
let borders_of sub =
  let m = String.length sub in
  let borders = Array.make (m + 1) (-1) in
  let k = ref (-1) in
  for i = 0 to m - 1 do
    while !k >= 0 && sub.[!k] <> sub.[i] do k := borders.(!k) done;
    incr k;
    borders.(i + 1) <- !k
  done;
  borders

(* Gives where a text is first in others, from the byte [i], or -1. *)
let finder sub =
  let m = String.length sub and borders = borders_of sub in
  fun text i ->
    let n = String.length text in
    let rec go i k =
      if k = m then i - m
      else if i >= n then -1
      else if k < 0 || text.[i] = sub.[k] then go (i + 1) (k + 1)
      else go i borders.(k)
    in
    go i 0

(* The same in bytes. *)
let held_find h sub i =
  let m = String.length sub and borders = borders_of sub and data = h.h_block.b_data in
  let rec go i k =
    if k = m then i - m
    else if i >= h.h_length then -1
    else if k < 0 || Bytes.get data i = sub.[k] then go (i + 1) (k + 1)
    else go i borders.(k)
  in
  go i 0

(* The value a name has: a variable among those around it, a field, or an argument. *)
let rec lookup env name =
  match env with
  | (n, v) :: rest -> if String.equal n name then v else lookup rest name
  | [] -> failwith ("no value named " ^ name)

let wrong_value name = failwith (sprintf "the value \"%s\" is of another type" name)
let int_arg av n = match lookup av n with V_int v -> v | _ -> wrong_value n
let float_arg av n = match lookup av n with V_float v -> v | _ -> wrong_value n
let decimal_arg av n = match lookup av n with V_decimal (d, s) -> (d, s) | _ -> wrong_value n
let bool_arg av n = match lookup av n with V_bool v -> v | _ -> wrong_value n
let text_arg av n = match lookup av n with V_string v -> v | _ -> wrong_value n
let bytes_arg av n = match lookup av n with V_bytes v -> v | _ -> wrong_value n
let enum_arg av n = match lookup av n with V_enum (_, v) -> v | _ -> wrong_value n

let overflow = V_error (V_builtin_error "OverflowError")
let integer_result = function Some n -> V_ok (V_int n) | None -> overflow
let decimal_result = function Ok (d, s) -> V_ok (V_decimal (d, s)) | Error er -> V_error (V_builtin_error er)

(* The built-in functions of values, but those of lists, maps and sets, as the C runtime
   computes them. *)
let builtin_method rv m av =
  let decimal = function Some (d, s) -> V_ok (V_decimal (d, s)) | None -> overflow in
  let rounding () = enum_arg av "rounding" in
  let scale () = match int_arg av "scale" with n when n >= 0L && n <= 18L -> Int64.to_int n | _ -> -1 in
  match (rv, m) with
  | V_int a, "plus" -> integer_result (checked_add a (int_arg av "value"))
  | V_int a, "minus" -> integer_result (checked_sub a (int_arg av "value"))
  | V_int a, "multiplied_by" -> integer_result (checked_mul a (int_arg av "value"))
  | V_int a, "divided_by" ->
      let b = int_arg av "value" in
      if b = 0L then V_error (V_builtin_error "DivisionByZeroError")
      else if a = Int64.min_int && b = -1L then overflow
      else V_ok (V_int (Int64.div a b))
  | V_int a, "remainder" ->
      let b = int_arg av "value" in
      if b = 0L then V_error (V_builtin_error "DivisionByZeroError")
      else if b = -1L then V_ok (V_int 0L)
      else V_ok (V_int (Int64.rem a b))
  | V_int a, "equals" -> V_bool (Int64.equal a (int_arg av "value"))
  | V_int a, "is_less_than" -> V_bool (Int64.compare a (int_arg av "value") < 0)
  | V_int a, "is_greater_than" -> V_bool (Int64.compare a (int_arg av "value") > 0)
  | V_int a, "is_between" -> V_bool (Int64.compare a (int_arg av "minimum") >= 0 && Int64.compare a (int_arg av "maximum") <= 0)
  | V_int a, "to_string" -> V_string (Int64.to_string a)
  | V_int a, "to_float" -> V_float (Int64.to_float a)
  | V_int a, "to_decimal" -> V_decimal (a, 0)
  | V_float a, ("plus" | "minus" | "multiplied_by" | "divided_by") ->
      let b = float_arg av "value" in
      if m = "divided_by" && b = 0.0 then V_error (V_builtin_error "DivisionByZeroError")
      else
        let x =
          match m with "plus" -> a +. b | "minus" -> a -. b | "multiplied_by" -> a *. b | _ -> a /. b
        in
        if Float.is_finite x then V_ok (V_float (if x = 0.0 then 0.0 else x)) else overflow
  | V_float a, "equals" -> V_bool (a = float_arg av "value")
  | V_float a, "is_less_than" -> V_bool (a < float_arg av "value")
  | V_float a, "is_greater_than" -> V_bool (a > float_arg av "value")
  | V_float a, "is_between" -> V_bool (a >= float_arg av "minimum" && a <= float_arg av "maximum")
  | V_float a, "to_string" -> V_string (float_text a)
  | V_float a, "to_decimal" -> decimal_result (decimal_of_float a (scale ()) (rounding ()))
  | V_float a, ("round" | "floor" | "ceil") ->
      let r = match m with "round" -> Float.round a | "floor" -> floor a | _ -> ceil a in
      if r >= -9223372036854775808.0 && r < 9223372036854775808.0 then V_ok (V_int (Int64.of_float r)) else overflow
  | V_decimal (d, s), "plus" -> decimal (decimal_add checked_add (d, s) (decimal_arg av "value"))
  | V_decimal (d, s), "minus" -> decimal (decimal_add checked_sub (d, s) (decimal_arg av "value"))
  | V_decimal (d, s), "multiplied_by" -> decimal (decimal_multiply (d, s) (decimal_arg av "value"))
  | V_decimal (d, s), "divided_by" -> decimal_result (decimal_divide (d, s) (decimal_arg av "value") (scale ()) (rounding ()))
  | V_decimal (d, s), "round" -> decimal_result (decimal_divide (d, s) (1L, 0) (scale ()) (rounding ()))
  | V_decimal (d, s), "equals" -> V_bool (decimal_compare (d, s) (decimal_arg av "value") = 0)
  | V_decimal (d, s), "is_less_than" -> V_bool (decimal_compare (d, s) (decimal_arg av "value") < 0)
  | V_decimal (d, s), "is_greater_than" -> V_bool (decimal_compare (d, s) (decimal_arg av "value") > 0)
  | V_decimal (d, s), "is_between" ->
      V_bool (decimal_compare (d, s) (decimal_arg av "minimum") >= 0 && decimal_compare (d, s) (decimal_arg av "maximum") <= 0)
  | V_decimal (d, s), "to_string" -> V_string (decimal_text (d, s))
  | V_decimal (d, s), "to_float" -> V_float (float_of_string (decimal_text (d, s)))
  | V_bool a, "equals" -> V_bool (a = bool_arg av "value")
  | V_bool a, "not" -> V_bool (not a)
  | V_bool a, "and" -> V_bool (a && bool_arg av "value")
  | V_bool a, "or" -> V_bool (a || bool_arg av "value")
  | V_bool a, "to_string" -> V_string (if a then "true" else "false")
  | V_string a, "equals" -> V_bool (String.equal a (text_arg av "value"))
  | V_string a, "length" -> V_int (Int64.of_int (symbol_count a))
  | V_string a, "is_empty" -> V_bool (a = "")
  | V_string a, "contains" -> V_bool (finder (text_arg av "value") a 0 >= 0)
  | V_string a, "starts_with" -> V_bool (String.starts_with ~prefix:(text_arg av "value") a)
  | V_string a, "ends_with" -> V_bool (String.ends_with ~suffix:(text_arg av "value") a)
  | V_string a, "split" -> (
      match text_arg av "separator" with
      | "" -> list_of (fun c -> V_string c) (symbols_of a)
      | separator ->
          let find = finder separator in
          list_filled (fun add ->
              let rec go start =
                match find a start with
                | -1 -> add (V_string (String.sub a start (String.length a - start)))
                | i ->
                    add (V_string (String.sub a start (i - start)));
                    go (i + String.length separator)
              in
              go 0))
  | V_string a, "to_string" -> V_string a
  | V_string a, "to_symbols" -> list_of (fun r -> V_symbol r) (symbols_of a)
  | V_string a, "to_bytes" -> v_bytes a
  | V_string a, "parse_hex" -> bytes_of_hex a
  | V_string a, "parse_base64" -> (
      match base64_read (enum_arg av "format") a with Some bytes -> V_ok (v_bytes bytes) | None -> V_error (V_builtin_error "ConversionError"))
  | V_string a, "to_integer" -> (
      match if number_text false a then Int64.of_string_opt a else None with
      | Some n -> V_ok (V_int n)
      | None -> V_error (V_builtin_error "ConversionError"))
  | V_string a, "to_float" -> (
      match if number_text true a then float_of_string_opt a else None with
      | Some f when Float.is_finite f -> V_ok (V_float (if f = 0.0 then 0.0 else f))
      | _ -> V_error (V_builtin_error "ConversionError"))
  | V_string a, "to_decimal" -> (
      match decimal_of_text a with
      | Ok (d, s) -> V_ok (V_decimal (d, s))
      | Error _ -> V_error (V_builtin_error "ConversionError"))
  | V_string a, (("to_date" | "to_time" | "to_date_time" | "to_instant") as m) -> (
      match read_iso (match m with "to_date" -> "Date" | "to_time" -> "Time" | "to_date_time" -> "DateTime" | _ -> "Instant") a with
      | Some v -> V_ok v
      | None -> V_error (V_builtin_error "ConversionError"))
  | V_string a, "to_timezone" -> (
      match List.find_opt (fun z -> z.z_name = a) (Lazy.force timezones) with
      | Some z -> V_ok (V_enum ("Timezone", z.z_variant))
      | None -> V_error (V_builtin_error "ConversionError"))
  | V_int a, "to_month" -> if a >= 1L && a <= 12L then V_ok (v_month (Int64.to_int a)) else V_error (V_builtin_error "ConversionError")
  | V_enum ("Month", v), "to_number" -> v_number (1 + place_of v months)
  | V_enum ("Timezone", v), "name" -> V_string (List.find (fun z -> z.z_variant = v) (Lazy.force timezones)).z_name
  | (V_instant _ | V_record _), "to_string" when iso_text rv <> None -> V_string (Option.get (iso_text rv))
  | V_instant a, "to_date_time" ->
      let timezone = match lookup av "timezone" with V_enum (_, z) -> z | _ -> wrong_value "timezone" in
      v_date_time (of_clock_number (local_of_instant timezone a))
  | V_instant a, ("plus" | "minus") -> (
      let length = total_of (lookup av "value") in
      match (if m = "plus" then checked_add else checked_sub) a length with
      | Some n when instant_valid n -> V_ok (V_instant n)
      | _ -> overflow)
  | V_instant a, ("duration_since" | "is_before" | "is_after") -> (
      let b = match lookup av "value" with V_instant b -> b | _ -> wrong_value "value" in
      match m with
      | "is_before" -> V_bool (a < b)
      | "is_after" -> V_bool (a > b)
      | _ -> if a < b then V_error (V_builtin_error "NegativeDurationError") else V_ok (V_quantity ("Duration", Int64.sub a b, "Microseconds")))
  | V_record ("DateTime", _), "to_instant" -> (
      let timezone = match lookup av "timezone" with V_enum (_, z) -> z | _ -> wrong_value "timezone" in
      let date, time = date_time_of rv in
      match instants_of_local timezone (clock_number date time) with
      | `Instant n -> V_ok (V_instant n)
      | `Too_far -> overflow
      | `Skipped n -> V_error (V_record ("SkippedTimeError", [ ("clock_change", V_instant n) ]))
      | `Repeated (a, b) -> V_error (V_record ("RepeatedTimeError", [ ("first", V_instant a); ("second", V_instant b) ])))
  | V_record ("Date", _), "weekday" -> V_enum ("Weekday", List.nth weekdays (weekday_of (day_number (date_of rv))))
  | V_record ("Date", _), ("plus" | "minus") -> (
      let value, unit =
        match lookup av "value" with
        | V_record (_, fs) -> ( match (List.assoc "value" fs, List.assoc "unit" fs) with V_int n, V_enum (_, u) -> (n, u) | _ -> wrong_value "value")
        | _ -> wrong_value "value"
      in
      match date_plus ~sign:(if m = "plus" then 1 else -1) (date_of rv) value unit with
      | `Date d -> V_ok (v_date d)
      | `Too_far -> overflow
      | `Missing (last, first) -> V_error (V_record ("MissingDayError", [ ("last_of_month", v_date last); ("first_of_next_month", v_date first) ])))
  | V_record ("Date", _), "is_before" -> V_bool (compare (date_of rv) (date_of (lookup av "value")) < 0)
  | V_record ("Date", _), "is_after" -> V_bool (compare (date_of rv) (date_of (lookup av "value")) > 0)
  | V_record ("Time", _), "is_before" -> V_bool (compare (time_of rv) (time_of (lookup av "value")) < 0)
  | V_record ("Time", _), "is_after" -> V_bool (compare (time_of rv) (time_of (lookup av "value")) > 0)
  | V_string a, "to_path" -> if path_valid a then V_ok (V_path a) else V_error (V_builtin_error "InvalidPathError")
  | V_symbol a, "equals" -> V_bool (match lookup av "value" with V_symbol b -> String.equal a b | _ -> wrong_value "value")
  | V_symbol a, "to_string" -> V_string a
  | V_symbol a, "codes" -> list_of (fun c -> V_int (Int64.of_int c)) (codes_of a)
  | V_int a, "to_bytes" -> (
      match bytes_of_integer a (enum_arg av "format") (enum_arg av "order") with
      | Some bytes -> V_ok (v_bytes bytes)
      | None -> V_error (V_builtin_error "ConversionError"))
  | V_bytes a, "length" -> V_int (Int64.of_int a.h_length)
  | V_bytes a, "is_empty" -> V_bool (a.h_length = 0)
  | V_bytes a, "get" ->
      let i = int_arg av "index" in
      if i >= 0L && i < Int64.of_int a.h_length then V_some (V_int (Int64.of_int (held_byte a (Int64.to_int i)))) else V_none
  | V_bytes a, "integer_at" -> (
      match integer_in a (int_arg av "index") (enum_arg av "format") (enum_arg av "order") with Some n -> V_some (V_int n) | None -> V_none)
  | V_bytes a, "slice" ->
      let start = int_arg av "start" and length = int_arg av "length" in
      if start < 0L || length < 0L || start > Int64.sub (Int64.of_int a.h_length) length then V_none
      else V_some (v_bytes (held_part a (Int64.to_int start) (Int64.to_int length)))
  | V_bytes a, "position_of" -> (
      let b = bytes_arg av "value" and start = int_arg av "start" in
      if start < 0L || start > Int64.of_int (a.h_length - b.h_length) then V_none
      else match held_find a (held_text b) (Int64.to_int start) with -1 -> V_none | i -> V_some (V_int (Int64.of_int i)))
  | V_bytes a, "xor" ->
      let b = bytes_arg av "value" in
      if a.h_length <> b.h_length then V_error (V_builtin_error "DifferentLengthsError")
      else V_ok (v_bytes (String.init a.h_length (fun i -> Char.chr (held_byte a i lxor held_byte b i))))
  | V_bytes a, "append" -> V_bytes (held_append a (bytes_arg av "value"))
  | V_bytes a, "equals" -> V_bool (held_equal a (bytes_arg av "value"))
  | V_bytes a, "to_integers" -> list_from a.h_length (fun i -> V_int (Int64.of_int (held_byte a i)))
  | V_bytes a, "to_hex" ->
      let digit i = let b = held_byte a (i / 2) in "0123456789abcdef".[if i mod 2 = 0 then b lsr 4 else b land 15] in
      V_string (String.init (2 * a.h_length) digit)
  | V_bytes a, "to_base64" -> V_string (base64_of (enum_arg av "format") (held_text a))
  | V_bytes a, "to_sha256" -> v_bytes (Bytes.unsafe_to_string (sha256 a.h_block.b_data a.h_length))
  | V_bytes a, "to_hmac_sha256" -> v_bytes (Bytes.unsafe_to_string (hmac_sha256 ~key:(bytes_arg av "key") a.h_block.b_data a.h_length))
  | V_bytes a, "to_string" ->
      let a = held_text a in
      if String.is_valid_utf_8 a && not (String.contains a '\000') then V_ok (V_string a)
      else V_error (V_builtin_error "ConversionError")
  | V_path a, "join" -> (
      match path_join a (text_arg av "part") with Some p -> V_ok (V_path p) | None -> V_error (V_builtin_error "InvalidPathError"))
  | V_path a, "equals" -> V_bool (match lookup av "value" with V_path b -> String.equal a b | _ -> wrong_value "value")
  | V_path a, "to_string" -> V_string a
  | (V_file a | V_directory a), "path" -> V_path a
  | V_quantity (n, value, unit), ("byte_count" | "to_microseconds") -> V_int (quantity_total n value unit)
  | V_quantity (n, value, unit), "to_string" -> V_string (quantity_text n value unit)
  | V_quantity (n, _, unit), ("plus" | "minus") -> (
      let value = lookup av "value" in
      let units = List.assoc n quantities in
      let smaller = match value with V_quantity (_, _, other) when List.assoc other units < List.assoc unit units -> other | _ -> unit in
      match (if m = "plus" then checked_add else checked_sub) (total_of rv) (total_of value) with
      | Some total when total >= 0L -> V_ok (V_quantity (n, Int64.div total (List.assoc smaller units), smaller))
      | Some _ -> V_error (V_builtin_error "NegativeDurationError")
      | None -> overflow)
  | V_quantity _, "is_less_than" -> V_bool (total_of rv < total_of (lookup av "value"))
  | V_quantity _, "is_greater_than" -> V_bool (total_of rv > total_of (lookup av "value"))
  | V_file p, "lines" -> V_line_reader (p, 0L)
  | V_line (text, _, _), "text" -> V_string text
  | V_line (_, p, offset), "next" -> V_line_reader (p, offset)
  | V_input_line (text, _), "text" -> V_string text
  | V_input_line (_, next), "next" -> V_input_reader next
  | _ -> failwith (sprintf "the built-in function %s" m)

(* ---------- JSON for running code ----------

   The same values and the same messages as the C runtime's (src/runtime/json.c), which reads a
   text once, straight into the program's types. This one reads it into a tree first, then
   makes the value from it: whether the whole text is JSON comes before anything else, and a
   key there twice before what the object holds. *)

type jvalue =
  | Jv_null
  | Jv_bool of bool
  | Jv_number of string  (* as written *)
  | Jv_text of string
  | Jv_list of jvalue list
  | Jv_object of (string * jvalue) list  (* in the order written, keys repeated or not *)

exception Json_problem of int * string

(* Writes a text in quotes, with quotes, backslashes and control characters escaped. *)
let json_add_quoted b s =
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
  Buffer.add_char b '"'

let json_quote s =
  let b = Buffer.create (String.length s + 2) in
  json_add_quoted b s;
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

(* What a text read into a Date, a Time, a DateTime or an Instant must be. *)
let json_iso_forms =
  [ ("Date", "a date like 2026-12-28"); ("Time", "a time like 09:30:00"); ("DateTime", "a date and a time like 2026-12-28T09:30:00"); ("Instant", "an instant like 2026-12-28T09:30:00Z") ]

(* An object's entries, with each key once. *)
let json_entries j path =
  match j with
  | Jv_object entries ->
      let once seen (k, _) =
        if Names.mem k seen then
          raise (Json_wrong ("JsonDuplicateKeyError", sprintf "The key %s is there twice at %s." (json_quote k) (json_where path)));
        Names.add k () seen
      in
      ignore (List.fold_left once Names.empty entries);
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

(* A value read from JSON into the type t, or Json_wrong saying where it does not fit. Each
   object's fields are counted before they are made (see the interpreter's limits). *)
let rec json_read (u : unions) ~(count : int -> unit) (t : ty) (j : jvalue) (path : json_step list) : value =
  let json_read = json_read ~count in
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
  | _ when is_iso t -> (
      let name = show_ty t in
      let form = List.assoc name json_iso_forms in
      match j with
      | Jv_text s -> (
          match read_iso name s with
          | Some v -> v
          | None -> raise (Json_wrong ("JsonTypeError", sprintf "The text %s at %s is not %s." (json_quote s) (json_where path) form)))
      | _ -> json_wrong j path form)
  | T_maybe _, Jv_null -> V_none
  | T_maybe i, _ -> V_some (json_read u i j path)
  | T_list i, Jv_list items ->
      let k = ref (-1) in
      list_of (fun x -> incr k; json_read u i x (Json_index !k :: path)) items
  | T_list _, _ -> json_wrong j path "a list"
  | T_map (_, v), _ ->
      map_of (in_order (fun (k, x) -> (V_string k, json_read u v x (Json_key k :: path))) (json_entries j path))
  | T_user (n, args), _ ->
      let entries = json_entries j path in
      let fs = fields_of_t u n args in
      count (List.length fs);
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

(* A value of type t written as JSON, without spaces, the fields in their declared order.
   How long the JSON may be after each part is said before writing it (see the interpreter's
   limits): a character takes up to 6 bytes, like \u0001. *)
let rec json_write (u : unions) ~(count : int -> unit) (b : Buffer.t) (t : ty) (v : value) =
  let add = Buffer.add_string b in
  let quoted s = count (Buffer.length b + (6 * String.length s)); json_add_quoted b s in
  let write = json_write u ~count b in
  let first = ref true in
  let comma () = if !first then first := false else add "," in
  match (t, v) with
  | T_string, V_string s -> quoted s
  | T_integer, V_int n -> add (Int64.to_string n)
  | T_float, V_float f -> add (json_float_text f)
  | T_decimal, V_decimal (d, s) -> add (decimal_text (d, s))
  | T_boolean, V_bool x -> add (if x then "true" else "false")
  | T_enum _, V_enum (_, x) -> quoted x
  | _ when is_iso t -> quoted (Option.get (iso_text v))
  | T_maybe _, V_none -> add "null"
  | T_maybe i, V_some x -> write i x
  | T_list i, V_list (a, n) ->
      add "[";
      Items.iter (fun x -> comma (); count (Buffer.length b); write i x) a n;
      add "]"
  | T_map (_, w), V_map _ ->
      add "{";
      each_entry (fun k x -> comma (); (match k with V_string k -> quoted k | _ -> failwith "a JSON key"); add ":"; write w x) v;
      add "}"
  | T_user (n, args), V_record (_, fs) ->
      add "{";
      List.iter (fun (f, ft) -> comma (); quoted (json_key u n f); add ":"; write ft (lookup fs f)) (fields_of_t u n args);
      add "}"
  | _ -> failwith ("no JSON form: " ^ show_ty t)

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
       VEX_AWAIT(n, vex_<callee>(...)), which gives the call's frame to the task to run and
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
   (see src/runtime/waiting.c); a program that never has a second task gets a smaller loop
   (one_task.c). spawn gives the call's frame to vex_spawn, which puts it in
   a new vex_Task on the ready queue; a spawned built-in, which pauses in its caller's
   frame, first gets a small async function of its own (spawn_builtin). await of a task
   resumes once it ended (VEX_AWAIT_TASK, VEX_AWAIT_TASKS for all()), the waiting task
   being woken by the one it waits for, then VEX_TASK_TAKE frees the frame and the task.
   sender.send and channel.receive start a frame of the runtime (vex_chan_send,
   vex_chan_receive), awaited like a call; a task waiting on a channel is parked on it.
   Stopping (vex_stop, set by a signal): vex_frames_run stops a task at its next await, and
   return again at its next round (VEX_STOP), where a task that went many rounds without
   waiting also gives the others a turn (turns.c); vex_loop then runs nothing more, and
   vex_cancel_task cancels the tasks the top level spawned and has not awaited, then goes
   through its frames, calling for each one vex_<name>_cancel, which releases what the
   frame holds at the state it stopped in: its parameters at 0, its result once it ended
   (-1), and at each resume point what the function would release leaving there
   (resume_point records it, from the variables alive in its blocks). A try that fails and
   a return release what the frame holds the same way, by vex_R_<name> (see What a frame
   holds).
   Memory: every value on the heap (a text, a list's items, a map's arrays, a declared
   error's fields) comes from vex_alloc, behind a vex_Head holding its counter. A text
   written in the code is a static VEX_TEXT, whose counter says it is never freed. A
   variable holding a list, a map, a set or bytes hands it over at its last use rather than
   sharing it (see Last uses), so append and with can change in place a value that nothing
   else uses. *)

(* A C string literal. Those of a text are UTF-8 and stay as they are, and bytes over 127 are
   escaped: clang warns of a literal that is not UTF-8. *)
let c_literal_of ~bytes (s : string) : string =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter
    (function
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\t' -> Buffer.add_string b "\\t"
      | '?' -> Buffer.add_string b "\\?"
      | c when Char.code c < 32 || (bytes && Char.code c > 127) -> Buffer.add_string b (sprintf "\\%03o" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b
let c_literal = c_literal_of ~bytes:false

(* The tables of the HTTP server and client, for C: the names of the methods and of the
   headers, the codes and the texts of the statuses, by tag, and two messages. *)
let http_tables () =
  sprintf "\nstatic const char *const vex_http_method_names[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, m) -> c_literal m) http_methods))
  ^ sprintf "__attribute__((unused)) static const char *const vex_http_header_names[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, n) -> c_literal n) http_headers))
  ^ sprintf "__attribute__((unused)) static const char vex_json_type_missing[] = %s, vex_json_type_wrong[] = %s;\n" (c_literal json_type_missing) (c_literal json_type_wrong)
  ^ sprintf "static const int vex_http_codes[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, c, _) -> string_of_int c) http_statuses))
  ^ sprintf "static const char *const vex_http_reasons[] = { 0, %s };\n" (String.concat ", " (List.map (fun (_, _, r) -> c_literal r) http_statuses))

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
  | T_instant -> "Instant"
  | T_stopwatch -> "Stopwatch"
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
  | T_tls -> "Tls"
  | T_tcp_connection -> "TcpConnection"
  | T_string -> "String"
  | T_boolean -> "Boolean"
  | T_nothing -> "Nothing"
  | T_exit_code -> "ExitCode"
  | T_user (n, args) | T_oneof (n, args) -> instance n args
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
  | T_secret t -> "Secret_" ^ mangle t
  | T_contract n -> n
  | T_func (a, params, ret) -> sprintf "%sFn_%s_to_%s" (if a then "Async" else "") (String.concat "_" (List.map (fun (_, t) -> mangle t) params)) (mangle ret)
  | T_map (k, v) -> sprintf "Map_%s_%s" (mangle k) (mangle v)
  | T_entry (k, v) -> sprintf "Entry_%s_%s" (mangle k) (mangle v)
  | T_set t -> "Set_" ^ mangle t

let rec c_type = function
  | T_integer | T_instant | T_stopwatch -> "int64_t"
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
  | T_tls -> "vex_Tls"
  | T_tcp_connection -> "vex_TcpConnection"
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
  | (T_maybe _ | T_secret _) as t -> "vex_" ^ mangle t
  | T_contract n -> "vex_C_" ^ n
  | T_oneof (n, args) -> "vex_U_" ^ instance n args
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

(* The table of the symbols, for C: the same as the one of vexc --run (see symbols.c). *)
let symbol_table_c () =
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
|}
    (Array.length table) (Buffer.contents rows)

let c_float f =
  let s = sprintf "%.17g" f in
  if String.exists (fun c -> c = '.' || c = 'e') s then s else s ^ ".0"

(* ---------- Naming every way out and await, before writing C ----------

   A try can leave a function in the middle of a statement, like an argument in
   Book(title = title, price = try text.to_float()). To free what is alive when it leaves,
   vexc must know exactly what that is. So before writing C, each body is rewritten until
   every try is the whole value of its own statement: `variable 3 = try ...`,
   `return try ...`, `yield try ...` or `try ...` alone. When it leaves, the only values
   alive are then variables.

   A return in an arm of a match leaves the same way, so a match holding one is the whole
   value of its statement too: in label.join(a = label.said(), b = match ... { ... }), a and
   b get a name, and a is released when an arm of b returns.

   An await is rewritten the same way, since an async function can pause there: it is the
   whole value of its statement (`variable 3 = await ...`, `return await ...`,
   `try await ...`, `await ...` alone, `return again await ...`), and the arguments of the
   call it awaits never wait. Each such statement is then one point where the function
   resumes, and only variables are alive across it, never half of a statement.

   A value that runs code and comes before the try in the same statement, like an earlier
   argument calling a function, gets a name too, so it still runs first. A match whose arms
   hold one gets a name as a whole; its arms are rewritten the same way, each on its own.
   Anonymous functions are their own functions: their bodies are rewritten apart.

   The new variables are named with numbers, which no Vex name can be. *)

(* Whether the function can leave or pause while it works e out: e holds a try, an await or
   a return, outside any anonymous function. *)
let can_leave =
  holds (fun e ->
    match e.desc with
    | Try _ | Await _ -> true
    | Match (_, arms) ->
        List.exists (fun (a : arm) -> match a.body with Block ss -> List.exists (function Return _ -> true | _ -> false) ss | Value _ -> false) arms
    | _ -> false)

(* Whether e holds an await, outside any anonymous function. *)
let has_await = holds (fun e -> match e.desc with Await _ -> true | _ -> false)

(* Whether evaluating e may run code: a call of any kind, or a match. *)
let rec runs_code e =
  match e.desc with
  | Int _ | Float _ | Decimal_lit _ | Symbol_lit _ | Bytes_lit _ | Nothing_value | Text _ | Var _ | Empty | Lambda _ -> false
  | Field _ | Boxed _ | Widened _ | Variant _ | List_lit _ -> List.exists runs_code (parts e)
  | _ -> true

(* Below, [names] counts the variables named so far. *)

(* A variable holding e, and the statement that declares it. *)
let name_value names e =
  incr names;
  let n = string_of_int !names in
  ([ Variable (n, e.pos, e) ], { e with desc = Var n })

let rec lower_stmts names ss = List.concat_map (lower_stmt names) ss

and lower_stmt names s =
  let pre, e = lower_top names (value_of s) in
  pre @ [ with_value s e ]

(* The whole value of a statement, where a try, an await or a match may stay. *)
and lower_top names e =
  match e.desc with
  | Try inner ->
      let pre, inner = lower_await names inner in
      (* try match { ... try ... }: the match is named first. try await stays. *)
      let pre, inner =
        if (match inner.desc with Await _ -> false | _ -> can_leave inner) then
          let pre2, v = name_value names inner in
          (pre @ pre2, v)
        else (pre, inner)
      in
      (pre, { e with desc = Try inner })
  | Again inner ->
      let pre, inner = lower_await names inner in
      (pre, { e with desc = Again inner })
  | _ -> lower_await names e

(* An await kept at the top of its statement: the call's operands are named when they wait. *)
and lower_await names e =
  match e.desc with
  | Await (Async_call call) ->
      let pre, call = lower names call in
      (pre, { e with desc = Await (Async_call call) })
  | Await _ -> lower_parts names e
  | _ -> lower names e

(* A value inside a statement: the statements to run first, and what is left of it, which
   holds none outside the arms of a match. *)
and lower names e =
  if not (can_leave e) then ([], lower_lambdas names e)
  else
    match e.desc with
    | Try _ ->
        let pre, e = lower_top names e in
        let pre2, v = name_value names e in
        (pre @ pre2, v)
    | Await _ | Again _ -> lower_top names e
    (* The call's operands run before the task starts; the call itself is not awaited. *)
    | Spawn call ->
        let pre, call = lower names call in
        (pre, { e with desc = Spawn call })
    | Match (_, arms) -> (
        match lower_operands names (parts e) with
        | pre, [ x ] -> (pre, { e with desc = Match (x, List.map (lower_arm names) arms) })
        | _ -> assert false)
    | _ -> lower_parts names e

and lower_parts names e =
  let pre, parts = lower_operands names (parts e) in
  (pre, with_parts e parts)

(* Values evaluated in written order, like the arguments of a call. Those before the last
   one that can leave are named when they run code, so they still run first; that one is
   named when it still can, in the arms of a match. *)
and lower_operands names es =
  let last = List.fold_left max (-1) (List.mapi (fun i e -> if can_leave e then i else -1) es) in
  let lowered =
    List.mapi
      (fun i e ->
        if i > last || (i < last && not (runs_code e)) then ([], lower_lambdas names e)
        else
          let pre, e = lower names e in
          if if i < last then runs_code e else can_leave e then
            let pre2, v = name_value names e in
            (pre @ pre2, v)
          else (pre, e))
      es
  in
  (List.concat_map fst lowered, List.map snd lowered)

and lower_arm names (a : arm) =
  let body =
    match a.body with
    | Value e when can_leave e -> Block (lower_stmt names (Yield e))
    | Value e -> Value (lower_lambdas names e)
    | Block ss -> Block (lower_stmts names ss)
  in
  { a with body }

(* e with the bodies of the anonymous functions inside it rewritten: each is a function of
   its own. *)
and lower_lambdas names e =
  match e.desc with
  | Lambda l -> { e with desc = Lambda { l with l_body = lower_stmts names l.l_body } }
  | Match (x, arms) ->
      let x = lower_lambdas names x in
      { e with desc = Match (x, List.map (map_arm (lower_lambdas names)) arms) }
  | _ -> ( match parts e with [] -> e | parts -> with_parts e (List.map (lower_lambdas names) parts))

(* Whether every try, await and match that returns, in a rewritten body, is the whole value
   of its statement. *)
let rec tries_on_top stmts =
  let plain e = not (can_leave e) in
  let awaited e = match e.desc with Await _ -> List.for_all plain (parts e) | _ -> plain e in
  List.for_all
    (fun s ->
      let e = value_of s in
      match e.desc with
      | Try inner | Again inner -> awaited inner
      | Match (x, arms) -> plain x && List.for_all (fun (a : arm) -> match a.body with Value e -> plain e | Block ss -> tries_on_top ss) arms
      | _ -> awaited e)
    stmts

(* A body, rewritten. *)
let lowered names body =
  let body = lower_stmts names body in
  if not (tries_on_top body) then failwith "vexc: a way out was left inside a statement";
  body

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
      | Match (x, arms) -> List.fold_left (fun acc a -> Paths.union acc (paths_of_arm a)) (paths_of x) arms
      | Text parts -> Paths.of_list (List.filter_map (function Shown x -> path_of x | Lit _ -> None) parts)
      | Call_variable (n, _, _) -> Paths.add [ n ] (paths_of_all (parts e))
      | _ -> paths_of_all (parts e))

and paths_of_all es = List.fold_left (fun acc e -> Paths.union acc (paths_of e)) Paths.empty es
and paths_of_arm a = paths_of_all (values_of_arm a)

(* Whether statements hold a return again, which goes around their function like a loop. *)
let runs_again (ss : stmt list) =
  List.exists (fun s -> holds (fun e -> match e.desc with Again _ -> true | _ -> false) (value_of s)) ss

(* e with its last uses marked, [after] being the paths read after it. *)
let rec mark_expr (after : Paths.t) (e : expr) : expr =
  let rec starts p q = match (p, q) with [], _ -> true | x :: p, y :: q -> x = y && starts p q | _ -> false in
  (* The paths inside p come right after it in the set, which is sorted; those holding p are
     p without its last fields. *)
  let read_after p =
    let rec held = function [] -> false | _ :: up as q -> Paths.mem (List.rev q) after || held up in
    held (List.rev p) || match Paths.find_first_opt (fun q -> compare q p >= 0) after with Some q -> starts p q | None -> false
  in
  match path_of e with
  | Some p -> { e with last_use = not (read_after p) }
  | None -> (
      match e.desc with
      | Match (x, arms) ->
          let x = mark_expr (List.fold_left (fun acc a -> Paths.union acc (paths_of_arm a)) after arms) x in
          let arm (a : arm) = { a with body = (match a.body with Value e -> Value (mark_expr after e) | Block ss -> Block (mark_stmts after ss)) } in
          { e with desc = Match (x, List.map arm arms) }
      | _ ->
          (* What each part reads counts as read after the others. It is taken out of what they
             all read, unless another one reads it too: a list written in the code may have
             thousands of items, and adding up the others for each would take too long. *)
          let parts = List.map (fun x -> (x, paths_of x)) (parts e) in
          let all, twice =
            List.fold_left
              (fun (all, twice) (_, read) -> (Paths.union all read, Paths.union twice (Paths.inter all read)))
              (after, Paths.empty) parts
          in
          let others read = Paths.fold (fun p all -> if Paths.mem p twice then all else Paths.remove p all) read all in
          with_parts e (List.map (fun (x, read) -> mark_expr (others read) x) parts))

(* The statements of a block, from the last one. A return leaves the function: nothing is
   read after it. *)
and mark_stmts after ss : stmt list =
  let mark (after, marked) s =
    let e = value_of s in
    let after = match s with Return _ -> Paths.empty | _ -> after in
    (Paths.union after (paths_of e), with_value s (mark_expr after e) :: marked)
  in
  snd (List.fold_left mark (after, []) (List.rev ss))

(* ---------- The C runtime ----------

   Every C function a program can need, whatever its own types are, is in a file of
   src/runtime, one for each subject. vexc holds them: src/build.ml makes them the texts of
   the module Runtime, where Runtime.maps is maps.c, without the comment and the #include it
   starts with. generate writes them in the order below, after the types of the program,
   then only_used keeps what the program needs. Each file includes the one before it in this
   order, so that a C compiler and an editor can read it: see src/runtime/check. *)

let runtime_before_loop =
  String.concat ""
    Runtime.[
      declared; output; numbers; texts; bytes; sha256; base64; paths; files; directories; lines; input; writers; quantities; conversions;
      decimals; random; decimal_sums; maps; decimal_division; out_of_memory; number_texts; memory; frames; clock; dates; timezones;
    ]

(* The event loop, in the two forms generate chooses from: a program that never has a second
   task needs neither the lists of tasks nor what tells which one goes on, so it gets
   Runtime.one_task instead. gives_turns: it has loops that give the others a turn. *)
let several_tasks_runtime ~gives_turns =
  String.concat "" Runtime.[ tasks; waiting; spawn; (if gives_turns then turns else ""); channels; loop ]

let runtime_after_loop = String.concat "" Runtime.[ process; join; assertions; concat ]

(* Only in programs that can use TLS, since its C asks for OpenSSL: see needs_openssl. *)
let tls_runtime = Runtime.tls ^ Runtime.tls_tasks

(* Only in programs that use them, as is Runtime.symbols and Runtime.json. *)
let http_runtime = String.concat "" Runtime.[ http; http_bodies; http_server; host_lookup; connecting; http_client ]

let websocket_runtime =
  String.concat ""
    Runtime.[ websocket; websocket_handshake; websocket_frames; websocket_pump; websocket_calls; websocket_rooms; websocket_server; websocket_client ]

let tcp_runtime = Runtime.tcp

(* ---------- Only the C that is used ----------

   The runtime has everything a program can ask for, and a small program asks for little. A
   C compiler drops what is not used, but only once it has read it, and without optimizing
   (vexc --quick) not even then. So the C written is cut into its pieces, a function, a
   type, a variable, a macro, each with the comment above it, and those that main needs,
   directly or not, are kept, in the same order.

   A piece is known by the names it declares, and needs every name it holds, wherever it is:
   too much is kept rather than too little. Names in comments and texts do not count. For
   this to work, the runtime follows a few rules, which a C compiler checks at once, since a
   missing piece does not compile:
   - no name is built by a macro (with ##): a macro writing a function is given its name,
     first, like VEX_QUANTITY(vex_Duration_of, ...);
   - outside functions, #if ... #endif is always kept whole, so it only holds what every
     program can have, like the headers. *)

(* The end of the C token at i, which is not a space: a comment, a text or a character, a
   name or a number, or one character. *)
let c_token_end (c : string) i =
  let n = String.length c in
  let rec after_name i = if i < n && (match String.unsafe_get c i with 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true | _ -> false) then after_name (i + 1) else i in
  let rec after_quote q i = if i >= n then n else if c.[i] = '\\' then after_quote q (i + 2) else if c.[i] = q then i + 1 else after_quote q (i + 1) in
  let rec after_comment i = if i + 1 >= n then n else if c.[i] = '*' && c.[i + 1] = '/' then i + 2 else after_comment (i + 1) in
  match c.[i] with
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> after_name i
  | ('"' | '\'') as q -> after_quote q (i + 1)
  | '/' when i + 1 < n && c.[i + 1] = '*' -> after_comment (i + 2)
  | _ -> i + 1

let is_c_name c i = match c.[i] with 'a' .. 'z' | 'A' .. 'Z' | '_' -> true | _ -> false

(* Every name c holds between two places. *)
let each_c_name (c : string) from until f =
  let rec go i =
    if i < until then
      if c.[i] = ' ' || c.[i] = '\n' then go (i + 1)
      else begin
        let e = c_token_end c i in
        if is_c_name c i then f (String.sub c i (e - i));
        go e
      end
  in
  go from

(* Cuts c into pieces: [piece from until always names] is told where each one is, whether it
   is always kept, and the names it declares. *)
let each_c_piece (c : string) piece =
  let n = String.length c in
  let rec skip_spaces i = if i < n && (c.[i] = ' ' || c.[i] = '\n') then skip_spaces (i + 1) else i in
  let rec skip i = let i = skip_spaces i in if i + 1 < n && c.[i] = '/' && c.[i + 1] = '*' then skip (c_token_end c i) else i in
  let word i = if i < n && is_c_name c i then String.sub c i (c_token_end c i - i) else "" in
  (* The end of a line that starts with #: of several when they end with a backslash, or when
     a comment goes on. *)
  let rec line_end i =
    if i >= n then n
    else
      match c.[i] with
      | '\n' -> i + 1
      | '\\' -> line_end (i + 2)
      | ' ' -> line_end (i + 1)
      | _ -> line_end (c_token_end c i)
  in
  (* A piece ending at i takes the rest of its line when it is only a comment. *)
  let rec rest_of_line i =
    if i >= n then n
    else
      match c.[i] with
      | ' ' -> rest_of_line (i + 1)
      | '\n' -> i + 1
      | '/' when i + 1 < n && c.[i + 1] = '*' -> rest_of_line (c_token_end c i)
      | _ -> i
  in
  (* The end of the #if whose next line is at i. *)
  let rec endif depth i =
    let e = line_end i in
    match if i < n && c.[i] = '#' then word (i + 1) else "" with
    | "if" | "ifdef" | "ifndef" -> endif (depth + 1) e
    | "endif" -> if depth = 0 then e else endif (depth - 1) e
    | _ -> if e >= n then n else endif depth e
  in
  (* A declaration, from its first token at i. Its names are those right before one of
     = , ; [ ( or the { of a struct, outside any parentheses and braces; the name of a
     pointer to a function, after its star; and between the braces of an enum, each one
     before , = or }. *)
  let declaration start i =
    let names = ref [] in
    let enum = ref false and body = ref false and value = ref false in
    let rec go i ~braces ~parens ~last ~last_end =
      let i = skip i in
      if i >= n then n
      else begin
        let e = c_token_end c i in
        let next = go e ~last:i ~last_end:e in
        let declares () =
          if (not !value) && last >= 0 && is_c_name c last then begin
            let name = String.sub c last (last_end - last) in
            (* struct and enum are no names: a type without one is named after its braces. *)
            if not (List.mem name [ "__attribute__"; "struct"; "enum"; "union" ]) then names := name :: !names
          end
        in
        let outside = braces = 0 && parens = 0 in
        let listed = !enum && braces = 1 && parens = 0 in
        match c.[i] with
        | '(' ->
            if outside then begin
              let j = skip e in
              if j < n && c.[j] = '*' then names := word (skip (j + 1)) :: !names else declares ()
            end;
            next ~braces ~parens:(parens + 1)
        | ')' -> next ~braces ~parens:(parens - 1)
        | '{' ->
            if outside then begin
              body := last >= 0 && c.[last] = ')' && not !value;
              if not !body then declares ()
            end;
            next ~braces:(braces + 1) ~parens
        | '}' ->
            if listed then (declares (); value := false);
            if braces = 1 && parens = 0 && !body then e else next ~braces:(braces - 1) ~parens
        | ('=' | ',' | ';' | '[') as mark when outside || listed ->
            declares ();
            if mark = '=' then value := true else if mark = ',' then value := false;
            if mark = ';' && outside then e else next ~braces ~parens
        | _ ->
            if outside && word i = "enum" then enum := true;
            next ~braces ~parens
      end
    in
    let until = rest_of_line (go i ~braces:0 ~parens:0 ~last:(-1) ~last_end:(-1)) in
    piece start until false !names;
    until
  in
  (* A macro writing a function, whose name comes first: its call ends with its ")". *)
  let macro_call start i =
    let rec close depth i =
      let i = skip i in
      let e = c_token_end c i in
      match c.[i] with '(' -> close (depth + 1) e | ')' -> if depth = 1 then e else close (depth - 1) e | _ -> close depth e
    in
    let until = rest_of_line (close 0 (c_token_end c i)) in
    piece start until false [ word (skip (c_token_end c i + 1)) ];
    until
  in
  let rec go start =
    let i = skip start in
    if i >= n then piece start n true []
    else
      go
        (if c.[i] = '#' then begin
           let e = line_end i in
           match word (i + 1) with
           | "define" ->
               piece start e false [ word (skip (i + 8)) ];
               e
           | "if" | "ifdef" | "ifndef" ->
               let e = endif 0 e in
               piece start e true [];
               e
           | _ ->
               piece start e true [];
               e
         end
         else
           let first = word i in
           let e = i + String.length first in
           if first <> "" && String.uppercase_ascii first = first && e < n && c.[e] = '(' then macro_call start i else declaration start i)
  in
  go 0

let only_used (c : string) : string =
  let pieces = ref [] and count = ref 0 in
  let declared : (string, int) Hashtbl.t = Hashtbl.create 1024 in
  let wanted = Queue.create () in
  each_c_piece c (fun from until always names ->
      if always then Queue.add !count wanted;
      List.iter (fun name -> Hashtbl.add declared name !count) names;
      pieces := (from, until) :: !pieces;
      incr count);
  let pieces = Array.of_list (List.rev !pieces) in
  let kept = Array.make (Array.length pieces) false in
  let want name =
    match Hashtbl.find_all declared name with
    | [] -> ()
    | l ->
        List.iter (fun p -> Queue.add p wanted) l;
        (* Asked once: the next time, there is nothing left to do. *)
        List.iter (fun _ -> Hashtbl.remove declared name) l
  in
  want "main";
  while not (Queue.is_empty wanted) do
    let p = Queue.pop wanted in
    if not kept.(p) then begin
      kept.(p) <- true;
      let from, until = pieces.(p) in
      each_c_name c from until want
    end
  done;
  let out = Buffer.create (String.length c / 2) in
  Array.iteri (fun p (from, until) -> if kept.(p) then Buffer.add_substring out c from (until - from)) pieces;
  Buffer.contents out

(* ---------- What a frame holds ----------

   An async function is left at many places: each await, where the program may be stopped,
   each try, each return. Its frame holds other values at each, and writing their releases
   there would make C that grows with the places times the values: most of the C of a long
   function. So the values a frame can hold are numbered, its places too, and one C
   function, vex_R_<name>(F, place), releases what a place holds, looked up in a table with
   a bit for each value. Its places are 0, its start, then each resume point, by the number
   the frame's state has there, and the ways out, which take numbers between them. *)
module Held_values = Map.Make (struct
  type t = int list

  let compare = List.compare Int.compare
end)

type frame = {
  mutable frame_fields : (string * string) list;  (* its variables, a C type and a name each, the last one first *)
  taken : (string, unit) Hashtbl.t;  (* their names *)
  mutable points : int;  (* the places numbered so far, after 0 *)
  releaser : string;  (* the C function: vex_R_<name> *)
  numbers : (string, int) Hashtbl.t;  (* the number of each value, known by its C name *)
  mutable values : (int * int * string) list;  (* each with how deep its block is, its number and the C code releasing it *)
  mutable known : int Held_values.t;  (* a place holding exactly these values *)
  mutable places : (int * int list) list;  (* what each place holds, the last one first *)
  mutable extras : (int * string) list;  (* what the C code of a resume point holds besides, as its releases *)
  mutable at_start : int list;  (* the parameters, which is also what a round of return again holds *)
  mutable fails : bool;  (* whether a try leaves it *)
}

let new_frame releaser =
  {
    frame_fields = [];
    taken = Hashtbl.create 16;
    points = 0;
    releaser;
    numbers = Hashtbl.create 16;
    values = [];
    known = Held_values.empty;
    places = [];
    extras = [];
    at_start = [];
    fails = false;
  }

let held_number frame depth name release =
  match Hashtbl.find_opt frame.numbers name with
  | Some n -> n
  | None ->
      let n = Hashtbl.length frame.numbers in
      Hashtbl.add frame.numbers name n;
      frame.values <- (depth, n, release ()) :: frame.values;
      n

let next_point frame =
  frame.points <- frame.points + 1;
  frame.points

let new_place frame place values =
  if not (Held_values.mem values frame.known) then frame.known <- Held_values.add values place frame.known;
  frame.places <- (place, values) :: frame.places

(* The C function releasing what a frame holds at a place. Values are released in the order
   a plain function releases them: those of the innermost block first, and in a block, the
   oldest first. Two blocks as deep as each other never hold values at the same time. *)
let frame_releaser frame frame_t =
  if frame.values = [] then ""
  else begin
    let values = List.sort (fun (d, n, _) (e, m, _) -> if d <> e then compare e d else compare n m) frame.values in
    let count = List.length values in
    let bit_of = Array.make count 0 in
    List.iteri (fun bit (_, n, _) -> bit_of.(n) <- bit) values;
    let words = (count + 63) / 64 in
    let row (_, numbers) =
      let row = Array.make words 0L in
      List.iter
        (fun n ->
          let bit = bit_of.(n) in
          row.(bit / 64) <- Int64.logor row.(bit / 64) (Int64.shift_left 1L (bit mod 64)))
        numbers;
      let hex = String.concat ", " (Array.to_list (Array.map (sprintf "0x%Lx") row)) in
      if words = 1 then hex else "{ " ^ hex ^ " }"
    in
    let rows = List.map row (List.sort (fun (a, _) (b, _) -> compare a b) frame.places) in
    let bits = if count <= 8 then 8 else if count <= 16 then 16 else if count <= 32 then 32 else 64 in
    let tests =
      List.mapi
        (fun bit (_, _, code) ->
          sprintf "  if (%s & UINT%d_C(0x%Lx)) %s\n"
            (if words = 1 then "held" else sprintf "held[%d]" (bit / 64))
            bits
            (Int64.shift_left 1L (bit mod 64))
            (String.trim code))
        values
    in
    sprintf "\n/* What the frame holds at each of its places, a bit each, is released. */\nstatic void %s(%s *F, int place) {\n  static const uint%d_t places[]%s = { %s };\n  const uint%d_t %s = places[place];\n%s}\n"
      frame.releaser frame_t bits
      (if words = 1 then "" else sprintf "[%d]" words)
      (String.concat ", " rows) bits
      (if words = 1 then "held" else "*held")
      (String.concat "" tests)
  end

(* ---------- What the code generator shares ----------

   The code generator is made of functions, in the sections below, each about one subject:
   the types, comparing and showing, sharing and releasing, JSON, then a function's values,
   calls, matches, statements and pauses, and at last the whole program. They share two
   records: an [output] for what lasts as long as the program is written, and a [writing]
   for the C function being written. Each C function starts with a new [writing], and what
   is written differently for a while, like an arm or a loop, with a copy of the one around
   it: nothing ever has to be put back. *)

type output = {
  c : checked;
  u : unions;
  all_kinds : string list;  (* the errors that hold no other, by their number, from 1 *)
  keepers : (string * (string * pos) list) list;  (* the types a contract's value can be of, each with its contracts: see type_id *)
  structs : Buffer.t;  (* the C written so far: the types, *)
  prototypes : Buffer.t;  (* the declarations of functions, *)
  bodies : Buffer.t;  (* and the functions *)
  mutable temporaries : int;  (* the C variables named so far: see fresh_name *)
  mutable spawned : int;  (* the functions made for a spawn of a built-in call: vex_spawned_<n> *)
  names : int ref;  (* the variables named so far for a way out or an await: see name_value *)
  generic : (string, stmt list) Hashtbl.t;  (* the bodies of generic functions, rewritten once for all their instances: see body_of *)
  written : (string, unit) Hashtbl.t;  (* the types and functions written once: see first_time *)
  later : ty Queue.t;  (* the types waiting for the one being written: see need *)
  instances : (func * (string * ty) list * string) Queue.t;  (* generic functions to write: what each type parameter stands for, and the C name *)
  has_tasks : bool Lazy.t;  (* whether the program can have more than one task at once: see starts_task *)
}

(* Whether the program imports WebSockets: the types they give and take are only there then. *)
let imports_sockets (u : unions) = Hashtbl.mem u.types "WebSocketClose"

(* The same for Tcp. *)
let imports_tcp (u : unions) = Hashtbl.mem u.types "Tcp"

(* Whether e starts another task, or an anonymous function in it does: only spawn and a
   server do, and opening a WebSocket, which has_tasks knows by its import. It knows Tcp the
   same way: tasks that send wait for their turn like on a channel. *)
let rec starts_task (e : expr) =
  holds
    (fun e ->
      match e.desc with
      | Spawn _ | Method ({ ty = T_http_server; _ }, "serve", _) -> true
      | Lambda l -> List.exists (fun s -> starts_task (value_of s)) l.l_body
      | _ -> false)
    e

let new_output (c : checked) =
  let prog = c.prog in
  {
    c;
    u = c.u;
    (* Built-in ones, then declared ones. *)
    all_kinds = error_types @ List.filter_map (fun d -> if is_error_decl d then Some d.tdname else None) prog.types;
    keepers =
      List.map (fun (d : type_decl) -> (d.tdname, d.implements)) prog.types
      @ List.filter_map (fun (d : union_decl) -> if d.variants <> [] then Some (d.uname, d.uimplements) else None) prog.unions;
    structs = Buffer.create 4096;
    prototypes = Buffer.create 4096;
    bodies = Buffer.create 16384;
    temporaries = 0;
    spawned = 0;
    names = ref 0;
    generic = Hashtbl.create 8;
    written = Hashtbl.create 64;
    later = Queue.create ();
    instances = Queue.create ();
    has_tasks =
      lazy
        (let start = List.exists (fun s -> starts_task (value_of s)) in
         imports_sockets c.u || imports_tcp c.u || start c.main || List.exists (fun (f : func) -> start f.steps) c.funcs);
  }

(* Whether this name is asked for the first time: what it names is then to be written. *)
let first_time out name =
  let first = not (Hashtbl.mem out.written name) in
  if first then Hashtbl.add out.written name ();
  first

(* What out.written says of a timezone the program names: see timezones_c. *)
let timezone_used variant = "timezone " ^ variant

(* A C variable no other has the name of. *)
let fresh_name out =
  out.temporaries <- out.temporaries + 1;
  sprintf "vex_t%d" out.temporaries

(* A C function written the first time its name is asked for. *)
let once out name write = if first_time out name then write ()

(* Writes a C function: its declaration, then what body gives, after the functions it asks
   for meanwhile. *)
let c_function out signature body =
  bprintf out.prototypes "%s;\n" signature;
  let body = body () in
  bprintf out.bodies "\n%s {\n%s}\n" signature body

(* ---------- The C types ----------

   From here to JSON, a type is always a real one: in generic code, its type parameters were
   replaced by what they stand for (see sub). One left would stop vexc, in mangle. *)

(* A contract's value, or a union's, knows the type it really is by this number: its place
   among the declared types, then the unions of variants, from 1. *)
let type_id out n =
  let rec go i = function [] -> assert false | (k, _) :: rest -> if k = n then i else go (i + 1) rest in
  go 1 out.keepers

(* The type with this name, which has no type parameters. *)
let named_type out n = resolve out.u { tname = n; targs = []; tpos = no_pos; tfunc = None }

(* The types a union's or a contract's value can be of, each with its name. *)
let members out t =
  match t with
  | T_oneof (n, args) -> List.map (function (T_user (l, _) | T_enum l) as t -> (l, t) | _ -> assert false) (joined_by out.u n args)
  | T_contract n ->
      List.filter_map (fun (k, implements) -> if List.mem_assoc n implements then Some (k, named_type out k) else None) out.keepers
  | _ -> []

(* The C type of t, once those of the values kept inside its own are written. A type
   only behind a pointer waits until t's is written, since it can hold a t: type Person {
   houses: List<House> } and type House { owner: Person }. *)
let rec need out t =
  define out t;
  while not (Queue.is_empty out.later) do define out (Queue.pop out.later) done
and behind_pointer out t = Queue.push t out.later
and define out t =
  match t with
  | (T_user (n, []) | T_error n) when Hashtbl.mem out.u.types n && params_of out.u n <> [] -> ()
  | (T_user (n, _) | T_error n)
    when Hashtbl.mem out.u.types n && first_time out ("type " ^ (match t with T_user _ -> mangle t | _ -> n)) ->
      let fields = match t with T_user (_, args) -> fields_of_t out.u n args | _ -> Hashtbl.find out.u.fields_of n in
      List.iter (fun (_, ft) -> define out ft) fields;
      let members =
        if fields = [] then "char vex_empty; "
        else String.concat "" (List.map (fun (f, ft) -> sprintf "%s f_%s; " (c_type ft) f) fields)
      in
      let name = match t with T_user _ -> c_type t | _ -> "vex_P_" ^ n in
      bprintf out.structs "typedef struct %s { %s} %s;\n" name members name
  | T_result (v, e) when first_time out (mangle t) ->
      define out v;
      (* A declared error's fields are behind a pointer. *)
      behind_pointer out e;
      bprintf out.structs "typedef struct %s { int ok; %s value; %s error; } %s;\n" (mangle t) (c_type v) (c_type e)
        (mangle t)
  | T_async t -> define out t
  | T_task t -> define out t
  | T_channel t | T_sender t -> behind_pointer out t; behind_pointer out (T_maybe t)
  (* A number and its unit, and its total in the smallest unit: a tag is the unit's place
     from 1. *)
  | (T_duration | T_file_size) when first_time out (mangle t) ->
      let n = mangle t in
      define out (T_enum (n ^ "Unit"));
      bprintf out.structs "typedef struct { int64_t f_value; vex_E_%sUnit f_unit; } %s;\n" n (c_type t);
      bprintf out.structs "__attribute__((unused)) static const int64_t vex_%s_units[] = { 0%s };\n" n
        (String.concat "" (List.map (fun (_, u) -> sprintf ", %LdLL" u) (List.assoc n quantities)));
      bprintf out.structs "__attribute__((unused)) static int64_t vex_%s_total(%s a) { return a.f_value * vex_%s_units[a.f_unit.tag]; }\n" n (c_type t) n
  (* A test: its name, and its function with the values that function uses: run, or start when
     it is async. *)
  | T_test when first_time out (c_type t) ->
      define out (T_result (T_nothing, T_error "AssertionError"));
      bprintf out.structs
        "typedef struct { const char *name; Result_Nothing_Error (*run)(void *); void *env; vex_Frame *(*start)(void *); } %s;\n" (c_type t)
  (* An enumerable: the variant's tag, its place from 1. *)
  | T_enum _ when first_time out ("enum " ^ mangle t) ->
      bprintf out.structs "typedef struct { int tag; } %s;\n" (c_type t)
  (* A union of types: the number of the type the value is, and the value behind a pointer. *)
  | T_oneof (n, args) when first_time out ("oneof " ^ mangle t) ->
      bprintf out.structs "typedef struct { int type; void *value; } %s;\n" (c_type t);
      (* The types of the program that are not generic are all written: see common_types. *)
      List.iter (function T_user (_, _ :: _) as t -> behind_pointer out t | _ -> ()) (joined_by out.u n args)
  (* A contract's value: the number of its type, and the value itself behind a pointer. *)
  | T_contract n when first_time out ("contract " ^ n) ->
      bprintf out.structs "typedef struct { int type; void *value; } vex_C_%s;\n" n
  (* A Maybe points to its value, or is NULL: a type can hold a Maybe of itself. *)
  | T_maybe item when first_time out (mangle t) ->
      bprintf out.structs "typedef struct { void *value; } %s;\n" (c_type t);
      behind_pointer out item
  (* A secret always points to its value, so even a number is in a block that vex_free wipes. *)
  | T_secret item when first_time out (mangle t) ->
      bprintf out.structs "typedef struct { void *value; } %s;\n" (c_type t);
      behind_pointer out item
  (* A field's function: a C function, and the values it was created among. The types it
     takes and gives are only named here: type Step { next: function (step: Step): Step } *)
  | T_func (is_async, params, ret) when first_time out (mangle t) ->
      List.iter
        (fun p ->
          match p with
          | T_user _ | T_result _ | T_entry _ ->
              bprintf out.structs "typedef struct %s %s;\n" (c_type p) (c_type p);
              behind_pointer out p
          | T_error _ -> behind_pointer out p
          | p -> define out p)
        (ret :: List.map snd params);
      bprintf out.structs "typedef struct { %s (*fn)(void *%s); void *env; } %s;\n"
        (if is_async then "vex_Frame *" else c_type ret)
        (String.concat "" (List.map (fun (_, p) -> ", " ^ c_type p) params))
        (c_type t)
  (* items is untyped, so a type can hold a list of itself: type Node { children: List<Node> } *)
  | T_list item when first_time out (mangle t) ->
      bprintf out.structs "typedef struct { int64_t length; void *items; } %s;\n" (c_type t);
      behind_pointer out item
  | T_map (k, v) when first_time out (mangle t) ->
      behind_pointer out k;
      behind_pointer out v
  | T_set item when first_time out (mangle t) ->
      behind_pointer out item
  | T_entry (k, v) when first_time out (mangle t) ->
      define out k;
      define out v;
      bprintf out.structs "typedef struct %s { %s f_key; %s f_value; } %s;\n" (c_type t) (c_type k) (c_type v) (c_type t)
  | _ -> ()

(* The frame's type of an async function giving t starts like this: the result after the
   frame, so the caller takes it out whatever function it called. *)
let async_view out t =
  need out t;
  let n = "vex_A_" ^ mangle t in
  if first_time out n then bprintf out.structs "typedef struct { vex_Frame frame; %s result; } %s;\n" (c_type t) n;
  n

let output_result = T_result (T_nothing, T_union "OutputError")

(* The types the runtime names, then the declared ones that are not generic. *)
let common_types out =
  (* The runtime declares it itself. *)
  ignore (first_time out "vex_A_ExitCode");
  List.iter (need out)
    [
      output_result;
      T_result (T_integer, T_error "OverflowError");
      T_enum "Rounding";
      T_enum "IntegerFormat";
      T_enum "ByteOrder";
      T_enum "Base64Format";
      T_list T_string;
      T_result (T_symbol, T_error "ConversionError");
      T_result (T_bytes, T_error "ConversionError");
      T_list T_test;
      T_result (T_maybe T_string, T_union "InputError");
      T_result (T_duration, T_union "DurationError");
      T_result (T_file_size, T_union "FileSizeError");
      (* Dates and times known only while running: Date(...) then gives a Result. *)
      T_result (t_date, T_error "InvalidDateError");
      T_result (t_time, T_error "InvalidTimeError");
      T_result (t_period, T_error "NegativePeriodError");
      (* What the HTTP runtime uses, in every program: it is only there when it is used. *)
      T_enum "HttpMethod";
      T_enum "HttpStatus";
      T_enum "HttpHeader";
      T_func (true, [ ("request", T_http_request) ], T_http_response);
      T_result (T_http_response, T_union "HttpError");
      T_result (T_http_request, T_error "InvalidHeaderError");
      T_result (T_string, T_error "NotUtf8TextError");
      (* The same for TLS. *)
      T_result (T_tls, T_error "InvalidCertificateError");
    ];
  let sockets = imports_sockets out.u and tcp = imports_tcp out.u in
  let there t = if t = T_web_socket || t = T_web_socket_room then sockets else if t = tcp_client || t = T_tcp_connection then tcp else true in
  List.iter (fun (t, _, _, r) -> if there t then need out r) methods;
  if sockets then List.iter (need out) [ websocket_handler; room_on_message; T_list T_web_socket ];
  List.iter (fun d -> if d.tparams_decl = [] then need out (named_type out d.tdname)) out.c.prog.types

(* ---------- Comparing values and showing them ---------- *)

(* An expression comparing two C values of type t. *)
let rec eq out t a b =
  match t with
  | T_integer | T_float -> sprintf "(%s == %s)" a b
  | T_instant -> sprintf "vex_Instant_equals(%s, %s)" a b
  | T_duration -> sprintf "vex_Duration_equals(%s, %s)" a b
  | T_decimal -> sprintf "(vex_decimal_compare(%s, %s) == 0)" a b
  | T_string | T_symbol -> sprintf "(strcmp(%s, %s) == 0)" a b
  | T_bytes -> sprintf "vex_Bytes_equals(%s, %s)" a b
  | T_boolean | T_nothing -> sprintf "((!%s) == (!%s))" a b
  | t -> sprintf "%s(%s, %s)" (eq_fn out t) a b

(* The C function comparing two values of type t. *)
and eq_fn out t =
  let name = "vex_eq_" ^ mangle t and ct = c_type t in
  once out name (fun () ->
    need out t;
    c_function out (sprintf "static int %s(%s a, %s b)" name ct ct) @@ fun () ->
    match t with
    | T_enum _ -> "  return a.tag == b.tag;\n"
    | T_oneof _ ->
        let cases =
          List.map
            (fun (l, lt) ->
              sprintf "  case %d: return %s;\n" (type_id out l)
                (eq out lt (sprintf "*(%s *)a.value" (c_type lt)) (sprintf "*(%s *)b.value" (c_type lt))))
            (members out t)
        in
        sprintf "  if (a.type != b.type) return 0;\n  switch (a.type) {\n%s  }\n  return 0;\n" (String.concat "" cases)
    | T_user (n, args) ->
        let fs = fields_of_t out.u n args in
        sprintf "  (void)a; (void)b;\n  return %s;\n"
          (String.concat " && " ("1" :: List.map (fun (f, ft) -> eq out ft ("a.f_" ^ f) ("b.f_" ^ f)) fs))
    | T_list i ->
        sprintf
          "  if (a.length != b.length) return 0;\n  for (int64_t i = 0; i < a.length; i++)\n    if (!%s) return 0;\n  return 1;\n"
          (eq out i (sprintf "((%s *)a.items)[i]" (c_type i)) (sprintf "((%s *)b.items)[i]" (c_type i)))
    | T_map (k, v) ->
        let hash, equals = map_key_fns k in
        sprintf
          "  if (a.length != b.length) return 0;\n  for (int64_t i = 0; i < a.length; i++) {\n    int64_t j = vex_map_find(b, (%s *)a.keys + i, sizeof(%s), %s, %s);\n    if (j < 0 || !%s) return 0;\n  }\n  return 1;\n"
          (c_type k) (c_type k) hash equals
          (eq out v (sprintf "((%s *)a.values)[i]" (c_type v)) (sprintf "((%s *)b.values)[j]" (c_type v)))
    | T_set t ->
        let hash, equals = map_key_fns t in
        sprintf
          "  if (a.length != b.length) return 0;\n  for (int64_t i = 0; i < a.length; i++)\n    if (vex_map_find(b, (%s *)a.keys + i, sizeof(%s), %s, %s) < 0) return 0;\n  return 1;\n"
          (c_type t) (c_type t) hash equals
    | T_entry (k, v) -> sprintf "  return %s && %s;\n" (eq out k "a.f_key" "b.f_key") (eq out v "a.f_value" "b.f_value")
    | T_maybe i ->
        sprintf "  if (!a.value || !b.value) return !a.value && !b.value;\n  return %s;\n"
          (eq out i (sprintf "*(%s *)a.value" (c_type i)) (sprintf "*(%s *)b.value" (c_type i)))
    | T_secret i -> sprintf "  return %s;\n" (same out i (sprintf "*(%s *)a.value" (c_type i)) (sprintf "*(%s *)b.value" (c_type i)))
    | _ -> assert false);
  name

(* The same for what a secret holds. It reads both to the end, also when their first parts
   differ, so the time it takes does not say where they do. It can say how long they are, like
   the length of a text, and which variant or type a value is. *)
and same out t a b =
  match t with
  | T_string | T_symbol -> sprintf "vex_same_texts(%s, %s)" a b
  | T_decimal -> sprintf "vex_same_decimals(%s, %s)" a b
  | T_secret _ | T_user _ | T_entry _ | T_list _ | T_maybe _ | T_oneof _ -> sprintf "%s(%s, %s)" (same_fn out t) a b
  (* Numbers and variants are compared at once, and Bytes are always read to the end. *)
  | _ -> eq out t a b

and same_fn out t =
  let name = "vex_same_" ^ mangle t and ct = c_type t in
  let held i = same out i (sprintf "*(%s *)a.value" (c_type i)) (sprintf "*(%s *)b.value" (c_type i)) in
  let all parts = sprintf "  (void)a; (void)b;\n  return %s;\n" (String.concat " & " ("1" :: parts)) in
  once out name (fun () ->
    need out t;
    c_function out (sprintf "static int %s(%s a, %s b)" name ct ct) @@ fun () ->
    match t with
    | T_secret i -> sprintf "  return %s;\n" (held i)
    | T_user (n, args) -> all (List.map (fun (f, ft) -> same out ft ("a.f_" ^ f) ("b.f_" ^ f)) (fields_of_t out.u n args))
    | T_entry (k, v) -> all [ same out k "a.f_key" "b.f_key"; same out v "a.f_value" "b.f_value" ]
    | T_list i ->
        let item l = sprintf "((%s *)%s.items)[i]" (c_type i) l in
        sprintf "  if (a.length != b.length) return 0;\n  int same = 1;\n  for (int64_t i = 0; i < a.length; i++) same &= %s;\n  return same;\n"
          (same out i (item "a") (item "b"))
    | T_maybe i -> sprintf "  if (!a.value || !b.value) return !a.value && !b.value;\n  return %s;\n" (held i)
    | T_oneof _ ->
        let case (l, lt) = sprintf "  case %d: return %s;\n" (type_id out l) (held lt) in
        sprintf "  if (a.type != b.type) return 0;\n  switch (a.type) {\n%s  }\n  return 0;\n" (String.concat "" (List.map case (members out t)))
    | _ -> assert false);
  name

(* A secret in the message of a failed Assert.equal, whatever it holds. *)
let shown_secret = "Secret(value = ...)"

(* An expression giving a C value of type t as Vex would write it. *)
let rec show out t x =
  match t with
  | T_integer -> sprintf "vex_integer_to_text(%s)" x
  | T_float -> sprintf "vex_float_to_text(%s)" x
  | T_decimal -> sprintf "vex_Decimal_to_string(%s)" x
  | T_string -> sprintf "vex_quoted(%s)" x
  | T_symbol -> sprintf "vex_symbol_text(%s)" x
  | T_bytes -> sprintf "vex_bytes_text(%s)" x
  | T_boolean -> sprintf "vex_boolean_text(%s)" x
  | T_nothing -> "VEX_TEXT(\"Nothing\")"
  | T_secret _ -> sprintf "((void)%s, %s)" x (c_string shown_secret)
  | t when is_iso t -> sprintf "vex_%s_to_string(%s)" (mangle t) x
  | t -> sprintf "%s(%s)" (show_fn out t) x

(* The C function giving a value of type t as Vex would write it. *)
and show_fn out t =
  let name = "vex_show_" ^ mangle t in
  (* Every part shown is a new text (or a literal): released once joined. *)
  let concat parts =
    let named = List.mapi (fun i p -> (sprintf "p%d" i, p)) parts in
    sprintf "({ %sconst char *joined = vex_concat(%d, %s); %sjoined; })"
      (String.concat "" (List.map (fun (n, p) -> sprintf "const char *%s = %s; " n p) named))
      (List.length parts) (String.concat ", " (List.map fst named))
      (String.concat "" (List.map (fun (n, _) -> sprintf "vex_release_text(%s); " n) named))
  in
  (* The items of a list, a map or a set, each shown by item: the item and what was shown
     before it are released once joined. *)
  let items empty item close =
    sprintf
      "  if (a.length == 0) return %s;\n  const char *s = VEX_TEXT(\"[\");\n  for (int64_t i = 0; i < a.length; i++)\n    { const char *x = %s; const char *next = vex_concat(3, s, i ? \", \" : \"\", x); vex_release_text(x); vex_release_text(s); s = next; }\n  const char *r = vex_concat(2, s, \"%s\");\n  vex_release_text(s);\n  return r;\n"
      (c_string empty) item close
  in
  once out name (fun () ->
    need out t;
    c_function out (sprintf "static const char *%s(%s a)" name (c_type t)) @@ fun () ->
    match t with
    | T_oneof _ ->
        let cases =
          List.map
            (fun (l, lt) ->
              sprintf "  case %d: return %s;\n" (type_id out l) (show out lt (sprintf "*(%s *)a.value" (c_type lt))))
            (members out t)
        in
        sprintf "  switch (a.type) {\n%s  }\n  return VEX_TEXT(\"\");\n" (String.concat "" cases)
    | T_duration | T_file_size | T_user ("Period", []) ->
        let n = mangle t in
        sprintf "  return %s;\n"
          (concat
             [ c_string (n ^ "(value = "); show out T_integer "a.f_value"; c_string ", unit = "; show out (T_enum (n ^ "Unit")) "a.f_unit"; "VEX_TEXT(\")\")" ])
    | T_enum n ->
        let cases =
          List.map
            (fun v -> sprintf "  case %d: return %s;\n" (variant_tag out.u n v) (c_string (n ^ "." ^ v)))
            (variants_of out.u n)
        in
        sprintf "  switch (a.tag) {\n%s  }\n  return VEX_TEXT(\"\");\n" (String.concat "" cases)
    | T_user (n, args) ->
        let fs = fields_of_t out.u n args in
        let field i (f, ft) = [ c_string (sprintf "%s%s = " (if i = 0 then "" else ", ") f); show out ft ("a.f_" ^ f) ] in
        if fs = [] then sprintf "  (void)a;\n  return %s;\n" (c_string (n ^ " {}"))
        else
          sprintf "  (void)a;\n  return %s;\n" (concat ((c_string (n ^ " { ") :: List.concat (List.mapi field fs)) @ [ "VEX_TEXT(\" }\")" ]))
    (* Written as it is made: [1, 2], or List<Integer>() *)
    | T_list i ->
        items (show_ty t ^ "()")
          (show out i (sprintf "((%s *)a.items)[i]" (c_type i)))
          "]"
    | T_map (k, v) ->
        items (show_ty t ^ "()")
          (concat [ show out k (sprintf "((%s *)a.keys)[i]" (c_type k)); "VEX_TEXT(\": \")"; show out v (sprintf "((%s *)a.values)[i]" (c_type v)) ])
          "]"
    (* Written as it is made: ["new", "sale"].to_set(), or Set<String>() *)
    | T_set t ->
        items (sprintf "Set<%s>()" (show_ty t))
          (show out t (sprintf "((%s *)a.keys)[i]" (c_type t)))
          "].to_set()"
    | T_entry (k, v) ->
        sprintf "  return %s;\n"
          (concat [ "VEX_TEXT(\"Entry(key = \")"; show out k "a.f_key"; "VEX_TEXT(\", value = \")"; show out v "a.f_value"; "VEX_TEXT(\")\")" ])
    | T_maybe i ->
        sprintf "  if (!a.value) return VEX_TEXT(\"Maybe.None\");\n  return %s;\n"
          (concat [ "VEX_TEXT(\"Maybe.Some(value = \")"; show out i (sprintf "*(%s *)a.value" (c_type i)); "VEX_TEXT(\")\")" ])
    | _ -> assert false);
  name

(* ---------- Sharing and releasing values ----------

   Values are counted. Every expression gives a value its writer owns: a variable read is
   shared, a field read is shared, a call gives a new one. A function owns its
   parameters; a built-in or an anonymous function only borrows them, and the caller
   releases its temporaries after the call. Each variable holding a counted value is
   released after the last statement of its block that uses it, and at every way out of
   the function before that.

   A counted value is a text (vex_share, vex_release_text), or holds one: a record or an
   entry shares and releases its fields, through vex_share_<T> and vex_release_<T>. A
   value put in a type not counted yet (a list, a map, a union) keeps its count there:
   it stays alive. *)

let rec counted out t =
  match t with
  | T_string | T_symbol | T_path | T_file | T_directory -> true
  (* They hold texts, or an open file. *)
  | T_line_reader | T_line | T_file_writer -> true
  (* The certificates given, or 0 for those of the computer: see values.h there. *)
  | T_tls -> true
  (* A line read from the console, kept until no reader or line uses it. *)
  | T_input_reader | T_input_line -> true
  (* Requests, responses and stops are blocks of the runtime (see http.c there). *)
  | T_http_request | T_http_response | T_stop | T_web_socket | T_web_socket_room | T_tcp_connection -> true
  (* Bytes are in a block of their own, counted even when empty. *)
  | T_bytes -> true
  | T_async t -> counted out t
  (* A task is freed by its await, with its result taken out: never released. *)
  | T_task _ -> false
  (* A channel's receiving end and its senders: see channels.c in the runtime. *)
  | T_channel _ | T_sender _ -> true
  | T_user (n, args) -> List.exists (fun (_, ft) -> counted out ft) (fields_of_t out.u n args)
  | T_entry (k, v) -> counted out k || counted out v
  (* A Maybe's value is in a block of its own, counted even for a number. *)
  | T_maybe _ -> true
  | T_secret _ -> true
  (* A list's items are in a block of their own, counted even when empty. *)
  | T_list _ -> true
  (* A map's or a set's keys, values and slots are blocks: the count is on the keys. *)
  | T_map _ | T_set _ -> true
  (* A stored function's values are in a block of its own; a test has a name and one. *)
  | T_func _ | T_test -> true
  (* A union's or a contract's value is in a block of its own; an error may have a payload. *)
  | T_oneof _ | T_contract _ | T_error _ | T_union _ -> true
  | T_result (v, e) -> counted out v || counted out e
  | T_param p -> failwith ("type parameter left in generated code: " ^ p)
  | _ -> false

(* The declared errors, each with its fields. *)
let error_fields out =
  List.filter_map
    (fun (d : type_decl) -> if is_error_decl d then Some (d.tdname, Hashtbl.find out.u.fields_of d.tdname) else None)
    out.c.prog.types

(* Whether a value of this type can hold another one of its type, at any depth, like a
   tree in a list of a tree: a program can then nest them without end. A stored function
   can too, whatever its type: see vex_release_env. *)
let nests out t =
  let parts t =
    match t with
    | T_maybe i | T_secret i | T_list i | T_set i | T_async i -> [ i ]
    | T_map (a, b) | T_entry (a, b) | T_result (a, b) -> [ a; b ]
    | T_user (n, args) -> List.map snd (fields_of_t out.u n args)
    | T_oneof _ | T_contract _ -> List.map snd (members out t)
    | T_error _ | T_union _ -> List.concat_map (fun (_, fs) -> List.map snd fs) (error_fields out)
    | _ -> []
  in
  let start = mangle t and seen = Hashtbl.create 16 in
  let rec reaches t =
    let name = mangle t in
    if name = start then true
    else if Hashtbl.mem seen name then false
    else begin
      Hashtbl.add seen name ();
      List.exists reaches (parts t)
    end
  in
  List.exists reaches (parts t)

(* The name of the C function doing what vex_<kind>_<T> does, called rather than written in
   place, for a function that runs once: see apart in writing. *)
let called out ~apart name ret arg =
  if not apart then name
  else begin
    let twin = "vex_apart_" ^ String.sub name 4 (String.length name - 4) in
    if not (List.mem name [ "vex_share"; "vex_release_text" ]) then once out twin (fun () ->
      bprintf out.prototypes "static %s %s(%s a);\n" ret twin arg;
      bprintf out.bodies "\n__attribute__((noinline)) static %s %s(%s a) { %s%s(a); }\n" ret twin arg (if ret = "void" then "" else "return ") name);
    twin
  end

(* The parts of a value that are counted, in its C struct. *)
let counted_fields out t =
  let fields =
    match t with
    | T_user (n, args) -> List.map (fun (f, ft) -> ("f_" ^ f, ft)) (fields_of_t out.u n args)
    | T_entry (k, v) -> [ ("f_key", k); ("f_value", v) ]
    | _ -> assert false
  in
  List.filter (fun (_, ft) -> counted out ft) fields

(* x, a C expression, given to one more owner. *)
let rec sharing ?(apart = false) out t x =
  let shared name = let ct = c_type t in sprintf "%s(%s)" (called out ~apart name ct ct) x in
  match t with
  | T_string | T_symbol | T_path | T_file | T_directory -> shared "vex_share"
  | T_async t -> sharing ~apart out t x
  | T_task _ -> x
  | T_channel _ -> shared "vex_chan_end_share"
  | T_sender _ -> shared "vex_chan_share"
  | T_http_request | T_http_response | T_stop | T_web_socket | T_web_socket_room | T_tcp_connection -> sprintf "vex_http_share(%s)" x
  | T_func _ ->
      let f = fresh_name out in
      sprintf "({ __auto_type %s = %s; %s.env = vex_share_env(%s.env); %s; })" f x f f f
  | t when counted out t -> shared (share_fn out t)
  | _ -> x

(* The C function sharing a value of type t. *)
and share_fn out t =
  let ct = c_type t and name = "vex_share_" ^ mangle t in
  once out name (fun () ->
    need out t;
    c_function out (sprintf "static %s %s(%s a)" ct name ct) @@ fun () ->
    (match t with
     (* Sharing a Maybe shares its block: the value inside has one more owner through it. *)
     | T_maybe _ | T_secret _ | T_oneof _ | T_contract _ -> "  if (a.value) vex_retain(a.value);\n"
     | T_list _ -> "  if (a.items) vex_retain(a.items);\n"
     | T_map _ | T_set _ -> "  if (a.keys) vex_retain(a.keys);\n"
     | T_bytes -> "  if (a.items) vex_retain(a.items);\n"
     | T_line_reader -> "  vex_retain(a.source);\n"
     | T_line -> "  a.text = vex_share(a.text);\n  vex_retain(a.source);\n"
     | T_file_writer -> "  vex_retain(a.handle);\n"
     | T_tls -> "  if (a.trust) vex_retain(a.trust);\n"
     | T_input_reader | T_input_line -> "  vex_retain(a.node);\n"
     | T_test -> "  a.name = vex_share(a.name);\n  a.env = vex_share_env(a.env);\n"
     | T_result (v, e) -> sprintf "  if (a.ok) a.value = %s;\n  else a.error = %s;\n" (sharing out v "a.value") (sharing out e "a.error")
     (* An error's payload: a declared error's fields, or an assertion's message. *)
     | T_error _ | T_union _ -> "  if (a.payload) vex_retain(a.payload);\n"
     | _ -> String.concat "" (List.map (fun (f, ft) -> sprintf "  a.%s = %s;\n" f (sharing out ft ("a." ^ f))) (counted_fields out t)))
    ^ "  return a;\n");
  name

(* A statement: one owner of x, a C expression, is done with it. *)
let rec releasing ?(apart = false) out t x =
  let released name = sprintf "%s(%s); " (called out ~apart name "void" (c_type t)) x in
  match t with
  | T_string | T_symbol | T_path | T_file | T_directory -> released "vex_release_text"
  | T_async t -> releasing ~apart out t x
  | T_task _ -> ""
  | T_channel _ -> released "vex_chan_end_release"
  | T_sender _ -> released "vex_chan_release"
  | T_http_request -> sprintf "vex_http_request_release(%s); " x
  | T_http_response -> sprintf "vex_http_response_release(%s); " x
  | T_stop -> sprintf "vex_http_stop_release(%s); " x
  | T_web_socket -> sprintf "vex_ws_release(%s); " x
  | T_web_socket_room -> sprintf "vex_ws_room_release(%s); " x
  | T_tcp_connection -> sprintf "vex_tcp_release(%s); " x
  | T_func _ -> sprintf "vex_release_env((%s).env); " x
  | t when counted out t -> released (release_fn out t)
  | _ -> ""

(* The C function releasing a value of type t. *)
and release_fn out t =
  let ct = c_type t and name = "vex_release_" ^ mangle t in
  once out name (fun () ->
    need out t;
    c_function out (sprintf "static void %s(%s a)" name ct) @@ fun () ->
    (* The number of each type, or error, holding something counted, with what releases it. *)
    let cases what l = if l = [] then "" else sprintf "  switch (a.%s) {\n%s  }\n" what (String.concat "" l) in
    let each_item code = if code = "" then "" else sprintf "  for (int64_t i = 0; i < a.length; i++) { %s}\n" code in
    let item t field = if counted out t then releasing out t (sprintf "((%s *)a.%s)[i]" (c_type t) field) else "" in
    match t with
    | T_maybe i | T_secret i ->
        release_block out t "value"
          ((if counted out i then sprintf "  %s\n" (releasing out i (sprintf "(*(%s *)a.value)" (c_type i))) else "") ^ "  vex_free(a.value);\n")
    | T_list i -> release_block out t "items" (each_item (item i "items") ^ "  vex_free(a.items);\n")
    | T_map (k, v) ->
        let each = item k "keys" ^ item v "values" in
        release_block out t "keys" (each_item each ^ "  vex_free(a.keys);\n  vex_free(a.values);\n  vex_free(a.slots);\n")
    (* The values of a set, which take no room, can be those of another one. *)
    | T_set k ->
        release_block out t "keys" (each_item (item k "keys") ^ "  vex_free(a.keys);\n  if (vex_drop(a.values)) vex_free(a.values);\n  vex_free(a.slots);\n")
    | T_oneof _ | T_contract _ ->
        let types =
          List.filter_map
            (fun (l, lt) ->
              if counted out lt then Some (sprintf "  case %d: %sbreak;\n" (type_id out l) (releasing out lt (sprintf "(*(%s *)a.value)" (c_type lt)))) else None)
            (members out t)
        in
        release_block out t "value" (cases "type" types ^ "  vex_free(a.value);\n")
    | T_error _ | T_union _ ->
        let errors =
          List.filter_map
            (fun (n, fields) ->
              match List.filter (fun (_, ft) -> counted out ft) fields with
              | [] -> None
              | fs ->
                  Some
                    (sprintf "  case VEX_KIND_%s: { vex_P_%s *p = a.payload; %sbreak; }\n" n n
                       (String.concat "" (List.map (fun (f, ft) -> releasing out ft ("p->f_" ^ f)) fs))))
            (error_fields out)
        in
        let block = release_block out t "payload" (cases "kind" errors ^ "  vex_free(a.payload);\n") in
        (* Apart, and most errors hold nothing: every Result is released, few hold an error. *)
        let held = "vex_payload_" ^ mangle t in
        bprintf out.bodies "\n__attribute__((cold, noinline)) static void %s(%s a) {\n%s}\n" held ct block;
        sprintf "  if (a.payload) %s(a);\n" held
    | T_bytes -> "  if (a.items && vex_drop(a.items)) vex_free(a.items);\n"
    | T_line_reader -> "  vex_release_lines(a.source);\n"
    | T_line -> "  vex_release_text(a.text);\n  vex_release_lines(a.source);\n"
    (* The file is closed once its writer is no longer used. *)
    | T_file_writer -> "  if (vex_drop(a.handle)) vex_writer_end(a.handle);\n"
    | T_tls -> "  if (a.trust && vex_drop(a.trust)) a.trust->end(a.trust);\n"
    | T_input_reader | T_input_line -> "  vex_release_input(a.node);\n"
    | T_test -> "  vex_release_text(a.name);\n  vex_release_env(a.env);\n"
    | T_result (v, e) -> sprintf "  if (a.ok) { %s}\n  else { %s}\n" (releasing out v "a.value") (releasing out e "a.error")
    | _ -> String.concat "" (List.map (fun (f, ft) -> "  " ^ releasing out ft ("a." ^ f) ^ "\n") (counted_fields out t)));
  name

(* Releasing a value's block, once its last user is gone, with what it holds. Values that
   nest must not go deeper on the stack: see nested values in memory.c, in the runtime. *)
and release_block out t block contents =
  if not (nests out t) then sprintf "  if (!a.%s || !vex_drop(a.%s)) return;\n%s" block block contents
  else begin
    let later = "vex_later_" ^ mangle t in
    bprintf out.prototypes "static void %s(const void *a);\n" later;
    bprintf out.bodies "\nstatic void %s(const void *a) { vex_release_%s(*(const %s *)a); }\n" later (mangle t) (c_type t);
    sprintf "  if (!a.%s || !vex_drop(a.%s) || vex_nested_later(a.%s, %s, &a, sizeof a)) return;\n%s  vex_nested_end();\n"
      block block block later contents
  end

(* A statement: the blocks of x, a C expression, now hold a secret. Whoever is the last to use
   each of them, vex_free fills it with zeros before giving it back: see vex_hide in memory.c.
   What the runtime keeps for itself, like a connection or the values of a stored function, is
   left as it is. *)
let rec hiding out t x =
  match t with
  | T_string | T_symbol | T_path | T_file | T_directory -> sprintf "vex_hide(%s, strlen(%s) + 1); " x x
  (* Its blocks were hidden when it was made. *)
  | T_secret _ -> ""
  | T_bytes | T_user _ | T_entry _ | T_list _ | T_map _ | T_set _ | T_maybe _ | T_oneof _ | T_contract _ | T_error _ | T_union _ | T_result _
    when counted out t ->
      sprintf "%s(%s); " (hide_fn out t) x
  | _ -> ""

(* The C function hiding a value of type t. A block already hidden is not looked into again:
   what it holds was hidden with it. *)
and hide_fn out t =
  let ct = c_type t and name = "vex_hide_" ^ mangle t in
  once out name (fun () ->
    need out t;
    c_function out (sprintf "static void %s(%s a)" name ct) @@ fun () ->
    let block place size inside = sprintf "  if (!%s || !vex_hide(%s, %s)) return;\n%s" place place size inside in
    let held i = sprintf "(*(%s *)a.value)" (c_type i) in
    let items i place = hiding out i (sprintf "((%s *)a.%s)[i]" (c_type i) place) in
    let each code = if code = "" then "" else sprintf "  for (int64_t i = 0; i < a.length; i++) { %s}\n" code in
    let size i = sprintf "(size_t)a.length * sizeof(%s)" (c_type i) in
    match t with
    | T_bytes -> "  if (a.items) vex_hide(a.items, (size_t)a.length);\n"
    | T_list i -> block "a.items" (size i) (each (items i "items"))
    | T_set k -> block "a.keys" (size k) (each (items k "keys"))
    | T_map (k, v) -> block "a.keys" (size k) (sprintf "  vex_hide(a.values, %s);\n%s" (size v) (each (items k "keys" ^ items v "values")))
    | T_maybe i -> block "a.value" (sprintf "sizeof(%s)" (c_type i)) (sprintf "  %s\n" (hiding out i (held i)))
    | T_oneof _ | T_contract _ ->
        let case (l, lt) = sprintf "  case %d: if (vex_hide(a.value, sizeof(%s))) { %s} break;\n" (type_id out l) (c_type lt) (hiding out lt (held lt)) in
        sprintf "  if (!a.value) return;\n  switch (a.type) {\n%s  }\n" (String.concat "" (List.map case (members out t)))
    (* A declared error's fields, or the message of a built-in one. *)
    | T_error _ | T_union _ ->
        let case (n, fields) =
          sprintf "  case VEX_KIND_%s: { vex_P_%s *p = a.payload; if (vex_hide(p, sizeof *p)) { %s} break; }\n" n n
            (String.concat "" (List.map (fun (f, ft) -> hiding out ft ("p->f_" ^ f)) fields))
        in
        sprintf "  if (!a.payload) return;\n  switch (a.kind) {\n%s  default: %s\n  }\n" (String.concat "" (List.map case (error_fields out)))
          (hiding out T_string "((const char *)a.payload)")
    | T_result (v, e) -> sprintf "  if (a.ok) { %s}\n  else { %s}\n" (hiding out v "a.value") (hiding out e "a.error")
    | _ -> String.concat "" (List.map (fun (f, ft) -> sprintf "  %s\n" (hiding out ft ("a." ^ f))) (counted_fields out t)));
  name

(* Whether a value of this type can be handed over by the variable holding it: a list, a
   map, a set or bytes, or what holds one. The others are shared, which costs as little. *)
let handed_over out t =
  let rec holds seen t =
    let name = mangle t in
    (not (List.mem name seen))
    &&
    let holds = holds (name :: seen) in
    match t with
    | T_list _ | T_map _ | T_set _ | T_bytes -> true
    | T_maybe i -> holds i
    | T_result (v, _) -> holds v
    | T_entry (k, v) -> holds k || holds v
    | T_user (n, args) -> List.exists (fun (_, ft) -> holds ft) (fields_of_t out.u n args)
    | _ -> false
  in
  holds [] t

(* The value of a variable, or of a field of one, given by its C place: the reader owns it.
   A list, a map, a set, bytes or a Maybe leaves its place empty, which releasing does nothing
   to, so the variable can still be released on every way out of the function. A record
   hands over each of its fields, and shares the others. *)
let rec handing_over ?(apart = false) out t place =
  if handed_over out t then sprintf "%s(&%s)" (hand_over_fn out t) place else sharing ~apart out t place

and hand_over_fn out t =
  let name = "vex_take_" ^ mangle t in
  once out name (fun () ->
    need out t;
    let ct = c_type t in
    bprintf out.prototypes "static %s %s(%s *a);\n" ct name ct;
    let field f ft = if counted out ft then sprintf "  r.%s = %s;\n" f (handing_over out ft ("a->" ^ f)) else "" in
    let body =
      match t with
      | T_list _ | T_bytes -> "  a->items = 0;\n"
      | T_map _ | T_set _ -> "  a->keys = 0;\n"
      | T_maybe _ -> "  a->value = 0;\n"
      | T_result (v, e) -> sprintf "  if (r.ok) r.value = %s;\n  else r.error = %s;\n" (handing_over out v "a->value") (sharing out e "a->error")
      | T_entry (k, v) -> field "f_key" k ^ field "f_value" v
      | T_user (n, args) -> String.concat "" (List.map (fun (f, ft) -> field ("f_" ^ f) ft) (fields_of_t out.u n args))
      | _ -> assert false
    in
    bprintf out.bodies "\nstatic %s %s(%s *a) {\n  %s r = *a;\n%s  return r;\n}\n" ct name ct ct body);
  name

(* What frees the block of a value of a channel carrying t, the block a Maybe points to. *)
let chan_drop out t =
  let name = "vex_chan_drop_" ^ mangle t in
  once out name (fun () ->
    let release = releasing out (T_maybe t) (sprintf "((%s){ b })" (c_type (T_maybe t))) in
    bprintf out.prototypes "static void %s(void *b);\n" name;
    bprintf out.bodies "\nstatic void %s(void *b) {\n  %s\n}\n" name release);
  name

(* ---------- Reading and writing JSON ---------- *)

(* Reading JSON: for each type, a table that says how, for the runtime to read it (see
   vex_JsonType in json.c); its C name. *)
let rec json_reader out t =
  let name = "vex_json_of_" ^ mangle t in
  (match t with
   | T_string | T_integer | T_float | T_decimal | T_boolean -> ()  (* the runtime's own *)
   | _ when is_iso t -> ()
   | _ ->
       once out name (fun () ->
         need out t;
         (* A type can hold values of itself. *)
         bprintf out.prototypes "static const vex_JsonType %s;\n" name;
         let table kind size values =
           let released = if counted out t then sprintf " .release = vex_json_release_%s," kind else "" in
           bprintf out.bodies "\nstatic const vex_JsonType %s = { .read = vex_json_read_%s,%s .size = sizeof(%s)%s };\n" name kind released size values
         in
         let holds kind i = table kind (c_type t) (sprintf ", .of = &%s" (json_reader out i)) in
         match t with
         | T_enum n ->
             let variants = variants_of out.u n in
             let names = "vex_json_variants_" ^ mangle t in
             bprintf out.bodies "\nstatic const char *const %s[] = { %s };" names (String.concat ", " (List.map c_literal variants));
             table "variant" (c_type t) (sprintf ", .count = %d, .variants = %s, .name = %s" (List.length variants) names (c_literal n))
         | T_maybe i -> holds "maybe" i
         | T_list i -> holds "list" i
         | T_map (_, v) -> holds "map" v
         | T_user (n, args) -> (
             match fields_of_t out.u n args with
             | [] -> table "object" (c_type t) ""
             | fields ->
                 let field (f, ft) =
                   let key = json_key out.u n f in
                   sprintf "\n  { %s, %d, __builtin_offsetof(%s, f_%s), &%s }," (c_literal key) (String.length key) (c_type t) f (json_reader out ft)
                 in
                 let written = String.concat "" (List.map field fields) in
                 let names = "vex_json_fields_" ^ mangle t in
                 bprintf out.bodies "\nstatic const vex_JsonField %s[] = {%s\n};" names written;
                 table "object" (c_type t) (sprintf ", .count = %d, .fields = %s" (List.length fields) names))
         | _ -> assert false));
  name

(* Writing JSON: for each type, a C function. *)
let rec json_writer out t =
  match t with
  | T_string | T_integer | T_float | T_decimal | T_boolean -> "vex_json_write_" ^ mangle t
  | _ when is_iso t -> "vex_json_write_" ^ mangle t
  | _ ->
      let name = "vex_json_write_" ^ mangle t in
      once out name (fun () ->
        need out t;
        let ct = c_type t in
        let sig_ = sprintf "static void %s(vex_JsonOut *o, %s a)" name ct in
        bprintf out.prototypes "%s;\n" sig_;
        let body =
          match t with
          | T_enum n ->
              sprintf "  switch (a.tag) {\n%s  }\n"
                (String.concat ""
                   (List.map
                      (fun v -> sprintf "    case %d: vex_out_str(o, %s); break;\n" (variant_tag out.u n v) (c_literal (json_quote v)))
                      (variants_of out.u n)))
          | T_maybe i -> sprintf "  if (!a.value) vex_out_str(o, \"null\");\n  else %s(o, *(%s *)a.value);\n" (json_writer out i) (c_type i)
          | T_list i ->
              sprintf "  vex_out_str(o, \"[\");\n  for (int64_t i = 0; i < a.length; i++) {\n    if (i) vex_out_str(o, \",\");\n    %s(o, ((%s *)a.items)[i]);\n  }\n  vex_out_str(o, \"]\");\n"
                (json_writer out i) (c_type i)
          | T_map (_, v) ->
              sprintf "  vex_out_str(o, \"{\");\n  for (int64_t i = 0; i < a.length; i++) {\n    if (i) vex_out_str(o, \",\");\n    vex_out_quoted(o, ((const char **)a.keys)[i]);\n    vex_out_str(o, \":\");\n    %s(o, ((%s *)a.values)[i]);\n  }\n  vex_out_str(o, \"}\");\n"
                (json_writer out v) (c_type v)
          | T_user (n, args) ->
              let fs = fields_of_t out.u n args in
              sprintf "  (void)a;\n  vex_out_str(o, \"{\");\n%s  vex_out_str(o, \"}\");\n"
                (String.concat ""
                   (List.mapi
                      (fun i (f, ft) ->
                        sprintf "  vex_out_str(o, %s);\n  %s(o, a.f_%s);\n"
                          (c_literal ((if i = 0 then "" else ",") ^ json_quote (json_key out.u n f) ^ ":"))
                          (json_writer out ft) f)
                      fs))
          | _ -> assert false
        in
        bprintf out.bodies "\n%s {\n%s}\n" sig_ body);
      name

(* ---------- The function being written ----------

   What is known of a C function while its body is written. The records and the maps in it
   never change: an arm, a block or a loop is written with a copy that says what is
   different there, so what is around it is still as it was. Only what lasts until the end
   of the C function is changed in place: the frame, and the variables of a block. *)

type writing = {
  out : output;
  stands_for : (string * ty) list;  (* in an instance of generic code, what each type parameter stands for *)
  gives : ty;  (* what the function gives, so what a try that fails returns *)
  (* What return again gives new values, before going back to vex_again, at the function's
     top: the receiver and the parameters, each with its C type. *)
  again_receiver : (string * string) option;
  again_params : (string * string) list;
  frame : frame option;  (* of an async function: its variables are fields of it, not on the C stack, so they outlive a pause *)
  var_names : string Names.t ref;  (* the C place of each variable that is not v_<name>, in the arm being written *)
  scopes : (string * ty) list ref list;  (* the values each block owns, the innermost block first *)
  c_names : (string * string) list;  (* the C name to release a variable by, when an arm hides it: see gen_type_arm *)
  replaced : (expr * string) list;  (* the C value of an await, or of a match, already written before its statement: see pause_point *)
  (* Whether what is written now runs at most once in each call of an async function: what
     it shares and releases is then done by calls (vex_apart_...), which cost nothing next
     to starting the function, rather than written in place each time: such a function
     holds little else, so gcc compiles it far sooner. Not in a loop, nor in a function that
     goes around with return again, nor in what is written in another C function. *)
  apart : bool;
}

(* A C function where nothing is written yet. *)
let new_writing out ~stands_for ~gives =
  {
    out;
    stands_for;
    gives;
    again_receiver = None;
    again_params = [];
    frame = None;
    var_names = ref Names.empty;
    scopes = [];
    c_names = [];
    replaced = [];
    apart = false;
  }

(* An arm's variables are its own. *)
let in_arm fn = { fn with var_names = ref !(fn.var_names) }

(* What may run many times. *)
let not_apart fn = { fn with apart = false }

let fresh fn = fresh_name fn.out

(* A type of the program, in the code being written: in generic code, a type parameter is
   what it stands for. *)
let sub fn t = subst fn.stands_for t

let ty_of fn (e : expr) =
  let t = sub fn e.ty in
  need fn.out t;
  t

let share fn t x = sharing ~apart:fn.apart fn.out t x
let release fn t x = releasing ~apart:fn.apart fn.out t x
let hand_over fn t place = handing_over ~apart:fn.apart fn.out t place

(* A block of its own for a Maybe's value: a share of x, a C expression. *)
let boxed fn t x =
  let b = fresh fn in
  sprintf "({ %s *%s = vex_alloc(sizeof(%s)); *%s = %s; (void *)%s; })" (c_type t) b (c_type t) b (share fn t x) b

(* A new block of n items of type t, each a share of the item at from, a C pointer. *)
let copied fn t n from =
  let b = fresh fn and i = fresh fn in
  sprintf "({ %s *%s = vex_alloc(%s * sizeof(%s)); for (int64_t %s = 0; %s < %s; %s++) %s[%s] = %s; %s; })" (c_type t) b n
    (c_type t) i i n i b i (share (not_apart fn) t (sprintf "((%s *)%s)[%s]" (c_type t) from i)) b

(* Statements giving a map, a C value just built from copies, its own share of each key
   and value. *)
let own_map fn m k v =
  let i = fresh fn in
  let part t field =
    if counted fn.out t then
      sprintf "((%s *)%s.%s)[%s] = %s; " (c_type t) m field i (share (not_apart fn) t (sprintf "((%s *)%s.%s)[%s]" (c_type t) m field i))
    else ""
  in
  let body = part k "keys" ^ (match v with Some v -> part v "values" | None -> "") in
  if body = "" then "" else sprintf "for (int64_t %s = 0; %s < %s.length; %s++) { %s} " i i m i body

(* The C place of a variable. *)
let var_c fn x = match Names.find_opt x !(fn.var_names) with Some c -> c | None -> "v_" ^ x

(* A new field of an async function's frame: <base>, or <base>_2 when it is taken. *)
let frame_field fn ctype base =
  let frame = Option.get fn.frame in
  let rec pick k =
    let n = if k = 1 then base else sprintf "%s_%d" base k in
    if Hashtbl.mem frame.taken n then pick (k + 1) else n
  in
  let n = pick 1 in
  Hashtbl.add frame.taken n ();
  frame.frame_fields <- (ctype, n) :: frame.frame_fields;
  "F->" ^ n

(* A variable of the program, kept in a new field of the frame: its C place. *)
let variable_field fn t x =
  let c = frame_field fn (c_type t) ("v_" ^ x) in
  fn.var_names := Names.add x c !(fn.var_names);
  c

(* A variable declared with its value: a C variable, or in an async function, a field. *)
let declare fn t x value =
  match fn.frame with
  | None -> sprintf "%s v_%s = %s; (void)v_%s; " (c_type t) x value x
  | Some _ -> sprintf "%s = %s; " (variable_field fn t x) value

let released_name fn x = match List.assoc_opt x fn.c_names with Some c -> c | None -> var_c fn x
let release_var fn (x, t) = release fn t (released_name fn x)
let exit_releases fn = String.concat "" (List.concat_map (fun s -> List.rev_map (release_var fn) !s) fn.scopes)

(* The same in an async function, as the numbers of the values its frame holds. *)
let held_now fn frame =
  let depth = List.length fn.scopes in
  List.concat (List.mapi (fun i s -> List.rev_map (fun (x, t) -> held_number frame (depth - i) (released_name fn x) (fun () -> release_var fn (x, t))) !s) fn.scopes)

(* A new resume point, where the frame holds what the function would release leaving
   now, and [extra]. *)
let resume_point ?(extra = "") fn =
  let frame = Option.get fn.frame in
  let point = next_point frame in
  new_place frame point (held_now fn frame);
  if extra <> "" then frame.extras <- (point, extra) :: frame.extras;
  point

(* The place holding what the frame holds now: one that is known already, or a new one. *)
let leaving_place fn frame =
  let now = held_now fn frame in
  match Held_values.find_opt now frame.known with
  | Some place -> place
  | None ->
      let place = next_point frame in
      new_place frame place now;
      place

(* The releases of an async function's return: written there when they are few. *)
let frame_releases fn frame =
  match held_now fn frame with
  | [] | [ _ ] | [ _; _ ] -> exit_releases fn
  | _ -> sprintf "%s(F, %d); " frame.releaser (leaving_place fn frame)

(* The parameters of a type of function. *)
let params_of_function = function T_func (_, params, _) -> params | _ -> assert false

(* A field of a value: directly in a struct, or behind a declared error's payload. *)
let field_c base t f =
  match t with
  | T_error n -> sprintf "((vex_P_%s *)(%s).payload)->f_%s" n base f
  | _ -> sprintf "(%s).f_%s" base f

(* The C place of a variable, or of a field of one, read where it is. *)
let rec place fn (e : expr) =
  match e.desc with
  | Var name -> Some (var_c fn name)
  | Field (x, f) -> Option.map (fun b -> field_c b (ty_of fn x) f) (place fn x)
  | _ -> None

(* Whether e, a variable or a field of one, hands its value over: this is its last use, and
   the variable owns it. What an anonymous function is lent, and a variable that an arm
   narrows to one type of its union, are not owned. *)
let hands_over fn (e : expr) =
  let rec owned (x : expr) =
    match x.desc with
    | Var n -> List.exists (fun s -> List.mem_assoc n !s) fn.scopes && not (List.mem_assoc n fn.c_names)
    | Field (i, _) -> (match ty_of fn i with T_user _ | T_entry _ -> owned i | _ -> false)
    | _ -> false
  in
  e.last_use && owned e

(* The arm of a match for a variant, and the type an arm is for, with the names of those it
   stands for. *)
let arm_for arms n v : arm = List.find (fun a -> a.pattern = P_variant (n, v)) arms
let type_matched (a : arm) = match a.pattern with P_type (t, names) -> (t, names) | P_variant _ -> assert false

(* The arms of a match one after the other, from the C test and the C block of each. *)
let branches_of arms (branch : arm -> string * string) =
  let last = List.length arms - 1 in
  String.concat ""
    (List.mapi
       (fun i a ->
         let test, body = branch a in
         sprintf "%s%s%s" (if i = 0 then "" else " else ") (if i = last then "" else sprintf "if (%s) " test) body)
       arms)

(* ---------- Instances of generic functions ----------

   A generic function is written once for each list of types it is called with. *)

(* The C name of a function, when it is not generic. *)
let plain_name (f : func) =
  match f.decl.owner with
  | Receiver _ -> sprintf "vex_m_%s_%s" f.of_type f.decl.fname
  | _ when f.decl.fname = "new" -> "vex_new_" ^ f.of_type
  | _ -> sprintf "vex_s_%s_%s" f.of_type f.decl.fname

(* The C name of an instance, with what each of its type parameters stands for. *)
let instance_name (f : func) (s : (string * ty) list) =
  let own = List.map fst f.decl.tparams in
  let of_type = List.filter (fun p -> not (List.mem p own)) f.type_params in
  let args ps = List.map (fun p -> List.assoc p s) ps in
  let own = if own = [] then "" else "_G" ^ String.concat "_" (List.map mangle (args own)) ^ "_E" in
  let of_type = if of_type = [] then f.of_type else instance f.of_type (args of_type) in
  plain_name { f with of_type } ^ own

(* The same, once it is on the list of those to write. *)
let instance_of out f s =
  let name = instance_name f s in
  if first_time out name then Queue.push (f, s, name) out.instances;
  name

(* What the type parameters of the function called stand for. *)
let call_subst fn (c : call) = List.map (fun (p, t) -> (p, sub fn t)) c.targs

(* The C name of the function called: its own, or that of the instance the call needs. *)
let callee fn (c : call) = match call_subst fn c with [] -> plain_name c.callee | s -> instance_of fn.out c.callee s

(* Its parameters as this call sees them: List<T> is List<Book>. *)
let params_for fn (c : call) =
  let s = call_subst fn c in
  List.map (fun (n, t) -> (n, subst s t)) c.callee.params

(* The function of a value's type, which may be generic: to_string, called by ${}. *)
let method_for out t m =
  match (Hashtbl.find_opt out.c.methods_tbl (Option.get (declared out.u t), m), t) with
  | Some f, T_user (_, args) when args <> [] -> instance_of out f (List.combine f.type_params args)
  | Some f, _ -> plain_name f
  (* Built in: date.to_string(). *)
  | None, _ -> sprintf "vex_%s_%s" (mangle t) m

(* ---------- Values ----------

   gen gives the C expression of a value, which whoever reads it owns. *)

let rec gen fn (e : expr) : string =
  match List.assq_opt e fn.replaced with Some code -> code | None -> gen_value fn e

and gen_value fn (e : expr) =
  match e.desc with
  | Nothing_value -> "0"
  | Int n ->
      if ty_of fn e = T_exit_code then Int64.to_string n
      else if n = Int64.min_int then "INT64_MIN"
      else sprintf "INT64_C(%Ld)" n
  | Float f -> c_float f
  | Decimal_lit (d, s) ->
      sprintf "((vex_Decimal){ %s, %d })" (if d = Int64.min_int then "INT64_MIN" else sprintf "INT64_C(%Ld)" d) s
  | Symbol_lit r -> c_string r
  | Bytes_lit b -> sprintf "vex_bytes_of(%d, %s)" (String.length b) (c_literal_of ~bytes:true b)
  | Text parts -> gen_text fn parts
  | Var name ->
      let t = ty_of fn e in
      if not (counted fn.out t) then var_c fn name else if hands_over fn e then hand_over fn t (var_c fn name) else share fn t (var_c fn name)
  | Field (inner, f) -> gen_field fn e inner f
  (* A function given to a field or a parameter: the C function, and its values on the
     heap. A function parameter given along is already one. *)
  | Lambda _ ->
      let t = ty_of fn e in
      let setup, call = gen_callback fn ~heap:true e in
      sprintf "({ %s(%s){ %s }; })" setup (c_type t) (call [])
  | List_lit items -> gen_list fn (ty_of fn e) items
  | Empty -> gen_empty (ty_of fn e)
  | Map_lit entries ->
      let k, v = match ty_of fn e with T_map (k, v) -> (k, v) | _ -> assert false in
      let l = fresh fn in
      need fn.out (T_list (T_entry (k, v)));
      let lt = T_list (T_entry (k, v)) and m = fresh fn in
      sprintf "({ %s %s = %s; vex_Map %s = ({ %s; }); %s%s%s; })" (c_type lt) l (gen_list fn lt entries) m (map_of_entries fn l k v)
        (own_map fn m k (Some v)) (release fn lt l) m
  | Record (name, args) -> gen_record fn e name args
  | Make (name, args) -> gen_make fn e name args
  (* A new channel: its receiving end. *)
  | Channel n ->
      let t = match ty_of fn e with T_channel t -> t | _ -> assert false in
      sprintf "vex_chan_new(%LdLL, %s)" n (chan_drop fn.out t)
  | Call call -> gen_known_call fn call
  | New call ->
      let made = gen_known_call fn call in
      (* Proved valid at compile time: take the value out of the Result. *)
      if is_result call.callee.ret && not (is_result (ty_of fn e)) then sprintf "(%s).value" made else made
  (* A function parameter: called with the values it was created among. *)
  | Call_variable (name, t, args) ->
      gen_call fn ~borrow:true (var_c fn name ^ ".fn") [ ("", var_c fn name ^ ".env") ] (params_of_function (sub fn t)) args
  | Call_field (receiver, f, t, args) -> gen_field_call fn receiver f (sub fn t) args
  | Call_contract (receiver, m, t, args) ->
      let n = match receiver.ty with T_contract n -> n | _ -> assert false in
      let first = gen_receiver fn receiver in
      gen_call fn (sprintf "vex_c_%s_%s" n m) [ first ] (params_of_function t) args
  | Static (n, m, args) -> gen_static fn e n m args
  | Method (receiver, m, args) -> gen_method fn e receiver m args
  | Variant (n, v, payload) ->
      if n = "Timezone" then ignore (first_time fn.out (timezone_used v));
      gen_variant fn e n v payload
  | Widened (inner, _) -> gen_widened fn inner (c_type (ty_of fn e))
  | Boxed (inner, n) -> gen_as_contract fn inner n
  | Match (scrutinee, arms) -> gen_match fn e scrutinee arms
  | Try inner -> gen_try fn inner
  | Await (Async_call call) -> gen fn call
  (* A channel's frame gives its result in its own layout, like a WebSocket's client: it is
     spawned like a built-in. *)
  | Spawn call when frame_call fn call && not (gives_block fn call) -> sprintf "vex_spawn(%s)" (gen fn call)
  | Spawn call -> spawn_builtin fn call
  (* Only the value of a return, written by gen_stmt; and tasks are awaited by pause_point. *)
  | Again _ | Await (Task _ | Task_within _ | All_tasks _) -> assert false

(* A text, from its parts: those written, and the values between them. *)
and gen_text fn parts =
  let c_part = function
    | Lit s -> c_string s
    | Shown x -> (
        let value = Option.get (place fn x) in
        match x.ty with
        | T_integer -> sprintf "vex_integer_to_text(%s)" value
        | T_float -> sprintf "vex_float_to_text(%s)" value
        | T_decimal -> sprintf "vex_Decimal_to_string(%s)" value
        | T_boolean -> sprintf "vex_Boolean_to_string(%s)" value
        | T_instant | T_duration | T_file_size -> sprintf "vex_%s_to_string(%s)" (mangle x.ty) value
        | T_contract c -> sprintf "vex_c_%s_to_string(%s)" c (share fn (T_contract c) value)
        | T_oneof (n, _) as t ->
            let c, _ =
              List.find
                (fun (c, _) -> List.mem_assoc "to_string" (Hashtbl.find fn.out.u.sigs_of c))
                (Hashtbl.find fn.out.u.decls n).uimplements
            in
            let v = fresh fn in
            sprintf "({ %s %s = %s; vex_c_%s_to_string((vex_C_%s){ %s.type, %s.value }); })" (c_type t) v
              (share fn t value) c c v v
        | t when declared fn.out.u (sub fn t) <> None ->
            sprintf "%s(%s)" (method_for fn.out (sub fn t) "to_string") (share fn (sub fn t) value)
        | _ -> value)
  in
  (* A part converted to text is new: released once joined. *)
  let converted = function
    | Shown { ty = T_integer | T_float | T_decimal | T_boolean | T_instant | T_duration | T_file_size | T_contract _ | T_oneof _; _ } -> true
    | Shown x -> declared fn.out.u (sub fn x.ty) <> None
    | Lit _ -> false
  in
  match parts with
  | [] -> "VEX_TEXT(\"\")"
  | [ Lit s ] -> c_string s
  | _ when List.exists converted parts ->
      let temps = List.map (fun p -> if converted p then Some (fresh fn) else None) parts in
      let decls =
        List.concat
          (List.map2 (fun p t -> match t with Some t -> [ sprintf "const char *%s = %s; " t (c_part p) ] | None -> []) parts temps)
      in
      let args = List.map2 (fun p t -> match t with Some t -> t | None -> c_part p) parts temps in
      let r = fresh fn in
      sprintf "({ %sconst char *%s = vex_concat(%d, %s); %s%s; })" (String.concat "" decls) r (List.length parts)
        (String.concat ", " args)
        (String.concat "" (List.filter_map (Option.map (release fn T_string)) temps))
        r
  | _ ->
      sprintf "vex_concat(%d, %s)" (List.length parts)
        (String.concat ", " (List.map c_part parts))

(* A field of a value. The record is only looked at: a variable or a field of one is read in
   place, and a record made for this read is released once the field is taken out. *)
and gen_field fn e inner f =
  let t = ty_of fn e and it = ty_of fn inner in
  match place fn inner with
  | Some b -> (if hands_over fn e then hand_over fn else share fn) t (field_c b it f)
  | None when counted fn.out it ->
      let x = fresh fn and r = fresh fn in
      sprintf "({ %s %s = %s; %s %s = %s; %s%s; })" (c_type it) x (gen fn inner) (c_type t) r
        (share fn t (field_c x it f)) (release fn it x) r
  | None -> share fn t (field_c (gen fn inner) it f)

and gen_list fn t items =
  let item = match t with T_list t -> t | _ -> assert false in
  let it = c_type item in
  let a = fresh fn in
  sprintf "({ %s *%s = vex_alloc(%d * sizeof(%s)); %s(%s){ %d, %s }; })" it a (List.length items) it
    (String.concat "" (List.mapi (fun i x -> sprintf "%s[%d] = %s; " a i (gen fn x)) items))
    (c_type t) (List.length items) a

(* List<T>(), Map<K, V>() or Set<T>(). *)
and gen_empty t =
  match t with
  | T_set t ->
      let hash, equals = map_key_fns t in
      sprintf "vex_map_build(0, NULL, NULL, sizeof(%s), 0, %s, %s)" (c_type t) hash equals
  | T_map (k, v) ->
      let hash, equals = map_key_fns k in
      sprintf "vex_map_build(0, NULL, NULL, sizeof(%s), sizeof(%s), %s, %s)" (c_type k) (c_type v) hash equals
  | T_list _ -> sprintf "((%s){ 0, vex_alloc(0) })" (c_type t)
  | _ -> assert false

(* A variant of an enumerable, a Boolean, a Maybe or a Result. *)
and gen_variant fn e n v payload =
  match (n, v, payload) with
  | ("Boolean", v, _) -> if v = "True" then "1" else "0"
  | (n, v, None) when Hashtbl.mem fn.out.u.enums n -> sprintf "((%s){ %d })" (c_type (ty_of fn e)) (variant_tag fn.out.u n v)
  | ("Maybe", "Some", Some p) ->
      let t = match ty_of fn e with T_maybe t -> t | _ -> assert false in
      let b = fresh fn in
      sprintf "({ %s *%s = vex_alloc(sizeof(%s)); *%s = %s; (%s){ %s }; })" (c_type t) b (c_type t) b (gen fn p)
        (c_type (ty_of fn e)) b
  | ("Maybe", _, _) -> sprintf "((%s){ 0 })" (c_type (ty_of fn e))
  | _, "Ok", payload ->
      let value = match payload with Some p -> gen fn p | None -> "0" in
      sprintf "((%s){ .ok = 1, .value = %s })" (c_type (ty_of fn e)) value
  | (_, _, Some p) ->
      sprintf "((%s){ .ok = 0, .error = %s })" (c_type (ty_of fn e)) (gen fn p)
  | _ -> assert false

(* A value given as a union, whose C type this is: of one of its types, or of a narrower union. *)
and gen_widened fn inner union =
  match ty_of fn inner with
  | T_oneof _ as t ->
      let x = fresh fn in
      sprintf "({ %s %s = %s; (%s){ %s.type, %s.value }; })" (c_type t) x (gen fn inner) union x x
  | t ->
      need fn.out t;
      let b = fresh fn in
      sprintf "({ %s *%s = vex_alloc(sizeof *%s); *%s = %s; (%s){ %d, %s }; })" (c_type t) b b b (gen fn inner) union
        (type_id fn.out (List.hd (type_leaves fn.out.u t))) b

(* A value given where the contract n is expected. *)
and gen_as_contract fn inner n =
  match ty_of fn inner with
  (* A union's value already knows its type, by the same number as a contract's. *)
  | T_oneof _ as t ->
      let x = fresh fn in
      sprintf "({ %s %s = %s; (vex_C_%s){ %s.type, %s.value }; })" (c_type t) x (gen fn inner) n x x
  | (T_user (own, _) | T_error own | T_enum own) as t ->
      let b = fresh fn in
      sprintf "({ %s *%s = vex_alloc(sizeof *%s); *%s = %s; (vex_C_%s){ %d, %s }; })" (c_type t) b b b (gen fn inner) n
        (type_id fn.out own) b
  | _ -> assert false

(* The value of a Result, or a return with its error. *)
and gen_try fn inner =
  let it = ty_of fn inner in
  need fn.out fn.gives;
  let tmp = fresh fn in
  (* The Result is owned: its value moves out. *)
  let value = tmp ^ ".value" in
  let failed =
    match fn.frame with
    | None -> sprintf "%sreturn (%s){ .ok = 0, .error = %s.error }; " (exit_releases fn) (c_type fn.gives) tmp
    (* Each try of an async function leaves by the same way out, at the end of its step. *)
    | Some frame ->
        frame.fails <- true;
        sprintf "vex_error = %s.error; vex_place = %d; goto vex_failed; " tmp (leaving_place fn frame)
  in
  sprintf "({ %s %s = %s; if (!%s.ok) { %s} %s; })" (c_type it) tmp (gen fn inner) tmp failed value

(* ---------- Making a value: Name(...) ---------- *)

(* A value of the built-in type with this name. *)
and gen_make fn e name args =
  match (name, args) with
  | "Test", args ->
      let value n = (List.find (fun a -> a.arg_name = n) args).value in
      let name = fresh fn in
      let setup, call = gen_callback fn ~heap:true (value "run") in
      let fields =
        match (value "run").desc with
        | Lambda { l_async = true; _ } ->
            (* call gives "function, values": an async test is started, not run. *)
            let c = call [] in
            let k = String.index c ',' in
            sprintf ".name = %s, .start = %s, .env =%s" name (String.sub c 0 k) (String.sub c (k + 1) (String.length c - k - 1))
        | _ -> sprintf "%s, %s" name (call [])
      in
      sprintf "({ const char *%s = %s; %s(vex_Test){ %s }; })" name (gen fn (value "name")) setup fields
  | "Entry", args ->
      let t = ty_of fn e in
      let k, v = match t with T_entry (k, v) -> (k, v) | _ -> assert false in
      (* Arguments in written order, then the entry. *)
      let temps = List.map (fun a -> (a.arg_name, fresh fn, a.value)) args in
      let decls =
        List.map (fun (n, tmp, value) -> sprintf "%s %s = %s; " (c_type (if n = "key" then k else v)) tmp (gen fn value)) temps
      in
      let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
      sprintf "({ %s(%s){ %s, %s }; })" (String.concat "" decls) (c_type t) (tmp "key") (tmp "value")
  (* A block of its own, hidden with those of what it holds. *)
  | "Secret", [ a ] ->
      let t = match ty_of fn e with T_secret t -> t | _ -> assert false in
      let ct = c_type t and b = fresh fn in
      sprintf "({ %s *%s = vex_alloc(sizeof(%s)); *%s = %s; vex_hide(%s, sizeof(%s)); %s(%s){ %s }; })" ct b ct b (gen fn a.value) b ct
        (hiding fn.out t (sprintf "(*%s)" b)) (c_type (ty_of fn e)) b
  (* A path, a file and a folder are each the path's text. *)
  | ("Path" | "File" | "Directory"), [ a ] -> gen fn a.value
  (* A quantity written in the code was checked while compiling: the value itself. *)
  | (("Duration" | "FileSize") as n), args ->
      let arg f = (List.find (fun a -> a.arg_name = f) args).value in
      if is_result (ty_of fn e) then gen_call fn (sprintf "vex_%s_of" n) [] [ ("value", T_integer); ("unit", T_enum (n ^ "Unit")) ] args
      else sprintf "((vex_%s){ %s, %s })" n (gen fn (arg "value")) (gen fn (arg "unit"))
  (* Those written in the code are records: see infer_desc. *)
  | (("Date" | "Time" | "Period") as n), args -> gen_call fn (sprintf "vex_%s_of" n) [] (Hashtbl.find fn.out.u.fields_of n) args
  (* HTTP values: their arguments in written order, given to the runtime, which keeps them. *)
  | "HttpServer", args ->
      gen_call fn "vex_http_server" [] [ ("port", T_integer); ("max_connections", T_integer); ("max_body_size", T_file_size); ("header_timeout", T_duration); ("stop_timeout", T_duration) ] args
  | "HttpRequest", args ->
      gen_call fn "vex_http_request_new" [] [ ("method", T_enum "HttpMethod"); ("url", T_string); ("body", T_bytes); ("tls", T_tls) ] args
  | "Stop", [] -> "vex_http_stop_new(0)"
  | "WebSocketRoom", [ { value = { desc = Int n; _ }; _ } ] -> sprintf "vex_ws_room_new(%LdLL)" n
  | _ -> assert false

(* A value built from its fields. A declared error's fields go behind its payload. *)
and gen_record fn e name args =
  (* A value goes where a wider type is expected, like an error into a union: its own
     type comes from its name, and its type arguments from the expression. *)
  let rt = match ty_of fn e with T_user (n, _) as t when n = name -> t | _ -> named_type fn.out name in
  let fields = match rt with T_user (n, a) -> fields_of_t fn.out.u n a | _ -> Hashtbl.find fn.out.u.fields_of name in
  let temps = List.map (fun a -> (a.arg_name, fresh fn, a.value)) args and type_of = found_in fields in
  let decls =
    List.map (fun (n, tmp, v) -> sprintf "%s %s = %s; " (c_type (Option.get (type_of n))) tmp (gen fn v)) temps
  in
  let init =
    match temps with
    | [] -> "0"
    | _ -> String.concat ", " (List.map (fun (n, tmp, _) -> sprintf ".f_%s = %s" n tmp) temps)
  in
  match rt with
  | T_error _ ->
      let p = fresh fn in
      sprintf
        "({ %svex_P_%s *%s = vex_alloc(sizeof *%s); *%s = (vex_P_%s){ %s }; (VexError){ VEX_KIND_%s, 0, %s }; })"
        (String.concat "" decls) name p p p name init name p
  | _ -> sprintf "({ %s(%s){ %s }; })" (String.concat "" decls) (c_type rt) init

(* ---------- Calls ---------- *)

(* A call: the arguments are evaluated in the order they are written, into temporaries,
   then passed in parameter order. [first] holds what comes before them (a receiver).
   With [borrow], the function only borrows its texts: a variable is passed as it is, and
   any other text is released after the call, with [after]. *)
and gen_call fn ?(borrow = false) ?(after = "") cname first (params : (string * ty) list) args =
  let type_of = found_in params in
  let temps =
    List.map
      (fun a ->
        let t = Option.get (type_of a.arg_name) in
        match a.value.desc with
        | Var x when borrow && counted fn.out t -> (a.arg_name, (var_c fn x, "", ""))
        (* A text written in the code is never freed. *)
        | Text ([] | [ Lit _ ]) when borrow -> (a.arg_name, (gen fn a.value, "", ""))
        | _ ->
            let tmp = fresh fn in
            ( a.arg_name,
              ( tmp,
                sprintf "%s %s = %s; " (c_type t) tmp (gen fn a.value),
                if borrow then release fn t tmp else "" ) ))
      args
  in
  let temp_of = found_in temps in
  let passed = List.map (fun (pn, _) -> let tmp, _, _ = Option.get (temp_of pn) in tmp) params in
  let decls = String.concat "" (List.map (fun (_, (_, d, _)) -> d) temps) in
  let releases = after ^ String.concat "" (List.map (fun (_, (_, _, r)) -> r) temps) in
  let call = sprintf "%s(%s)" cname (String.concat ", " (List.map snd first @ passed)) in
  if releases = "" then sprintf "({ %s%s%s; })" (String.concat "" (List.map fst first)) decls call
  else
    let r = fresh fn in
    sprintf "({ %s%s__auto_type %s = %s; %s%s; })" (String.concat "" (List.map fst first)) decls r call releases r

(* The value a function is called on, evaluated before its arguments. *)
and gen_receiver fn receiver =
  let t = ty_of fn receiver in
  let x = fresh fn in
  (sprintf "%s %s = %s; " (c_type t) x (gen fn receiver), x)

(* A call of a function of the program. *)
and gen_known_call fn call =
  let first = Option.map (gen_receiver fn) call.receiver in
  gen_call fn (callee fn call) (Option.to_list first) (params_for fn call) call.args

(* A field holding a function, of type t: called with the values it was created among. *)
and gen_field_call fn receiver f t args =
  let rt = ty_of fn receiver in
  let r = fresh fn and called = fresh fn in
  let first = (sprintf "%s %s = %s; %s %s = %s; " (c_type rt) r (gen fn receiver) (c_type t) called (field_c r rt f), called ^ ".env") in
  gen_call fn ~borrow:true ~after:(release fn rt r) (called ^ ".fn") [ first ] (params_of_function t) args

(* A built-in function of a type: Type.function(...). *)
and gen_static fn e n m args =
  match (n, m, args) with
  | "Output", "log", [ a ] -> gen_call fn ~borrow:true "vex_output_log" [] [ (a.arg_name, T_string) ] [ a ]
  | "Random", (("integer" | "decimal") as m), args ->
      (* The arguments in written order, then passed as minimum, maximum (and scale). *)
      let temps = List.map (fun a -> (a.arg_name, fresh fn, a.value)) args in
      let decls = List.map (fun (_, tmp, v) -> sprintf "%s %s = %s; " (c_type (ty_of fn v)) tmp (gen fn v)) temps in
      let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
      let passed = List.map tmp (if m = "decimal" then [ "minimum"; "maximum"; "scale" ] else [ "minimum"; "maximum" ]) in
      sprintf "({ %svex_random_%s(%s); })" (String.concat "" decls) m (String.concat ", " passed)
  | "Random", "boolean", [] -> "((int)(vex_random_u64() & 1))"
  | "Input", "line", [] -> "vex_input_line()"
  (* Clock.sleep waited at its statement's pause point (see pause_point). *)
  | "Clock", "sleep", [ _ ] -> "0"
  | "Clock", "now", [] -> "vex_instant_now()"
  | "Clock", "stopwatch", [] -> "vex_now()"
  | "Tls", "system", [] -> "((vex_Tls){ 0 })"
  | "Input", "lines", [] -> "vex_input_lines()"
  | "Random", "bytes", [ a ] -> sprintf "vex_random_bytes(%s)" (gen fn a.value)
  | "Random", "pick", [ a ] ->
      let lt = ty_of fn a.value in
      let item = match lt with T_list t -> t | _ -> assert false in
      let l = fresh fn and r = fresh fn in
      sprintf "({ %s %s = %s; %s %s = { 0 }; if (%s.length) %s.value = %s; %s%s; })"
        (c_type lt) l (gen fn a.value) (c_type (ty_of fn e)) r l r
        (boxed fn item (sprintf "((%s *)%s.items)[vex_random_below((uint64_t)%s.length)]" (c_type item) l l))
        (release fn lt l) r
  | "Random", "shuffle", [ a ] ->
      (* Fisher-Yates on a copy: every order is as likely. *)
      let lt = ty_of fn a.value in
      let item = match lt with T_list t -> t | _ -> assert false in
      let it = c_type item in
      let l = fresh fn and b = fresh fn and i = fresh fn and j = fresh fn and x = fresh fn and r = fresh fn in
      sprintf
        "({ %s %s = %s; %s *%s = %s; \
         for (int64_t %s = %s.length - 1; %s > 0; %s--) { int64_t %s = (int64_t)vex_random_below((uint64_t)%s + 1); %s %s = %s[%s]; %s[%s] = %s[%s]; %s[%s] = %s; } \
         %s %s = { %s.length, %s }; %s%s; })"
        (c_type lt) l (gen fn a.value) it b (copied fn item (l ^ ".length") (l ^ ".items"))
        i l i i j i it x b i b i b j b j x
        (c_type lt) r l b (release fn lt l) r
  | "Symbol", "from_codes", [ a ] ->
      let l = fresh fn and r = fresh fn in
      sprintf "({ vex_List_Integer %s = %s; __auto_type %s = vex_Symbol_from_codes(%s); %s%s; })" l (gen fn a.value) r l
        (release fn (T_list T_integer) l) r
  | "Tls", "trusting", [ a ] ->
      let text = fresh fn and r = fresh fn in
      sprintf "({ const char *%s = %s; __auto_type %s = vex_Tls_trusting(%s); %s%s; })" text (gen fn a.value) r text (release fn T_string text) r
  | "Path", "from_parts", [ a ] ->
      let l = fresh fn and r = fresh fn in
      sprintf "({ vex_List_String %s = %s; __auto_type %s = vex_path_from_parts(%s.length, (const char **)%s.items); %s%s; })" l
        (gen fn a.value) r l l (release fn (T_list T_string) l) r
  | "Bytes", "from_integers", [ a ] ->
      let l = fresh fn and r = fresh fn in
      sprintf "({ vex_List_Integer %s = %s; __auto_type %s = vex_Bytes_from_integers(%s); %s%s; })" l (gen fn a.value) r l
        (release fn (T_list T_integer) l) r
  | "Test", "run", [ a ] ->
      test_runner fn.out;
      sprintf "vex_test_run(%s)" (gen fn a.value)
  | "Assert", "equal", args when (match ty_of fn (List.hd args).value with T_duration | T_instant | T_enum _ | T_user _ | T_oneof _ | T_list _ | T_maybe _ | T_map _ | T_entry _ | T_set _ | T_secret _ -> true | _ -> false) ->
      let t = ty_of fn (List.hd args).value in
      (* The arguments in written order; the message shows the expected value first. *)
      let temps = List.map (fun a -> (a.arg_name, fresh fn)) args in
      let decls = List.map (fun a -> sprintf "%s %s = %s; " (c_type t) (List.assoc a.arg_name temps) (gen fn a.value)) args in
      let actual = List.assoc "actual" temps and expected = List.assoc "expected" temps in
      let r = fresh fn and se = fresh fn and sa = fresh fn and msg = fresh fn in
      sprintf "({ %sResult_Nothing_Error %s; if (%s) %s = vex_assertion(1, 0); else { const char *%s = %s, *%s = %s; const char *%s = vex_concat(5, \"Expected \", %s, \", but got \", %s, \".\"); vex_release_text(%s); vex_release_text(%s); %s = vex_assertion(0, %s); } %s%s%s; })"
        (String.concat "" decls) r (eq fn.out t actual expected) r se (show fn.out t expected) sa (show fn.out t actual) msg se sa se sa r msg
        (release fn t actual) (release fn t expected) r
  | "Assert", m, args ->
      (* The arguments, in written order, then passed in parameter order. *)
      let params = match m with "equal" -> [ "actual"; "expected" ] | "fail" -> [ "message" ] | _ -> [ "value" ] in
      let temps = List.map (fun a -> (a.arg_name, fresh fn, a.value)) args in
      let decls = List.map (fun (_, tmp, v) -> sprintf "%s %s = %s; " (c_type (ty_of fn v)) tmp (gen fn v)) temps in
      let passed = List.map (fun pn -> let _, tmp, _ = List.find (fun (n, _, _) -> n = pn) temps in tmp) params in
      let called =
        match m with
        | "equal" ->
            let _, _, v = List.hd temps in
            "vex_assert_equal_" ^ mangle (ty_of fn v)
        | _ -> "vex_assert_" ^ m
      in
      let releases =
        if m = "fail" then ""
        else String.concat "" (List.map (fun (_, tmp, v) -> release fn (ty_of fn v) tmp) temps)
      in
      if releases = "" then sprintf "({ %s%s(%s); })" (String.concat "" decls) called (String.concat ", " passed)
      else
        let r = fresh fn in
        sprintf "({ %s__auto_type %s = %s(%s); %s%s; })" (String.concat "" decls) r called (String.concat ", " passed) releases r
  | "Stop", "on_signal", [] -> "vex_http_stop_new(1)"
  | "HttpResponse", "text", args ->
      gen_call fn "vex_http_response_text" [] [ ("status", T_enum "HttpStatus"); ("content", T_string) ] args
  | "HttpResponse", "html", args ->
      gen_call fn "vex_http_response_html" [] [ ("status", T_enum "HttpStatus"); ("content", T_string) ] args
  | "HttpResponse", "bytes", args ->
      gen_call fn "vex_http_response_bytes" [] [ ("status", T_enum "HttpStatus"); ("content", T_bytes); ("content_type", T_string) ] args
  | "HttpResponse", "websocket", args ->
      gen_call fn "vex_http_response_websocket" [] [ ("origins", T_list T_string); ("max_message_size", T_file_size); ("ping_every", T_duration); ("handler", websocket_handler) ] args
  | "HttpResponse", "json", args ->
      (* The status, then the value, written as JSON like to_json(). *)
      let status = List.find (fun a -> a.arg_name = "status") args and value = List.find (fun a -> a.arg_name = "content") args in
      let t = ty_of fn value.value in
      let st = fresh fn and x = fresh fn and o = fresh fn in
      let first, second =
        let s = sprintf "vex_E_HttpStatus %s = %s; " st (gen fn status.value) and v = sprintf "%s %s = %s; " (c_type t) x (gen fn value.value) in
        if (List.hd args).arg_name = "status" then (s, v) else (v, s)
      in
      sprintf "({ %s%svex_JsonOut %s = { 0, 0, 0 }; %s(&%s, %s); %svex_http_response_json(%s, vex_out_done(&%s)); })" first second o
        (json_writer fn.out t) o x (release fn t x) st o
  | _ -> assert false

(* A built-in function of a value: value.function(...). *)
and gen_method fn e receiver m args =
  match (ty_of fn receiver, m, args) with
  | t, "to_json", [] ->
      let x = fresh fn and o = fresh fn in
      sprintf "({ %s %s = %s; vex_JsonOut %s = { 0, 0, 0 }; %s(&%s, %s); %svex_out_done(&%s); })" (c_type t) x (gen fn receiver) o
        (json_writer fn.out t) o x (release fn t x) o
  | T_string, "parse_json", [] ->
      let rt = ty_of fn e in
      let t = match rt with T_result (t, _) -> t | _ -> assert false in
      let x = fresh fn and r = fresh fn in
      sprintf "({ const char *%s = %s; %s %s = { 0 }; %s.ok = vex_json_parse(%s, &%s.value, &%s, &%s.error); vex_release_text(%s); %s; })" x (gen fn receiver)
        (c_type rt) r r x r (json_reader fn.out t) r x r
  (* request.json<Book>(): the body, read where it is like parse_json reads a text. *)
  | ((T_http_request | T_http_response) as ht), "json", [] ->
      let rt = ty_of fn e in
      let t = match rt with T_result (t, _) -> t | _ -> assert false in
      let q = fresh fn and r = fresh fn in
      sprintf
        "({ %s %s = %s; %s %s = { 0 }; if (vex_http_json_ok(%s->headers, %s->body, &%s.error)) %s.ok = vex_json_parse_body(&%s->body, vex_only_user(%s), &%s.value, &%s, &%s.error); %s%s; })"
        (c_type ht) q (gen fn receiver) (c_type rt) r q q r r q q r (json_reader fn.out t) r (release fn ht q) r
  | T_secret t, "reveal", [] ->
      let x = fresh fn and r = fresh fn in
      let place = sprintf "(*(%s *)%s.value)" (c_type t) x in
      sprintf "({ %s %s = %s; %s %s = %s; %s%s; })" (c_type (T_secret t)) x (gen fn receiver) (c_type t) r (share fn t place) (release fn (T_secret t) x) r
  | ((T_enum _ | T_user _ | T_oneof _ | T_list _ | T_map _ | T_entry _ | T_set _ | T_secret _) as t), "equals", [ a ] ->
      let x = fresh fn and y = fresh fn and r = fresh fn in
      sprintf "({ %s %s = %s; %s %s = %s; int %s = %s; %s%s%s; })" (c_type t) x (gen fn receiver) (c_type t) y (gen fn a.value) r
        (eq fn.out t x y) (release fn t x) (release fn t y) r
  (* Channels: sender() borrows the receiving end; send and receive start a frame of the
     runtime, owning the channel and the value (see channels.c there). *)
  | T_channel _, "sender", [] ->
      let x = fresh fn and r = fresh fn in
      sprintf "({ vex_ChanEnd *%s = %s; vex_Chan *%s = vex_chan_sender(%s); vex_chan_end_release(%s); %s; })" x (gen fn receiver) r x x r
  | T_channel t, "receive", [ w ] ->
      let x = fresh fn in
      sprintf "({ vex_ChanEnd *%s = %s; vex_chan_receive(%s, %s, vex_Duration_total(%s)); })" x (gen fn receiver) x (chan_drop fn.out t) (gen fn w.value)
  | T_sender t, "send", args ->
      let x = fresh fn and b = fresh fn and w = fresh fn in
      (* The arguments in written order, then the value goes in its block. *)
      let temps = List.map (fun a -> (a.arg_name, fresh fn, a.value)) args in
      let decls = List.map (fun (_, tmp, v) -> sprintf "%s %s = %s; " (c_type (ty_of fn v)) tmp (gen fn v)) temps in
      let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
      sprintf "({ vex_Chan *%s = %s; %s%s *%s = vex_alloc(sizeof(%s)); *%s = %s; int64_t %s = vex_Duration_total(%s); vex_chan_send(%s, %s, %s); })" x (gen fn receiver)
        (String.concat "" decls) (c_type t) b (c_type t) b (tmp "value") w (tmp "within") x b w
  | T_list _, m, args -> gen_list_method fn e receiver m args
  | T_map (k, v), m, args -> gen_map_method fn receiver k v m args
  | T_set t, m, args -> gen_set_method fn receiver t m args
  (* Bytes nothing else uses grow in place, so append is given theirs, and lent the value. *)
  | T_bytes, "append", [ a ] ->
      let x = fresh fn and y = fresh fn and r = fresh fn in
      sprintf "({ vex_Bytes %s = %s; vex_Bytes %s = %s; vex_Bytes %s = vex_Bytes_append(%s, %s); %s%s; })" x (gen fn receiver) y (gen fn a.value) r x y (release fn T_bytes y) r
  | T_enum "HttpStatus", "code", [] -> sprintf "vex_HttpStatus_code(%s)" (gen fn receiver)
  | t, "message", [] when is_error t ->
      let x = fresh fn and r = fresh fn in
      sprintf "({ VexError %s = %s; const char *%s = vex_error_message(%s); %s%s; })" x (gen fn receiver) r x
        (release fn t x) r
  (* A WebSocket's client: what the handler gives has any type, so the runtime is told
     where the handler's frame holds it, and how to release it. *)
  | _, "open", args ->
      let t = match ty_of fn e with T_async (T_result (t, _)) | T_result (t, _) -> t | _ -> assert false in
      let handler = T_func (true, [ ("socket", T_web_socket) ], t) in
      need fn.out handler;
      let name = "vex_ws_open_" ^ mangle t in
      once fn.out name (fun () ->
        let view = async_view fn.out t and drop = chan_drop fn.out t in
        bprintf fn.out.bodies
          "\nstatic vex_Frame *%s(%s r, vex_Duration within, %s h) {\n  return vex_ws_open(r.f_url, r.f_tls, vex_FileSize_total(r.f_max_message_size), vex_Duration_total(r.f_ping_every), vex_Duration_total(within), h.fn, h.env, __builtin_offsetof(%s, result), sizeof(%s), %s);\n}\n"
          name (c_type websocket_request) (c_type handler) view (c_type t) drop;
        bprintf fn.out.prototypes "static vex_Frame *%s(%s r, vex_Duration within, %s h);\n" name (c_type websocket_request) (c_type handler));
      let r = fresh fn in
      gen_call fn ~borrow:true ~after:(release fn websocket_request r) name
        [ (sprintf "%s %s = %s; " (c_type websocket_request) r (gen fn receiver), r) ]
        [ ("within", T_duration); ("handler", handler) ] args
  | rt, m, args ->
      let ((_, x) as first) = gen_receiver fn receiver in
      let _, _, params, _ = List.find (fun (r, name, _, _) -> r = rt && name = m) methods in
      let first, after =
        match receiver.desc with
        | Var x when counted fn.out rt -> (("", var_c fn x), "")
        | _ -> (first, if counted fn.out rt then release fn rt x else "")
      in
      gen_call fn ~borrow:true ~after (sprintf "vex_%s_%s" (mangle rt) m) [ first ] params args

(* ---------- Sets, maps and lists ---------- *)

(* A map from the C list of entries l: their keys and values side by side, then the map. *)
and map_of_entries fn l k v =
  let et = T_entry (k, v) in
  need fn.out et;
  let ks = fresh fn and vs = fresh fn and i = fresh fn and m = fresh fn in
  let hash, equals = map_key_fns k in
  sprintf
    "%s *%s = vex_alloc(%s.length * sizeof(%s)); %s *%s = vex_alloc(%s.length * sizeof(%s)); for (int64_t %s = 0; %s < %s.length; %s++) { %s[%s] = ((%s *)%s.items)[%s].f_key; %s[%s] = ((%s *)%s.items)[%s].f_value; } vex_Map %s = vex_map_build(%s.length, %s, %s, sizeof(%s), sizeof(%s), %s, %s); vex_free(%s); vex_free(%s); %s"
    (c_type k) ks l (c_type k) (c_type v) vs l (c_type v) i i l i ks i (c_type et) l i vs i (c_type et) l i m l ks vs
    (c_type k) (c_type v) hash equals ks vs m

(* Statements putting key, and value for a map, in the map m, C variables that are all used
   up. A map nothing else uses is changed in place, and any other is copied first: either
   way, m is then the new map. A key that is there keeps its place, with the new value. *)
and map_put fn m k v key value =
  let kt = c_type k and hash, equals = map_key_fns k in
  let vs = match v with Some v -> sprintf "sizeof(%s)" (c_type v) | None -> "0" in
  let c = fresh fn and j = fresh fn and slot = fresh fn in
  let mt = match v with Some v -> T_map (k, v) | None -> T_set k in
  let replace =
    match (v, value) with
    | Some v, Some value ->
        let at = sprintf "((%s *)%s.values)[%s]" (c_type v) m j in
        sprintf "%s%s = %s; " (release fn v at) at value
    | _ -> ""
  in
  sprintf
    "if (!vex_only_user(%s.keys)) { vex_Map %s = vex_map_copy(%s, sizeof(%s), %s); %s%s%s = %s; } uint64_t %s; int64_t %s = vex_map_look(%s, &%s, sizeof(%s), %s, %s, &%s); if (%s >= 0) { %s%s} else vex_map_add(&%s, &%s, &%s, sizeof(%s), %s, %s, %s); "
    m c m kt vs (own_map fn c k v) (release fn mt m) m c slot j m key kt hash equals slot j replace (release fn k key) m key
    (Option.value ~default:key value) kt vs hash slot

(* The functions of a Set. The receiver, then the argument, are evaluated in written order. *)
and gen_set_method fn receiver t m args =
  let ct = c_type t in
  let hash, equals = map_key_fns t in
  let sv = fresh fn and arg = fresh fn in
  let outer =
    sprintf "vex_Map %s = %s; %s" sv (gen fn receiver)
      (match args with
       | [ a ] -> sprintf "%s %s = %s; " (c_type (ty_of fn a.value)) arg (gen fn a.value)
       | _ -> "")
  in
  let fns = sprintf "sizeof(%s), %s, %s" ct hash equals in
  (* The set and its argument are evaluated first, outside, and released once the value is
     made: a new set holds copies, and takes its own share of each. *)
  let pre = "" in
  let finish code =
    let r = fresh fn in
    sprintf "({ %s__auto_type %s = %s; %s%s%s; })" outer r code (release fn (ty_of fn receiver) sv)
      (match args with [ a ] -> release fn (ty_of fn a.value) arg | _ -> "")
      r
  in
  let built code =
    let mp = fresh fn in
    sprintf "({ vex_Map %s = %s; %s%s; })" mp code (own_map fn mp t None) mp
  in
  match m with
  | "with" -> sprintf "({ %s%s%s; })" outer (map_put fn sv t None arg None) sv
  | _ ->
  finish @@
  match m with
  | "length" -> sprintf "({ %s%s.length; })" pre sv
  | "is_empty" -> sprintf "({ %s%s.length == 0; })" pre sv
  | "has" -> sprintf "({ %svex_map_find(%s, &%s, %s) >= 0; })" pre sv arg fns
  | "without" -> built (sprintf "vex_map_without(%s, &%s, sizeof(%s), 0, %s, %s)" sv arg ct hash equals)
  | "union" ->
      (* The set itself when the other one adds nothing: one more user. *)
      let mp = fresh fn in
      let own = match own_map fn mp t None with "" -> "" | own -> sprintf " else { %s}" own in
      sprintf "({ vex_Map %s = vex_set_union(%s, %s, %s); if (%s.keys == %s.keys) vex_retain(%s.keys);%s %s; })" mp sv arg fns mp sv mp own mp
  | "intersection" -> built (sprintf "vex_set_keep(%s, %s, 1, %s)" sv arg fns)
  | "difference" -> built (sprintf "vex_set_keep(%s, %s, 0, %s)" sv arg fns)
  | "values" ->
      need fn.out (T_list t);
      sprintf "({ %s(%s){ %s.length, %s }; })" pre (c_type (T_list t)) sv (copied fn t (sv ^ ".length") (sv ^ ".keys"))
  | _ -> assert false

(* The functions of a Map. The receiver, then the arguments, are evaluated in written order. *)
and gen_map_method fn receiver k v m args =
  let kt = c_type k and vt = c_type v in
  let hash, equals = map_key_fns k in
  let mv = fresh fn in
  let temps = List.map (fun a -> (a.arg_name, fresh fn, a.value)) args in
  let decls =
    String.concat ""
      (List.map (fun (n, tmp, value) -> sprintf "%s %s = %s; " (if n = "key" then kt else vt) tmp (gen fn value)) temps)
  in
  let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
  (* The map and the arguments are evaluated first, outside, and released once the value
     is made: a new map holds copies, and takes its own share of each. *)
  let outer = sprintf "vex_Map %s = %s; %s" mv (gen fn receiver) decls in
  let pre = "" in
  let finish code =
    let r = fresh fn in
    sprintf "({ %s__auto_type %s = %s; %s%s%s; })" outer r code (release fn (ty_of fn receiver) mv)
      (String.concat "" (List.map (fun (n, tmp, _) -> release fn (if n = "key" then k else v) tmp) temps))
      r
  in
  let built code =
    let mp = fresh fn in
    sprintf "({ vex_Map %s = %s; %s%s; })" mp code (own_map fn mp k (Some v)) mp
  in
  let find () = sprintf "vex_map_find(%s, &%s, sizeof(%s), %s, %s)" mv (tmp "key") kt hash equals in
  let list_of t items = need fn.out (T_list t); sprintf "(%s){ %s.length, %s }" (c_type (T_list t)) mv (copied fn t (mv ^ ".length") items) in
  match m with
  | "with" -> sprintf "({ %s%s%s; })" outer (map_put fn mv k (Some v) (tmp "key") (Some (tmp "value"))) mv
  | _ ->
  finish @@
  match m with
  | "length" -> sprintf "({ %s%s.length; })" pre mv
  | "is_empty" -> sprintf "({ %s%s.length == 0; })" pre mv
  (* A Maybe of a value has a share of it, in a block of its own. *)
  | "get" ->
      let r = fresh fn and j = fresh fn in
      need fn.out (T_maybe v);
      sprintf "({ %s%s %s = { 0 }; int64_t %s = %s; if (%s >= 0) %s.value = %s; %s; })" pre
        (c_type (T_maybe v)) r j (find ()) j r (boxed fn v (sprintf "((%s *)%s.values)[%s]" vt mv j)) r
  | "has" -> sprintf "({ %s%s >= 0; })" pre (find ())
  | "without" -> built (sprintf "vex_map_without(%s, &%s, sizeof(%s), sizeof(%s), %s, %s)" mv (tmp "key") kt vt hash equals)
  | "keys" -> sprintf "({ %s%s; })" pre (list_of k (mv ^ ".keys"))
  | "values" -> sprintf "({ %s%s; })" pre (list_of v (mv ^ ".values"))
  | "entries" ->
      let et = T_entry (k, v) in
      need fn.out et;
      let items = fresh fn and i = fresh fn in
      let fn = not_apart fn in
      sprintf
        "({ %s%s *%s = vex_alloc(%s.length * sizeof(%s)); for (int64_t %s = 0; %s < %s.length; %s++) %s[%s] = (%s){ %s, %s }; %s; })"
        pre (c_type et) items mv (c_type et) i i mv i items i (c_type et)
        (share fn k (sprintf "((%s *)%s.keys)[%s]" kt mv i)) (share fn v (sprintf "((%s *)%s.values)[%s]" vt mv i))
        (sprintf "(%s){ %s.length, %s }" (c_type (T_list et)) mv items)
      |> fun code -> need fn.out (T_list et); code
  | _ -> assert false

(* The functions of a List. The receiver, then the arguments, are evaluated in written order. *)
and gen_list_method fn e receiver m args =
  let fn = not_apart fn in
  let lt = ty_of fn receiver in
  let item = match lt with T_list t -> t | _ -> assert false in
  let it = c_type item in
  let l = fresh fn in
  let at i = sprintf "((%s *)%s.items)[%s]" it l i in
  let rt = match ty_of fn e with T_async t -> t | t -> t in
  let value n = (List.find (fun a -> a.arg_name = n) args).value in
  (* Plain arguments in written order; a function argument has nothing to evaluate. *)
  let temps =
    List.filter_map
      (fun a ->
        match a.value.desc with
        | Lambda _ -> None
        | _ ->
            let tmp = fresh fn in
            Some (a.arg_name, tmp, sprintf "%s %s = %s; " (c_type (ty_of fn a.value)) tmp (gen fn a.value)))
      args
  in
  let tmp n = let _, t, _ = List.find (fun (x, _, _) -> x = n) temps in t in
  (* The list and the arguments are evaluated first, outside; the list is released once the
     value is made. *)
  let outer = sprintf "%s %s = %s; %s" (c_type lt) l (gen fn receiver) (String.concat "" (List.map (fun (_, _, d) -> d) temps)) in
  let pre = "" in
  let finish code =
    let r = fresh fn in
    sprintf "({ %s__auto_type %s = %s; %s%s; })" outer r code (release fn lt l) r
  in
  let i = fresh fn in
  let loop body = sprintf "for (int64_t %s = 0; %s < %s.length; %s++) { %s }" i i l i body in
  match m with
  (* A list nothing else uses grows in place, and any other is copied first: either way, it
     is then the new list. *)
  | "append" ->
      let a = fresh fn in
      let own = loop (sprintf "%s[%s] = %s;" a i (share fn item (sprintf "%s[%s]" a i))) in
      sprintf
        "({ %sif (!vex_only_user(%s.items)) { %s *%s = vex_copy(%s.items, %s.length, sizeof(%s)); %s%s%s.items = %s; } %s.items = vex_room(%s.items, %s.length, sizeof(%s)); ((%s *)%s.items)[%s.length++] = %s; %s; })"
        outer l it a l l it (if counted fn.out item then own ^ " " else "") (release fn lt l) l a l l l it it l l (tmp "value") l
  | _ ->
  finish @@
  match m with
  | "length" -> sprintf "({ %s%s.length; })" pre l
  | "is_empty" -> sprintf "({ %s%s.length == 0; })" pre l
  (* A Maybe of an item has a share of it, in a block of its own. *)
  | "get" ->
      let r = fresh fn and ix = tmp "index" in
      sprintf "({ %s%s %s = { 0 }; if (%s >= 0 && %s < %s.length) %s.value = %s; %s; })" pre (c_type rt) r ix ix l r
        (boxed fn item (at ix)) r
  | "first" ->
      let r = fresh fn in
      sprintf "({ %s%s %s = { 0 }; if (%s.length) %s.value = %s; %s; })" pre (c_type rt) r l r (boxed fn item (at "0")) r
  | "last" ->
      let r = fresh fn in
      sprintf "({ %s%s %s = { 0 }; if (%s.length) %s.value = %s; %s; })" pre (c_type rt) r l r
        (boxed fn item (at (l ^ ".length - 1"))) r
  | "find" ->
      let setup, call = gen_callback fn (value "with") in
      let r = fresh fn in
      sprintf "({ %s%s%s %s = { 0 }; %s %s; })" pre setup (c_type rt) r
        (loop (sprintf "if (%s) { %s.value = %s; break; }" (call [ at i ]) r (boxed fn item (at i))))
        r
  | "to_path" -> sprintf "%svex_path_from_parts(%s.length, (const char **)%s.items)" pre l l
  | "join" ->
      let r = fresh fn in
      sprintf "({ %sconst char *%s = vex_join(%s.length, (const char **)%s.items, %s); vex_release_text(%s); %s; })" pre r l l
        (tmp "separator") (tmp "separator") r
  (* Fewer values in the set or map than items in the list: one was there twice. *)
  | "to_set" | "to_map" ->
      let hash, equals = map_key_fns (match item with T_entry (k, _) -> k | t -> t) in
      let built =
        match item with
        | T_entry (k, v) ->
            let mp = fresh fn in
            sprintf "({ vex_Map %s = ({ %s; }); %s%s; })" mp (map_of_entries fn l k v) (own_map fn mp k (Some v)) mp
        | _ ->
            let mp = fresh fn in
            sprintf "({ vex_Map %s = vex_map_build(%s.length, %s.items, %s.items, sizeof(%s), 0, %s, %s); %s%s; })" mp l l l
              (c_type item) hash equals (own_map fn mp item None) mp
      in
      let r = fresh fn in
      sprintf "({ %s%s %s = { .ok = 1, .value = %s }; if (%s.value.length < %s.length) { %s%s = (%s){ .ok = 0, .error = (VexError){ VEX_KIND_%s, 0, 0 } }; } %s; })"
        pre (c_type rt) r built r l (release fn (match rt with T_result (v, _) -> v | _ -> assert false) (r ^ ".value")) r (c_type rt)
        (if m = "to_set" then "DuplicateValueError" else "DuplicateKeyError")
        r
  | "unique" ->
      let hash, equals = map_key_fns item and s = fresh fn in
      (* The map's keys become the list's block: the rest of the map is freed. *)
      sprintf "({ %svex_Map %s = vex_map_build(%s.length, %s.items, %s.items, sizeof(%s), 0, %s, %s); %svex_free(%s.values); vex_free(%s.slots); (%s){ %s.length, vex_fit(%s.keys, %s.length, %s.length, sizeof(%s)) }; })"
        pre s l l l it hash equals (own_map fn s item None) s s (c_type lt) s s s l it
  | "sum" ->
      let r = fresh fn in
      sprintf "({ %s%s %s = { .ok = 1 }; %s %s; })" pre (c_type rt) r
        (loop (sprintf "%s = vex_%s_plus(%s.value, %s); if (!%s.ok) break;" r (mangle item) r (at i) r))
        r
  | "map" ->
      let setup, call = gen_callback fn (value "with") in
      let out_t = match rt with T_list t -> c_type t | _ -> assert false in
      let a = fresh fn in
      sprintf "({ %s%s%s *%s = vex_alloc(%s.length * sizeof(%s)); %s (%s){ %s.length, %s }; })" pre setup out_t a l out_t
        (loop (sprintf "%s[%s] = %s;" a i (call [ at i ])))
        (c_type rt) l a
  | "filter" ->
      let setup, call = gen_callback fn (value "with") in
      let a = fresh fn and k = fresh fn in
      sprintf "({ %s%s%s *%s = vex_alloc(%s.length * sizeof(%s)); int64_t %s = 0; %s (%s){ %s, vex_fit(%s, %s, %s.length, sizeof(%s)) }; })" pre setup it a l it k
        (loop (sprintf "if (%s) %s[%s++] = %s;" (call [ at i ]) a k (share fn item (at i))))
        (c_type lt) k a k l it
  (* The function is given what was made so far, so it can change it in place. *)
  | "aggregate" ->
      let setup, call = gen_callback fn ~gives_last:true (value "with") in
      let r = fresh fn in
      (match rt with
       | T_result (v, _) ->
           let next = fresh fn in
           let drop = release fn v (r ^ ".value") in
           sprintf "({ %s%s%s %s = { .ok = 1, .value = %s }; %s %s; })" pre setup (c_type rt) r (tmp "start")
             (loop (sprintf "%s %s = %s; %s%s = %s; if (!%s.ok) break;" (c_type rt) next (call [ at i; hand_over fn v (r ^ ".value") ]) drop r next r))
             r
       | _ ->
           let next = fresh fn in
           let drop = release fn rt r in
           sprintf "({ %s%s%s %s = %s; %s %s; })" pre setup (c_type rt) r (tmp "start")
             (loop (sprintf "%s %s = %s; %s%s = %s;" (c_type rt) next (call [ at i; hand_over fn rt r ]) drop r next))
             r)
  | _ -> assert false

(* ---------- Matches ----------

   A match is a value, "({ ... })"; with [into], a C block storing its value there instead,
   since an async function cannot resume inside a value (see pause_point). The checker
   guarantees the arms cover every value, so the last arm needs no test. *)

and gen_match fn ?into e scrutinee arms =
  let st = ty_of fn scrutinee and rt = ty_of fn e in
  let s = fresh fn and r = match into with Some place -> place | None -> fresh fn in
  let result pre branches =
    match into with
    | None -> sprintf "({ %s%s %s; %s %s; })" pre (c_type rt) r branches r
    | Some _ -> sprintf "{ %s%s } " pre branches
  in
  match st with
  | T_boolean ->
      let arm v = gen_arm (in_arm fn) r (arm_for arms "Boolean" v).body in
      let pre = sprintf "int %s = %s; " s (gen fn scrutinee) in
      let yes = arm "True" in
      let no = arm "False" in
      result pre (sprintf "if (%s) { %s } else { %s }" s yes no)
  | T_enum n ->
      let branches =
        branches_of arms (fun a ->
          let v = match a.pattern with P_variant (_, v) -> v | P_type _ -> assert false in
          (sprintf "%s.tag == %d" s (variant_tag fn.out.u n v), sprintf "{ %s }" (gen_arm (in_arm fn) r a.body)))
      in
      result (sprintf "%s %s = %s; " (c_type st) s (gen fn scrutinee)) branches
  | _ ->
  let value, done_ = scrutinee_of fn scrutinee in
  let pre = sprintf "%s %s = %s; " (c_type st) s value in
  match st with
  | T_maybe t ->
      let some = gen_binding_arm fn r (arm_for arms "Maybe" "Some") t (sprintf "*(%s *)%s.value" (c_type t) s) (fun () -> done_ s) in
      let none = gen_binding_arm fn r (arm_for arms "Maybe" "None") T_nothing "" (fun () -> done_ s) in
      result pre (sprintf "if (%s.value) { %s } else { %s }" s some none)
  | T_result (v, er) ->
      let ok = gen_binding_arm fn r (arm_for arms "Result" "Ok") v (s ^ ".value") (fun () -> done_ s) in
      let error = gen_binding_arm fn r (arm_for arms "Result" "Error") er (s ^ ".error") (fun () -> done_ s) in
      result pre (sprintf "if (%s.ok) { %s } else { %s }" s ok error)
  | T_oneof _ -> result pre (branches_of arms (gen_type_arm fn r s scrutinee st (fun () -> done_ s)))
  (* An error is matched on its kind. *)
  | _ ->
      result pre
        (branches_of arms (fun a ->
          let _, names = type_matched a in
          let test = String.concat " || " (List.map (fun n -> sprintf "%s.kind == VEX_KIND_%s" s n) names) in
          (test, sprintf "{ %s%s }" (done_ s) (gen_arm (in_arm fn) r a.body))))

(* The value a match looks at: a variable, or a field of one, in place; any other value is
   owned, and released once its arm has taken its own share out of it. *)
and scrutinee_of fn (x : expr) =
  match place fn x with
  | Some p -> (p, fun _ -> "")
  | None -> (gen fn x, fun s -> release fn (ty_of fn x) s)

(* An arm that can name what the value holds, a C expression of type t: its variable owns a
   share of it. *)
and gen_binding_arm fn r (a : arm) t held done_ =
  let fn = in_arm fn in
  let bind, owned =
    match a.binding with
    | Some (b, _) when counted fn.out t -> (declare fn t b (share fn t held), [ (b, t) ])
    | Some (b, _) -> (declare fn t b held, [])
    | None -> ("", [])
  in
  bind ^ done_ () ^ gen_arm fn ~owned r a.body

(* A union of types is matched on the number of its type. Inside an arm naming one type,
   the variable matched is that type: a C variable of the same name, declared in the arm,
   hides the union's. *)
and gen_type_arm fn r s scrutinee st done_ (a : arm) =
  let fn = in_arm fn in
  let t, names = type_matched a in
  let t = sub fn t in
  need fn.out t;
  let test = String.concat " || " (List.map (fun n -> sprintf "%s.type == %d" s (type_id fn.out n)) names) in
  let as_type () =
    match t with
    | T_oneof _ -> sprintf "(%s){ %s.type, %s.value }" (c_type t) s s
    | _ -> sprintf "*(%s *)%s.value" (c_type t) s
  in
  (* The narrowed variable hides the union's: the union is still released under the
     name of a copy, or in an async function by its own field, which nothing hides. In
     an arm narrowing it again, that name is already there. *)
  let narrow, hidden =
    match scrutinee.desc with
    | Var x when t <> st && List.mem_assoc x fn.c_names -> (declare fn t x (as_type ()), [])
    | Var x when t <> st ->
        let union = var_c fn x in
        if Option.is_some fn.frame then (declare fn t x (as_type ()), [ (x, union) ])
        else
          let keep = fresh fn in
          (sprintf "%s %s = %s; (void)%s; %s" (c_type st) keep union keep (declare fn t x (as_type ())), [ (x, keep) ])
    | _ -> ("", [])
  in
  let arm = gen_arm { fn with c_names = hidden @ fn.c_names } r a.body in
  (test, sprintf "{ %s%s%s }" narrow (done_ ()) arm)

(* An arm stores its value in [r]: directly, or through the yield ending its block.
   A return inside the block leaves the C function, as it leaves the Vex one.
   [owned]: the values the arm's variable owns. *)
and gen_arm fn ?(owned = []) r = function
  | Value b -> sprintf "%s = %s; %s" r (gen fn b) (String.concat "" (List.map (release_var fn) owned))
  | Block stmts -> sprintf "{ %s}" (gen_block fn r owned stmts)

(* ---------- Anonymous functions ---------- *)

(* An anonymous function, ready to call: the code that prepares it, and how to call it
   on C expressions. It becomes a C function of its own, given the values it uses
   through a struct. With [heap], for a Test, a field or a parameter, those values go
   on the heap, since the function outlives this code. *)
and gen_callback fn ?(heap = false) ?(gives_last = false) (f : expr) : string * (string list -> string) =
  let l = match f.desc with Lambda l -> l | _ -> assert false in
  let id = fresh fn in
  let env_t = id ^ "_env" in
  let ret = sub fn l.l_ret in
  need fn.out ret;
  let captures = List.map (fun (n, t) -> (n, sub fn t)) l.l_captures in
  List.iter (fun (_, t) -> need fn.out t) captures;
  let params = List.map (fun (n, t) -> (n, sub fn t)) l.l_params in
  List.iter (fun (_, t) -> need fn.out t) params;
  write_callback fn id ~gives_last l ret params captures;
  let env_v = fresh fn in
  let init shared = List.map (fun (n, t) -> sprintf ".c_%s = %s" n (if shared then share fn t (var_c fn n) else var_c fn n)) captures in
  (* A stored function outlives this code, so its values go on the heap. *)
  if heap then begin
    let init = String.concat ", " (sprintf ".vex_drop = %s_drop" id :: init true) in
    bprintf fn.out.prototypes "static void %s_drop(void *vex_p);\n" id;
    bprintf fn.out.bodies "\nstatic void %s_drop(void *vex_p) {\n  %s *vex_e = vex_p;\n  (void)vex_e;\n%s}\n" id env_t
      (String.concat "" (List.map (fun (n, t) -> "  " ^ release fn t ("vex_e->c_" ^ n) ^ "\n") captures));
    ( sprintf "%s *%s = vex_alloc(sizeof *%s); *%s = (%s){ %s }; " env_t env_v env_v env_v env_t init,
      fun _ -> sprintf "%s, %s" id env_v )
  end
  else
    ( sprintf "%s %s = { %s }; " env_t env_v (if captures = [] then "0" else String.concat ", " (init false)),
      fun xs -> sprintf "%s(&%s%s)" id env_v (String.concat "" (List.map (fun x -> ", " ^ x) xs)) )

(* The C function id of an anonymous function, and the struct of the values it uses. With
   [gives_last], its last parameter is given, not lent: the function owns it. *)
and write_callback fn id ~gives_last l ret params captures =
  let given =
    if not gives_last then []
    else
      let n, t = List.nth params (List.length params - 1) in
      if counted fn.out t then [ (n, t) ] else []
  in
  (* First, how to release the values it holds: any stored function is released alike. *)
  bprintf fn.out.structs "typedef struct { void (*vex_drop)(void *); %s} %s_env;\n"
    (String.concat "" (List.map (fun (n, t) -> sprintf "%s c_%s; " (c_type t) n) captures))
    id;
  let c_params = "void *vex_envp" ^ String.concat "" (List.map (fun (n, t) -> sprintf ", %s v_%s" (c_type t) n) params) in
  let inside = new_writing fn.out ~stands_for:fn.stands_for ~gives:ret in
  let prelude = sprintf "  %s_env *vex_env = vex_envp;\n  (void)vex_env;\n" id in
  if l.l_async then begin
    (* Its frame keeps its own share of what it is given, since the caller only lends
       it, and may be done with it before the function ends. *)
    let inputs =
      List.map (fun (n, t) -> (n, t, if List.mem_assoc n given then "v_" ^ n else share fn t ("v_" ^ n))) params
      @ List.map (fun (n, t) -> (n, t, share fn t ("vex_env->c_" ^ n))) captures
    in
    let owned = List.filter_map (fun (n, t, _) -> if counted fn.out t then Some (n, t) else None) inputs in
    async_function { inside with apart = fn.apart } ~prelude id c_params inputs owned l.l_body
  end
  else begin
    let unpack =
      String.concat "" (List.map (fun (n, t) -> sprintf "  %s v_%s = vex_env->c_%s; (void)v_%s;\n" (c_type t) n n n) captures)
    in
    c_function fn.out (sprintf "static %s %s(%s)" (c_type ret) id c_params) @@ fun () ->
    prelude ^ unpack ^ gen_body inside given l.l_body
  end

(* ---------- Statements ---------- *)

(* The body of a function, [owned] being the values it owns from the start. *)
and gen_body fn owned stmts = gen_block fn ~indent:true "" owned (mark_stmts Paths.empty stmts)

(* A block, whose yield stores its value in r: after each statement, the values it owns that
   no later statement uses are released. A return or a yield releases them itself. *)
and gen_block fn ?(indent = false) r owned stmts =
  let mine = ref owned in
  let fn = { fn with scopes = mine :: fn.scopes } in
  (* The last statement using each name. *)
  let last = Hashtbl.create 16 in
  List.iteri (fun i s -> List.iter (fun x -> Hashtbl.replace last x i) (names_in_stmts [] [ s ])) stmts;
  let used_after i (x, _) = match Hashtbl.find_opt last x with Some j -> j > i | None -> false in
  let line code = if indent then "  " ^ code ^ "\n" else code in
  let dead_now i =
    let dead, keep = List.partition (fun x -> not (used_after i x)) !mine in
    mine := keep;
    String.concat "" (List.map (release_var fn) dead)
  in
  let first = dead_now (-1) in
  let codes =
    List.mapi
      (fun i s ->
        let code = gen_stmt fn r s in
        match s with
        | Return _ | Yield _ ->
            mine := [];
            line code
        | _ -> line (code ^ dead_now i))
      stmts
  in
  (if first = "" then "" else line first) ^ String.concat "" codes

(* In an async function, a statement awaiting a call, or holding a match that does, is
   written after its pause point. *)
and gen_stmt fn r s =
  let fn, pause = if Option.is_some fn.frame then pause_point fn s else (fn, "") in
  let code =
    match s with
    | Variable (name, _, e) ->
        let value = gen fn e in
        let t = ty_of fn e in
        let code =
          if Option.is_some fn.frame then sprintf "%s = %s; " (variable_field fn t name) value
          else sprintf "%s v_%s = %s; " (c_type t) name value
        in
        if counted fn.out t then (let mine = List.hd fn.scopes in mine := (name, t) :: !mine);
        code
    | Return (_, { desc = Again { desc = Call call | Await (Async_call { desc = Call call; _ }); _ }; _ }) -> gen_again fn call
    | Return (_, e) -> gen_return fn (gen fn e)
    | Yield e -> sprintf "%s = %s; %s" r (gen fn e) (String.concat "" (List.rev_map (release_var fn) !(List.hd fn.scopes)))
    | Expr_stmt e when counted fn.out (ty_of fn e) -> release fn (ty_of fn e) (gen fn e)
    | Expr_stmt e -> sprintf "(void)(%s); " (gen fn e)
  in
  pause ^ code

(* Leaving the function with v, a C expression. *)
and gen_return fn v =
  match fn.frame with
  | Some frame -> sprintf "{ F->base.result = %s; %sreturn VEX_DONE; } " v (frame_releases fn frame)
  | None ->
      let releases = exit_releases fn in
      if releases = "" then sprintf "return %s; " v
      else
        let t = fresh fn in
        sprintf "{ __auto_type %s = %s; %sreturn %s; } " t v releases t

(* return again: the next round's values are computed first, from this round's; then what
   this round still holds is released, and the parameters take the new values. *)
and gen_again fn call =
  let next =
    (match (call.receiver, fn.again_receiver) with Some r, Some (n, t) -> [ (n, t, r) ] | _ -> [])
    @ List.map (fun a -> (a.arg_name, List.assoc a.arg_name fn.again_params, a.value)) call.args
  in
  let temps = List.map (fun (n, t, v) -> (n, fresh fn, t, v)) next in
  let decls = String.concat "" (List.map (fun (_, tmp, t, v) -> sprintf "%s %s = %s; " t tmp (gen fn v)) temps) in
  let releases = exit_releases fn in
  let assigns = String.concat "" (List.map (fun (n, tmp, _, _) -> sprintf "%s = %s; " (var_c fn n) tmp) temps) in
  (* In an async function, each round is a place where a stopped program stops, and where a
     task that did not wait for many rounds gives the others a turn (see turns.c), holding
     only the next round's parameters: it goes on at 0, the start of the function. *)
  let stop =
    match fn.frame with
    | None -> ""
    | Some frame ->
        let point = next_point frame in
        new_place frame point frame.at_start;
        sprintf "if (vex_stop) { F->base.frame.state = %d; return VEX_STOP; } " point
        ^ if Lazy.force fn.out.has_tasks then "if (!--vex_rounds_left) { F->base.frame.state = 0; return vex_give_turn(); } " else ""
  in
  sprintf "{ %s%s%s%sgoto vex_again; } " decls releases assigns stop

(* ---------- Pauses of an async function ---------- *)

(* Whether an awaited call runs as a frame of its own: a function written in Vex, a
   contract's, or a function value. A built-in runs at once (see pause_point), but for a few,
   whose frames the runtime makes. *)
and frame_call fn (call : expr) =
  match call.desc with
  | Call _ | Call_variable _ | Call_field _ | Call_contract _ | Static ("Test", "run", _) -> true
  | Method (receiver, m, _) -> (
      match (ty_of fn receiver, m) with
      | T_channel _, "receive" | T_sender _, "send" | T_http_server, "serve" | T_http_request, "send" | T_web_socket_room, "join" -> true
      | T_web_socket, m -> m <> "close"
      | T_tcp_connection, _ -> true
      | t, "connect" -> t = tcp_client
      | _, m -> m = "open")
  | _ -> false

(* Whether its frame gives a block holding the value, or an error, rather than a Result: a
   channel's, or a WebSocket's client's. *)
and gives_block fn (call : expr) =
  match call.desc with
  | Method (r, ("receive" | "send"), _) -> ( match ty_of fn r with T_channel _ | T_sender _ -> true | _ -> false)
  | Method (_, "open", _) -> true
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
and pause_point fn s : writing * string =
  let value = value_of s in
  let point () = resume_point fn in
  (* The statement then finds the value of e, an await or a match, written here. *)
  let taken_from e code pause = ({ fn with replaced = (e, code) :: fn.replaced }, pause) in
  let awaited =
    match value.desc with
    | Await awaited -> Some (value, awaited)
    | Try ({ desc = Await awaited; _ } as a) -> Some (a, awaited)
    | _ -> None
  in
  match awaited with
  | Some (_, Async_call { desc = Static ("Output", "log", _); _ }) -> (fn, sprintf "VEX_WAIT_FD(%d, STDOUT_FILENO, POLLOUT);\n  " (point ()))
  | Some (_, Async_call { desc = Static ("Input", "line", _); _ }) -> (fn, sprintf "VEX_WAIT_INPUT(%d);\n  " (point ()))
  | Some (_, Async_call { desc = Static ("Clock", "sleep", [ a ]); _ }) ->
      let until = frame_field fn "int64_t" (fresh fn) in
      let d = gen fn a.value in
      (fn, sprintf "%s = vex_sleep_until(vex_Duration_total(%s));\n  VEX_SLEEP(%d, %s);\n  " until d (point ()) until)
  | Some (_, Async_call { desc = Method (r, "next", _); _ }) when ty_of fn r = T_input_reader ->
      (fn, sprintf "VEX_WAIT_INPUT(%d);\n  " (point ()))
  | Some (a, Async_call ({ desc = Method (receiver, (("map" | "filter" | "find" | "aggregate") as m), args); _ } as call))
    when (match ty_of fn receiver with T_list _ -> true | _ -> false) ->
      let code, v = gen_list_loop fn call receiver m args in
      taken_from a v code
  (* A task with a limit: once it is over, the task is cancelled and freed, and the
     await gives a TimeoutError; a task ending at the same time wins. *)
  | Some (a, Task_within (({ ty = T_task t; _ } as v), limit)) ->
      let n = point () in
      let task = gen fn v in
      let ms = frame_field fn "int64_t" (fresh fn) and until = frame_field fn "int64_t" (fresh fn) and late = frame_field fn "int" (fresh fn) in
      let d = gen fn limit in
      let rt = sub fn (T_result (t, T_error "TimeoutError")) in
      need fn.out rt;
      let rc = c_type rt in
      taken_from a
        (sprintf
            "({ %s vex_r; if (%s) { vex_cancel_task(%s); vex_task_free(%s); vex_r = (%s){ .ok = 0, .error = vex_task_timeout(%s) }; } else vex_r = (%s){ .ok = 1, .value = VEX_TASK_TAKE(%s, %s) }; vex_r; })"
            rc late task task rc ms rc (async_view fn.out (sub fn t)) task)
        (sprintf "%s = vex_Duration_total(%s);\n  %s = vex_sleep_until(%s);\n  VEX_AWAIT_TASK_WITHIN(%d, %s, %s, %s);\n  " ms d until ms n task until late)
  | Some (a, Task ({ ty = T_task t; _ } as v)) ->
      let n = point () in
      let task = gen fn v in
      taken_from a (sprintf "VEX_TASK_TAKE(%s, %s)" (async_view fn.out (sub fn t)) task) (sprintf "VEX_AWAIT_TASK(%d, %s);\n  " n task)
  | Some (a, All_tasks { desc = Var x; ty = T_list (T_task t); _ }) ->
      (* Each task's result, in the list's order; the list itself is released like any. *)
      let n = point () in
      let l = var_c fn x and i = frame_field fn "int64_t" (fresh fn) in
      let rt = sub fn t in
      need fn.out (T_list rt);
      taken_from a
        (sprintf
            "({ %s *vex_a = vex_alloc(%s.length * sizeof(%s)); for (int64_t vex_i = 0; vex_i < %s.length; vex_i++) vex_a[vex_i] = VEX_TASK_TAKE(%s, ((vex_Task **)%s.items)[vex_i]); (%s){ %s.length, vex_a }; })"
            (c_type rt) l (c_type rt) l (async_view fn.out rt) l (c_type (T_list rt)) l)
        (sprintf "VEX_AWAIT_TASKS(%d, %s, %s);\n  " n l i)
  (* A channel's frames give a value's block, or a TimeoutError, made into the Result. *)
  | Some (a, Async_call ({ desc = Method (_, m, _); _ } as call)) when gives_block fn call ->
      let n = point () in
      let start = gen fn call in
      let rt = match ty_of fn call with T_async t | t -> t in
      need fn.out rt;
      let rc = c_type rt in
      let take =
        if m = "send" then
          sprintf "({ VexError vex_e; int vex_ok = vex_chan_sent(vex_callee, &vex_e); (%s){ .ok = vex_ok, .value = 0, .error = vex_e }; })" rc
        else
          let t = match rt with T_result (t, _) -> t | _ -> assert false in
          sprintf
            "({ VexError vex_e; void *vex_b = %s(vex_callee, &vex_e); %s vex_r; if (vex_b) { vex_r = (%s){ .ok = 1, .value = *(%s *)vex_b }; vex_free(vex_b); } else vex_r = (%s){ .ok = 0, .error = vex_e }; vex_r; })"
            (if m = "open" then "vex_ws_opened" else "vex_chan_received") rc rc (c_type t) rc
      in
      taken_from a take (sprintf "VEX_AWAIT(%d, %s);\n  " n start)
  | Some (a, Async_call call) when frame_call fn call ->
      let n = point () in
      let start = gen fn call in
      taken_from a (sprintf "VEX_TAKE(%s)" (async_view fn.out (ty_of fn a))) (sprintf "VEX_AWAIT(%d, %s);\n  " n start)
  | Some _ -> (fn, "")
  | None -> (
      match value.desc with
      | Match (scrutinee, arms) when has_await value ->
          let into = frame_field fn (c_type (ty_of fn value)) (fresh fn) in
          taken_from value into (gen_match fn ~into value scrutinee arms ^ "\n  ")
      | _ -> (fn, ""))

(* spawn of a built-in call, like Clock.sleep or file.content(), which pauses inside its
   caller's frame rather than in one of its own: it gets a small async function,
   vex_spawned_<n>, whose parameters are the call's operands, plus the values the
   functions given to it use, and which returns the call awaited. *)
and spawn_builtin fn call =
  let k = fn.out.spawned + 1 in
  fn.out.spawned <- k;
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
  let inner = with_parts call (List.map operand (parts call)) in
  let inputs = List.rev_map (fun (n, (x : expr)) -> (n, ty_of fn x)) !operands in
  let operand_values = List.rev_map snd !operands in
  let captures = List.rev_map (fun (n, t) -> (n, sub fn t)) !captured in
  let all = inputs @ captures in
  let rt = match ty_of fn call with T_async t | t -> t in
  need fn.out rt;
  let params = if all = [] then "void" else String.concat ", " (List.map (fun (n, t) -> sprintf "%s v_%s" (c_type t) n) all) in
  let body = [ Return (call.pos, { call with desc = Await (Async_call inner); ty = rt }) ] in
  async_function { (new_writing fn.out ~stands_for:fn.stands_for ~gives:rt) with apart = fn.apart } name params
    (List.map (fun (n, t) -> (n, t, "v_" ^ n)) all)
    (List.filter (fun (_, t) -> counted fn.out t) all)
    body;
  (* The operands run in order, before the task starts. *)
  let temps =
    List.map (fun (x : expr) -> let tmp = fresh fn in (tmp, sprintf "%s %s = %s; " (c_type (ty_of fn x)) tmp (gen fn x))) operand_values
    @ List.map
        (fun (n, t) ->
          let tmp = fresh fn in
          (tmp, sprintf "%s %s = %s; " (c_type t) tmp (gen fn { call with desc = Var n; ty = t })))
        captures
  in
  sprintf "({ %svex_spawn(%s(%s)); })" (String.concat "" (List.map snd temps)) name (String.concat ", " (List.map fst temps))

(* An awaited map, filter, find or aggregate given an async function: its loop is written
   in the frame, around a resume point, since each call of the function can pause. *)
and gen_list_loop fn call receiver m args =
  let lt = ty_of fn receiver in
  let item = match lt with T_list t -> t | _ -> assert false in
  let it = c_type item in
  let rt = match ty_of fn call with T_async t | t -> t in
  let field t = frame_field fn t (fresh fn) in
  let l = field (c_type lt) and i = field "int64_t" and r = field (c_type rt) in
  let value n = (List.find (fun a -> a.arg_name = n) args).value in
  let at = sprintf "((%s *)%s.items)[%s]" it l i in
  let list = sprintf "%s = %s; " l (gen fn receiver) in
  let start =
    if m <> "aggregate" then ""
    else
      match rt with
      | T_result _ -> sprintf "%s = (%s){ .ok = 1, .value = %s }; " r (c_type rt) (gen fn (value "start"))
      | _ -> sprintf "%s = %s; " r (gen fn (value "start"))
  in
  let f = value "with" in
  let cb_ret = match f.desc with Lambda l -> sub fn l.l_ret | _ -> assert false in
  let setup, call_with = gen_callback fn ~gives_last:(m = "aggregate") f in
  (* The items made so far, by map and filter, and how many filter kept. *)
  let made = match m with "map" | "filter" -> Some (field ((match rt with T_list t -> c_type t | _ -> it) ^ " *")) | _ -> None in
  let kept = if m = "filter" then Some (field "int64_t") else None in
  (* Stopped while an item's call is awaited: the list, what was made so far, or what
     aggregate holds. *)
  let extra =
    release fn lt l
    ^
    match (m, made, rt) with
    | "map", Some a, T_list t ->
        let each = release fn t (sprintf "%s[vex_j]" a) in
        (if each = "" then "" else sprintf "for (int64_t vex_j = 0; vex_j < %s; vex_j++) %s" i each) ^ sprintf "vex_free(%s); " a
    | "filter", Some a, _ ->
        let k = Option.get kept in
        let each = release fn item (sprintf "%s[vex_j]" a) in
        (if each = "" then "" else sprintf "for (int64_t vex_j = 0; vex_j < %s; vex_j++) %s" k each) ^ sprintf "vex_free(%s); " a
    | "aggregate", _, T_result (v, _) -> release fn v (r ^ ".value")
    | "aggregate", _, _ -> release fn rt r
    | _ -> ""
  in
  let n = resume_point ~extra fn in
  let await_with xs = sprintf "VEX_AWAIT(%d, ({ %s%s; }));" n setup (call_with xs) in
  let take = sprintf "VEX_TAKE(%s)" (async_view fn.out cb_ret) in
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
        sprintf "%s = vex_alloc(%s.length * sizeof(%s)); %s = 0;\n  %s%s = (%s){ %s, vex_fit(%s, %s, %s.length, sizeof(%s)) }; " a l it k
          (loop (sprintf "%s\n    if (%s) %s[%s++] = %s;" (await_with [ at ]) take a k (share fn item at)))
          r (c_type rt) k a k l it
    | "find" ->
        sprintf "%s = (%s){ 0 };\n  %s" r (c_type rt)
          (loop (sprintf "%s\n    if (%s) { %s.value = %s; break; }" (await_with [ at ]) take r (boxed fn item at)))
    | "aggregate" -> (
        match rt with
        | T_result (v, _) ->
            loop
              (sprintf "%s\n    { %s vex_next = %s; %s%s = vex_next; if (!%s.ok) break; }" (await_with [ at; hand_over fn v (r ^ ".value") ])
                 (c_type rt) take (release fn v (r ^ ".value")) r r)
        | _ ->
            loop (sprintf "%s\n    { %s vex_next = %s; %s%s = vex_next; }" (await_with [ at; hand_over fn rt r ]) (c_type rt) take (release fn rt r) r))
    | _ -> assert false
  in
  (list ^ start ^ code ^ release fn lt l ^ "\n  ", r)

(* ---------- Async functions ---------- *)

(* An async function as a state machine: vex_F_<name>, its frame's type; <name>, which
   starts it from its C parameters [params] (after [prelude]), giving each of [inputs]
   (a variable, its type, its C value) its field; and <name>_step, which runs its body
   from where it paused. [owned]: the variables it must release. *)
and async_function around ?(prelude = "") name params inputs owned body =
  let out = around.out and ret = around.gives in
  let view = async_view out ret in
  (* vex_m_Rocket_launch's frame is vex_F_m_Rocket_launch. *)
  let short = if String.starts_with ~prefix:"vex_" name then String.sub name 4 (String.length name - 4) else name in
  let frame_t = "vex_F_" ^ short and frame = new_frame ("vex_R_" ^ short) in
  let again = runs_again body in
  let fn = { around with frame = Some frame; apart = not again } in
  let fill = String.concat "" (List.map (fun (x, t, from) -> sprintf "  %s = %s;\n" (variable_field fn t x) from) inputs) in
  frame.at_start <- List.rev_map (fun (x, t) -> held_number frame 1 (released_name fn x) (fun () -> release_var fn (x, t))) owned;
  new_place frame 0 frame.at_start;
  let code = gen_body fn owned body in
  bprintf out.structs "typedef struct {\n  %s base;\n%s} %s;\n" view
    (String.concat "" (List.rev_map (fun (t, n) -> sprintf "  %s %s;\n" t n) frame.frame_fields))
    frame_t;
  bprintf out.prototypes "static vex_Frame *%s(%s);\nstatic int %s_step(vex_Frame *vex_frame);\nstatic void %s_cancel(vex_Frame *vex_frame);\n" name params name name;
  bprintf out.bodies "\nstatic vex_Frame *%s(%s) {\n%s  %s *F = vex_frame_new(sizeof *F, %s_step, %s_cancel);\n%s  return &F->base.frame;\n}\n"
    name params prelude frame_t name name fill;
  let releases place = if frame.values = [] then "" else sprintf "  %s(F, %s);\n" frame.releaser place in
  Buffer.add_string out.bodies (frame_releaser frame frame_t);
  (* Stopped: its result once it ended, or what it holds at its place, and what its loop
     holds there (see gen_list_loop). *)
  let extras =
    if frame.extras = [] then ""
    else
      sprintf "  switch (F->base.frame.state) {\n%s  }\n"
        (String.concat "" (List.rev_map (fun (n, code) -> sprintf "  case %d: %sbreak;\n" n code) frame.extras))
  in
  bprintf out.bodies
    "\n__attribute__((cold)) static void %s_cancel(vex_Frame *vex_frame) {\n  %s *F = (%s *)vex_frame;\n  if (F->base.frame.state == -1) { %sreturn; }\n%s%s}\n"
    name frame_t frame_t (release around ret "F->base.result") (releases "F->base.frame.state") extras;
  let ways_out, failed =
    if not frame.fails then ("", "")
    else
      ( "  VexError vex_error;\n  int vex_place;\n",
        sprintf "vex_failed:\n  F->base.result = (%s){ .ok = 0, .error = vex_error };\n%s  return VEX_DONE;\n" (c_type ret)
          (if frame.values = [] then "  (void)vex_place;\n" else releases "vex_place") )
  in
  bprintf out.bodies "\nstatic int %s_step(vex_Frame *vex_frame) {\n  %s *F = (%s *)vex_frame;\n%s  switch (F->base.frame.state) {\n  case 0:;\n%s%s  }\n  abort();\n%s}\n"
    name frame_t frame_t ways_out (if again then "  vex_again:;\n" else "") code failed

(* Test.run, an async function running each test in turn, an async one awaited, and
   writing a line for each, then the count. Its exit code is 1 when one failed or the
   output did. Written once, by the first program asking for it. *)
and test_runner out =
  if first_time out "test runner" then begin
    need out (T_list T_test);
    ignore (async_view out output_result);
    (* Its C releases the tests by a call: vex_apart_release_List_Test. *)
    ignore (releasing ~apart:true out (T_list T_test) "");
    bprintf out.structs
      "typedef struct { vex_A_ExitCode base; vex_List_Test tests; int64_t i, passed, failed; int output_ok; Result_Nothing_Error r; const char *line; } vex_F_test_run;\n";
    bprintf out.prototypes "static vex_Frame *vex_test_run(vex_List_Test tests);\nstatic int vex_test_run_step(vex_Frame *vex_frame);\n";
    Buffer.add_string out.bodies Runtime.test_run
  end

(* ---------- The whole program ---------- *)

(* The steps of a function, every way out and await named. *)
let body_of out (f : func) =
  if f.type_params = [] then lowered out.names f.steps
  else
    let name = plain_name f in
    match Hashtbl.find_opt out.generic name with
    | Some body -> body
    | None ->
        let body = lowered out.names f.steps in
        Hashtbl.add out.generic name body;
        body

(* A function written in Vex, or an instance of a generic one, with its C name: a plain C
   function, or an async one's state machine, whose frame gets the receiver and the
   parameters. *)
let write_function out ?(stands_for = []) name (f : func) =
  let real (n, t) = (n, subst stands_for t) in
  let receiver = Option.to_list (Option.map real f.on) in
  List.iter (fun (_, t) -> need out t) receiver;
  let ret = subst stands_for f.ret in
  need out ret;
  let params = List.map real f.params in
  List.iter (fun (_, t) -> need out t) params;
  let with_c_type (n, t) = (n, c_type t) in
  let fn =
    {
      (new_writing out ~stands_for ~gives:ret) with
      again_receiver = Option.map with_c_type (List.nth_opt receiver 0);
      again_params = List.map with_c_type params;
    }
  in
  let inputs = receiver @ params in
  let c_params = if inputs = [] then "void" else String.concat ", " (List.map (fun (n, t) -> sprintf "%s v_%s" (c_type t) n) inputs) in
  (* What it owns from the start: its receiver and its parameters. *)
  let owned = List.filter (fun (_, t) -> counted out t) inputs in
  let body = body_of out f in
  if f.decl.is_async then async_function fn name c_params (List.map (fun (n, t) -> (n, t, "v_" ^ n)) inputs) owned body
  else
    c_function out (sprintf "static %s %s(%s)" (c_type ret) name c_params) @@ fun () ->
    let code = gen_body fn owned body in
    (* Where each round of return again goes back to. *)
    if runs_again body then "vex_again:;\n" ^ code else code

(* A contract's functions run the function of the type the value really is. *)
let write_contract out (cd : contract_decl) =
  let n = cd.cname in
  need out (T_contract n);
  let implementers = List.filter (fun (_, implements) -> List.mem_assoc n implements) out.keepers in
  List.iter
    (fun (m, (is_async, params, ret)) ->
      need out ret;
      List.iter (fun (_, t) -> need out t) params;
      (* An async one gives the frame of the function it starts. *)
      let rc = if is_async then "vex_Frame *" else c_type ret in
      let signature =
        sprintf "static %s vex_c_%s_%s(vex_C_%s vex_self%s)" rc n m n
          (String.concat "" (List.map (fun (p, t) -> sprintf ", %s v_%s" (c_type t) p) params))
      in
      c_function out signature @@ fun () ->
      let cases =
        List.map
          (fun (k, _) ->
            let t = named_type out k in
            sprintf "  case %d: { %s r = vex_m_%s_%s(%s%s); %sreturn r; }\n" (type_id out k) rc k m
              (sharing out t (sprintf "*(%s *)vex_self.value" (c_type t)))
              (String.concat "" (List.map (fun (p, _) -> ", v_" ^ p) params))
              (releasing out (T_contract n) "vex_self"))
          implementers
      in
      sprintf "  switch (vex_self.type) {\n%s  }\n  abort();\n" (String.concat "" cases))
    (Hashtbl.find out.u.sigs_of n)

(* message() of any error: a built-in text, an assertion's own, or the type's message(). *)
let write_messages out =
  bprintf out.bodies "\nstatic const char *vex_error_message(VexError e) {\n  switch (e.kind) {\n";
  List.iter
    (fun (n, text) ->
      if List.mem n message_errors then
        bprintf out.bodies "  case VEX_KIND_%s: return e.payload ? vex_share((const char *)e.payload) : %s;\n" n (c_string text)
      else bprintf out.bodies "  case VEX_KIND_%s: return %s;\n" n (c_string text))
    builtin_messages;
  (* message() owns its error: it gets its own share. *)
  List.iter
    (fun (d : type_decl) ->
      if is_error_decl d then bprintf out.bodies "  case VEX_KIND_%s: return vex_m_%s_message(vex_share_Error(e));\n" d.tdname d.tdname)
    out.c.prog.types;
  bprintf out.bodies "  }\n  return VEX_TEXT(\"An error occurred.\");\n}\n"

(* What the clocks of the timezones did, for C: see src/runtime/timezones.c. A program holds
   those it names, 2 KB each at most, or [all] of them when it may read one from a text, about
   140 KB. *)
let timezones_c out ~all =
  let every = List.mapi (fun i z -> (i + 1, z)) (Lazy.force timezones) in
  let zones =
    match List.filter (fun (_, z) -> all || Hashtbl.mem out.written (timezone_used z.z_variant)) every with
    (* Functions that take a timezone, never given one: an empty table would not compile. *)
    | [] -> [ List.hd every ]
    | named -> named
  in
  let most = List.fold_left (fun most (_, z) -> max most (Array.length (read_clocks z.z_clocks).c_at)) 1 zones in
  sprintf "\n/* Each timezone: its tag, its name, and what its clocks did. The most changes one has. */\n#define VEX_ZONE_CHANGES %d\ntypedef struct { int tag; const char *name, *clocks; } vex_Zone;\nstatic const vex_Zone vex_zones[] = {\n%s};\n"
    most
    (String.concat "" (List.map (fun (i, z) -> sprintf "  { %d, %s, %s },\n" i (c_literal z.z_name) (c_literal z.z_clocks)) zones))

(* The C of the program: its own, and what it needs of the runtime. *)
let with_runtime out =
  (* The names the program's own C holds, to leave out the large parts of the runtime at
     once; only_used then takes what is needed of the others. *)
  let named = Hashtbl.create 1024 in
  let code = Buffer.contents out.bodies in
  each_c_name code 0 (String.length code) (fun name -> Hashtbl.replace named name ());
  let uses prefixes = Hashtbl.fold (fun name () found -> found || List.exists (fun prefix -> String.starts_with ~prefix name) prefixes) named false in
  (* The runtime's own tests ask for all of it (see tests/run.sh). *)
  let whole = Sys.getenv_opt "VEX_WHOLE_RUNTIME" <> None and sockets = imports_sockets out.u in
  (* Only a program with other tasks needs the loop that runs them, and one with channels,
     where a task alone would wait for another. *)
  let several = whole || Lazy.force out.has_tasks || uses [ "vex_chan_" ] in
  let tcp = uses [ "vex_Tcp_"; "vex_TcpConnection_"; "vex_tcp_" ] in
  let http = sockets || tcp || uses [ "vex_http_"; "vex_HttpServer_"; "vex_HttpRequest_"; "vex_HttpResponse_"; "vex_HttpStatus_"; "vex_Stop_" ] in
  let whole_http = whole && http in
  (if whole then Fun.id else only_used)
  @@ String.concat ""
    [
      Runtime.system;
      "\n";
      String.concat "" (List.mapi (fun i n -> sprintf "#define VEX_KIND_%s %d\n" n (i + 1)) out.all_kinds);
      Runtime.values;
      "\n";
      Runtime.async;
      Buffer.contents out.structs;
      "\n";
      output_error_kind ();
      "\n";
      (if whole || uses [ "vex_Instant_to_date_time"; "vex_DateTime_to_instant"; "vex_Timezone_name"; "vex_String_to_timezone" ] then
         timezones_c out ~all:(whole || uses [ "vex_String_to_timezone"; "vex_json_of_Timezone" ])
       else "");
      runtime_before_loop;
      (if several then several_tasks_runtime ~gives_turns:(uses [ "vex_give_turn" ]) else Runtime.one_task);
      runtime_after_loop;
      "\n";
      (* The symbol table is large: only programs that cut texts get it. *)
      (if uses [ "vex_String_length"; "vex_String_split"; "vex_String_to_symbols"; "vex_Symbol_codes"; "vex_Symbol_from_codes" ] then
         symbol_table_c () ^ Runtime.symbols
       else "");
      (* Only programs that open a connection to a server, or read certificates, need OpenSSL. *)
      (if whole_http || tcp || uses [ "vex_tls_"; "vex_Tls_"; "vex_HttpRequest_send"; "vex_ws_open" ] then tls_runtime else "");
      (* The HTTP server and client, then WebSockets, after what they build on. *)
      (if http then
         http_tables () ^ http_runtime
       else "");
      (if tcp then tcp_runtime else "");
      (if sockets then
         sprintf "\n#define VEX_WS_TEXT %d\n#define VEX_WS_BYTES %d\n" (type_id out "WebSocketText") (type_id out "WebSocketBytes")
         ^ websocket_runtime
       else "");
      (if uses [ "vex_json_"; "vex_out_d" ] then Runtime.json else "");
      Buffer.contents out.prototypes;
      code;
      "\n";
      (if several then Runtime.main_several_tasks else Runtime.main_one_task);
    ]

let generate (c : checked) : string =
  let out = new_output c in
  common_types out;
  (* Every program has them: the test runner and message() use them. *)
  ignore (share_fn out (T_union "Error"));
  ignore (release_fn out (T_union "Error"));
  List.iter (fun (f : func) -> if f.type_params = [] then write_function out (plain_name f) f) c.funcs;
  List.iter (write_contract out) c.prog.contracts;
  async_function (new_writing out ~stands_for:[] ~gives:T_exit_code) "vex_main" "void" [] [] (lowered out.names c.main);
  (* Each instance of generic code asked for so far, and those they ask for in turn. *)
  while not (Queue.is_empty out.instances) do
    let f, stands_for, name = Queue.pop out.instances in
    write_function out ~stands_for name f
  done;
  write_messages out;
  with_runtime out

(* ---------- Running ----------

   vexc --run, and the playground's Run button, run a checked program without a C
   compiler: the same values, the same text and the same exit code as the program the C
   code makes. An async call runs at once, as every call is awaited where it is written;
   a task pauses where it would wait, as an OCaml 5 effect (see Tasks above).
   tests/run.sh compares both for every test program. *)

(* An Integer of the program that counts something, as an int of OCaml, which has 63 bits,
   or 32 in the browser: past the largest one, that one, which nothing reaches either. *)
let count_of (n : int64) = Int64.to_int (max (Int64.of_int min_int) (min n (Int64.of_int max_int)))

(* Writes that much of a text at the current place of a file. *)
let rec write_part fd text at length =
  if length > 0 then
    match Unix.single_write_substring fd text at length with
    | n -> write_part fd text (at + n) (length - n)
    | exception Unix.Unix_error (Unix.EINTR, _, _) -> write_part fd text at length

let closing fd f = Fun.protect ~finally:(fun () -> try Unix.close fd with Unix.Unix_error _ -> ()) f

(* Replaces the text of a file that exists, never losing it: the new text goes whole to a file
   next to it, which then takes its name, so a full disk or a stop in the middle leaves the
   file as it was. The new file has the same owner and permissions; through a link, the file
   it leads to is replaced, not the link.
   Where that cannot be, the text is written over the old one, which is put back if that
   fails: a folder where no file can be made, an owner that cannot be given, a file with
   several names (hard links) or mounted on its own, or one that must stay the same (over).
   synced: on the disk before it takes the name, so a power cut leaves one text or the other.
   A Unix_error when it cannot be written. The same as vex_File_overwrite in the C runtime,
   for vexc --format and vexc --run. *)
let replace_file ?(synced = false) ?(over = fun _ -> false) path (text : string) =
  let length = String.length text in
  (* Opened first: a file that may not be written is refused, even in a folder that may be. *)
  let fd = Unix.openfile path [ Unix.O_WRONLY; Unix.O_CLOEXEC ] 0 in
  closing fd @@ fun () ->
  (* What goes past the end of the old text is written first: a full disk refuses that part,
     before the old text is touched. What the new text covers of it is kept meanwhile, when the
     file may be read. *)
  let write_over (was : Unix.stats) =
    let covered = min length was.st_size in
    let kept =
      if covered = 0 then ""
      else
        match Unix.openfile path [ Unix.O_RDONLY; Unix.O_CLOEXEC ] 0 with
        | exception Unix.Unix_error ((Unix.EACCES | Unix.EPERM), _, _) -> ""
        | from -> (
            closing from @@ fun () ->
            let b = Bytes.create covered in
            let rec fill at =
              if at < covered then
                match Unix.read from b at (covered - at) with
                | 0 -> raise (Unix.Unix_error (Unix.EIO, "read", path))
                | n -> fill (at + n)
                | exception Unix.Unix_error (Unix.EINTR, _, _) -> fill at
            in
            fill 0;
            Bytes.unsafe_to_string b)
    in
    let put s at n place =
      ignore (Unix.lseek fd place Unix.SEEK_SET);
      write_part fd s at n
    in
    try
      put text covered (length - covered) was.st_size;
      put text 0 covered 0;
      if length < was.st_size then Unix.ftruncate fd length
    with Unix.Unix_error _ as failed ->
      (try
         put kept 0 (String.length kept) 0;
         Unix.ftruncate fd was.st_size
       with Unix.Unix_error _ -> ());
      raise failed
  in
  let write_aside target (was : Unix.stats) =
    let rec create k =
      let name = Filename.concat (Filename.dirname target) (sprintf ".vex-%d-%d.tmp" (Unix.getpid ()) k) in
      match Unix.openfile name [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL; Unix.O_CLOEXEC ] 0o600 with
      | fd -> Some (name, fd)
      | exception Unix.Unix_error (Unix.EEXIST, _, _) when k < 100 -> create (k + 1)
      | exception Unix.Unix_error ((Unix.EEXIST | Unix.EACCES | Unix.EPERM | Unix.EROFS | Unix.ENAMETOOLONG), _, _) -> None
    in
    match create 0 with
    | None -> false
    | Some (name, fd) -> (
        let unlink () = try Unix.unlink name with Unix.Unix_error _ -> () in
        let given () =
          let is = Unix.fstat fd in
          if (is.st_uid, is.st_gid) <> (was.st_uid, was.st_gid) then Unix.fchown fd was.st_uid was.st_gid;
          Unix.fchmod fd was.st_perm
        in
        let worked f = match f () with () -> true | exception Unix.Unix_error _ -> false in
        try
          let same =
            try
              write_part fd text 0 length;
              let same = worked given in
              if synced then Unix.fsync fd;
              same
            with e -> (try Unix.close fd with Unix.Unix_error _ -> ()); raise e
          in
          (* Some disks report a failed write only then. *)
          Unix.close fd;
          let done_ = same && worked (fun () -> Unix.rename name target) in
          if not done_ then unlink ();
          done_
        with e -> unlink (); raise e)
  in
  let was = Unix.fstat fd in
  if was.st_kind <> Unix.S_REG then write_part fd text 0 length
  else begin
    let done_ =
      was.st_nlink = 1 && (not (over was))
      &&
      (* Ctrl-C waits for the file to be done, so nothing is left next to it. *)
      let held = Unix.sigprocmask Unix.SIG_BLOCK [ Sys.sigint; Sys.sigterm; Sys.sighup ] in
      Fun.protect ~finally:(fun () -> ignore (Unix.sigprocmask Unix.SIG_SETMASK held)) @@ fun () ->
      match Unix.realpath path with target -> write_aside target was | exception Unix.Unix_error _ -> false
    in
    if not done_ then write_over was
  end

(* Files and folders for vexc --run, through OCaml's Sys, Unix and channels, giving the same
   errors as the C runtime. Each is checked first where OCaml's message would not tell
   them apart. In the playground, js_of_ocaml keeps them in memory. *)
let fs_says message part = String.includes ~affix:part (String.lowercase_ascii message)

(* The error for OCaml's message about a failed call: not_found for a path that leads nowhere. *)
let fs_error ~not_found message =
  let says = fs_says message in
  if says "no such file" || says "not a directory" then not_found
  else if says "permission denied" || says "not permitted" || says "read-only" then "AccessDeniedError"
  else if says "no space" || says "quota" then "DiskFullError"
  else "UnknownFileSystemError"

(* A compiled program closes a file's writer as soon as nothing uses it any more. Here, only
   the garbage collector knows, and it runs when memory is needed, not descriptors: it closes
   those it finds (see fs_writer), and is made to look for them once fs_writers_spare were
   opened since the last time, or when the system has no descriptor left. A cycle, Gc.major,
   finds those that nothing used when it started, which is enough in the first case; the
   second one needs them all, so Gc.full_major, three times as long. *)
let fs_writers = ref 0
module Descriptors = Set.Make (struct type t = Unix.file_descr let compare = compare end)
let fs_written = ref Descriptors.empty  (* those of the writers open *)

(* The garbage collector may close a writer at any time, also in the middle of this. *)
let rec fs_written_change change fd =
  let was = !fs_written in
  let is = change fd was in
  if !fs_written == was then fs_written := is else fs_written_change change fd
let fs_writers_spare = 128
let fs_writers_most = ref fs_writers_spare

let fs_close_unused_writers collect =
  collect ();
  fs_writers_most := !fs_writers + fs_writers_spare

(* Runs what opens a file or a folder. *)
let fs_opening f =
  let again () = fs_close_unused_writers Gc.full_major; f () in
  try f () with
  | Sys_error m when !fs_writers > 0 && fs_says m "too many open files" -> again ()
  | Unix.Unix_error ((Unix.EMFILE | Unix.ENFILE), _, _) when !fs_writers > 0 -> again ()

let fs_try ~not_found f =
  try Ok (fs_opening f) with
  | Sys_error m -> Error (fs_error ~not_found m)
  | Unix.Unix_error (e, _, _) -> Error (fs_error ~not_found (Unix.error_message e))
let fs_is_directory p = try Sys.is_directory p with Sys_error _ -> false

let fs_read p =
  if fs_is_directory p then Error "NotAFileError"
  else
    fs_try ~not_found:"FileNotFoundError" (fun () ->
        let ic = open_in_bin p in
        Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> In_channel.input_all ic))

let fs_output oc content =
  Fun.protect ~finally:(fun () -> close_out_noerr oc) (fun () -> output_string oc content; close_out oc)

(* Never a file that exists. One that could not be written whole is removed. *)
let fs_create ?(permissions = 0o666) p content =
  if Sys.file_exists p then Error (if fs_is_directory p then "NotAFileError" else "FileAlreadyExistsError")
    (* Checked first, since the playground's memory would make the folder. *)
  else if not (fs_is_directory (Filename.dirname p)) then Error "ParentDirectoryNotFoundError"
  else fs_try ~not_found:"ParentDirectoryNotFoundError" (fun () ->
      let oc = open_out_gen [ Open_wronly; Open_binary; Open_creat; Open_excl ] permissions p in
      try fs_output oc content
      with failed -> (try Sys.remove p with Sys_error _ -> ()); raise failed)

(* Changes a file, only one that exists. *)
let fs_change p f =
  if fs_is_directory p then Error "NotAFileError"
  else if not (Sys.file_exists p) then Error "FileNotFoundError"
  else fs_try ~not_found:"FileNotFoundError" f

(* A writer of the program open on the file still leads to it afterwards. *)
let fs_overwrite p content =
  let has_writer (file : Unix.stats) =
    Descriptors.exists
      (fun fd -> match Unix.fstat fd with st -> (st.st_dev, st.st_ino) = (file.st_dev, file.st_ino) | exception Unix.Unix_error _ -> false)
      !fs_written
  in
  fs_change p (fun () ->
      try replace_file ~over:has_writer p content
      (* The playground's files, in memory: there is one text, and no disk to be full. *)
      with Failure _ -> fs_output (open_out_bin p) content)

(* Adds a text at the end of a file opened with O_APPEND, without a buffer: all of it, or
   nothing. When only a part fits on the disk, it is taken back, unless another program wrote
   after it since: from and upto are where the part written is. *)
let fs_add fd text =
  let length = String.length text in
  let rec add at from upto =
    if at < length then
      match Unix.single_write_substring fd text at (length - at) with
      | n when at + n = length -> ()
      | n ->
          let ends = try Unix.lseek fd 0 Unix.SEEK_CUR with Unix.Unix_error _ -> 0 in
          add (at + n) (if ends - n = upto then from else ends - n) ends
      | exception Unix.Unix_error (Unix.EINTR, _, _) -> add at from upto
      | exception (Unix.Unix_error _ as failed) ->
          (try
             let is = Unix.fstat fd in
             if upto > 0 && is.st_kind = Unix.S_REG && is.st_size = upto then Unix.ftruncate fd from
           with Unix.Unix_error _ -> ());
          raise failed
  in
  add 0 0 (-1)

let fs_append p content =
  fs_change p (fun () ->
      let fd = Unix.openfile p [ Unix.O_WRONLY; Unix.O_APPEND; Unix.O_CLOEXEC ] 0 in
      closing fd (fun () -> fs_add fd content))

(* The copy has the same permissions, so a script can still be executed. The playground's
   files, in memory, have none. *)
let fs_copy p q =
  match fs_read p with
  | Error e -> Error e
  | Ok content ->
      let permissions = match Unix.stat p with st -> st.st_perm land 0o777 | exception (Unix.Unix_error _ | Failure _) -> 0o666 in
      fs_create ~permissions q content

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
    | Sys_error m when fs_says m "cross-device" -> copy_then_delete ()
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

(* A file that exists, open to add lines at its end, until nothing uses the writer: each line
   is written at once, so nothing waits for the file to be closed. *)
let fs_writer p =
  if fs_is_directory p then Error "NotAFileError"
  else if not (Sys.file_exists p) then Error "FileNotFoundError"
  else begin
    if !fs_writers >= !fs_writers_most then fs_close_unused_writers Gc.major;
    fs_try ~not_found:"FileNotFoundError" (fun () ->
        let oc = open_out_gen [ Open_wronly; Open_append; Open_binary ] 0o666 p in
        let fd = Unix.descr_of_out_channel oc in
        incr fs_writers;
        fs_written_change Descriptors.add fd;
        Gc.finalise (fun oc -> decr fs_writers; fs_written_change Descriptors.remove fd; close_out_noerr oc) oc;
        oc)
  end

let fs_append_line oc line =
  fs_try ~not_found:"FileNotFoundError" (fun () ->
      fs_add (Unix.descr_of_out_channel oc) (line ^ "\n");
      (* Used until here: not closed before by the garbage collector. *)
      ignore (Sys.opaque_identity oc))

(* A file there is not a folder. *)
let fs_directory_error p m =
  if Sys.file_exists p && not (fs_is_directory p) then "NotADirectoryError" else fs_error ~not_found:"DirectoryNotFoundError" m

(* What an entry of a folder is, a link not followed, except to know whether it leads to a
   folder: one that leads nowhere is a file. A Unix_error when the system cannot tell. *)
let fs_entry p =
  match (Unix.lstat p).Unix.st_kind with
  | Unix.S_DIR -> `Folder
  | Unix.S_LNK -> if fs_is_directory p then `Link_to_folder else `File
  | Unix.S_REG | Unix.S_CHR | Unix.S_BLK | Unix.S_FIFO | Unix.S_SOCK -> `File
  | exception Unix.Unix_error (Unix.ENOENT, _, _) -> `File
  (* The playground's files, in memory, have no links. *)
  | exception Failure _ -> if fs_is_directory p then `Folder else `File

(* The files of a folder, sorted by path; with recursive, those of the folders inside it,
   found like in the C runtime. A link to a folder is left out and never entered. *)
let fs_files p recursive =
  let rec list folders files =
    match folders with
    | [] -> Ok (List.sort compare files)
    | p :: rest -> (
        match
          Array.fold_left
            (fun (folders, files) name ->
              let c = if p = "/" then "/" ^ name else p ^ "/" ^ name in
              match fs_entry c with
              | `Folder -> ((if recursive then c :: folders else folders), files)
              | `Link_to_folder -> (folders, files)
              | `File -> (folders, c :: files))
            (rest, files) (fs_opening (fun () -> Sys.readdir p))
        with
        | folders, files -> list folders files
        | exception Sys_error m -> Error (fs_directory_error p m)
        | exception Unix.Unix_error (e, _, _) -> Error (fs_error ~not_found:"DirectoryNotFoundError" (Unix.error_message e)))
  in
  if Sys.file_exists p && not (fs_is_directory p) then Error "NotADirectoryError" else list [ p ] []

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
    with Sys_error m -> Error (if fs_says m "not empty" then "DirectoryNotEmptyError" else fs_directory_error p m)

(* ---------- Tasks, for vexc --run and the playground ----------

   Like a compiled program, a program run by vexc --run is made of tasks on one thread, its
   top level the first one, run in the same order as by vex_loop in the C runtime.
   A task that must wait performs Wait, with what it waits for: the scheduler keeps the
   rest of the task, an OCaml 5 continuation, and runs the other tasks meanwhile. Waking a
   task costs what it waits for, never what the others do: the one that sends to a channel,
   or that ends, wakes the one waiting for that; those with a limit are ordered by time; and
   what only the system knows, like whether a socket can be read, is asked once for all of
   them (came), when no task is ready, or every millisecond when some always are. With none
   ready, vexc --run waits in select(2), and the playground gives the page back until one
   can go on. spawn starts a task with start_task, after computing the call's operands in
   the task spawning it. *)
type wait =
  | Input_line  (* a line of the console's input, or its end *)
  | Output  (* the console's output can be written *)
  | Time of float  (* a time, in seconds on steady_time *)
  | Turn  (* the playground's page gets a turn: nothing else runs before this task goes on *)
  | Others  (* the tasks that are ready go first *)
  | Event of (unit -> unit) ref * float  (* what calls the function put there, like a spawned task as it ends, or a time, whichever first *)
  | Parked of parked  (* on a channel *)
  (* a socket ready to read, or to write, or a time, or a Stop that fired, whichever first *)
  | Socket of Unix.file_descr * bool * float * stop option
  | Wired of web_socket * bool * bool * float  (* a WebSocket's descriptor to read, to write, or neither, a time, or a poke *)

type _ Effect.t += Wait : wait -> unit Effect.t

let ready_tasks : (unit -> unit) Queue.t = Queue.create ()

(* A task waiting: for what, until when (infinity: no limit), since when, counted in waits,
   and the rest of it. yields: its limit was over already, at that look (looks), or none. *)
type waiter = { task : task_ctl; what : wait; limit : float; yields : float option; since : float; rest : unit -> unit }

(* A task, to cancel it while the program goes on, like a server cancels the requests
   still answered once its stop_timeout is over: gone, it is never resumed, it leaves the
   places it waits in, and the tasks it spawned are cancelled with it. cleanup then
   ends what it holds outside the program, like a client's WebSocket, and unwind its stack:
   while a task waits, it raises Task_cancelled where it does. *)
and task_ctl = {
  id : float;
  mutable gone : bool;
  mutable waits : waiter option;
  mutable parked_at : parked option;  (* the channel it waits on, or was woken on and did not go on yet *)
  mutable children : task_ctl By_order.t;  (* those it spawned that have not ended *)
  parent : task_ctl option;
  mutable cleanup : unit -> unit;
  mutable unwind : unit -> unit;
}

(* Ends a task where it is. OCaml never frees the stack of a continuation that is dropped,
   so a cancelled task must be left this way. Only start_task catches it; what a finally
   does on the way must not wait, nor close again what cleanup closed. *)
exception Task_cancelled

let task_of parent id =
  { id; gone = false; waits = None; parked_at = None; children = By_order.empty; parent; cleanup = ignore; unwind = ignore }

let root_ctl = task_of None 0.

(* The task running. *)
let current_ctl = ref root_ctl

(* Numbers for the tasks, and for their waits. *)
let counted = ref 0.

let next_number () =
  counted := !counted +. 1.;
  !counted

(* What cancels a task spawned by the running one. *)
let new_ctl () = task_of (Some !current_ctl) (next_number ())

(* The tasks waiting, in up to two places: those with a limit, ordered by it, then by when
   they started waiting; and those waiting for what only the system, or the page, knows.
   Those whose limit is over already, like one of 0, only let the others go first: they are
   apart, in yielding, until no task is ready, like in the C runtime's vex_yields. *)
module Times = Set.Make (struct
  type t = waiter

  let compare a b = match Float.compare a.limit b.limit with 0 -> Float.compare a.since b.since | c -> c
end)

let times = ref Times.empty
let yielding : waiter By_order.t ref = ref By_order.empty

(* How many times the loop looked while tasks were ready. *)
let looks = ref 0.
let watched : waiter By_order.t ref = ref By_order.empty

(* The playground: the rest of the task that gives the page a turn, run first after it. *)
let paused : (unit -> unit) option ref = ref None

(* Which of those watched can go on, asked once for all of them, waiting at most that many
   seconds for one, or with no limit below 0. The page never waits. *)
let came : (float -> waiter By_order.t -> waiter list) ref = ref (fun _ _ -> [])

(* A clock that never goes back, unlike the computer's, which can be corrected at any time:
   whole microseconds since some moment. OCaml has none, so it is in clock.c, and in clock.js
   for the playground. *)
external steady_clock : unit -> (float[@unboxed]) = "vexc_steady_clock_byte" "vexc_steady_clock" [@@noalloc]

let steady_now () = Int64.of_float (steady_clock ())

(* The same in seconds: every sleep and every limit goes by it. *)
let steady_time () = steady_clock () /. 1e6

(* The last time read: whether a limit is over goes by it, and the loop reads it less
   (run_tasks). *)
let clock = ref 0.

let now () =
  clock := steady_time ();
  !clock

(* Limits are in microseconds, like a Duration's total. *)
let limit_end (within : int64) = now () +. (Int64.to_float within /. 1e6)

(* A limit in the texts of errors, like vex_limit_text in the C runtime: "2 milliseconds", or
   "1500 microseconds" when it is not a whole number of them. *)
let limit_text (within : int64) =
  let n, unit = if Int64.rem within 1000L = 0L then (Int64.div within 1000L, "millisecond") else (within, "microsecond") in
  sprintf "%Ld %s%s" n unit (if n = 1L then "" else "s")

(* Whether what a task would wait for is already there, without waiting. *)
let wait_ready : (wait -> bool) ref = ref (fun _ -> true)

let wait_for w = if not (!wait_ready w) then Effect.perform (Wait w)

(* The rounds of return again that the running task went through, in its async functions,
   since it last went on. A loop may never have to wait, so once there are turn_every of
   them, the task lets those that are ready go first: like in a compiled program (see
   turns.c), and counted the same way, so that both give the same. With no other task ready,
   nor waiting for a time or for the system, nobody would take the turn. *)
let turn_every = 128
let rounds = ref 0

let round_ended () =
  incr rounds;
  if !rounds = turn_every then begin
    rounds := 0;
    if not (Queue.is_empty ready_tasks && Times.is_empty !times && By_order.is_empty !yielding && By_order.is_empty !watched) then
      Effect.perform (Wait Others)
  end

(* Several tasks may wait for the next line: once it came, the first takes it, and the
   others wait for the next one. *)
let rec wait_for_line () =
  if not (!wait_ready Input_line) then begin
    Effect.perform (Wait Input_line);
    wait_for_line ()
  end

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

let fire (s : stop) =
  s.fired <- true;
  List.iter (fun wake -> !wake ()) s.servers

let take_signal () =
  if !signal_pending <> 0 && not !signal_taken then begin
    signal_taken := true;
    List.iter fire !signal_stops;
    if !draining <= 0 then stop_signal := !signal_pending
  end

let drained () =
  decr draining;
  if !draining <= 0 && !signal_taken then stop_signal := !signal_pending

let stop_point () =
  take_signal ();
  if !stop_signal <> 0 then raise Task_cancelled

(* A waiting task leaves every place it waits in. *)
let leave w =
  w.task.waits <- None;
  if Option.is_some w.yields then yielding := By_order.remove w.since !yielding
  else if w.limit < infinity then times := Times.remove w !times;
  match w.what with
  | Input_line | Output | Socket _ | Wired _ -> watched := By_order.remove w.since !watched
  | Parked p ->
      if p.receiving then p.on.receivers <- By_order.remove w.since p.on.receivers else p.on.senders <- By_order.remove w.since p.on.senders
  | Event (event, _) -> event := ignore
  | Time _ | Turn | Others -> ()

(* What a waiting task waits for came: it goes on, after the tasks ready before it. *)
let wake w =
  leave w;
  Queue.push w.rest ready_tasks

(* A task starts waiting. *)
let start_waiting task what rest =
  let limit =
    match what with
    | Time t | Event (_, t) | Socket (_, _, t, _) | Wired (_, _, _, t) -> t
    | Parked p -> p.until
    | Input_line | Output | Turn | Others -> infinity
  in
  let yields = if limit <= !clock then Some !looks else None in
  let w = { task; what; limit; yields; since = next_number (); rest } in
  task.waits <- Some w;
  if Option.is_some yields then yielding := By_order.add w.since w !yielding
  else if limit < infinity then times := Times.add w !times;
  match what with
  | Input_line | Output | Socket _ | Wired _ -> watched := By_order.add w.since w !watched
  | Parked p ->
      task.parked_at <- Some p;
      p.go_on <- (fun () -> wake w);
      if p.receiving then p.on.receivers <- By_order.add w.since p p.on.receivers else p.on.senders <- By_order.add w.since p p.on.senders
  | Event (event, _) -> event := fun () -> wake w
  | Turn -> paused := Some (fun () -> leave w; rest ())
  | Others -> wake w
  | Time _ -> ()

(* A new task, run once the tasks before it waited or ended. An exception leaving it
   leaves run_tasks too, except Task_cancelled. *)
let start_task ?ctl (f : unit -> unit) =
  let parent = !current_ctl in
  let ctl = match ctl with Some c -> c | None -> new_ctl () in
  parent.children <- By_order.add ctl.id ctl parent.children;
  let ended () = parent.children <- By_order.remove ctl.id parent.children in
  let resume go () =
    if not ctl.gone then begin
      current_ctl := ctl;
      go ()
    end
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
                 | Wait what ->
                     (* The rest of the task, k, runs once: as it goes on, or as it is cancelled. *)
                     Some
                       (fun (k : (a, unit) Effect.Deep.continuation) ->
                         ctl.unwind <- (fun () -> Effect.Deep.discontinue k Task_cancelled);
                         start_waiting ctl what
                           (resume (fun () ->
                                ctl.parked_at <- None;
                                ctl.unwind <- ignore;
                                Effect.Deep.continue k ())))
                 | _ -> None);
           }))
    ready_tasks

(* The first task waiting to receive, or to send, goes on. *)
let wake_first waiting = match By_order.min_binding_opt waiting with Some (_, p) -> p.go_on () | None -> ()

let wake_all waiting = By_order.iter (fun _ p -> p.go_on ()) waiting

(* Cancels a task and those it spawned, the last one first: none is resumed again, and each
   leaves the places it waits in. Its stack, when it started, is unwound last: the finally of
   http_serve puts back the cleanup there was before it. *)
let rec cancel_task ctl =
  ctl.gone <- true;
  let parked = ctl.parked_at in
  ctl.parked_at <- None;
  (match (ctl.waits, parked) with
  | Some w, _ -> leave w
  (* Woken for what came on the channel, but cancelled before it could run: the next one
     waiting goes on in its place, or it would wait although a value, or room, is there. *)
  | None, Some { handed = true; receiving = true; on; _ } when not (Queue.is_empty on.items) -> wake_first on.receivers
  | None, Some { handed = true; receiving = false; on; _ } when Int64.of_int (Queue.length on.items) < on.capacity -> wake_first on.senders
  | None, _ -> ());
  (match ctl.parent with Some parent -> parent.children <- By_order.remove ctl.id parent.children | None -> ());
  let rec cancel_children () =
    match By_order.max_binding_opt ctl.children with
    | Some (id, child) ->
        ctl.children <- By_order.remove id ctl.children;
        cancel_task child;
        cancel_children ()
    | None -> ()
  in
  cancel_children ();
  ctl.cleanup ();
  ctl.unwind ()

(* Drops every task without unwinding it: vexc --run then starts or ends, and in the
   playground JavaScript frees them. *)
let clear_tasks () =
  Queue.clear ready_tasks;
  times := Times.empty;
  yielding := By_order.empty;
  watched := By_order.empty;
  paused := None;
  root_ctl.children <- By_order.empty;
  current_ctl := root_ctl

(* The running task waits on ch, until a time, and is woken by a task that sends or makes
   room, or by its limit: where it waited, with whether its limit is over. *)
let place_on (ch : chan) ~receiving ~handed until =
  let ctl = !current_ctl in
  { on = ch; receiving; handed; until; gone = (fun () -> ctl.gone); go_on = ignore; timed_out = false }

let park ch ~receiving ~handed until =
  let p = place_on ch ~receiving ~handed until in
  Effect.perform (Wait (Parked p));
  p

(* A TimeoutError, saying what did not happen within the limit, like a compiled program. *)
let timeout_error ~receiving (within : int64) =
  V_error
    (V_message_error
       ( "TimeoutError",
         if receiving then sprintf "Nothing was received within %s." (limit_text within)
         else sprintf "The channel stayed full for %s, so the value was not sent." (limit_text within) ))

(* sender.send(value =, within =): waits while the channel is full, up to the limit, then
   puts the value in it, and wakes the first task waiting to receive. Once the limit is
   over, the value is not sent. The clock is only read, for until, if the task waits. *)
let chan_send (ch : chan) (v : value) (within : int64) =
  let rec go until late =
    if Int64.of_int (Queue.length ch.items) < ch.capacity then begin
      Queue.push v ch.items;
      wake_first ch.receivers;
      V_ok V_nothing
    end
    else if late then timeout_error ~receiving:false within
    else wait (if until = 0. then limit_end within else until)
  and wait until = go until (park ch ~receiving:false ~handed:true until).timed_out in
  go 0. false

(* channel.receive(within =): the next value, waiting for one up to the limit, and wakes
   the first task waiting to send. A value there when the limit is over still wins. *)
let chan_receive (ch : chan) (within : int64) =
  let rec go until late =
    match Queue.take_opt ch.items with
    | Some v ->
        wake_first ch.senders;
        V_ok v
    | None -> if late then timeout_error ~receiving:true within else wait (if until = 0. then limit_end within else until)
  and wait until = go until (park ch ~receiving:true ~handed:true until).timed_out in
  go 0. false

(* What the tasks came to: none can go on, nor will, since they ended, or wait for each
   other; or, in the playground, which never blocks: the page gets a turn; or the first time
   one waits for, infinity when they only wait for the page. *)
type pause = Over | Page_turn | Until of float

(* While tasks are ready, one after the other, the loop still looks at what the others wait
   for once this many seconds passed since it last did, and yielding ones wait for that many
   looks at most, like in the C runtime. It goes by the last time a task read, and reads it
   when none did for eight of them. *)
let look_every = 0.001
let yield_most = 10.
let runs_unread = 8

(* The playground: when the page gets its next turn. *)
let turn_ends = ref infinity

(* Looks once at what every task waits for: those that can go on are ready, in the order
   they started waiting, those whose limit on a channel is over last. *)
let look timeout =
  let busy = not (Queue.is_empty ready_tasks) in
  if busy then looks := !looks +. 1.;
  let woken = if timeout = 0. && By_order.is_empty !watched then [] else !came timeout !watched in
  List.iter leave woken;
  let time = now () in
  let over w =
    leave w;
    match w.what with Parked p -> p.timed_out <- true | _ -> ()
  in
  let rec limits woken =
    match Times.min_elt_opt !times with Some w when w.limit <= time -> over w; limits (w :: woken) | _ -> yields woken
  and yields woken =
    match By_order.min_binding_opt !yielding with
    | Some (_, ({ yields = Some at; _ } as w)) when (not busy) || at +. yield_most <= !looks -> over w; yields (w :: woken)
    | _ -> woken
  in
  let last w = match w.what with Parked _ -> 1 | _ -> 0 in
  match limits woken with
  | [ w ] -> Queue.push w.rest ready_tasks
  | woken ->
      List.sort (fun a b -> match Int.compare (last a) (last b) with 0 -> Float.compare a.since b.since | c -> c) woken
      |> List.iter (fun w -> Queue.push w.rest ready_tasks)

(* Called before vexc --run waits with no task ready, for so many seconds, or with no limit
   below 0: how many it may wait instead (see tcp_unused). It is told once a task ran. *)
let before_waiting : (float -> float) ref = ref Fun.id
let tasks_ran = ref false

(* Runs the tasks until none can go on. blocking: when all of them wait, waits with them. *)
let run_tasks ~blocking : pause =
  let next_look = ref (now () +. look_every) in
  let rec go seen runs =
    take_signal ();
    if !stop_signal <> 0 then (clear_tasks (); Over)
    else if Option.is_some !paused then Page_turn
    else
      match Queue.take_opt ready_tasks with
      | Some task ->
          rounds := 0;
          tasks_ran := true;
          task ();
          let unread = !clock = seen in
          if unread && runs < runs_unread then go seen (runs + 1)
          else begin
            let time = if unread then now () else !clock in
            if time >= !turn_ends then Page_turn
            else begin
              if time >= !next_look then begin
                look 0.;
                next_look := !clock +. look_every
              end;
              go !clock 1
            end
          end
      | None -> (
          match Times.min_elt_opt !times with
          | None when By_order.is_empty !watched && By_order.is_empty !yielding -> Over
          | first ->
              let limit = match first with Some w -> w.limit | None -> infinity in
              let at_once = (not blocking) || not (By_order.is_empty !yielding) in
              look (if at_once then 0. else !before_waiting (if limit = infinity then -1. else max 0. (limit -. now ())));
              if Queue.is_empty ready_tasks && not blocking then Until limit
              else begin
                next_look := !clock +. look_every;
                go !clock 1
              end)
  in
  match !paused with
  | Some rest ->
      paused := None;
      rest ();
      go !clock 1
  | None -> go !clock 1

(* vexc --run's console input, read with Unix.read into a buffer of its own rather than an
   in_channel's, so select(2) tells whether the next line can be read. A line that does not
   fit in the buffer waits in pieces, joined once its end came: each byte is copied a few
   times at most, however long the input and its lines are. *)
let stdin_part = 65536
let stdin_data = lazy (Bytes.create stdin_part)
let stdin_from = ref 0  (* what was read and not used yet: from there... *)
let stdin_until = ref 0  (* ... to there *)
let stdin_searched = ref 0  (* there is no "\n" before it *)
let stdin_pieces = ref []  (* the start of the line, the last piece first *)
let stdin_ended = ref false
let stdin_failed = ref false

(* Called when no whole line is left. *)
let stdin_fill () =
  let data = Lazy.force stdin_data in
  let length = !stdin_until - !stdin_from in
  if stdin_part - length < 4096 then begin
    stdin_pieces := Bytes.sub_string data !stdin_from length :: !stdin_pieces;
    stdin_until := 0
  end
  else begin
    if !stdin_from > 0 then Bytes.blit data !stdin_from data 0 length;
    stdin_until := length
  end;
  stdin_from := 0;
  stdin_searched := !stdin_until;
  match Unix.read Unix.stdin data !stdin_until (stdin_part - !stdin_until) with
  | 0 -> stdin_ended := true
  | n -> stdin_until := !stdin_until + n
  | exception Unix.Unix_error (Unix.EINTR, _, _) -> ()
  | exception Unix.Unix_error _ -> stdin_failed := true

(* Where the next line ends, when its end came: only what was not looked at yet is. *)
let stdin_line_end () =
  let data = Lazy.force stdin_data in
  while !stdin_searched < !stdin_until && Bytes.get data !stdin_searched <> '\n' do incr stdin_searched done;
  if !stdin_searched < !stdin_until then Some !stdin_searched else None

let stdin_has_line () = !stdin_ended || !stdin_failed || stdin_line_end () <> None

(* The next line, up to a place in the buffer. *)
let stdin_take until =
  let last = Bytes.sub_string (Lazy.force stdin_data) !stdin_from (until - !stdin_from) in
  let line = if !stdin_pieces = [] then last else String.concat "" (List.rev (last :: !stdin_pieces)) in
  stdin_pieces := [];
  stdin_from := min (until + 1) !stdin_until;
  stdin_searched := !stdin_from;
  line

(* Whether fd can be read (or written) without waiting; a failure counts, so the call sees it. *)
let fd_ready ?(write = false) fd =
  match Unix.select (if write then [] else [ fd ]) (if write then [ fd ] else []) [] 0.0 with
  | r, w, _ -> r <> [] || w <> []
  | exception Unix.Unix_error _ -> true

let fired = function Some (s : stop) -> s.fired | None -> false

let native_ready = function
  | Input_line ->
      let rec go () = stdin_has_line () || (fd_ready Unix.stdin && (stdin_fill (); go ())) in
      go ()
  | Output -> fd_ready ~write:true Unix.stdout
  | Socket (fd, write, until, stop) -> fired stop || steady_time () >= until || fd_ready ~write fd
  | Time _ | Turn | Others | Event _ | Parked _ | Wired _ -> false

let () = wait_ready := native_ready

(* Asks select(2) once for every descriptor the tasks wait on. *)
let native_came timeout (watched : waiter By_order.t) : waiter list =
  let gone = function Some (_, gone) -> gone () | None -> false in
  (* What the system has no part in. *)
  let already w =
    match w.what with
    | Input_line -> stdin_has_line ()
    | Socket (_, _, _, stop) -> fired stop
    | Wired (ws, _, _, _) -> ws.w_poked || (fired ws.w_stop && ws.w_why = None) || gone ws.w_taker || gone ws.w_turn
    | _ -> false
  in
  (* The descriptors a task waits to read, then to write. *)
  let descriptors w =
    match w.what with
    | Input_line -> ([ Unix.stdin ], [])
    | Output -> ([], [ Unix.stdout ])
    | Socket (fd, write, _, _) -> if write then ([], [ fd ]) else ([ fd ], [])
    | Wired (({ w_fd = Some fd; _ } as ws), reading, writing, _) ->
        let either a b = if a || b then [ fd ] else [] in
        (either (reading && not ws.w_reads_out) (writing && ws.w_writes_in), either (writing && not ws.w_writes_in) (reading && ws.w_reads_out))
    | _ -> ([], [])
  in
  let now, others = List.partition already (List.map snd (By_order.bindings watched)) in
  let asked = List.map (fun w -> (w, descriptors w)) others in
  let reads = List.concat_map (fun (_, (r, _)) -> r) asked and writes = List.concat_map (fun (_, (_, w)) -> w) asked in
  (* A day at most: some systems refuse much longer, and the loop then only looks again. *)
  let timeout = if now <> [] then 0. else if timeout < 0. then -1. else min timeout 86400. in
  let can =
    match Unix.select reads writes [] timeout with
    | [], [], _ -> fun _ -> false
    | r, w, _ ->
        let set l = let t = Hashtbl.create 16 in List.iter (fun fd -> Hashtbl.replace t fd ()) l; t in
        let r = set r and w = set w in
        fun (reads, writes) -> List.exists (Hashtbl.mem r) reads || List.exists (Hashtbl.mem w) writes
    | exception Unix.Unix_error (Unix.EINTR, _, _) -> fun _ -> false
    (* One of them cannot be asked about: each is, on its own, and that one counts as ready. *)
    | exception Unix.Unix_error _ -> fun (reads, writes) -> List.exists (fd_ready ~write:false) reads || List.exists (fd_ready ~write:true) writes
  in
  now @ List.filter_map (fun (w, d) -> if can d && (w.what <> Input_line || native_ready Input_line) then Some w else None) asked

let () = came := native_came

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
          (try ignore (Unix.select [] [ Unix.stdout ] [] (-1.)) with Unix.Unix_error (Unix.EINTR, _, _) -> ());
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
  | e when fs_says (Unix.error_message e) "quota" -> "QuotaExceededError"
  | _ -> "UnknownOutputError"

(* ---------- TLS, for vexc --run ----------

   The same file of C as in compiled programs, src/runtime/tls.c, called through src/tls.c: it
   decides who is trusted and what each error says. Only the waiting is written here, on the
   tasks of vexc --run. The playground has no network, so no TLS either: what needs it stops
   the program with No_network. *)

let http_network = ref true

exception No_network

let no_network_message =
  "The playground has no network: a server cannot listen, a request cannot be sent, a connection cannot be opened, and there is no TLS. Run this program with vexc on your computer."

external tls_system : unit -> tls_trust = "vexc_tls_system"
external tls_read_certificates : string -> tls_trust option = "vexc_tls_trusting"
external tls_why : unit -> string = "vexc_tls_why"
external tls_start : tls_trust -> Unix.file_descr -> string -> tls_link = "vexc_tls_start"
external tls_said : unit -> int = "vexc_tls_said"
external tls_shake : tls_link -> int = "vexc_tls_shake"
external tls_read : tls_link -> Bytes.t -> int -> int -> int = "vexc_tls_read"
external tls_write : tls_link -> string -> int -> int -> int = "vexc_tls_write"

(* Says that nothing more is sent: what comes is still read. *)
external tls_shut : tls_link -> unit = "vexc_tls_shut"

(* Says that the connection ends, and frees it: once, before its descriptor is closed. *)
external tls_end : tls_link -> unit = "vexc_tls_end"

(* Only the certificates of a text in the PEM form, or why they cannot be read. *)
let tls_trusting certificates =
  if not !http_network then raise No_network;
  match tls_read_certificates certificates with Some trust -> Ok trust | None -> Error (tls_why ())

(* What a step says, as numbered by the first enum of tls.c. An error is its name, then its
   message. *)
let tls_step = function
  | 0 -> `Done
  | 1 -> `Wait false
  | 2 -> `Wait true
  | 3 -> `Ended
  | 5 -> `Failed ("CertificateError", tls_why ())
  | 6 -> `Failed ("TlsProtocolError", tls_why ())
  | _ -> `Failed ("ConnectionLostError", tls_why ())

(* Waits until the connection can be read, or written, up to a time: whether it came first. *)
let tls_wait fd ~write until =
  steady_time () < until
  && begin
       wait_for (Socket (fd, write, until, None));
       true
     end

(* Starts TLS on a connection that is open, to a host whose name its certificate must have, up
   to a time: the connection to read and write from there, or why it is not safe. within is
   what the time was made from, for the message. *)
let tls_secure trust fd host ~within until =
  let link = tls_start (match trust with Some trust -> trust | None -> tls_system ()) fd host in
  let rec go step =
    match tls_step step with
    | `Done -> Ok link
    | `Wait write ->
        if tls_wait fd ~write until then go (tls_shake link)
        else Error ("TimeoutError", sprintf "TLS was not ready within %s." (limit_text within))
    | `Ended -> Error ("ConnectionLostError", "The connection ended before TLS was ready.")
    | `Failed why -> Error why
  in
  match go (match tls_said () with 0 -> tls_shake link | failed -> failed) with
  | Ok _ as secured -> secured
  | Error _ as failed -> tls_end link; failed
  | exception e -> tls_end link; raise e

(* What comes on a safe connection, up to a time: how many bytes, 0 once the other side said
   that it ends, None when the time came first, or why it was lost. *)
let rec tls_read_until link fd until into at room =
  match tls_read link into at room with
  | 0 -> (
      match tls_step (tls_said ()) with
      | `Wait write -> if tls_wait fd ~write until then tls_read_until link fd until into at room else Ok None
      | `Failed (_, why) -> Error why
      | `Done | `Ended -> Ok (Some 0))
  | n -> Ok (Some n)

let tls_ended = "The connection was lost: the other side ended it."

(* What came in plain text, when TLS starts: VEX_TLS_EARLY in tls.c, for the bytes that a
   TcpConnection keeps. *)
let tls_early = "Something came from the server before TLS started, so it cannot be trusted."

(* Sends a whole text on a safe connection, up to a time: whether it all left, or why the
   connection was lost. The other tasks go on after 16 writes, also when the other side always
   takes more at once. *)
let tls_write_until link fd until text =
  let rec go at writes =
    if at = String.length text then Ok true
    else if writes = 16 then
      if steady_time () >= until then Ok false
      else begin
        Effect.perform (Wait Others);
        go at 0
      end
    else
      match tls_write link text at (String.length text - at) with
      | 0 -> (
          match tls_step (tls_said ()) with
          | `Wait write -> if tls_wait fd ~write until then go at 0 else Ok false
          | `Failed (_, why) -> Error why
          | `Done | `Ended -> Error tls_ended)
      | n -> go (at + n) (writes + 1)
  in
  go 0 0

(* ---------- HTTP, for vexc --run ----------

   The same server and client as the C runtime's (see http.c there), on OCaml's sockets: a
   task per connection, waiting with Socket, so select(2) watches it; select only watches
   descriptors below 1024, so a server here takes about a thousand connections at once, and
   is full past that. The playground has no network: there, serving or
   sending stops the program with No_network. *)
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

(* Where the first character of s that p wants is, from i: at the end when there is none. *)
let http_index_from s i p = Option.value ~default:(String.length s) (String.find_first_index p ~start:i s)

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
      let rec go seen acc = function
        | [] -> Some (path, List.rev acc)
        | "" :: rest -> go seen acc rest
        | part :: rest -> (
            let k, v =
              match String.index_opt part '=' with
              | Some j -> (String.sub part 0 j, String.sub part (j + 1) (String.length part - j - 1))
              | None -> (part, "")
            in
            match (http_decode k true, http_decode v true) with
            | Some k, Some v when not (Names.mem k seen) -> go (Names.add k () seen) ((k, v) :: acc) rest
            | _ -> None)
      in
      go Names.empty [] parts

(* An address of the web: whether it is https, its host, its authority (host and port as
   written), its port and its target. *)
type http_address = { a_secure : bool; a_host : string; a_authority : string; a_port : int; a_target : string }

let http_url url =
  let starts prefix = String.starts_with ~prefix (String.lowercase_ascii url) in
  let secure = starts "https://" in
  if (not (secure || starts "http://")) || String.exists (fun c -> Char.code c <= 32 || Char.code c >= 127) url then None
  else
    let from = if secure then 8 else 7 in
    let e = http_index_from url from (fun c -> c = '/' || c = '?' || c = '#') in
    let a = String.sub url from (e - from) in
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
        | None -> Some (if secure then 443 else 80)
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
              Some { a_secure = secure; a_host = host; a_authority = a; a_port = port; a_target = target })
      | _ -> None

let http_request_new meth url body tls =
  let path, query =
    match http_url url with
    | Some address -> Option.value ~default:("", []) (http_target address.a_target)
    | None -> ("", [])
  in
  { r_method = meth; r_url = Some url; r_path = path; r_query = query; r_headers = []; r_body = body; r_tls = tls; r_redirects = 0L }

(* with_header: the header's name, or None when the value cannot be sent. *)
let http_header_name variant value = if http_header_value_valid value then List.assoc_opt variant http_headers else None

(* The same headers with name holding value, in its place when it was there. *)
let http_set_header headers name value =
  if List.mem_assoc name headers then List.map (fun (k, v) -> if k = name then (k, value) else (k, v)) headers else headers @ [ (name, value) ]

let http_status_variant code = List.find_map (fun (v, c, _) -> if c = code then Some v else None) http_statuses
let http_status_code v = List.find_map (fun (v', c, _) -> if v = v' then Some c else None) http_statuses |> Option.get
let http_status_reason v = List.find_map (fun (v', _, r) -> if v = v' then Some r else None) http_statuses |> Option.get

let http_token_char c = http_header_name_valid (String.make 1 c)

(* Where a line of a head ends: at its CRLF. *)
let http_line_end = String.find_first ~sub:"\r\n"

(* Header lines, each ending with CRLF, into names and values: None for a line that is not
   one. The values of a header given again are joined with ", ". *)
let http_header_lines block =
  let rec go seen acc i =
    if i >= String.length block then Some (List.rev_map (fun (name, values) -> (name, String.concat ", " (List.rev !values))) acc)
    else
      match http_line_end ~start:i block with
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
                | Some value -> (
                    let name = String.lowercase_ascii name in
                    match Names.find_opt name seen with
                    | Some values ->
                        values := value :: !values;
                        go seen acc (j + 2)
                    | None ->
                        let values = ref [ value ] in
                        go (Names.add name values seen) ((name, values) :: acc) (j + 2))))
  in
  go Names.empty [] 0

let http_has_token list token =
  List.exists (fun t -> String.lowercase_ascii (String.trim t) = token) (String.split_on_char ',' list)

let http_head_max = 16384

(* Where the head that starts at at ends, after its empty line, in the n bytes there: those
   seen before, which do not end it, are not looked at again. *)
let http_head_end data at n seen =
  let is k c = Bytes.get data (at + k) = c in
  let rec go k =
    if k >= n then None else if is k '\n' && k >= 3 && is (k - 1) '\r' && is (k - 2) '\n' && is (k - 3) '\r' then Some (k + 1) else go (k + 1)
  in
  go seen

let http_date () =
  let t = Unix.gmtime (Unix.time ()) in
  let days = [| "Sun"; "Mon"; "Tue"; "Wed"; "Thu"; "Fri"; "Sat" |]
  and months = [| "Jan"; "Feb"; "Mar"; "Apr"; "May"; "Jun"; "Jul"; "Aug"; "Sep"; "Oct"; "Nov"; "Dec" |] in
  sprintf "%s, %02d %s %d %02d:%02d:%02d GMT" days.(t.tm_wday) t.tm_mday months.(t.tm_mon) (1900 + t.tm_year) t.tm_hour t.tm_min t.tm_sec

(* A response as the server writes it. *)
let http_response_text status headers body ~closing ~is_head =
  let code = http_status_code status in
  let empty = code = 204 || code = 304 in
  let body = if code = 205 then "" else body in
  let b = Buffer.create (String.length body + 256) in
  bprintf b "HTTP/1.1 %d %s\r\n" code (http_status_reason status);
  List.iter (fun (k, v) -> bprintf b "%s: %s\r\n" k v) headers;
  if not empty then bprintf b "content-length: %d\r\n" (String.length body);
  bprintf b "date: %s\r\n" (http_date ());
  if closing then Buffer.add_string b "connection: close\r\n";
  Buffer.add_string b "\r\n";
  if (not empty) && not is_head then Buffer.add_string b body;
  Buffer.contents b

(* The size a content-length says, or None. One that does not fit is over any limit. *)
let http_body_size text =
  if text = "" || String.exists (fun c -> c < '0' || c > '9') text then None
  else Some (String.fold_left (fun n c -> if n > 100_000_000_000_000_000 then max_int else (n * 10) + Char.code c - 48) 0 text)

type http_head = { h_method : string; h_is_head : bool; h_path : string; h_query : (string * string) list; h_headers : (string * string) list; h_chunked : bool; h_length : int; h_keep : bool; h_minor : int }

(* The request's head, without its empty line: the head, or the status to answer. *)
let http_parse_head head max_body =
  let eol = Option.get (http_line_end head) in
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
                          | None, Some cl -> (
                              match http_body_size cl with
                              | None -> Error 400
                              | Some n -> if n > count_of max_body then Error 413 else Ok (false, n))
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


let http_would_block = function Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR -> true | _ -> false

(* Where random values come from: the system's secure source, like compiled programs.
   The playground replaces it with the browser's, crypto.getRandomValues. *)
let random_source : (int -> string) ref =
  ref (fun n ->
      let ic = open_in_bin "/dev/urandom" in
      Fun.protect ~finally:(fun () -> close_in ic) (fun () -> really_input_string ic n))

(* Their room is taken first, so a length no machine can hold says so at once, like in a
   compiled program. *)
let random_bytes (length : int64) =
  if length > Int64.of_int Sys.max_string_length then raise Out_of_memory;
  let n = Int64.to_int length and part = 65536 in
  if n <= part then !random_source n
  else begin
    let b = Bytes.create n in
    let rec fill at =
      if at < n then begin
        let k = min part (n - at) in
        Bytes.blit_string (!random_source k) 0 b at k;
        fill (at + k)
      end
    in
    fill 0;
    Bytes.unsafe_to_string b
  end

(* ---------- WebSockets, for vexc --run ----------

   The same as the C runtime's (see websocket.h there): the connection's task is the socket's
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

let ws_accept key = base64_of "Standard" (ws_sha1 (key ^ "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"))

(* A key is 16 bytes in base64. *)
let ws_key_ok key = String.length key = 24 && match base64_read "Standard" key with Some bytes -> String.length bytes = 16 | None -> false

let ws_new ~client ~max ~ping stop =
  let place () = { items = Queue.create (); capacity = 1L; receivers = By_order.empty; senders = By_order.empty } in
  { w_fd = None; w_link = None; w_reads_out = false; w_writes_in = false; w_tied = 0; w_client = client; w_max = count_of (Stdlib.max 1L max); w_ping = Stdlib.max 1L ping; w_stop = stop; w_gate = place (); w_flush = place ();
    w_poked = false; w_turn = None; w_taker = None; w_handled = false; w_head = Buffer.create 14; w_in_payload = false; w_left = 0; w_mask_at = 0;
    w_message = 0; w_data = Buffer.create 16; w_control = Buffer.create 16; w_rest = ""; w_rest_at = 0; w_ready = None; w_frames = Queue.create (); w_first = []; w_at = 0; w_sends = 0; w_sent = 0;
    w_pinged = None; w_heard = 0.0; w_close_sent = false; w_close_got = false; w_failing = false; w_broken = false; w_close_by = infinity; w_why = None;
    w_behind = []; w_told = 0 }

let ws_later time within = time +. (Int64.to_float within /. 1e6)

(* The task woken to take its turn; one cancelled meanwhile gives it up. *)
let ws_held = function Some (_, gone) -> not (gone ()) | None -> false
let ws_mine holder p = match (holder, p) with Some (q, _), Some p -> q == p | _ -> false

let ws_next_sender ws =
  if (not (ws_held ws.w_turn)) && ws.w_sent = ws.w_sends then
    match By_order.min_binding_opt ws.w_gate.senders with
    | Some (_, p) -> ws.w_turn <- Some (p, p.gone); p.go_on ()
    | None -> ws.w_turn <- None

let ws_next_receiver ws =
  if (not (ws_held ws.w_taker)) && ws.w_ready <> None then
    match By_order.min_binding_opt ws.w_gate.receivers with
    | Some (_, p) -> ws.w_taker <- Some (p, p.gone); p.go_on ()
    | None -> ws.w_taker <- None

let ws_finish ws kind text =
  if ws.w_why = None then begin
    ws.w_why <- Some (kind, text);
    wake_all ws.w_gate.receivers;
    wake_all ws.w_gate.senders
  end

(* The places of what a room holds, in the order it came. *)
let room_places = ref 0.
let room_place () = room_places := !room_places +. 1.; !room_places

let said_drop said =
  said.s_users <- said.s_users - 1;
  if said.s_users = 0 then begin
    said.s_room.texts <- By_order.remove said.s_place said.s_room.texts;
    said.s_room.held <- said.s_room.held - 1
  end

let said_wait ws said =
  let b =
    match List.find_opt (fun b -> b.b_room == said.s_room) ws.w_behind with
    | Some b -> b
    | None ->
        let b = { b_room = said.s_room; b_place = room_place (); b_texts = 0 } in
        b.b_room.behind <- By_order.add b.b_place ws b.b_room.behind;
        ws.w_behind <- b :: ws.w_behind;
        b
  in
  b.b_texts <- b.b_texts + 1;
  said.s_users <- said.s_users + 1

let said_end ws said =
  let b = List.find (fun b -> b.b_room == said.s_room) ws.w_behind in
  b.b_texts <- b.b_texts - 1;
  if b.b_texts = 0 then begin
    b.b_room.behind <- By_order.remove b.b_place b.b_room.behind;
    ws.w_behind <- List.filter (fun other -> other != b) ws.w_behind
  end;
  said_drop said

(* A frame is written, or never will be. *)
let ws_frame_end ws f = match f.f_kind with Said said -> said_end ws said | Plain | Own -> ()

let ws_writing ws = ws.w_first <> [] || not (Queue.is_empty ws.w_frames)

let ws_frames_drop ws =
  List.iter (ws_frame_end ws) ws.w_first;
  Queue.iter (ws_frame_end ws) ws.w_frames;
  ws.w_first <- [];
  Queue.clear ws.w_frames;
  ws.w_at <- 0;
  ws.w_tied <- 0

(* What still waits is dropped at once: nothing more is written. *)
let ws_lost ws how =
  ws_finish ws "ConnectionLostError" (sprintf "The connection was lost: %s." how);
  ws.w_broken <- true;
  ws_frames_drop ws

let ws_hung_up = "the other side hung up without closing the WebSocket"

let ws_frame_of ws opcode data kind =
  let n = String.length data and b = Buffer.create 14 in
  let masked = if ws.w_client then 0x80 else 0 in
  Buffer.add_uint8 b (0x80 lor opcode);
  if n < 126 then Buffer.add_uint8 b (masked lor n)
  else if n < 65536 then (Buffer.add_uint8 b (masked lor 126); Buffer.add_uint16_be b n)
  else (Buffer.add_uint8 b (masked lor 127); Buffer.add_int64_be b (Int64.of_int n));
  if ws.w_client then Buffer.add_string b (!random_source 4);
  { f_head = Buffer.contents b; f_data = data; f_kind = kind }

(* A frame goes after those that wait. *)
let ws_frame ?(kind = Plain) ws opcode data = Queue.push (ws_frame_of ws opcode data kind) ws.w_frames

(* A ping or a pong goes right after the frame being written, or those that TLS holds, before
   all others, but takes the place of the last one like it, when that one still waits there. *)
let ws_urgent ws opcode data =
  let rec part taken first =
    if taken <= 0 then ([], first)
    else
      match (match first with f :: rest -> Some (f, rest) | [] -> Option.map (fun f -> (f, [])) (Queue.take_opt ws.w_frames)) with
      | None -> ([], [])
      | Some (f, rest) ->
          let writing, waiting = part (taken - String.length f.f_head - String.length f.f_data) rest in
          (f :: writing, waiting)
  in
  let writing, waiting = part (ws.w_at + ws.w_tied) ws.w_first in
  let frame = ws_frame_of ws opcode data Plain in
  let like f = Char.code f.f_head.[0] land 15 = opcode in
  ws.w_first <- (writing @ if List.exists like waiting then List.map (fun f -> if like f then frame else f) waiting else frame :: waiting)

(* What one write gives the system: the most that Unix.write takes at once. *)
let ws_buffer = lazy (Bytes.create 65536)

(* What a step of TLS that did nothing says, as the system would for a connection without it. *)
let ws_tls_said usual =
  match tls_step (tls_said ()) with
  | `Wait write -> (write <> usual, Unix.EAGAIN)
  | `Done | `Ended | `Failed _ -> (false, Unix.EPIPE)

(* Gives the system the frames that wait, as many as fit in the buffer, a client's masked. *)
let ws_write ws fd =
  let b = Lazy.force ws_buffer in
  let size = Bytes.length b in
  let rec gather used at frames =
    match frames () with
    | Seq.Cons (f, rest) when used < size ->
        let head = String.length f.f_head in
        let h = min (max 0 (head - at)) (size - used) in
        Bytes.blit_string f.f_head (min at head) b used h;
        let used = used + h and from = max 0 (at - head) in
        let k = min (String.length f.f_data - from) (size - used) in
        if ws.w_client then
          for j = 0 to k - 1 do
            Bytes.set b (used + j) (Char.chr (Char.code f.f_data.[from + j] lxor Char.code f.f_head.[head - 4 + ((from + j) land 3)]))
          done
        else Bytes.blit_string f.f_data from b used k;
        gather (used + k) 0 rest
    | _ -> used
  in
  let length = gather 0 ws.w_at (Seq.append (List.to_seq ws.w_first) (Queue.to_seq ws.w_frames)) in
  match ws.w_link with
  | None -> Unix.single_write fd b 0 length
  | Some link ->
      let sent = tls_write link (Bytes.unsafe_to_string b) 0 length in
      ws.w_writes_in <- false;
      ws.w_tied <- (if sent = 0 then length else 0);
      if sent > 0 then sent
      else begin
        let other_way, why = ws_tls_said true in
        ws.w_writes_in <- other_way;
        raise (Unix.Unix_error (why, "write", ""))
      end

(* What came, like Unix.read: 0 once the other side ended. *)
let ws_read ws fd into =
  match ws.w_link with
  | None -> Unix.read fd into 0 (Bytes.length into)
  | Some link -> (
      ws.w_reads_out <- false;
      match tls_read link into 0 (Bytes.length into) with
      | 0 when tls_step (tls_said ()) = `Ended -> 0
      | 0 ->
          let other_way, why = ws_tls_said false in
          ws.w_reads_out <- other_way;
          raise (Unix.Unix_error (why, "read", ""))
      | n -> n)

(* That many bytes more are written: the frames that end there no longer wait. *)
let rec ws_wrote ws n =
  ws.w_at <- ws.w_at + n;
  match (match ws.w_first with f :: _ -> Some f | [] -> Queue.peek_opt ws.w_frames) with
  | Some f when ws.w_at >= String.length f.f_head + String.length f.f_data ->
      (match ws.w_first with _ :: rest -> ws.w_first <- rest | [] -> ignore (Queue.pop ws.w_frames));
      ws.w_at <- ws.w_at - String.length f.f_head - String.length f.f_data;
      (match f.f_kind with
       | Own ->
           ws.w_sent <- ws.w_sent + 1;
           wake_all ws.w_flush.senders
       | Plain | Said _ -> ());
      ws_frame_end ws f;
      ws_wrote ws 0
  | _ -> ()

(* Whether no frame is left, the kernel is full, or the connection is over. *)
let rec ws_flush ws =
  match ws.w_fd with
  | None -> `Over
  | Some _ when ws.w_broken -> `Over
  | Some fd when ws_writing ws -> (
      match ws_write ws fd with
      | k -> ws_wrote ws k; ws_flush ws
      | exception Unix.Unix_error (Unix.EINTR, _, _) -> ws_flush ws
      | exception Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) ->
          ws_next_sender ws;
          `Full
      | exception Unix.Unix_error _ ->
          ws_lost ws ws_hung_up;
          `Over)
  | Some _ ->
      ws_next_sender ws;
      `Empty

let ws_cut_reason reason =
  if String.length reason <= close_reason_max then reason
  else
    let rec back n = if n > 0 && Char.code reason.[n] land 0xC0 = 0x80 then back (n - 1) else n in
    String.sub reason 0 (back close_reason_max)

let ws_send_close ws code reason =
  if not ws.w_close_sent then begin
    ws.w_close_sent <- true;
    ws.w_close_by <- steady_time () +. 5.;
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
  | 9 -> if not ws.w_close_sent then ws_urgent ws 10 (Buffer.contents ws.w_control)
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
        (if not text then ws.w_ready <- Some (V_record ("WebSocketBytes", [ ("bytes", v_bytes data) ]))
         else
           match http_utf8 data with
           | Some t -> ws.w_ready <- Some (V_record ("WebSocketText", [ ("text", V_string t) ]))
           | None ->
               ws_fail ws 1007 (if String.contains data '\000' then "sent a text holding the byte 0, which no String holds" else "sent a text that is not valid UTF-8"));
        ws_next_receiver ws
      end
  | _ -> ()

(* Looks at what came, data from there on, until a message is ready: w_rest is what is left. *)
let ws_feed ws data from =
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
                let length = if extra = 0 then len else if extra = 2 then String.get_uint16_be head 2 else count_of (String.get_int64_be head 2) in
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
  let used = go from in
  let left = used < n && not ws.w_failing in
  ws.w_rest <- (if left then data else "");
  ws.w_rest_at <- (if left then used else 0)

let ws_hang_up ws =
  (match ws.w_fd with
   | Some fd ->
       (if ws.w_broken then try Unix.setsockopt_optint fd Unix.SO_LINGER (Some 0) with Unix.Unix_error _ -> ());
       Option.iter tls_end ws.w_link;
       (try Unix.close fd with Unix.Unix_error _ -> ())
   | None -> ());
  ws.w_fd <- None;
  ws.w_link <- None;
  ws_frames_drop ws;
  wake_all ws.w_flush.senders

(* The connection ends, or was cancelled: the socket's other users see it lost. *)
let ws_end ws =
  if ws.w_fd <> None then begin
    ws_lost ws "the server stopped";
    ws.w_broken <- false;
    ws_hang_up ws
  end

(* The pump: until the descriptor is closed and the handler ended. *)
let ws_pump ?link ws fd rest (handler : unit -> int * string) =
  ws.w_fd <- Some fd;
  ws.w_link <- link;
  ws.w_rest <- rest;
  ws.w_heard <- steady_time ();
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
          Option.iter tls_shut ws.w_link;
          try Unix.shutdown fd Unix.SHUTDOWN_SEND with Unix.Unix_error _ -> ()
        end;
        let now = steady_time () in
        let reading = ws.w_ready = None && not ws.w_close_got in
        let silent = ws_later ws.w_heard ws.w_ping in
        let until =
          if ws.w_close_sent then ws.w_close_by
          else if ws.w_ready <> None then infinity
          else
            match ws.w_pinged with
            (* From when the ping was sent: a program busy meanwhile sends it late. *)
            | Some sent -> ws_later sent ws.w_ping
            | None -> silent
        in
        if ws.w_close_sent && now >= until then begin
          ws.w_broken <- true;
          ws_hang_up ws
        end
        else if reading && ws.w_rest <> "" then begin
          ws_feed ws ws.w_rest ws.w_rest_at;
          go reads
        end
        else begin
          let full = flushed = `Full in
          let idle () =
            if reading && (not ws.w_close_sent) && now >= until then
              if ws.w_pinged <> None then begin
                ws_lost ws (sprintf "the other side did not answer a ping within %s" (limit_text ws.w_ping));
                ws_hang_up ws
              end
              else begin
                ws.w_pinged <- Some now;
                ws_urgent ws 9 "";
                go reads
              end
            else begin
              wait reading full until;
              go 0
            end
          in
          if not reading || reads >= 16 then idle ()
          else
            match ws_read ws fd chunk with
            | 0 ->
                ws_lost ws ws_hung_up;
                ws.w_broken <- false;
                ws_hang_up ws
            | k ->
                ws.w_heard <- now;
                ws.w_pinged <- None;
                if not ws.w_failing then ws_feed ws (Bytes.sub_string chunk 0 k) 0;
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
  let p = park place ~receiving ~handed:false until in
  (Some p, p.timed_out)

let ws_receive ?limit ws within =
  let until = Option.value ~default:(limit_end within) limit in
  let rec go (p, late) =
    let mine = ws_mine ws.w_taker p in
    if mine then ws.w_taker <- None;
    match ws.w_ready with
    | Some m when mine || not (ws_held ws.w_taker) ->
        ws.w_ready <- None;
        ws.w_heard <- steady_time ();
        ws.w_pinged <- None;
        ws.w_poked <- true;
        V_ok m
    | _ when ws.w_why <> None -> ws_error ws
    | _ when late -> timeout_error ~receiving:true within
    | _ -> go (ws_park ws.w_gate ~receiving:true until)
  in
  go (None, false)

let ws_send ws opcode data within =
  let until = limit_end within in
  let mark = ref 0 in
  let rec go (p, late) =
    let mine = ws_mine ws.w_turn p in
    if mine then ws.w_turn <- None;
    if !mark = 0 && ws.w_why = None && (mine || (ws.w_sent = ws.w_sends && (not (ws_held ws.w_turn)) && By_order.is_empty ws.w_gate.senders)) then begin
      let writing = ws_writing ws in
      ws_frame ~kind:Own ws opcode data;
      ws.w_sends <- ws.w_sends + 1;
      mark := ws.w_sends;
      if (not writing) && ws_flush ws <> `Empty then ws.w_poked <- true
    end;
    if !mark > 0 && ws.w_sent >= !mark then V_ok V_nothing
    else if if !mark > 0 then ws.w_fd = None || ws.w_broken else ws.w_why <> None then ws_error ws
    else if late then begin
      ws_lost ws ("a message was not sent within " ^ limit_text within);
      ws.w_poked <- true;
      V_error (V_message_error ("TimeoutError", sprintf "The message was not sent within %s, so the connection was cut." (limit_text within)))
    end
    else go (ws_park (if !mark > 0 then ws.w_flush else ws.w_gate) ~receiving:false until)
  in
  go (None, false)

(* Rooms: see websocket_rooms.c in the C runtime. *)
let room_told = ref 0

(* Whether the oldest text of a room waits for the socket: the first of the room's tells. *)
let waits_for_oldest ws room =
  let of_room f = match f.f_kind with Said said when said.s_room == room -> Some said.s_place | _ -> None in
  match Seq.find_map of_room (Seq.append (List.to_seq ws.w_first) (Queue.to_seq ws.w_frames)) with
  | Some place -> fst (By_order.min_binding room.texts) = place
  | None -> false

(* A text that has to wait. In a full room, the sockets that the oldest one waits for are
   written to, then cut when it still does. *)
let said_new room =
  if room.held >= room.room_capacity then begin
    let behind = List.filter (fun (_, ws) -> waits_for_oldest ws room) (By_order.bindings room.behind) in
    let flush (_, ws) =
      if waits_for_oldest ws room && ws_flush ws = `Full && waits_for_oldest ws room then begin
        let n = List.fold_left (fun n b -> n + b.b_texts) 0 ws.w_behind in
        ws_lost ws (sprintf "the other side reads too slowly, and %d message%s waiting for it" n (if n = 1 then " was" else "s were"))
      end;
      if ws.w_broken then ws.w_poked <- true
    in
    List.iter flush behind
  end;
  let said = { s_room = room; s_place = room_place (); s_users = 1 } in
  room.texts <- By_order.add said.s_place said room.texts;
  room.held <- room.held + 1;
  said

let room_broadcast room text except =
  incr room_told;
  List.iter (fun ws -> ws.w_told <- !room_told) except;
  let made = ref None in  (* once it has to wait for someone *)
  let said () =
    match !made with
    | Some said -> said
    | None ->
        let said = said_new room in
        made := Some said;
        said
  in
  let tell ws =
    (* The kernel may take what waits by now: nobody is cut for a text that has not to. *)
    if ws_writing ws && Option.is_none !made && room.held >= room.room_capacity && ws_flush ws = `Over then ws.w_poked <- true;
    if ws.w_broken then ()
    else if ws_writing ws then begin
      let said = said () in
      if not ws.w_broken then begin
        ws_frame ~kind:(Said said) ws 1 text;
        said_wait ws said
      end
    end
    else begin
      ws_frame ws 1 text;
      match ws_flush ws with
      | `Empty -> ()
      | `Over -> ws.w_poked <- true
      | `Full ->
          ws.w_poked <- true;
          (* The rest of it waits, the only frame there. *)
          let said = said () in
          Queue.push { (Queue.pop ws.w_frames) with f_kind = Said said } ws.w_frames;
          said_wait ws said
    end
  in
  By_order.iter
    (fun _ ws ->
      if ws.w_told <> !room_told && ws.w_why = None && ws.w_fd <> None then begin
        ws.w_told <- !room_told;
        tell ws
      end)
    room.members;
  Option.iter said_drop !made

let room_join room ws (on_message : string -> value) =
  let place = room_place () in
  room.members <- By_order.add place ws room.members;
  Fun.protect ~finally:(fun () -> room.members <- By_order.remove place room.members) @@ fun () ->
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

(* What reading gives, up to a time: how many bytes, 0 once the connection ended. With TLS,
   which is link, only the other side says that it ends: a connection that was cut is lost. *)
let http_read_until ?link fd until into at room =
  let rec read () =
    match Unix.read fd into at room with
    | n -> Ok n
    | exception Unix.Unix_error (e, _, _) when http_would_block e ->
        if steady_time () >= until then Error `Late
        else begin
          wait_for (Socket (fd, false, until, None));
          read ()
        end
    | exception Unix.Unix_error _ -> Ok 0
  in
  match link with
  | None -> read ()
  | Some link -> (
      match tls_read_until link fd until into at room with
      | Ok (Some n) -> Ok n
      | Ok None -> Error `Late
      | Error why -> Error (`Lost why))

(* A body, a request's or an answer's, as it is read: see the C runtime's vex_Body. *)
type http_cut = At_size | At_digits | At_rest | At_line_end | At_data_cr | At_data_lf | At_trailer | At_end

type http_body = {
  mutable b_bytes : Bytes.t;
  mutable b_length : int;
  b_most : int;
  b_max : int;
  mutable b_left : int;
  mutable b_around : int;
  b_chunked : bool;
  mutable b_at : http_cut;
  mutable b_last : bool;
  b_to_end : bool;
  b_request : bool;
}

let http_body_around = 16384

(* How many of the bytes left can go in the body's block, which grows when it is full. *)
let http_body_room b =
  let held = Bytes.length b.b_bytes in
  if b.b_length = held then b.b_bytes <- Bytes.extend b.b_bytes 0 ((if held > b.b_most / 2 then b.b_most else held * 2) - held);
  min (Bytes.length b.b_bytes - b.b_length) b.b_left

(* Takes the bytes from i to n that are the body's, looking at each once: what the body came
   to, and where what follows it starts. *)
let rec http_body_take b from i n =
  if b.b_left > 0 && b.b_at = At_data_cr && i < n then begin
    let k = min (http_body_room b) (n - i) in
    Bytes.blit from i b.b_bytes b.b_length k;
    b.b_length <- b.b_length + k;
    b.b_left <- b.b_left - k;
    http_body_take b from (i + k) n
  end
  else if not b.b_chunked then ((if b.b_left > 0 then `More else if b.b_to_end then `Large else `Whole), i)
  else if i = n then (`More, i)
  else begin
    let c = Bytes.get from i in
    (* around: whether the byte is one the chunks do not need. *)
    let go_on ?(around = b.b_last) at =
      b.b_at <- at;
      if around && b.b_request then b.b_around <- b.b_around + 1;
      if b.b_around > b.b_length + http_body_around then `Bad else `More
    in
    let took =
      match b.b_at with
      | At_data_cr -> if c = '\r' then go_on At_data_lf else `Bad
      | At_data_lf -> if c = '\n' then go_on At_size else `Bad
      | (At_size | At_digits) when http_hex c >= 0 ->
          (* A size that does not fit is over any limit. *)
          if b.b_left lsr 57 > 0 then `Large
          else begin
            b.b_left <- (b.b_left * 16) + http_hex c;
            go_on At_digits ~around:(b.b_left = 0)
          end
      | At_size -> `Bad
      | At_digits when b.b_request && not (List.mem c [ '\r'; ';'; ' '; '\t' ]) -> `Bad
      | At_digits | At_rest -> if c = '\r' then go_on At_line_end else if c = '\n' && b.b_request then `Bad else go_on At_rest ~around:true
      | At_line_end when c <> '\n' -> if b.b_request then `Bad else go_on (if c = '\r' then At_line_end else At_rest) ~around:true
      | At_line_end when b.b_last -> go_on At_trailer
      | At_line_end ->
          if b.b_left > b.b_max - b.b_length then `Large
          else if b.b_left > 0 then go_on At_data_cr
          else if not b.b_request then `Whole
          else begin
            b.b_last <- true;
            go_on At_trailer ~around:false
          end
      | At_trailer -> if c = '\n' then `Bad else go_on (if c = '\r' then At_end else At_rest)
      | At_end -> if c = '\n' then `Whole else `Bad
    in
    if took = `More then http_body_take b from (i + 1) n else (took, i + 1)
  end

(* The body of a request, or of an answer, up to a time, starting with the bytes of came from
   i to n, which came with its head: its chunks, or as many bytes as size, or all until the
   connection ends. Once whole, it comes with the bytes that follow it: where they are, and
   from where to where. *)
let http_body ?link fd until ~request ~chunked ~size ~max came i n =
  if (match size with Some n -> n > max | None -> false) then `Large
  else begin
    let to_end = size = None && not chunked in
    let most = match size with Some n -> n | None -> if chunked || max = max_int then max else max + 1 in
    let b =
      { b_bytes = Bytes.create (min most (Int.max (n - i) (if size = None then 4096 else 65536))); b_length = 0; b_most = most; b_max = max;
        b_left = (if chunked then 0 else most); b_around = 0; b_chunked = chunked; b_at = (if chunked then At_size else At_data_cr); b_last = false;
        b_to_end = to_end; b_request = request }
    in
    let whole from i n =
      `Whole ((if b.b_length = Bytes.length b.b_bytes then Bytes.unsafe_to_string b.b_bytes else Bytes.sub_string b.b_bytes 0 b.b_length), from, i, n)
    in
    (* Chunks are read here first; without any, a body is read right into its block. *)
    let chunk = lazy (Bytes.create 65536) in
    let rec go reads from n (took, i) =
      match took with
      | `Whole -> whole from i n
      | (`Bad | `Large) as wrong -> wrong
      | `More when reads = 16 ->
          (* The other tasks go on meanwhile, also when more always came. *)
          if steady_time () >= until then `Late
          else begin
            (* What TLS holds already does not show on the descriptor. *)
            Effect.perform (Wait (if link = None then Socket (fd, false, until, None) else Others));
            go 0 from n (`More, i)
          end
      | `More -> (
          let room = if chunked then 65536 else http_body_room b in
          let into = if chunked then Lazy.force chunk else b.b_bytes in
          match http_read_until ?link fd until into (if chunked then 0 else b.b_length) room with
          | Error ((`Late | `Lost _) as wrong) -> wrong
          | Ok 0 -> if to_end then whole from n n else `Cut
          | Ok n when chunked -> go (reads + 1) into n (http_body_take b into 0 n)
          | Ok k ->
              b.b_length <- b.b_length + k;
              b.b_left <- b.b_left - k;
              go (reads + 1) from n (http_body_take b from n n))
    in
    go 0 came n (http_body_take b came i n)
  end

(* One connection's task: requests one after the other, each given to the handler. ended
   closes it when the task is cancelled. idle is told since when it waits for its client to
   send a request, then that it no longer does. *)
let http_conn (_, _, max_body, header_limit, _) (stop : stop) (handler : http_request -> http_response) fd (ended : (unit -> unit) ref) ~idle =
  (* What was read and not used yet: len bytes from at, the first seen ones not ending a head. *)
  let data = ref (Bytes.create 4096) and at = ref 0 and len = ref 0 and seen = ref 0 in
  let data_max = http_head_max + 1024 in
  let read () =
    if !at > 0 then Bytes.blit !data !at !data 0 !len;
    at := 0;
    if !len = Bytes.length !data then data := Bytes.extend !data 0 (data_max - !len);
    match Unix.read fd !data !len (Bytes.length !data - !len) with
    | 0 -> `Closed
    | k -> len := !len + k; `Read
    | exception Unix.Unix_error (e, _, _) when http_would_block e -> `Again
    | exception Unix.Unix_error _ -> `Closed
  in
  let drop n =
    at := !at + n;
    len := !len - n;
    seen := 0
  in
  (* A client that always sends more, or always takes more, still lets the other tasks go
     on: after 16 reads, writes or requests without a wait, like in the C runtime. *)
  let busy = ref 0 in
  let long () = incr busy; !busy > 16 in
  let turn () = busy := 0; Effect.perform (Wait Others) in
  (* Gives whether the time is over, and nothing came. *)
  let wait ?stop write until =
    busy := 0;
    wait_for (Socket (fd, write, until, stop));
    steady_time () >= until && not (fd_ready ~write fd)
  in
  (* Gives whether everything was written. *)
  let write s =
    let n = String.length s in
    let rec go off until =
      if off >= n then true
      else
        match Unix.single_write_substring fd s off (n - off) with
        | k ->
            let until = limit_end header_limit in
            if off + k < n && long () then turn ();
            go (off + k) until
        | exception Unix.Unix_error (e, _, _) when http_would_block e -> (not (wait true until)) && go off until
        | exception Unix.Unix_error _ -> false
    in
    go 0 (limit_end header_limit)
  in
  let close () = !ended () in
  (* An answer of the server itself, then what the client still sends is dropped for a moment. *)
  let refuse code =
    let status = Option.get (http_status_variant code) in
    let reason = http_status_reason status in
    if write (http_response_text status [ ("content-type", "text/plain; charset=utf-8") ] reason ~closing:true ~is_head:false) then begin
      (try Unix.shutdown fd Unix.SHUTDOWN_SEND with Unix.Unix_error _ -> ());
      let until = limit_end 1_000_000L in
      let rec linger () =
        match Unix.read fd !data 0 (Bytes.length !data) with
        | 0 -> ()
        | _ when not (long ()) -> linger ()
        | _ -> if steady_time () < until then (turn (); linger ())
        | exception Unix.Unix_error (e, _, _) when http_would_block e -> if not (wait false until) then linger ()
        | exception Unix.Unix_error _ -> ()
      in
      linger ()
    end;
    close ()
  in
  let rec next_request () =
    let until = limit_end header_limit in
    let since = !clock in
    if long () then turn ();
    let rec head late =
      while !len > 0 && (match Bytes.get !data !at with '\r' | '\n' -> true | _ -> false) do drop 1 done;
      if !len > 0 then idle None;
      match http_head_end !data !at !len !seen with
      | Some e -> if e > http_head_max + 2 then `Refuse 431 else `Head e
      | None ->
          seen := !len;
          if !len > http_head_max then `Refuse 431
          else if late || (stop.fired && !len = 0) then if !len = 0 then `Close else `Refuse 408
          else if long () then
            if steady_time () >= until then head true
            else begin
              turn ();
              head false
            end
          else
            match read () with
            | `Closed -> `Close
            | `Read -> head false
            | `Again ->
                if !len = 0 then idle (Some since);
                head (wait ?stop:(if !len = 0 then Some stop else None) false until)
    in
    match head false with
    | `Close -> close ()
    | `Refuse code -> refuse code
    | `Head end_ -> (
        match http_parse_head (Bytes.sub_string !data !at (end_ - 2)) max_body with
        | Error code -> refuse code
        | Ok (h, go_on) -> (
            if go_on then ignore (try Unix.single_write_substring fd "HTTP/1.1 100 Continue\r\n\r\n" 0 25 with Unix.Unix_error _ -> 0);
            drop end_;
            let size = if h.h_chunked then None else Some h.h_length in
            match http_body fd (limit_end header_limit) ~request:true ~chunked:h.h_chunked ~size ~max:(count_of max_body) !data !at (!at + !len) with
            | `Cut | `Lost _ -> close ()
            | `Bad -> refuse 400
            | `Large -> refuse 413
            | `Late -> refuse 408
            | `Whole (body, from, i, n) ->
                (* What came after the body is for the next request. *)
                len := n - i;
                if from == !data then at := i
                else begin
                  at := 0;
                  if !len > Bytes.length !data then data := Bytes.create (max !len data_max);
                  Bytes.blit from i !data 0 !len
                end;
                let request =
                  { r_method = h.h_method; r_url = None; r_path = h.h_path; r_query = h.h_query; r_headers = h.h_headers; r_body = body; r_tls = None; r_redirects = 0L }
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
                      ws_pump ws fd (Bytes.sub_string !data !at !len) (fun () -> o.o_handler ws)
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

(* How long a connection waited at least for its client to send a request, before a full
   server closes it: VEX_IDLE_LEAST there. *)
let http_idle_least = 0.1

(* server.serve: accepts until the Stop fires, then waits for each connection's task. *)
let http_serve settings (stop : stop) handler (listening : (Unix.file_descr, string) result) =
  match listening with
  | Error name -> Error name
  | Ok fd ->
      let count = ref 0 and none_left = ref ignore and turns = ref 0 in
      (* Each connection's task, by its number, to cancel those left once stop_timeout is
         over, the last one first. *)
      let conns : ((unit -> unit) ref * task_ctl) By_order.t ref = ref By_order.empty in
      let each_conn f = Seq.iter (fun (_, (ended, ctl)) -> f ended ctl) (By_order.to_rev_seq !conns) in
      if stop.on_signal then begin
        incr draining;
        signal_stops := stop :: !signal_stops
      end;
      let _, most, _, _, stop_limit = settings in
      (* Full, like in the C runtime: those waiting for their client to send a request, the
         longest first, with since when, and what closes each; and what wakes the server. *)
      let idles : (float * Unix.file_descr * (unit -> unit)) By_order.t ref = ref By_order.empty in
      let wake = ref ignore in
      stop.servers <- wake :: stop.servers;
      let rec make_room () =
        match By_order.min_binding_opt !idles with
        | Some (place, (since, c, close)) when since +. http_idle_least <= steady_time () -> (
            idles := By_order.remove place !idles;
            match Unix.recv c (Bytes.create 1) 0 1 [ Unix.MSG_PEEK ] with
            | 1 -> make_room ()
            | _ | (exception Unix.Unix_error _) -> close (); true)
        | _ -> false
      in
      let hold until =
        let until = match By_order.min_binding_opt !idles with Some (_, (since, _, _)) -> min until (since +. http_idle_least) | None -> until in
        Effect.perform (Wait (Event (wake, until)))
      in
      (* Out of descriptors: others than the connections may give some back. *)
      let find_descriptor () = if not (make_room ()) then hold (limit_end 100_000L) in
      (* select(2) only watches descriptors below 1024: a connection accepted past that waits
         for a lower one. *)
      let rec lowered c =
        if (Obj.magic c : int) < 1000 then Some c
        else if stop.fired then (Unix.close c; None)
        else begin
          (try find_descriptor () with e -> Unix.close c; raise e);
          match Unix.dup ~cloexec:true c with
          | lower when (Obj.magic lower : int) < (Obj.magic c : int) -> Unix.close c; lowered lower
          | higher -> Unix.close higher; lowered c
          | exception Unix.Unix_error _ -> lowered c
        end
      in
      let over () =
        stop.servers <- List.filter (fun w -> w != wake) stop.servers;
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
          each_conn (fun ended _ -> !ended ());
          conns := By_order.empty;
          before ());
      Fun.protect ~finally:(fun () -> ctl.cleanup <- before; over ()) @@ fun () ->
      while not stop.fired do
        (* Connections that keep coming still give the other tasks a turn. *)
        incr turns;
        if !turns land 63 = 0 then Effect.perform (Wait (Socket (fd, false, infinity, Some stop))) else wait_for (Socket (fd, false, infinity, Some stop));
        if stop.fired then ()
        else if Int64.of_int !count >= most && not (make_room ()) then hold infinity
        else
          match lowered (fst (Unix.accept ~cloexec:true fd)) with
          | None -> ()
          | Some c ->
              Unix.set_nonblock c;
              (try Unix.setsockopt c Unix.TCP_NODELAY true with Unix.Unix_error _ -> ());
              incr count;
              let ctl = new_ctl () in
              let ended = ref ignore in
              (* Once: the number of a closed descriptor may already be another's. *)
              (ended := fun () -> ended := ignore; try Unix.close c with Unix.Unix_error _ -> ());
              conns := By_order.add ctl.id (ended, ctl) !conns;
              let place = ref 0. in
              let close () = cancel_task ctl; !ended () in
              let idle = function
                | None -> idles := By_order.remove !place !idles
                | Some _ when By_order.mem !place !idles -> ()
                | Some since ->
                    if By_order.is_empty !idles then !wake ();
                    place := next_number ();
                    idles := By_order.add !place (since, c, close) !idles
              in
              start_task ~ctl (fun () ->
                  Fun.protect
                    ~finally:(fun () ->
                      idle None;
                      !ended ();
                      decr count;
                      if !count = 0 then !none_left ();
                      !wake ();
                      conns := By_order.remove ctl.id !conns)
                    (fun () -> http_conn settings stop handler c ended ~idle))
          | exception Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR | Unix.ECONNABORTED), _, _) -> ()
          | exception Unix.Unix_error ((Unix.EMFILE | Unix.ENFILE), _, _) -> find_descriptor ()
          | exception Unix.Unix_error _ -> Effect.perform (Wait (Time (steady_time () +. 0.1)))
      done;
      deaf ();
      (* The requests being answered have until stop_timeout, then those left are cancelled. *)
      if !count > 0 then Effect.perform (Wait (Event (none_left, limit_end stop_limit)));
      each_conn (fun ended ctl ->
          cancel_task ctl;
          !ended ());
      conns := By_order.empty;
      Ok ()

(* The status of an answer whose code is from 200 to 599: a code HttpStatus does not have is
   like the first of its class. *)
let http_status_like code =
  match http_status_variant code with Some v -> v | None -> Option.get (http_status_variant (code / 100 * 100))

(* Looking a name up, like in the C runtime (see host_lookup.c): getaddrinfo only gives
   back once the name servers answered, or took too long, so a child process calls it, and
   the task waits to read what it writes: an address on each line. Tasks wanting the same
   name at the same time share its lookup, and the last one to leave it ends the child.
   A thread would do with less, but the playground is built from this file, and OCaml's
   threads do not exist there. *)
type lookup = {
  child : int;
  answers : Unix.file_descr;
  said : Buffer.t;
  mutable users : int;
  mutable addresses : Unix.inet_addr list option;  (* once the child is done *)
}

let http_lookups : (string, lookup) Hashtbl.t = Hashtbl.create 8
let http_lookups_most = 64

let http_addresses host options =
  match Unix.getaddrinfo host "" (Unix.AI_SOCKTYPE Unix.SOCK_STREAM :: options) with
  | found -> List.filter_map (fun a -> match a.Unix.ai_addr with Unix.ADDR_INET (address, _) -> Some address | _ -> None) found
  | exception (Not_found | Unix.Unix_error _) -> []

let http_close fd = try Unix.close fd with Unix.Unix_error _ -> ()

(* The child: it writes what it finds, and ends without running what vexc does as it exits. *)
let http_look_up host into =
  (try
     List.iter (fun s -> Sys.set_signal s Sys.Signal_default) [ Sys.sigint; Sys.sigterm; Sys.sighup; Sys.sigpipe ];
     (* Of the program's descriptors it keeps this one, or a connection the program closes
        meanwhile would stay open. *)
     for i = 0 to 1023 do
       let fd : Unix.file_descr = Obj.magic (i : int) in
       if fd <> into then http_close fd
     done;
     let text = String.concat "" (List.map (fun address -> Unix.string_of_inet_addr address ^ "\n") (http_addresses host [])) in
     let rec write at = if at < String.length text then write (at + Unix.write_substring into text at (String.length text - at)) in
     write 0
   with _ -> ());
  Unix._exit 0

(* Starts looking a name up: it raises a Unix_error when there is no room for it, as many
   being looked up already, or the system having no descriptor or no process left. *)
let http_lookup_start host =
  if Hashtbl.length http_lookups >= http_lookups_most then raise (Unix.Unix_error (Unix.EAGAIN, "lookup", host));
  let answers, into = Unix.pipe ~cloexec:true () in
  (* select(2) only watches descriptors below 1024. *)
  if (Obj.magic answers : int) >= 1000 then begin
    Unix.close answers;
    Unix.close into;
    raise (Unix.Unix_error (Unix.EMFILE, "lookup", host))
  end;
  match Unix.fork () with
  | 0 -> http_look_up host into
  | child ->
      Unix.close into;
      Unix.set_nonblock answers;
      { child; answers; said = Buffer.create 64; users = 0; addresses = None }
  | exception e ->
      Unix.close answers;
      Unix.close into;
      raise e

(* No other task joins it from now on. *)
let http_lookup_unlist host lookup =
  match Hashtbl.find_opt http_lookups host with Some l when l == lookup -> Hashtbl.remove http_lookups host | _ -> ()

let http_lookup_end lookup =
  http_close lookup.answers;
  (try Unix.kill lookup.child Sys.sigkill with Unix.Unix_error _ -> ());
  let rec wait () = try ignore (Unix.waitpid [] lookup.child) with Unix.Unix_error (Unix.EINTR, _, _) -> wait () | Unix.Unix_error _ -> () in
  wait ()

(* The addresses of a name, up to a time: None once it is over. *)
let http_name host until =
  let rec read lookup =
    let chunk = Bytes.create 1024 in
    let ended () =
      let lines = List.rev (List.tl (List.rev (String.split_on_char '\n' (Buffer.contents lookup.said)))) in
      lookup.addresses <- Some (List.filter_map (fun line -> try Some (Unix.inet_addr_of_string line) with Failure _ -> None) lines);
      http_lookup_unlist host lookup
    in
    match lookup.addresses with
    | Some _ as found -> found
    | None -> (
        match Unix.read lookup.answers chunk 0 (Bytes.length chunk) with
        | 0 -> ended (); read lookup
        | n -> Buffer.add_subbytes lookup.said chunk 0 n; read lookup
        | exception Unix.Unix_error (e, _, _) when http_would_block e ->
            if steady_time () >= until then None
            else begin
              wait_for (Socket (lookup.answers, false, until, None));
              read lookup
            end
        | exception Unix.Unix_error _ -> ended (); read lookup)
  in
  let rec find () =
    match Hashtbl.find_opt http_lookups host with
    | Some _ as found -> found
    | None -> (
        match http_lookup_start host with
        | lookup -> Hashtbl.replace http_lookups host lookup; Some lookup
        | exception Unix.Unix_error _ ->
            (* It tries again a little later, like a server that cannot accept. *)
            let now = steady_time () in
            if now >= until then None
            else begin
              Effect.perform (Wait (Time (min until (now +. 0.02))));
              find ()
            end)
  in
  match find () with
  | None -> None
  | Some lookup ->
      lookup.users <- lookup.users + 1;
      Fun.protect
        ~finally:(fun () ->
          lookup.users <- lookup.users - 1;
          if lookup.users = 0 then begin
            http_lookup_unlist host lookup;
            http_lookup_end lookup
          end)
        (fun () -> read lookup)

(* Connects to a host, up to a time: the descriptor, or the name of the error. Each address
   is tried in order, the next one once the last one was refused, or did not answer within
   http_dial_soon seconds; those before it may still answer, and the first that does is the
   connection. *)
let http_dial_soon = 0.25
let http_dial_most = 8

let http_dial host port until =
  let trying = ref [] in  (* the last one first *)
  (* Whether connecting started. *)
  let start address =
    let address = Unix.ADDR_INET (address, port) in
    match Unix.socket ~cloexec:true (Unix.domain_of_sockaddr address) Unix.SOCK_STREAM 0 with
    | exception Unix.Unix_error _ -> false
    (* select(2) only watches descriptors below 1024. *)
    | fd when (Obj.magic fd : int) >= 1000 -> http_close fd; false
    | fd -> (
        Unix.set_nonblock fd;
        let started () =
          if List.length !trying = http_dial_most then begin
            http_close (List.nth !trying (http_dial_most - 1));
            trying := List.filteri (fun i _ -> i < http_dial_most - 1) !trying
          end;
          trying := fd :: !trying;
          true
        in
        match Unix.connect fd address with
        | () -> started ()
        | exception Unix.Unix_error ((Unix.EINPROGRESS | Unix.EWOULDBLOCK | Unix.EAGAIN | Unix.EINTR), _, _) -> started ()
        | exception Unix.Unix_error _ -> http_close fd; false)
  in
  let rec go left ~next_at ~late =
    let answered, waited = List.partition (fd_ready ~write:true) !trying in
    let connected, refused = List.partition (fun fd -> Unix.getsockopt_error fd = None) (List.rev answered) in
    let idle = match !trying with [] -> true | last :: _ -> List.mem last refused in
    List.iter http_close refused;
    trying := waited @ connected;
    match (connected, left) with
    | fd :: _, _ ->
        trying := List.filter (fun other -> other <> fd) !trying;
        Ok fd
    | [], [] when waited = [] -> Error "ConnectionRefusedError"
    | [], _ when late -> Error "TimeoutError"
    | [], address :: left when idle || steady_time () >= next_at ->
        let started = start address in
        go left ~next_at:(if started then steady_time () +. http_dial_soon else 0.) ~late:false
    | [], _ ->
        let soon = if left <> [] then next_at else if List.length waited > 1 then steady_time () +. http_dial_soon else until in
        wait_for (Socket (List.hd waited, true, min until soon, None));
        go left ~next_at ~late:(steady_time () >= until)
  in
  match (match http_addresses host [ Unix.AI_NUMERICHOST ] with [] -> http_name host until | found -> Some found) with
  | None -> Error "TimeoutError"
  | Some [] -> Error "HostNotFoundError"
  | Some addresses -> Fun.protect ~finally:(fun () -> List.iter http_close !trying) (fun () -> go addresses ~next_at:0. ~late:false)

(* Why a client got no answer: an error with its usual message, or with its own. *)
let http_lost why = `Message ("ConnectionLostError", why)
let http_unread = function `Late -> `Named "TimeoutError" | `Lost why -> http_lost why

(* Writes a whole request, up to a time. A server that closed the connection may have
   answered already, so that is not an error here, but with TLS nothing is read after that. *)
let http_write_until ?link fd out until =
  let rec write off writes =
    if off >= String.length out then Ok ()
    else
      match Unix.single_write_substring fd out off (String.length out - off) with
      | k when writes < 16 -> write (off + k) (writes + 1)
      | k -> turn (off + k)
      | exception Unix.Unix_error (e, _, _) when http_would_block e -> turn off
      | exception Unix.Unix_error _ -> Ok ()
  (* The other tasks go on meanwhile, also when the server always takes more at once. *)
  and turn off =
    if steady_time () >= until then Error (`Named "TimeoutError")
    else begin
      Effect.perform (Wait (Socket (fd, true, until, None)));
      write off 0
    end
  in
  match link with
  | None -> write 0 0
  | Some link -> (
      match tls_write_until link fd until out with
      | Ok true -> Ok ()
      | Ok false -> Error (`Named "TimeoutError")
      | Error why -> Error (http_lost why))

(* The code of the status line a head starts with, or 0 when it is not one of HTTP/1.x. *)
let http_answer_code head =
  let line = String.sub head 0 (Option.get (http_line_end head)) in
  let digit c = c >= '0' && c <= '9' in
  if
    String.length line >= 12
    && String.sub line 0 7 = "HTTP/1."
    && line.[8] = ' '
    && line.[9] >= '1' && line.[9] <= '5'
    && digit line.[10] && digit line.[11]
    && (String.length line = 12 || line.[12] = ' ')
  then int_of_string (String.sub line 9 3)
  else 0

(* The limits on the head of an answer, the interim ones before it included, like in C. *)
let http_answer_head_max = 65536
let http_answer_lines_max = 256

(* The head of an answer, up to its empty line, with its code and what came after it, or the
   name of the error. Interim answers (1xx) before it are skipped, and count in its size.
   upgrade: a 101 was asked for. *)
let http_answer ?link fd until ~max ~upgrade =
  let data = Buffer.create 4096 and chunk = Bytes.create 4096 in
  let rec ends i =
    if i > Buffer.length data then None
    else if Buffer.nth data (i - 1) = '\n' && Buffer.sub data (i - 4) 4 = "\r\n\r\n" then Some i
    else ends (i + 1)
  in
  let rec read skipped seen =
    match ends (Stdlib.max 4 (seen + 1)) with
    | Some e when skipped + e <= max -> (
        let head = Buffer.sub data 0 e and rest = Buffer.sub data e (Buffer.length data - e) in
        match http_answer_code head with
        | code when code >= 200 || (code = 101 && upgrade) -> Ok (code, head, rest)
        | code when code < 100 || code = 101 -> Error (`Named "InvalidResponseError")
        | _ ->
            Buffer.clear data;
            Buffer.add_string data rest;
            read (skipped + e) 0)
    | None when skipped + Buffer.length data < max -> (
        let seen = Buffer.length data in
        match http_read_until ?link fd until chunk 0 4096 with
        | Error why -> Error (http_unread why)
        | Ok 0 -> Error (`Named (if skipped + seen = 0 then "ConnectionResetError" else "InvalidResponseError"))
        | Ok n ->
            Buffer.add_subbytes data chunk 0 n;
            read skipped seen)
    | _ -> Error (`Named "InvalidResponseError")
  in
  read 0 0

let http_answer_headers head =
  let from = Option.get (http_line_end head) + 2 in
  let block = String.sub head from (String.length head - 2 - from) in
  if String.fold_left (fun n c -> if c = '\n' then n + 1 else n) 0 block > http_answer_lines_max then None else http_header_lines block

(* A path without its "." and "..", like vex_http_no_dots in the C runtime. *)
let http_no_dots path =
  if path = "" then ""
  else
    let rec go kept = function
      | [] -> kept
      | [ ("." | "..") as last ] -> "" :: (if last = ".." && kept <> [] then List.tl kept else kept)
      | "." :: rest -> go kept rest
      | ".." :: rest -> go (if kept = [] then [] else List.tl kept) rest
      | part :: rest -> go (part :: kept) rest
    in
    String.concat "" (List.rev_map (fun part -> "/" ^ part) (go [] (List.tl (String.split_on_char '/' path))))

(* The URL that a location header says, read from the URL that gave it (RFC 3986, 5.2): a whole
   one, or only its end, like "/books". What follows a "#" is not for servers. *)
let http_located from location =
  let cut s i p = let j = http_index_from s i p in (String.sub s 0 j, String.sub s j (String.length s - j)) in
  let location = fst (cut location 0 (fun c -> c = '#')) and from = fst (cut from 0 (fun c -> c = '#')) in
  let starts prefix = String.starts_with ~prefix location in
  let colon = http_index_from location 0 (fun c -> String.contains ":/?#" c) in
  if colon < String.length location && location.[colon] = ':' then location
  else
    let scheme = http_index_from from 0 (fun c -> c = ':') + 1 in
    let host, _ = cut from (scheme + 2) (fun c -> c = '/' || c = '?') in
    let path, _ = cut from (String.length host) (fun c -> c = '?') in
    let url =
      if location = "" then from
      else if starts "?" then path ^ location
      else if starts "//" then String.sub from 0 scheme ^ location
      else if starts "/" then host ^ location
      else
        match String.rindex_opt path '/' with
        | Some i when i >= String.length host -> String.sub path 0 (i + 1) ^ location
        | _ -> host ^ "/" ^ location
    in
    let host, rest = cut url (scheme + 2) (fun c -> c = '/' || c = '?') in
    let path, query = cut rest 0 (fun c -> c = '?') in
    host ^ http_no_dots path ^ query

(* Where a redirect with this code leads, from the address a request was sent to, or the message
   of a RedirectError. What the program wrote is never dropped nor sent where it was not meant
   to go: a redirect that would need it is an error, which says so. *)
let http_redirect (r : http_request) ~from ~address ~meth ~followed code headers =
  let web a = (if a.a_secure then "https://" else "http://") ^ a.a_authority in
  if followed = r.r_redirects then
    Error (sprintf "The server redirects more than %Ld time%s." followed (if followed = 1L then "" else "s"))
  else
    match List.assoc_opt "location" headers with
    | None -> Error "The server redirects without saying where: its answer has no location header."
    | Some location -> (
        let url = http_located from location in
        match http_url url with
        | None -> Error "The server redirects to something that is not the URL of a web page."
        | Some _ when (code = 301 || code = 302) && meth <> "GET" && meth <> "HEAD" ->
            Error (sprintf "The server redirects a %s request with the status %d, which does not say whether to send it again or to make it a GET." meth code)
        | Some there when address.a_secure && not there.a_secure ->
            Error (sprintf "The server redirects from https to http, which is not safe: to %s." (web there))
        | Some there -> (
            let same = there.a_secure = address.a_secure && there.a_port = address.a_port && String.lowercase_ascii there.a_host = String.lowercase_ascii address.a_host in
            match List.find_opt (fun name -> List.mem_assoc name r.r_headers) [ "authorization"; "cookie" ] with
            | Some own when not same ->
                Error (sprintf "The server redirects to %s, and the header %s of the request is only for %s." (web there) own (web address))
            | _ -> Ok (url, there)))

(* request.send(within =, max_body_size =): connects, writes the request, reads the response,
   then does the same where it is redirected to, when the request says so. bare: it was turned
   into a GET, without its body nor the headers that say what it is. *)
let http_send (r : http_request) (within : int64) (max_body : int64) =
  if not !http_network then raise No_network;
  let until = limit_end within in
  let ( let* ) = Result.bind in
  let named name result = Option.to_result ~none:(`Named name) result in
  let rec ask url address ~bare ~followed =
    let meth = if bare then "GET" else List.assoc r.r_method http_methods in
    let is_head = meth = "HEAD" in
    let headers = if bare then List.filter (fun (k, _) -> not (String.starts_with ~prefix:"content-" k)) r.r_headers else r.r_headers in
    let sent = if bare then "" else r.r_body in
    let* answered =
      let* fd = Result.map_error (fun name -> `Named name) (http_dial address.a_host address.a_port until) in
      Fun.protect ~finally:(fun () -> http_close fd) @@ fun () ->
      let* link =
        if not address.a_secure then Ok None
        else
          match tls_secure r.r_tls fd address.a_host ~within until with
          | Ok link -> Ok (Some link)
          | Error ("TimeoutError", _) -> Error (`Named "TimeoutError")
          | Error why -> Error (`Message why)
      in
      Fun.protect ~finally:(fun () -> Option.iter tls_end link) @@ fun () ->
      let b = Buffer.create 256 in
      bprintf b "%s %s HTTP/1.1\r\n" meth address.a_target;
      if not (List.mem_assoc "host" headers) then bprintf b "host: %s\r\n" address.a_authority;
      List.iter (fun (k, v) -> bprintf b "%s: %s\r\n" k v) headers;
      if sent <> "" || (meth <> "GET" && not is_head) then bprintf b "content-length: %d\r\n" (String.length sent);
      Buffer.add_string b "connection: close\r\n\r\n";
      Buffer.add_string b sent;
      let* () = http_write_until ?link fd (Buffer.contents b) until in
      let* code, head, rest = http_answer ?link fd until ~max:http_answer_head_max ~upgrade:false in
      let* headers = named "InvalidResponseError" (http_answer_headers head) in
      let read ~chunked size =
        match http_body ?link fd until ~request:false ~chunked ~size ~max:(count_of max_body) (Bytes.unsafe_of_string rest) 0 (String.length rest) with
        | `Whole (body, _, _, _) -> Ok body
        | `Large -> Error (`Named "ResponseTooLargeError")
        | (`Late | `Lost _) as why -> Error (http_unread why)
        | `Bad | `Cut -> Error (`Named "InvalidResponseError")
      in
      if r.r_redirects > 0L && List.mem code [ 301; 302; 303; 307; 308 ] then
        match http_redirect r ~from:url ~address ~meth ~followed code headers with
        | Ok (url, address) -> Ok (`Redirect (url, address, bare || (code = 303 && not is_head)))
        | Error why -> Error (`Message ("RedirectError", why))
      else
        let* body =
          if is_head || code = 204 || code = 304 then Ok ""
          else
            match (List.assoc_opt "transfer-encoding" headers, List.assoc_opt "content-length" headers) with
            | Some te, _ when String.lowercase_ascii te = "chunked" -> read ~chunked:true None
            | _, Some length -> ( match http_body_size length with None -> Error (`Named "InvalidResponseError") | size -> read ~chunked:false size)
            | _ -> read ~chunked:false None
        in
        Ok (`Response { s_status = http_status_like code; s_broken = false; s_headers = headers; s_body = body; s_open = None })
    in
    match answered with
    | `Response response -> Ok response
    | `Redirect (url, address, bare) -> ask url address ~bare ~followed:(Int64.add followed 1L)
  in
  let answer =
    let url = Option.value ~default:"" r.r_url in
    let* address = named "InvalidUrlError" (http_url url) in
    ask url address ~bare:false ~followed:0L
  in
  match answer with
  | Error (`Named ("TimeoutError" as name)) -> Error (`Message (name, sprintf "No response came within %s." (limit_text within)))
  | Error (`Named ("ResponseTooLargeError" as name)) ->
      Error (`Message (name, sprintf "The server's answer has a body larger than %Ld byte%s." max_body (if max_body = 1L then "" else "s")))
  | answer -> answer

(* A WebSocketRequest's open(within =, handler =): connects, asks for the socket, then is its
   pump until it is closed and the handler ended. Ok, or the error. *)
let ws_open url tls ~max ~ping within (handler : web_socket -> unit) =
  if not !http_network then raise No_network;
  let until = limit_end within in
  let ( let* ) = Result.bind in
  let refused why = Error (`Message ("WebSocketRefusedError", "The server did not open a WebSocket: " ^ why)) in
  (* ws is to http what wss is to https. *)
  let address =
    let starts prefix = String.starts_with ~prefix (String.lowercase_ascii url) in
    if starts "ws://" || starts "wss://" then http_url ("http" ^ String.sub url 2 (String.length url - 2)) else None
  in
  let ctl = !current_ctl in
  let opened =
    let* address = Option.to_result ~none:(`Named "InvalidWebSocketUrlError") address in
    let* fd = Result.map_error (fun name -> `Named name) (http_dial address.a_host address.a_port until) in
    ctl.cleanup <- (fun () -> http_close fd);
    let key = base64_of "Standard" (!random_source 16) in
    let ask =
      sprintf "GET %s HTTP/1.1\r\nhost: %s\r\nupgrade: websocket\r\nconnection: Upgrade\r\nsec-websocket-version: 13\r\nsec-websocket-key: %s\r\n\r\n" address.a_target address.a_authority key
    in
    let secured =
      if not address.a_secure then Ok None
      else
        match tls_secure tls fd address.a_host ~within until with
        | Ok link -> ctl.cleanup <- (fun () -> tls_end link; http_close fd); Ok (Some link)
        | Error ("TimeoutError", _) -> Error (`Named "TimeoutError")
        | Error why -> Error (`Message why)
    in
    let answered =
      let* link = secured in
      let* () = http_write_until ?link fd ask until in
      let* code, head, rest = http_answer ?link fd until ~max:16384 ~upgrade:true in
      if code <> 101 then refused (sprintf "it answered with the status %d." code)
      else
        match http_answer_headers head with
        | Some headers
          when let get n = Option.value ~default:"" (List.assoc_opt n headers) in
               String.lowercase_ascii (get "upgrade") = "websocket"
               && http_has_token (get "connection") "upgrade"
               && get "sec-websocket-accept" = ws_accept key
               && (not (List.mem_assoc "sec-websocket-extensions" headers))
               && not (List.mem_assoc "sec-websocket-protocol" headers) ->
            Ok (fd, link, rest)
        | _ -> refused "its answer does not fit what was asked."
    in
    ctl.cleanup <- ignore;
    if Result.is_error answered then begin
      Result.iter (Option.iter tls_end) secured;
      http_close fd
    end;
    answered
  in
  match opened with
  | Error (`Named "TimeoutError") ->
      Error (`Message ("TimeoutError", sprintf "The WebSocket was not open within %s." (limit_text within)))
  | Error e -> Error e
  | Ok (fd, link, rest) ->
      let ws = ws_new ~client:true ~max ~ping None in
      ctl.cleanup <- (fun () -> ws_end ws);
      ws_pump ?link ws fd rest (fun () ->
          handler ws;
          (1000, ""));
      ctl.cleanup <- ignore;
      Ok ()

(* ---------- Tcp, for vexc --run ----------

   The same connections as the C runtime's, with the same rules and the same messages: see
   tcp.c there. *)

(* A compiled program closes a connection once nothing uses it, and the other side sees it.
   Here, only the garbage collector knows, and it runs when memory is needed. So it is made to
   look for them before the program waits, unless a call uses each of them: once after some
   task ran, and seldom enough to take a twentieth of the time at most. It is made to as well
   once tcp_spare were opened since the last time, since a program has about a thousand
   descriptors. The connections still open are kept here, without what holds them, so they
   end as they should when the program does. *)
module Connections = Map.Make (struct type t = Unix.file_descr let compare = compare end)
let tcp_opened : tls_link option Connections.t ref = ref Connections.empty

(* The garbage collector may close one at any time, also in the middle of this. *)
let rec tcp_opened_change change =
  let was = !tcp_opened in
  let is = change was in
  if !tcp_opened == was then tcp_opened := is else tcp_opened_change change

let tcp_used = ref 0  (* how many a call uses *)
let tcp_spare = 128
let tcp_most = ref tcp_spare
let tcp_look_at = ref 0.

let tcp_look () =
  let start = steady_time () in
  Gc.full_major ();
  let time = steady_time () in
  tcp_look_at := time +. (20. *. (time -. start));
  tcp_most := Connections.cardinal !tcp_opened + tcp_spare

let tcp_unused limit =
  if (not !tasks_ran) || Connections.cardinal !tcp_opened <= !tcp_used then limit
  else
    let soon = !tcp_look_at -. steady_time () in
    if soon > 0. then if limit < 0. then soon else min limit soon
    else begin
      tcp_look ();
      tasks_ran := false;
      limit
    end

let () = before_waiting := tcp_unused

let tcp_close c =
  match c.t_open with
  | None -> ()
  | Some (fd, link) ->
      c.t_open <- None;
      tcp_opened_change (Connections.remove fd);
      Option.iter tls_end link;
      http_close fd

(* Once the program ended. *)
let tcp_close_all () =
  Connections.iter (fun fd link -> Option.iter tls_end link; http_close fd) !tcp_opened;
  tcp_opened := Connections.empty

let tcp_new host fd link =
  let c =
    { t_host = host; t_open = Some (fd, link); t_in = Bytes.empty; t_first = 0; t_length = 0; t_receiving = false; t_sending = false; t_ended = false; t_over = false;
      t_why = None; t_turn = None; t_gate = { items = Queue.create (); capacity = 1L; receivers = By_order.empty; senders = By_order.empty }; t_users = 0 }
  in
  tcp_opened_change (Connections.add fd link);
  Gc.finalise tcp_close c;
  c

(* Runs a call of a connection, which stays open meanwhile. *)
let tcp_using c call =
  if c.t_users = 0 then incr tcp_used;
  c.t_users <- c.t_users + 1;
  Fun.protect call ~finally:(fun () ->
      c.t_users <- c.t_users - 1;
      if c.t_users = 0 then decr tcp_used)

(* Nothing more is sent. The first reason wins. *)
let tcp_lost c why = if c.t_why = None then c.t_why <- Some why

(* The same, and nothing more is read. The tasks that wait for the connection go on. *)
let tcp_cut c why =
  tcp_lost c why;
  c.t_over <- true;
  Option.iter (fun (fd, _) -> try Unix.shutdown fd Unix.SHUTDOWN_ALL with Unix.Unix_error _ -> ()) c.t_open

let tcp_reason = function Unix.ECONNRESET | Unix.EPIPE -> tls_ended | _ -> "The connection was lost."
let tcp_gone c = Error (`Message ("ConnectionLostError", Option.get c.t_why))
let tcp_late what within ending = Error (`Message ("TimeoutError", sprintf "%s within %s%s" what (limit_text within) ending))

(* Waits for the connection, up to a time: whether that time came. The other tasks always get a
   turn, also when it came before. *)
let tcp_wait fd ~write until =
  Effect.perform (Wait (Socket (fd, write, until, None)));
  steady_time () >= until

(* Tcp.connect(within =). *)
let tcp_connect host port within =
  if not !http_network then raise No_network;
  let until = limit_end within in
  if port < 1L || port > 65535L then Error (`Message ("AddressError", sprintf "%Ld is not a port: a port is from 1 to 65535." port))
  else if host = "" then Error (`Named "HostNotFoundError")
  else begin
    if Connections.cardinal !tcp_opened >= !tcp_most then tcp_look ();
    match http_dial host (Int64.to_int port) until with
    | Ok fd ->
        (try Unix.setsockopt fd Unix.TCP_NODELAY true with Unix.Unix_error _ -> ());
        Ok (tcp_new host fd None)
    | Error "TimeoutError" -> tcp_late "The connection was not open" within "."
    | Error name -> Error (`Named name)
  end

(* The first task waiting to send gets its turn. *)
let tcp_next_sender c =
  c.t_turn <- Option.map snd (By_order.min_binding_opt c.t_gate.senders);
  c.t_sending <- Option.is_some c.t_turn;
  Option.iter (fun p -> p.go_on ()) c.t_turn

(* connection.send(bytes =, within =). *)
let tcp_send c bytes within =
  tcp_using c @@ fun () ->
  let until = limit_end within and length = String.length bytes in
  let place = ref None and mine = ref false and held = ref false and sent = ref 0 in
  let given_turn () = match (c.t_turn, !place) with Some p, Some q -> p == q | _ -> false in
  let late () =
    (* A part may have left, so nothing can follow it. *)
    tcp_cut c (sprintf "The connection was lost: some bytes were not sent within %s." (limit_text within));
    tcp_late "The bytes were not sent" within ", so the connection was cut."
  in
  let lost why ~over =
    tcp_lost c why;
    if over then c.t_over <- true;
    tcp_gone c
  in
  let rec turn over =
    if (not !mine) && ((not c.t_sending) || given_turn ()) then begin
      c.t_turn <- None;
      c.t_sending <- true;
      mine := true
    end;
    match c.t_open with
    | _ when c.t_why <> None -> tcp_gone c
    | _ when !mine -> write (Option.get c.t_open) 0 over
    | _ when over -> late ()
    | _ ->
        let p = place_on c.t_gate ~receiving:false ~handed:false until in
        place := Some p;
        Effect.perform (Wait (Parked p));
        turn p.timed_out
  and write ((fd, link) as wire) writes over =
    let wait write = if over then late () else after (tcp_wait fd ~write until) in
    if !sent = length then Ok ()
    else if writes = 16 then if steady_time () >= until then late () else after (tcp_wait fd ~write:true until)
    else
      match link with
      | None -> (
          match Unix.single_write_substring fd bytes !sent (length - !sent) with
          | n -> sent := !sent + n; write wire (writes + 1) over
          | exception Unix.Unix_error (e, _, _) when http_would_block e -> wait true
          (* What came before is still there to read. *)
          | exception Unix.Unix_error (e, _, _) -> lost (tcp_reason e) ~over:false)
      | Some link -> (
          match tls_write link bytes !sent (length - !sent) with
          | 0 -> (
              held := true;
              match tls_step (tls_said ()) with
              | `Wait write -> wait write
              | `Failed (_, why) -> lost why ~over:true
              | `Done | `Ended -> lost tls_ended ~over:true)
          | n -> held := false; sent := !sent + n; write wire (writes + 1) over)
  (* It may have been cut while the task waited. *)
  and after over = if c.t_why <> None then tcp_gone c else write (Option.get c.t_open) 0 over in
  let leave () = if !mine || given_turn () then tcp_next_sender c in
  match turn false with
  | result -> leave (); result
  | exception e ->
      if !held || (!sent > 0 && !sent < length) then tcp_cut c "The connection was lost: a task was cancelled while it was sending.";
      leave ();
      raise e

(* Reads what came after the bytes kept: how many, 0 once the other side ended. *)
let tcp_read c (fd, link) =
  let at = c.t_first + c.t_length in
  let room = Bytes.length c.t_in - at in
  match link with
  | None -> (
      match Unix.read fd c.t_in at room with
      | n -> `Came n
      | exception Unix.Unix_error (e, _, _) -> if http_would_block e then `Wait false else `Lost (tcp_reason e))
  | Some link -> (
      match tls_read link c.t_in at room with
      | 0 -> ( match tls_step (tls_said ()) with `Wait write -> `Wait write | `Failed (_, why) -> `Lost why | `Done | `Ended -> `Came 0)
      | n -> `Came n)

let tcp_room c more =
  if c.t_first > 0 then Bytes.blit c.t_in c.t_first c.t_in 0 c.t_length;
  c.t_first <- 0;
  let room = Bytes.length c.t_in in
  if room - c.t_length < more then begin
    let larger = Bytes.create (max (c.t_length + more) (2 * room)) in
    Bytes.blit c.t_in 0 larger 0 c.t_length;
    c.t_in <- larger
  end

(* connection.receive(within =), receive_exactly(length =, within =) and receive_until(byte =,
   within =, max_size =): the bytes, or None once the other side ended, which is an error for the
   last two. *)
let tcp_receive c what within =
  let until = limit_end within in
  let message kind text = Error (`Message (kind, text)) in
  let seen = ref 0 in
  (* How many of the bytes kept to give. *)
  let enough () =
    match what with
    | `Some -> if c.t_length = 0 then None else Some (min c.t_length 65536)
    | `Exactly n -> if Int64.of_int c.t_length < n then None else Some (Int64.to_int n)
    | `Until (byte, max) ->
        let most = min c.t_length (count_of max) and byte = Char.chr (Int64.to_int byte) in
        let rec find i = if i >= most then None else if Bytes.get c.t_in (c.t_first + i) = byte then Some (i + 1) else find (i + 1) in
        let found = find !seen in
        seen := most;
        found
  in
  let late () =
    match what with
    | `Some -> tcp_late "Nothing was received" within "."
    | `Exactly n -> tcp_late (sprintf "Only %d of the %Ld bytes came" c.t_length n) within "."
    | `Until (byte, _) -> tcp_late (sprintf "The byte %Ld did not come" byte) within "."
  in
  let rec go reads over =
    match (enough (), what) with
    | Some n, _ ->
        let given = Bytes.sub_string c.t_in c.t_first n in
        c.t_first <- c.t_first + n;
        c.t_length <- c.t_length - n;
        if c.t_length = 0 then begin
          c.t_first <- 0;
          c.t_in <- Bytes.empty
        end;
        Ok (Some given)
    | None, `Until (byte, max) when Int64.of_int c.t_length >= max ->
        message "ResponseTooLargeError" (sprintf "The byte %Ld is not in the first %Ld byte%s." byte max (if max = 1L then "" else "s"))
    | None, _ when c.t_over -> (
        match what with
        | _ when not c.t_ended -> tcp_gone c
        | `Some -> Ok None
        | `Exactly n -> message "ConnectionLostError" (sprintf "The connection ended after %d of the %Ld bytes." c.t_length n)
        | `Until (byte, _) -> message "ConnectionLostError" (sprintf "The connection ended before the byte %Ld came." byte))
    | None, _ -> (
        let ((fd, link) as wire) = Option.get c.t_open in
        (* What TLS holds already would not wake the task: it has 16 KB at most, which the
           next reads take. *)
        if reads >= 16 && (link = None || reads >= 32) then if steady_time () >= until then late () else pause fd ~write:false
        else begin
          tcp_room c (if what = `Some then 65536 else 16384);
          match tcp_read c wire with
          | `Came n when n > 0 ->
              c.t_length <- c.t_length + n;
              go (reads + 1) over
          | `Wait write -> if over then late () else pause fd ~write
          | (`Came _ | `Lost _) as ended ->
              (match ended with `Lost why -> tcp_lost c why | `Came _ -> ());
              c.t_ended <- c.t_why = None;
              c.t_over <- true;
              go reads over
        end)
  and pause fd ~write =
    if c.t_length = 0 then c.t_in <- Bytes.empty;
    go 0 (tcp_wait fd ~write until)
  in
  match what with
  | `Exactly n when n < 0L -> Error (`Named "NegativeLengthError")
  | `Until (byte, _) when byte < 0L || byte > 255L -> Error (`Named "ConversionError")
  | _ when c.t_receiving -> message "ConnectionBusyError" "Another task already receives on this connection."
  | _ ->
      c.t_receiving <- true;
      tcp_using c @@ fun () -> Fun.protect ~finally:(fun () -> c.t_receiving <- false) (fun () -> go 0 false)

(* connection.secure(tls =, within =): the descriptor goes to the connection it gives. *)
let tcp_secure c trust within =
  let until = limit_end within in
  let message kind text = Error (`Message (kind, text)) in
  if c.t_why <> None then tcp_gone c
  else if c.t_receiving || c.t_sending then message "ConnectionBusyError" "Another task sends or receives on this connection, so TLS cannot start."
  else begin
    let fd, link = Option.get c.t_open and early = c.t_length > 0 in
    c.t_open <- None;
    tcp_opened_change (Connections.remove fd);
    c.t_in <- Bytes.empty;
    c.t_first <- 0;
    c.t_length <- 0;
    c.t_ended <- false;
    tcp_cut c "TLS started on this connection: use the one that secure gives.";
    let failed () =
      Option.iter tls_end link;
      http_close fd;
      c.t_why <- Some "TLS did not start on this connection, so it was closed."
    in
    match
      if link <> None then Error ("TlsProtocolError", "This connection uses TLS already.")
      else if early then Error ("TlsProtocolError", tls_early)
      else tls_secure trust fd c.t_host ~within until
    with
    | Ok link -> Ok (tcp_new c.t_host fd (Some link))
    | Error (kind, text) -> failed (); message kind text
    | exception e -> failed (); raise e
  end

(* The console's input, a line at a time, without its "\n": None once it ended. vexc --run
   reads stdin; the playground asks the page. *)
let input_source : (unit -> string option) ref =
  ref (fun () ->
      while not (stdin_has_line ()) do stdin_fill () done;
      match stdin_line_end () with
      | Some i -> Some (stdin_take i)
      (* The lines read before a failure come first, then the failure, once. The start of a
         line stays for the next read: what comes later may go on with it. *)
      | None when !stdin_failed ->
          stdin_failed := false;
          raise (Sys_error "the input failed")
      | None when !stdin_pieces <> [] || !stdin_until > !stdin_from -> Some (stdin_take !stdin_until)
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

(* ---------- Running Vex code ----------

   One interpreter runs programs, with vexc --run and in the playground, and the
   constructors the compiler checks (see evaluate_constructors). It gives what the C runtime
   gives: a compiled program does not look again at what the compiler checked. *)

(* What a constructor run by the compiler may still use: steps, items and characters read by
   built-in functions, bytes of the texts and lists built, and calls inside one another. And
   the constructor calls already refused. *)
type limits = {
  mutable steps : int;
  mutable reads : int;
  mutable bytes : int;
  mutable calls : int;
  mutable refused : call list;
}

(* Why it cannot go on: it used one of them up, or called a function whose result changes
   at each run. *)
type stopped = Too_long | Too_large | Too_deep | Changing of string

exception Constructor_stopped of stopped

type interpreter = {
  values : arg list -> (string * value) list;
  run : func -> (string * value) list -> value;  (* what a function gives *)
  message_of : value -> string;  (* an error's message *)
  body : stmt list -> value;  (* what statements return *)
}

(* Runs a program without limits, or a constructor within some. A constructor never waits,
   prints, or reads anything: new is not async, and every function that does is. *)
let interpreter ?limits (c : checked) ~(print : string -> unit) : interpreter =
  let u = c.u in
  let checking = limits <> None in
  let left = match limits with Some l -> l | None -> { steps = 10_000; reads = 0; bytes = 0; calls = 0; refused = [] } in
  let stop why = raise (Constructor_stopped why) in
  let out_of_steps () =
    if checking then stop Too_long;
    left.steps <- 10_000;
    !on_steps ()
  in
  (* These only count while checking a constructor, and before the work is done: a single
     call can go through a long list many times, or make a text far longer than the code. *)
  let read n =
    if checking then begin
      if n > left.reads then stop Too_long;
      left.reads <- left.reads - n
    end
  in
  (* n items of so many bytes each, never multiplied first: an int has 32 bits in the browser. *)
  let build ?(each = 1) n =
    if checking then begin
      if n > left.bytes / each then stop Too_large;
      left.bytes <- left.bytes - (n * each)
    end
  in
  (* The texts about to be joined into a new one. *)
  let build_text separator texts =
    if checking then List.iter (fun s -> read 1; build (String.length s + String.length separator)) texts
  in
  let join separator texts = build_text separator texts; String.concat separator texts in
  (* What a value holds, in items, or in groups of 4 characters. *)
  let size = function
    | V_string s | V_symbol s | V_path s -> (String.length s / 4) + 1
    | V_bytes h -> (h.h_length / 4) + 1
    | (V_list _ | V_map _ | V_set _) as v -> count_items v
    | V_http_request { r_body = s; _ } | V_http_response { s_body = s; _ } -> (String.length s / 4) + 1
    | _ -> 0
  in
  let count_given av = if checking then List.iter (fun (_, v) -> read (size v)) av in
  let count_call m rv av =
    count_given av;
    match (rv, m) with
    | _, ("is_empty" | "first" | "starts_with" | "ends_with") | (V_bytes _ | V_list _ | V_map _ | V_set _), ("get" | "length" | "last" | "has") | V_bytes _, ("integer_at" | "slice") | (V_string _ | V_symbol _ | V_path _), "to_string" | V_string _, "to_bytes" -> ()
    (* A text read symbol by symbol, then given as a list, each item with its own text. *)
    | V_string s, "length" -> read (2 * String.length s)
    | V_string s, ("to_symbols" | "split") | V_symbol s, "codes" ->
        read (2 * String.length s);
        build ~each:64 (String.length s)
    | V_bytes h, "to_integers" ->
        read (2 * h.h_length);
        build ~each:64 h.h_length
    | V_string s, ("parse_hex" | "parse_base64") -> read (String.length s)
    | V_bytes h, ("to_sha256" | "to_base64") -> read h.h_length
    | V_bytes h, "to_hmac_sha256" -> read (h.h_length + (bytes_arg av "key").h_length)
    | V_map _, "entries" -> read (size rv); build ~each:144 (size rv)
    (* What it already has is shared, but for a few arrays: see Items. *)
    | (V_list _ | V_map _ | V_set _), ("append" | "with") -> read (min 32 (size rv))
    | _ -> read (size rv)
  in
  (* What it built, but not a text it only gives as another type. *)
  let count_result m v =
    match (m, match v with V_ok v -> v | v -> v) with
    | ("to_string" | "to_bytes" | "text" | "body"), _ -> ()
    | _, (V_string s | V_path s) -> build (String.length s)
    | _, V_bytes h | "slice", V_some (V_bytes h) -> build h.h_length
    | ("append" | "with"), v -> build ~each:24 (min 32 (size v))
    | _, ((V_list _ | V_set _) as v) -> build ~each:8 (size v)
    | _, (V_map _ as v) -> build ~each:16 (size v)
    | _ -> ()
  in
  let field v f =
    match v with
    | V_record (_, fs) -> lookup fs f
    | V_quantity (n, value, unit) -> if f = "value" then V_int value else V_enum (n ^ "Unit", unit)
    | _ -> failwith ("no record for the field " ^ f)
  in
  let path_from a n =
    let parts = List.map (function V_string s -> s | _ -> failwith "a path's part") (Items.to_list a n) in
    build_text "/" parts;
    match path_of_parts parts with Some p -> V_ok (V_path p) | None -> V_error (V_builtin_error "InvalidPathError")
  in
  (* The name of the type a value really is, for a match on types and for dispatch. *)
  let type_name = function
    | V_record (n, _) | V_builtin_error n -> n
    | V_message_error (n, _) -> n
    | V_enum (n, _) -> n
    | _ -> failwith "a value without a declared type"
  in
  (* Equal values, compared by their types' rules. *)
  let rec same a b =
    if checking then read 1;
    match (a, b) with
    | V_int x, V_int y -> Int64.equal x y
    | (V_string x, V_string y | V_symbol x, V_symbol y | V_path x, V_path y) ->
        if checking then read (String.length x / 32);
        String.equal x y
    | V_bytes x, V_bytes y ->
        if checking then read (x.h_length / 32);
        held_equal x y
    | V_enum (x, v), V_enum (y, w) -> String.equal v w && String.equal x y
    | V_decimal (da, sa), V_decimal (db, sb) -> decimal_compare (da, sa) (db, sb) = 0
    | V_float x, V_float y -> x = y
    | V_bool x, V_bool y -> x = y
    | V_record (x, fa), V_record (y, fb) -> String.equal x y && List.for_all (fun (f, v) -> same v (lookup fb f)) fa
    | V_list (xs, n), V_list (ys, m) -> n = m && Items.all_from 0 n (fun i -> same (Items.get xs n i) (Items.get ys n i))
    | V_some x, V_some y -> same x y
    | V_none, V_none | V_nothing, V_nothing -> true
    (* In any order: the keys of a map, and the values of a set, are there once. *)
    | V_map { entries; placed; _ }, V_map other ->
        let get i = Items.get entries (2 * placed) i in
        let found p =
          match get (2 * p) with
          | V_unused -> true
          | key ->
              let q = find b key in
              q >= 0 && same (get ((2 * p) + 1)) (Items.get other.entries (2 * other.placed) ((2 * q) + 1))
        in
        count_items a = count_items b && Items.all_from 0 placed found
    | V_set { values; placed; _ }, V_set _ ->
        let found p = match Items.get values placed p with V_unused -> true | x -> find b x >= 0 in
        count_items a = count_items b && Items.all_from 0 placed found
    | V_quantity _, V_quantity _ -> total_of a = total_of b
    | V_instant x, V_instant y -> Int64.equal x y
    | (V_some _ | V_none), (V_some _ | V_none) -> false
    | V_secret x, V_secret y -> same_hidden x y
    (* The values of a union, of two of its types. *)
    | (V_record _ | V_enum _), (V_record _ | V_enum _) -> false
    | _ -> failwith "values that cannot be compared"
  (* The same for what a secret holds, read to the end also when the first parts differ, as
     vex_same_<T> does: see same, in the C it writes. *)
  and same_hidden a b =
    match (a, b) with
    | (V_string x, V_string y | V_symbol x, V_symbol y) ->
        if checking then read (String.length x / 32);
        held_equal (held_of_text x) (held_of_text y)
    | V_decimal (da, sa), V_decimal (db, sb) ->
        let scale = max sa sb in
        let whole d s = Int64.div d (pow10 s) and rest d s = Int64.mul (Int64.rem d (pow10 s)) (pow10 (scale - s)) in
        let wholes = Int64.equal (whole da sa) (whole db sb) and rests = Int64.equal (rest da sa) (rest db sb) in
        wholes && rests
    | V_record (x, fa), V_record (y, fb) ->
        String.equal x y && List.fold_left (fun all (f, v) -> let one = same_hidden v (lookup fb f) in one && all) true fa
    | V_list (xs, n), V_list (ys, m) ->
        let all = ref (n = m) in
        if n = m then for i = 0 to n - 1 do if not (same_hidden (Items.get xs n i) (Items.get ys n i)) then all := false done;
        !all
    | V_some x, V_some y -> same_hidden x y
    | _ -> same a b
  (* The place of a key in a map or a set. When it is not there, -1 less the slot it would
     take in its index, so always less than 0.

     Up to few_keys, they are read one after the other: it is as fast, and takes no memory.
     Past that, an index is made at the first search. The maps made from this one share it,
     like their items (see key_added), so a place past those of this map is not one of its
     keys, and neither is one whose key it does not have any more. *)
  and find v key =
    match v with
    | V_map { entries; placed; index = No_index } when placed <= few_keys -> find_among entries 2 placed key 0
    | V_set { values; placed; index = No_index } when placed <= few_keys -> find_among values 1 placed key 0
    | V_map ({ entries; placed; _ } as m) ->
        (match m.index with No_index -> m.index <- index_of entries 2 placed | Index _ -> ());
        find_slot entries 2 placed placed m.index key
    | V_set ({ values; placed; _ } as s) ->
        (match s.index with No_index -> s.index <- index_of values 1 placed | Index _ -> ());
        find_slot values 1 placed placed s.index key
    | _ -> failwith "a map or a set"
  (* width: 2 for the entries of a map, a key then its value, and 1 for the values of a set. *)
  and find_among a width placed key p =
    if p = placed then -1 else if same a.(width * p) key then p else find_among a width placed key (p + 1)
  (* Among the keys placed before the place before. *)
  and find_slot a width placed before index key =
    match index with
    | No_index -> failwith "an index"
    | Index { slots; _ } ->
        let n = width * placed and last = slot_count slots - 1 in
        let rec look slot =
          let p = slot_place slots slot in
          if p < 0 then -1 - slot
          else if p < before && (match Items.get a n (width * p) with V_unused -> false | k -> same k key) then p
          else look ((slot + 1) land last)
        in
        look (hash key land last)
  (* Keys that are the same have the same hash: 1.0 and 1.00 too. *)
  and hash key =
    read 1;
    match key with
    | V_int n -> Hashtbl.hash n
    | V_string s | V_symbol s ->
        if checking then read (String.length s / 32);
        Hashtbl.hash s
    | V_enum (_, v) -> Hashtbl.hash v
    | V_decimal (d, s) ->
        let d = ref d and s = ref s in
        while !s > 0 && Int64.rem !d 10L = 0L do
          read 1;
          d := Int64.div !d 10L;
          decr s
        done;
        Hashtbl.hash !d + !s
    | _ -> 0
  (* A key that is there twice, which repeated is told, keeps its first place. *)
  and index_of ?(repeated = ignore) a width placed =
    let count = ref 32 in
    while !count < 2 * placed do count := 2 * !count done;
    build ~each:4 !count;
    let slots = { places = Bytes.make (4 * !count) '\000'; filled = placed } in
    let index = Index { gone = 0; slots } in
    for p = 0 to placed - 1 do
      let at = find_slot a width placed p index (Items.get a (width * placed) (width * p)) in
      if at < 0 then slot_fill slots (-1 - at) p else repeated ()
    done;
    index
  in
  let made width a placed index =
    if width = 2 then V_map { entries = a; placed; index } else V_set { values = a; placed; index }
  in
  (* The same without the key at p, and without the places of those gone before: -1 for
     these only. *)
  let compacted a width placed p =
    let i = ref (-1) in
    match list_filled (fun add -> Items.iter (fun x -> incr i; if !i / width <> p && x != V_unused then add x) a (width * placed)) with
    | V_list (a, n) -> (a, n / width)
    | _ -> failwith "a list"
  in
  (* The same with a key that find did not find, giving at, and its value (none in a set). *)
  let rec key_added a width placed index at key value =
    let longer () = if width = 1 then Items.append a placed key else Items.append_two a (2 * placed) key value in
    match index with
    | No_index -> made width (longer ()) (placed + 1) No_index
    | Index { slots; gone } when 4 * (placed + 1) <= 3 * slot_count slots ->
        if slots.filled = placed then begin
          slot_fill slots (-1 - at) placed;
          slots.filled <- placed + 1;
          made width (longer ()) (placed + 1) index
        end
        else begin
          (* Another map was made from this one before, and has its own key at this place: a
             copy of the index, without the keys that came after those of this map. They
             never took a slot that one of its keys looks at before finding its own. *)
          build (Bytes.length slots.places);
          let slots = { places = Bytes.copy slots.places; filled = placed } in
          for slot = 0 to slot_count slots - 1 do
            if slot_place slots slot >= placed then slot_fill slots slot (-1)
          done;
          let index = Index { gone; slots } in
          key_added a width placed index (find_slot a width placed placed index key) key value
        end
    (* Its slots are nearly full: the next search makes a larger index. *)
    | Index { gone = 0; _ } -> made width (longer ()) (placed + 1) No_index
    | Index _ ->
        let a, placed = compacted a width placed (-1) in
        key_added a width placed No_index at key value
  in
  (* The same without the key at p. In a large one, its place stays, not used, until half of
     them are so. *)
  let key_gone a width placed index p =
    match index with
    | Index { gone; slots } when 2 * (gone + 1) < placed ->
        let a = Items.change a (width * placed) (width * p) (fun items k -> Array.fill items k width V_unused) in
        made width a placed (Index { gone = gone + 1; slots })
    | No_index when placed <= few_keys ->
        let left = width * (placed - 1) and at = width * p in
        let less = Array.sub a 0 left in
        Array.blit a (at + width) less at (left - at);
        made width less (placed - 1) No_index
    | _ ->
        let a, placed = compacted a width placed p in
        made width a placed No_index
  in
  let set_with s x =
    let at = find s x in
    match s with
    | V_set { values; placed; index } when at < 0 -> key_added values 1 placed index at x V_unused
    | _ -> s
  in
  let set_filled fill =
    let s = ref (V_set { values = [||]; placed = 0; index = No_index }) in
    fill (fun x -> s := set_with !s x);
    !s
  in
  (* The list of a set's values, which shares them when none is gone. *)
  let list_of_set = function
    | V_set { values; placed; index } when gone_from index = 0 -> V_list (values, placed)
    | s -> list_filled (fun add -> each_value add s)
  in
  (* A map or a set made from items that may have the same key twice, or None. *)
  let distinct a width placed =
    match
      if placed > few_keys then index_of ~repeated:(fun () -> raise_notrace Exit) a width placed
      else if Items.all_from 0 placed (fun p -> find_among a width p a.(width * p) 0 < 0) then No_index
      else raise_notrace Exit
    with
    | index -> Some (made width a placed index)
    | exception Exit -> None
  in
  let is_true = function V_bool b -> b | _ -> failwith "not a Boolean" in
  (* A value as Vex writes it, in the message of a failed Assert.equal. *)
  let rec show t v =
    read 1;
    match (t, v) with
    | T_integer, V_int n -> Int64.to_string n
    | T_float, V_float f -> float_text f
    | T_decimal, V_decimal (d, s) -> decimal_text (d, s)
    | T_string, V_string s -> join "" [ "\""; s; "\"" ]
    | T_symbol, V_symbol s -> "Symbol(value = \"" ^ s ^ "\")"
    | T_bytes, V_bytes b -> bytes_text (held_text b)
    | T_boolean, V_bool b -> if b then "Boolean.True" else "Boolean.False"
    | T_nothing, _ -> "Nothing"
    | T_secret _, _ -> shown_secret
    | _, V_quantity (n, value, unit) -> sprintf "%s(value = %Ld, unit = %sUnit.%s)" n value n unit
    | _, V_enum (n, x) -> n ^ "." ^ x
    (* A date or a time as its text, and a Period like a Duration. *)
    | _ when is_iso t -> Option.get (iso_text v)
    | T_user ("Period", _), V_record (_, fs) -> sprintf "Period(value = %s, unit = %s)" (show T_integer (lookup fs "value")) (show (T_enum "PeriodUnit") (lookup fs "unit"))
    | T_oneof (union, args), V_record (n, _) ->
        show (List.find (function T_user (m, _) -> m = n | _ -> false) (joined_by u union args)) v
    | T_contract _, V_record (n, _) -> show (T_user (n, [])) v
    | T_user (n, args), V_record (_, fs) ->
        let shown = List.map (fun (f, ft) -> f ^ " = " ^ show ft (lookup fs f)) (fields_of_t u n args) in
        if shown = [] then n ^ " {}" else n ^ " { " ^ join ", " shown ^ " }"
    | T_list _, V_list (_, 0) -> show_ty t ^ "()"
    | T_list i, V_list (a, n) -> "[" ^ join ", " (List.map (show i) (Items.to_list a n)) ^ "]"
    | (T_map _ | T_set _), (V_map _ | V_set _) when count_items v = 0 -> show_ty t ^ "()"
    | T_map (k, w), V_map _ ->
        let shown = ref [] in
        each_entry (fun a b -> shown := (show k a ^ ": " ^ show w b) :: !shown) v;
        "[" ^ join ", " (List.rev !shown) ^ "]"
    | T_set i, V_set _ -> show (T_list i) (list_of_set v) ^ ".to_set()"
    | T_entry (k, w), V_record (_, fs) -> sprintf "Entry(key = %s, value = %s)" (show k (lookup fs "key")) (show w (lookup fs "value"))
    | T_maybe _, V_none -> "Maybe.None"
    | T_maybe i, V_some x -> join "" [ "Maybe.Some(value = "; show i x; ")" ]
    | _ -> failwith ("cannot show a value of type " ^ show_ty t)
  in
  let error n = V_error (V_builtin_error n) in
  let json_text t v =
    let b = Buffer.create 64 in
    json_write u ~count:(fun size -> if checking then (read 8; if size > left.bytes then stop Too_large)) b t v;
    build (Buffer.length b);
    V_string (Buffer.contents b)
  in
  (* A text read into the type a call to parse_json or json gives. *)
  let read_json (e : expr) s =
    let t = match e.ty with T_result (t, _) -> t | _ -> failwith "no type to read" in
    read (8 * String.length s);
    build ~each:64 (String.length s);
    match json_parse_text s with
    | Error m -> V_error (V_message_error ("JsonSyntaxError", m))
    | Ok j -> (
        try V_ok (json_read u ~count:(fun fields -> read (4 * fields); build ~each:48 fields) t j [])
        with Json_wrong (k, m) -> V_error (V_message_error (k, m)))
  in
  (* The keys and values of a list of entries, one after the other. *)
  let entries_of a n = Items.make (2 * n) (fun i -> field (Items.get a n (i / 2)) (if i land 1 = 0 then "key" else "value")) in
  let rec eval env (e : expr) : value =
    left.steps <- left.steps - 1;
    if left.steps <= 0 then out_of_steps ();
    match e.desc with
    | Int n -> V_int n
    | Nothing_value -> V_nothing
    | Float f -> V_float f
    | Decimal_lit (d, s) -> V_decimal (d, s)
    | Symbol_lit s -> V_symbol s
    | Bytes_lit b -> v_bytes b
    | Text parts ->
        let text = function
          | Lit s -> s
          | Shown x -> (
              match shown env x with
              | V_int n -> Int64.to_string n
              | V_float f -> float_text f
              | V_decimal (d, s) -> decimal_text (d, s)
              | V_bool b -> if b then "true" else "false"
              | V_string s | V_symbol s | V_path s -> s
              | V_instant n -> instant_text n
              | V_quantity (n, value, unit) -> quantity_text n value unit
              | v -> ( match call_method (type_name v) "to_string" v [] with V_string s -> s | _ -> failwith "to_string"))
        in
        V_string (join "" (List.map text parts))
    | Var n -> lookup env n
    | Map_lit entries -> (
        match list_of (eval env) entries with
        | V_list (a, n) -> V_map { entries = entries_of a n; placed = n; index = No_index }
        | _ -> failwith "map literal")
    | Empty -> (
        match e.ty with
        | T_list _ -> V_list ([||], 0)
        | T_map _ -> V_map { entries = [||]; placed = 0; index = No_index }
        | _ -> V_set { values = [||]; placed = 0; index = No_index })
    | Make (name, args) -> make e name (args_of env args)
    | Call { callee; receiver = None; args; _ } -> run callee (args_of env args)
    | Call { callee; receiver = Some x; args; _ } ->
        let v = eval env x in
        let av = args_of env args in
        run_on callee v av
    | New ({ callee; args; _ } as call) -> (
        if checking && List.memq call left.refused then raise Already_reported;
        let v = run callee (args_of env args) in
        if not (is_result callee.ret) || is_result e.ty then v
        else
          (* Checked by the compiler: the value itself, out of its Result. *)
          match v with
          | V_ok v -> v
          | V_error _ -> raise Already_reported
          | _ -> failwith "new")
    | Call_variable (name, _, args) -> apply_named (lookup env name) (args_of env args)
    | Call_field (x, f, _, args) ->
        let v = eval env x in
        let av = args_of env args in
        apply_named (field v f) av
    (* The function of the type the value really is. *)
    | Call_contract (x, m, _, args) ->
        let v = eval env x in
        let av = args_of env args in
        if m = "equals" then V_bool (same v (lookup av "value")) else call_method (type_name v) m v av
    | Static (n, m, args) -> static env n m args
    | Record (name, args) -> record name (args_of env args)
    | List_lit items -> list_of (eval env) items
    | Lambda l -> V_lambda (l, env)
    | Boxed (inner, _) | Widened (inner, _) -> eval env inner
    | Field (inner, f) -> field (eval env inner) f
    | Channel n -> V_channel { items = Queue.create (); capacity = n; receivers = By_order.empty; senders = By_order.empty }
    | (Await _ | Spawn _) when checking -> failwith "a constructor that waits"
    (* A task: once it ended, what it gave. *)
    | Await (Task x) ->
        stop_point ();
        joined (eval env x)
    (* A task with a limit: once it is over, the task is cancelled. *)
    | Await (Task_within (x, limit)) -> (
        stop_point ();
        match (eval env x, eval env limit) with
        | V_task c, limit ->
            let within = total_of limit in
            let until = limit_end within in
            (* Always through the scheduler, like a compiled program: with a limit of 0, the
               task still starts. *)
            if c.task_result = None then Effect.perform (Wait (Event (c.task_ended, until)));
            (match c.task_result with
            | Some r -> V_ok r
            | None ->
                c.task_cancel ();
                V_error (V_message_error ("TimeoutError", sprintf "The task did not end within %s, so it was cancelled." (limit_text within))))
        | _ -> failwith "await within")
    | Await (All_tasks x) -> (
        stop_point ();
        match eval env x with V_list (tasks, n) -> list_from n (fun i -> joined (Items.get tasks n i)) | _ -> failwith "all")
    | Await (Async_call call) ->
        stop_point ();
        eval env call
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
        let call =
          match call.desc with
          | Method (({ ty = T_http_server; _ } as r), "serve", args) ->
              (* A spawned server listens at once, like a compiled one. *)
              let r = operand r in
              let listening =
                match eval !frozen r with
                | V_http_server (port, _, _, _, _) -> (
                    match http_listen port with Ok fd -> V_ok (V_socket fd) | Error name -> V_error (V_builtin_error name))
                | _ -> failwith "serve"
              in
              frozen := ("spawn listening", listening) :: !frozen;
              let args = List.map (fun a -> { a with value = operand a.value }) args in
              { call with desc = Method (r, "serve", args @ [ { arg_name = "listening"; value = { call with desc = Var "spawn listening" } } ]) }
          | _ -> with_parts call (List.map operand (parts call))
        in
        let cell = { task_result = None; task_cancel = ignore; task_ended = ref ignore } and env = !frozen in
        let ctl = new_ctl () in
        cell.task_cancel <- (fun () -> cancel_task ctl);
        (* A server's port is taken already: it is given back when its task is cancelled
           before it starts. *)
        (match List.assoc_opt "spawn listening" env with
        | Some (V_ok (V_socket fd)) -> ctl.cleanup <- (fun () -> Unix.close fd)
        | _ -> ());
        start_task ~ctl (fun () ->
            ctl.cleanup <- ignore;
            cell.task_result <- Some (eval env call);
            !(cell.task_ended) ());
        V_task cell
    (* Only the value of a return, run by block. *)
    | Again _ -> failwith "again outside a return"
    | Method (recv, "to_json", []) -> json_text recv.ty (eval env recv)
    | Method (({ ty = T_string; _ } as recv), "parse_json", []) -> (
        match eval env recv with V_string s -> read_json e s | _ -> failwith "parse_json")
    | Method (({ ty = T_http_request | T_http_response; _ } as recv), "json", []) -> (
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
            build (String.length body);
            (* A byte 0 is left for the syntax error, which says where it is. *)
            if String.is_valid_utf_8 body then read_json e body else error "JsonNotUtf8Error"))
    | Method (recv, m, args) -> (
        let rv = eval env recv in
        let av = args_of env args in
        method_of e recv rv m av)
    | Variant ("Boolean", v, _) -> V_bool (v = "True")
    | Variant ("Maybe", "Some", Some p) -> V_some (eval env p)
    | Variant ("Maybe", _, _) -> V_none
    | Variant ("Result", "Ok", None) -> V_ok V_nothing
    | Variant ("Result", "Ok", Some p) -> V_ok (eval env p)
    | Variant ("Result", _, Some p) -> V_error (eval env p)
    | Variant (n, v, _) -> V_enum (n, v)
    | Try inner -> ( match eval env inner with V_ok v -> v | V_error er -> raise_notrace (Tried er) | _ -> failwith "try")
    | Match (scrutinee, arms) -> (
        let sv = eval env scrutinee in
        let matches a =
          match (a.pattern, sv) with
          | P_variant (_, "Ok"), V_ok _ | P_variant (_, "Error"), V_error _ -> true
          | P_variant (_, "True"), V_bool true | P_variant (_, "False"), V_bool false -> true
          | P_variant (_, "Some"), V_some _ | P_variant (_, "None"), V_none -> true
          | P_variant (n, v), V_enum (n', v') -> v = v' && (n = n' || not (Hashtbl.mem u.enums n))
          | P_type (T_union "Error", _), (V_record _ | V_builtin_error _ | V_message_error _) -> true
          | P_type (_, names), (V_record _ | V_builtin_error _ | V_message_error _ | V_enum _) ->
              List.exists (String.equal (type_name sv)) names
          | _ -> false
        in
        let a = match List.find_opt matches arms with Some a -> a | None -> failwith "no arm matched" in
        let env =
          match (a.binding, sv) with
          | None, _ -> env
          | Some (b, _), (V_ok v | V_error v | V_some v) -> (b, v) :: env
          | Some _, _ -> failwith "a name for a variant that holds nothing"
        in
        match a.body with Value b -> eval env b | Block stmts -> block env stmts)
  (* A variable, or a field of one, inside a text. *)
  and shown env (x : expr) =
    match x.desc with Var n -> lookup env n | Field (x, f) -> field (shown env x) f | _ -> failwith "shown"
  (* A value of the built-in type with this name. *)
  and make (e : expr) name av =
    let arg n = lookup av n in
    match name with
    | "Test" -> ( match arg "name" with V_string n -> V_test (n, arg "run") | _ -> failwith "Test")
    | "Entry" -> V_record ("Entry", [ ("key", arg "key"); ("value", arg "value") ])
    | "Secret" -> V_secret (arg "value")
    | "Path" -> ( match arg "value" with V_string p -> V_path p | _ -> failwith "Path")
    | "File" -> ( match arg "path" with V_path p -> V_file p | _ -> failwith "File")
    | "Directory" -> ( match arg "path" with V_path p -> V_directory p | _ -> failwith "Directory")
    | "Duration" | "FileSize" -> make_quantity name av ~checked:(not (is_result e.ty))
    | "Date" | "Time" | "Period" -> make_checked name (List.map (fun (f, _) -> (f, arg f)) (Hashtbl.find u.fields_of name))
    | "HttpServer" -> (
        match (arg "port", arg "max_connections", arg "max_body_size", arg "header_timeout", arg "stop_timeout") with
        | V_int port, V_int connections, body, header, stop -> V_http_server (port, connections, total_of body, total_of header, total_of stop)
        | _ -> failwith "HttpServer")
    | "HttpRequest" -> (
        match (arg "method", arg "url", arg "body", arg "tls") with
        | V_enum (_, m), V_string url, V_bytes body, V_tls tls ->
            (* Each name of its query is looked for among those before it. *)
            if checking then begin
              let names = String.fold_left (fun n c -> if c = '&' then n + 1 else n) 0 url in
              build ~each:64 (String.length url);
              read (if names > 10_000 then max_int else names * names)
            end;
            V_http_request (http_request_new m url (held_text body) tls)
        | _ -> failwith "HttpRequest")
    | "Stop" -> V_stop { fired = false; on_signal = false; servers = [] }
    | "WebSocketRoom" -> (
        match arg "capacity" with
        | V_int n -> V_web_socket_room { room_capacity = count_of n; members = By_order.empty; held = 0; texts = By_order.empty; behind = By_order.empty }
        | _ -> failwith "WebSocketRoom")
    | _ -> failwith ("no built-in type " ^ name)
  and joined = function
    | V_task c ->
        if c.task_result = None then Effect.perform (Wait (Event (c.task_ended, infinity)));
        Option.get c.task_result
    | _ -> failwith "await of a task"
  and args_of env args = List.map (fun a -> (a.arg_name, eval env a.value)) args
  and record name given =
    match Hashtbl.find_opt u.fields_of name with
    | Some fields ->
        let value_of = found_in given in
        V_record (name, List.map (fun (f, _) -> (f, match value_of f with Some v -> v | None -> lookup given f)) fields)
    | None when List.mem name error_types -> V_builtin_error name
    | None -> V_record (name, given)
  and block env = function
    | [] -> failwith "a block without yield"
    | Yield e :: _ -> eval env e
    (* The next round's values are all known before it starts. *)
    | Return (_, { desc = Again { desc = Call { receiver; args; _ } | Await (Async_call { desc = Call { receiver; args; _ }; _ }); _ }; _ }) :: _ ->
        let rv = Option.map (eval env) receiver in
        raise_notrace (Again_round (rv, args_of env args))
    | Return (_, e) :: _ -> raise_notrace (Returned (eval env e))
    | Variable (n, _, e) :: rest -> block ((n, eval env e) :: env) rest
    | Expr_stmt e :: rest ->
        ignore (eval env e);
        block env rest
  (* A function written with return again runs as a loop: each round starts from the
     values the last one gave, so the rounds do not pile up. *)
  and run (f : func) env =
    let calls = left.calls in
    match run_body f.steps env with
    | v -> v
    | exception Again_round (rv, av) ->
        left.calls <- calls;
        if f.decl.is_async then begin
          stop_point ();
          round_ended ()
        end;
        run f (match (rv, f.on) with Some v, Some (r, _) -> (r, v) :: av | _ -> av)
  and run_body body env =
    let calls = left.calls in
    if checking then begin
      if calls = 0 then stop Too_deep;
      left.calls <- calls - 1
    end;
    let v =
      match block env body with
      | _ -> failwith "a function without return"
      | exception Returned v -> v
      | exception Tried er -> V_error er
    in
    left.calls <- calls;
    v
  and run_on f rv av =
    match f.on with Some (r, _) -> run f ((r, rv) :: av) | None -> failwith "a function without a receiver"
  (* A function of a type, or a contract's, run for the type the value really is. *)
  and call_method n m rv av =
    match Hashtbl.find_opt c.methods_tbl (n, m) with
    | Some f -> run_on f rv av
    (* Built in for a type like the declared ones: date.weekday(). *)
    | None -> builtin_method rv m av
  and message_of = function
    | V_builtin_error n -> List.assoc n builtin_messages
    | V_message_error (_, m) -> m
    | er -> ( match call_method (type_name er) "message" er [] with V_string m -> m | _ -> failwith "message")
  (* An anonymous function, given its values by name. *)
  and apply_named fn av =
    match fn with
    | V_lambda (l, cenv) -> run_body l.l_body (List.map (fun (n, _) -> (n, lookup av n)) l.l_params @ cenv)
    | _ -> failwith "not a function"
  and apply fn inputs =
    match fn with
    | V_lambda (l, cenv) -> run_body l.l_body (List.map2 (fun (n, _) v -> (n, v)) l.l_params inputs @ cenv)
    | _ -> failwith "not a function"
  (* What a call to a server gave: a value, or an error with its usual message, or its own. *)
  and given : 'a. ('a -> value) -> ('a, [ `Named of string | `Message of string * string ]) result -> value =
    fun value -> function
      | Ok v -> V_ok (value v)
      | Error (`Named name) -> error name
      | Error (`Message (kind, text)) -> V_error (V_message_error (kind, text))
  (* A built-in function of a value. *)
  and method_of (e : expr) (recv : expr) rv m av =
    let arg n = lookup av n in
    match rv with
    | (V_record _ | V_enum _) when m = "equals" -> V_bool (same rv (arg "value"))
    | V_record ("WebSocketRequest", _) when m = "open" -> (
        let result = ref V_nothing in
        match (field rv "url", field rv "tls") with
        | V_string url, V_tls tls -> (
            let max = total_of (field rv "max_message_size") and ping = total_of (field rv "ping_every") in
            match ws_open url tls ~max ~ping (total_of (arg "within")) (fun ws -> result := apply (arg "handler") [ V_web_socket ws ]) with
            | Ok () -> V_ok !result
            | Error (`Named name) -> error name
            | Error (`Message (kind, text)) -> V_error (V_message_error (kind, text)))
        | _ -> failwith "open")
    | V_record ("Tcp", _) when m = "connect" -> (
        match (field rv "host", field rv "port") with
        | V_string host, V_int port -> given (fun c -> V_tcp_connection c) (tcp_connect host port (total_of (arg "within")))
        | _ -> failwith "connect")
    | V_enum ("HttpStatus", v) when m = "code" -> V_int (Int64.of_int (http_status_code v))
    (* The message of an error whose type declares it. *)
    | V_record (n, _) | V_enum (n, _) -> call_method n m rv av
    | _ when not checking -> built_in e recv rv m av
    | _ ->
        count_call m rv av;
        let v = built_in e recv rv m av in
        count_result m v;
        v
  and built_in e recv rv m av =
    let arg n = lookup av n in
    match rv with
    | V_int _ | V_float _ | V_decimal _ | V_bool _ | V_string _ | V_symbol _ | V_bytes _ | V_path _ | V_line _ | V_input_line _ -> builtin_method rv m av
    | (V_list _ | V_map _ | V_set _ | V_quantity _ | V_instant _ | V_secret _) when m = "equals" -> V_bool (same rv (arg "value"))
    | V_secret held -> held
    | V_quantity _ | V_instant _ -> builtin_method rv m av
    | V_stopwatch start -> V_quantity ("Duration", Int64.sub (steady_now ()) start, "Microseconds")
    | V_list (items, n) -> list_method e recv items n m av
    | V_map { entries; placed; _ } -> map_method rv entries placed m av
    | V_set { values; placed; _ } -> set_method rv values placed m av
    | V_builtin_error _ | V_message_error _ -> V_string (message_of rv)
    | V_file _ | V_directory _ -> if m = "path" || m = "lines" then builtin_method rv m av else file_method rv m av
    | V_line_reader _ | V_file_writer _ | V_input_reader _ -> file_method rv m av
    | V_channel ch when m = "sender" -> V_sender ch
    | V_channel ch when m = "receive" -> chan_receive ch (total_of (arg "within"))
    | V_sender ch when m = "send" ->
        let within = total_of (arg "within") in
        chan_send ch (arg "value") within
    | V_http_server (port, _, _, _, _) when m = "serve" -> (
        let stop = match arg "until" with V_stop s -> s | _ -> failwith "serve" in
        let handler = arg "handler" in
        let listening =
          match List.assoc_opt "listening" av with
          | Some (V_ok (V_socket fd)) -> Ok fd
          | Some (V_error (V_builtin_error name)) -> Error name
          | _ -> http_listen port
        in
        let answer request = match apply handler [ V_http_request request ] with V_http_response r -> r | _ -> failwith "handler" in
        match (rv, http_serve (match rv with V_http_server (a, b, c, d, e) -> (a, b, c, d, e) | _ -> assert false) stop answer listening) with
        | _, Ok () -> V_ok V_nothing
        | _, Error name -> error name)
    | V_http_request r -> (
        let pairs l = map_of (List.map (fun (k, v) -> (V_string k, V_string v)) l) in
        match m with
        | "method" -> V_enum ("HttpMethod", r.r_method)
        | "path" -> V_string r.r_path
        | "query" -> pairs r.r_query
        | "headers" -> pairs r.r_headers
        | "body" -> v_bytes r.r_body
        | "text" -> ( match http_utf8 r.r_body with Some t -> V_ok (V_string t) | None -> error "NotUtf8TextError")
        | "with_header" -> (
            match (arg "name", arg "value") with
            | V_enum (_, n), V_string v -> (
                match http_header_name n v with
                | Some l -> V_ok (V_http_request { r with r_headers = http_set_header r.r_headers l v })
                | None -> error "InvalidHeaderError")
            | _ -> failwith "with_header")
        | "with_redirects" -> ( match arg "maximum" with V_int n -> V_http_request { r with r_redirects = n } | _ -> failwith "with_redirects")
        | "send" -> (
            given (fun resp -> V_http_response resp) (http_send r (total_of (arg "within")) (total_of (arg "max_body_size"))))
        | _ -> failwith ("HttpRequest." ^ m))
    | V_http_response r -> (
        match m with
        | "status" -> V_enum ("HttpStatus", r.s_status)
        | "headers" -> map_of (List.map (fun (k, v) -> (V_string k, V_string v)) r.s_headers)
        | "body" -> v_bytes r.s_body
        | "text" -> ( match http_utf8 r.s_body with Some t -> V_ok (V_string t) | None -> error "NotUtf8TextError")
        | "with_header" -> (
            match (arg "name", arg "value") with
            | V_enum (_, n), V_string v -> (
                match http_header_name n v with
                | Some l -> V_ok (V_http_response { r with s_headers = http_set_header r.s_headers l v; s_broken = r.s_broken && l <> "content-type" })
                | None -> error "InvalidHeaderError")
            | _ -> failwith "with_header")
        | _ -> failwith ("HttpResponse." ^ m))
    | V_web_socket ws -> (
        let within () = total_of (arg "within") in
        match m with
        | "receive" -> ws_receive ws (within ())
        | "send" -> ( match arg "text" with V_string t -> ws_send ws 1 t (within ()) | _ -> failwith "send")
        | "send_bytes" -> ( match arg "bytes" with V_bytes b -> ws_send ws 2 (held_text b) (within ()) | _ -> failwith "send_bytes")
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
            | V_string text, V_list (except, n) ->
                room_broadcast room text (List.map (function V_web_socket ws -> ws | _ -> failwith "except") (Items.to_list except n));
                V_nothing
            | _ -> failwith "broadcast")
        | _ -> failwith ("WebSocketRoom." ^ m))
    | V_tcp_connection c -> (
        let within = total_of (arg "within") in
        match m with
        | "send" -> ( match arg "bytes" with V_bytes b -> given (fun () -> V_nothing) (tcp_send c (held_text b) within) | _ -> failwith "send")
        | "receive" -> given (function Some b -> V_some (v_bytes b) | None -> V_none) (tcp_receive c `Some within)
        | "receive_exactly" | "receive_until" ->
            let what =
              match (m, List.map snd (List.filter (fun (n, _) -> n = "length" || n = "byte") av)) with
              | "receive_exactly", [ V_int length ] -> `Exactly length
              | _, [ V_int byte ] -> `Until (byte, total_of (arg "max_size"))
              | _ -> failwith m
            in
            given (fun b -> v_bytes (Option.get b)) (tcp_receive c what within)
        | "secure" -> ( match arg "tls" with V_tls trust -> given (fun c -> V_tcp_connection c) (tcp_secure c trust within) | _ -> failwith "secure")
        | _ -> failwith ("TcpConnection." ^ m))
    | V_stop s when m = "now" ->
        fire s;
        V_nothing
    | _ -> failwith (sprintf "the built-in function %s" m)
  (* The functions of built-in types themselves. *)
  and static env n m args =
    match (n, m, args) with
    | "Stop", "on_signal", [] -> V_stop { fired = false; on_signal = true; servers = [] }
    | ("Random" | "Clock"), _, _ when checking -> stop (Changing (n ^ "." ^ m))
    | "HttpResponse", "websocket", args -> (
        let av = args_of env args in
        let handler = lookup av "handler" in
        let run ws =
          match apply handler [ V_web_socket ws ] with
          | V_record (_, fs) -> (
              match (lookup fs "code", lookup fs "reason") with V_int c, V_string why -> (Int64.to_int c, why) | _ -> failwith "WebSocketClose")
          | _ -> failwith "handler"
        in
        match (lookup av "origins", lookup av "max_message_size", lookup av "ping_every") with
        | V_list (origins, n), max, ping ->
            let origins = List.map (function V_string o -> o | _ -> failwith "origins") (Items.to_list origins n) in
            V_http_response
              { s_status = "UpgradeRequired"; s_broken = false; s_headers = []; s_body = "";
                s_open = Some { o_origins = origins; o_max = total_of max; o_ping = total_of ping; o_handler = run } }
        | _ -> failwith "websocket")
    | "HttpResponse", m, args -> (
        let av = args_of env args in
        count_given av;
        let status = match lookup av "status" with V_enum (_, s) -> s | _ -> failwith "HttpResponse" in
        let make kind body = V_http_response { s_status = status; s_broken = false; s_headers = [ ("content-type", kind) ]; s_body = body; s_open = None } in
        match m with
        | "text" -> ( match lookup av "content" with V_string t -> make "text/plain; charset=utf-8" t | _ -> failwith "text")
        | "html" -> ( match lookup av "content" with V_string t -> make "text/html; charset=utf-8" t | _ -> failwith "html")
        | "json" ->
            let v = List.find (fun a -> a.arg_name = "content") args in
            (match json_text v.value.ty (lookup av "content") with V_string s -> make "application/json" s | _ -> failwith "json")
        | _ -> (
            match (lookup av "content", lookup av "content_type") with
            | V_bytes b, V_string t ->
                V_http_response { s_status = status; s_broken = not (http_content_type_valid t); s_headers = [ ("content-type", t) ]; s_body = held_text b; s_open = None }
            | _ -> failwith "bytes"))
    | "Output", "log", [ a ] -> (
        wait_for Output;
        match eval env a.value with
        | V_string s -> ( match print s with () -> V_ok V_nothing | exception Unix.Unix_error (e, _, _) -> error (output_error e))
        | _ -> failwith "Output.log")
    | "Input", "line", [] -> (
        wait_for_line ();
        match read_input_line () with
        | Ok None -> V_ok V_none
        | Ok (Some line) -> V_ok (V_some (V_string line))
        | Error name -> error name)
    | "Input", "lines", [] -> V_input_reader { state = Unread }
    (* The time of the computer, in whole microseconds. *)
    | "Clock", "now", [] -> V_instant (Int64.of_float (Unix.gettimeofday () *. 1e6))
    | "Clock", "stopwatch", [] -> V_stopwatch (steady_now ())
    | "Tls", "system", [] -> V_tls None
    | "Tls", "trusting", [ a ] -> (
        match eval env a.value with
        | V_string certificates -> (
            match tls_trusting certificates with
            | Ok trust -> V_ok (V_tls (Some trust))
            | Error why -> V_error (V_message_error ("InvalidCertificateError", why)))
        | _ -> failwith "Tls.trusting")
    (* Always through the scheduler, so even a sleep of 0 gives the other tasks a turn. *)
    | "Clock", "sleep", [ a ] ->
        let within = total_of (eval env a.value) in
        Effect.perform (Wait (Time (limit_end within)));
        V_nothing
    | ("Symbol" | "Bytes" | "Path"), _, [ a ] -> (
        let items, count = match eval env a.value with V_list (items, n) -> (items, n) | _ -> failwith m in
        read count;
        build ~each:80 count;
        match n with
        | "Bytes" -> bytes_of_integers items count
        | "Path" -> path_from items count
        | _ -> (
            let code = function V_int n when n >= 0L && n <= 0x10FFFFL -> Int64.to_int n | _ -> -1 in
            match symbol_of_codes (List.map code (Items.to_list items count)) with Some r -> V_ok (V_symbol r) | None -> error "ConversionError"))
    | "Random", "integer", args -> (
        let av = args_of env args in
        match (lookup av "minimum", lookup av "maximum") with
        | V_int a, V_int b -> if a > b then error "EmptyRangeError" else V_ok (V_int (random_between a b))
        | _ -> failwith "Random.integer")
    | "Random", "decimal", args -> (
        let av = args_of env args in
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
    | "Random", "boolean", [] -> V_bool (Char.code (!random_source 1).[0] land 1 = 1)
    | "Random", "bytes", [ a ] -> (
        match eval env a.value with
        | V_int n when n < 0L -> error "NegativeLengthError"
        | V_int n -> V_ok (v_bytes (random_bytes n))
        | _ -> failwith "Random.bytes")
    | "Random", "pick", [ a ] -> (
        match eval env a.value with
        | V_list (_, 0) -> V_none
        | V_list (items, n) -> V_some (Items.get items n (random_below n))
        | _ -> failwith "Random.pick")
    | "Random", "shuffle", [ a ] -> (
        match eval env a.value with
        | V_list (items, n) ->
            let arr = Array.init n (Items.get items n) in
            for i = Array.length arr - 1 downto 1 do
              let j = random_below (i + 1) in
              let x = arr.(i) in
              arr.(i) <- arr.(j);
              arr.(j) <- x
            done;
            list_from n (Array.get arr)
        | _ -> failwith "Random.shuffle")
    | "Test", "run", [ a ] -> (
        match eval env a.value with
        | V_list (tests, n) ->
            let passed = ref 0 and failed = ref 0 and output_ok = ref true in
            let print line =
              wait_for Output;
              try print line with Unix.Unix_error _ -> output_ok := false
            in
            Items.iter
              (function
                | V_test (name, run) -> (
                    match apply_named run [] with
                    | V_ok _ -> incr passed; print ("\xe2\x9c\x93 " ^ name)
                    | V_error er -> incr failed; print ("\xe2\x9c\x97 " ^ name ^ ": " ^ message_of er)
                    | _ -> failwith "a test gave no Result")
                | _ -> failwith "Test.run")
              tests n;
            print (sprintf "%d passed, %d failed" !passed !failed);
            V_int (if !failed = 0 && !output_ok then 0L else 1L)
        | _ -> failwith "Test.run")
    | "Assert", m, args -> (
        let av = args_of env args in
        let assertion ok message = if ok then V_ok V_nothing else V_error (V_message_error ("AssertionError", message ())) in
        match m with
        | "true" -> assertion (is_true (lookup av "value")) (fun () -> "Expected Boolean.True, but got Boolean.False.")
        | "false" -> assertion (not (is_true (lookup av "value"))) (fun () -> "Expected Boolean.False, but got Boolean.True.")
        | "fail" -> assertion false (fun () -> text_arg av "message")
        | "equal" ->
            let actual = lookup av "actual" and expected = lookup av "expected" in
            let t = (List.find (fun a -> a.arg_name = "actual") args).value.ty in
            assertion (same actual expected) (fun () -> sprintf "Expected %s, but got %s." (show t expected) (show t actual))
        | _ -> failwith ("Assert." ^ m))
    | _ -> failwith (sprintf "%s.%s" n m)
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
    | V_file p, "bytes" -> ( match fs_read p with Ok s -> V_ok (v_bytes s) | Error name -> error name)
    | V_file p, "create" -> done_ (fs_create p (text "content"))
    | V_file p, "overwrite" -> done_ (fs_overwrite p (text "content"))
    | V_file p, "append" -> done_ (fs_append p (text "content"))
    | V_file p, "exists" -> V_bool (Sys.file_exists p && not (fs_is_directory p))
    | V_file p, "copy" -> ( match lookup av "to" with V_file q -> done_ (fs_copy p q) | _ -> failwith m)
    | V_file p, "move" -> ( match lookup av "to" with V_file q -> done_ (fs_move p q) | _ -> failwith m)
    | V_file p, "size" -> ( match fs_size p with Ok n -> V_ok (V_quantity ("FileSize", n, "Bytes")) | Error name -> error name)
    | V_file p, "delete" -> done_ (fs_delete p)
    | V_directory p, "files" -> (
        match fs_files p (is_true (lookup av "recursive")) with
        | Ok l -> V_ok (list_of (fun f -> V_file f) l)
        | Error name -> error name)
    | V_directory p, "exists" -> V_bool (fs_is_directory p)
    | V_directory p, "create" -> done_ (fs_create_directory p (is_true (lookup av "parents")))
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
        if node.state = Unread then wait_for_line ();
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
  and list_method e recv items n m av =
    let arg name = lookup av name in
    let each f = Items.iter f items n in
    match m with
    | "length" -> V_int (Int64.of_int n)
    | "is_empty" -> V_bool (n = 0)
    | "get" ->
        let i = int_arg av "index" in
        if i >= 0L && i < Int64.of_int n then V_some (Items.get items n (Int64.to_int i)) else V_none
    | "first" -> if n = 0 then V_none else V_some (Items.get items n 0)
    | "last" -> if n = 0 then V_none else V_some (Items.get items n (n - 1))
    | "find" ->
        let f = arg "with" and found = ref V_none in
        let other i =
          let x = Items.get items n i in
          not (is_true (apply f [ x ])) || (found := V_some x; false)
        in
        ignore (Items.all_from 0 n other);
        !found
    | "append" -> V_list (Items.append items n (arg "value"), n + 1)
    | "join" -> V_string (join (text_arg av "separator") (List.map (function V_string x -> x | _ -> failwith "join") (Items.to_list items n)))
    | "to_path" -> path_from items n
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
        let total =
          ref
            (match recv.ty with
             | T_list T_float -> V_ok (V_float 0.0)
             | T_list T_decimal -> V_ok (V_decimal (0L, 0))
             | _ -> V_ok (V_int 0L))
        in
        each (fun x -> total := step !total x);
        !total
    | "map" -> let f = arg "with" in list_from n (fun i -> apply f [ Items.get items n i ])
    | "filter" -> let f = arg "with" in list_filled (fun add -> each (fun x -> if is_true (apply f [ x ]) then add x))
    | "aggregate" ->
        let f = arg "with" in
        (* A total that can fail starts as Result.Ok(start), and stops at the first error. *)
        let fallible = match e.ty with T_result _ | T_async (T_result _) -> true | _ -> false in
        let total = ref (if fallible then V_ok (arg "start") else arg "start") in
        each (fun x -> if not fallible then total := apply f [ x; !total ] else match !total with V_ok t -> total := apply f [ x; t ] | _ -> ());
        !total
    | "unique" -> list_of_set (set_filled each)
    | "to_set" -> ( match distinct items 1 n with Some s -> V_ok s | None -> error "DuplicateValueError")
    | "to_map" -> ( match distinct (entries_of items n) 2 n with Some m -> V_ok m | None -> error "DuplicateKeyError")
    | _ -> failwith ("List has no " ^ m)
  and map_method rv entries placed m av =
    let arg name = lookup av name in
    match m with
    | "length" -> V_int (Int64.of_int (count_items rv))
    | "is_empty" -> V_bool (count_items rv = 0)
    | "get" ->
        let p = find rv (arg "key") in
        if p < 0 then V_none else V_some (Items.get entries (2 * placed) ((2 * p) + 1))
    | "has" -> V_bool (find rv (arg "key") >= 0)
    | "with" ->
        let key = arg "key" and value = arg "value" in
        let p = find rv key in
        if p < 0 then key_added entries 2 placed (index_now rv) p key value
        else
          let entries = Items.change entries (2 * placed) (2 * p) (fun items k -> items.(k + 1) <- value) in
          V_map { entries; placed; index = index_now rv }
    | "without" ->
        let p = find rv (arg "key") in
        if p < 0 then rv else key_gone entries 2 placed (index_now rv) p
    | "keys" -> list_filled (fun add -> each_entry (fun k _ -> add k) rv)
    | "values" -> list_filled (fun add -> each_entry (fun _ v -> add v) rv)
    | "entries" -> list_filled (fun add -> each_entry (fun k v -> add (V_record ("Entry", [ ("key", k); ("value", v) ]))) rv)
    | _ -> failwith ("Map has no " ^ m)
  and set_method rv values placed m av =
    let arg name = lookup av name in
    match m with
    | "length" -> V_int (Int64.of_int (count_items rv))
    | "is_empty" -> V_bool (count_items rv = 0)
    | "has" -> V_bool (find rv (arg "value") >= 0)
    | "with" -> set_with rv (arg "value")
    | "without" ->
        let p = find rv (arg "value") in
        if p < 0 then rv else key_gone values 1 placed (index_now rv) p
    | "union" ->
        let all = ref rv in
        each_value (fun x -> all := set_with !all x) (arg "value");
        !all
    | "intersection" | "difference" ->
        let other = arg "value" and kept = m = "intersection" in
        set_of (list_filled (fun add -> each_value (fun x -> if find other x >= 0 = kept then add x) rv))
    | "values" -> list_of_set rv
    | _ -> failwith ("Set has no " ^ m)
  in
  {
    values = args_of [];
    run;
    message_of;
    body = (fun stmts -> run_body stmts []);
  }

(* Starts a program as the first task; the exit code is there once its tasks ended. *)
let start_program (c : checked) ~(print : string -> unit) : int option ref =
  let program = interpreter c ~print in
  let code = ref None in
  clear_tasks ();
  start_task (fun () ->
      code := Some (match program.body c.main with V_int n -> Int64.to_int n | _ -> failwith "the program gave no exit code"));
  code

(* ---------- Constructors checked while compiling ----------

   A constructor given only values written in the code, like Longitude(value = 200.0), is
   run by the compiler. When it fails, the program does not compile, and the error's own
   message says why; when it succeeds, the call gives the value itself, not a Result. The
   compiled program does not look at that Result again, so a constructor that cannot be
   checked is refused too, with the reason and what to write instead.

   Nothing happens outside of the compiler (see interpreter), and nothing is kept from one
   check to the next. Each constructor has all of its limits. *)

(* Whether an exception says that the stack is full: in the browser, not always Stack_overflow. *)
let stack_ran_out = function
  | Stack_overflow -> true
  | e ->
      let text = String.lowercase_ascii (Printexc.to_string e) in
      List.exists (fun s -> finder s text 0 >= 0) [ "stack overflow"; "call stack"; "too much recursion" ]

let evaluate_constructors (c : checked) : unit =
  let left = { steps = 0; reads = 0; bytes = 0; calls = 0; refused = [] } in
  let interpreter = interpreter ~limits:left c ~print:ignore in
  let attempt f =
    left.steps <- 100_000;
    left.reads <- 20_000_000;
    left.bytes <- 64_000_000;
    left.calls <- 10_000;
    match f () with
    | v -> Ok v
    | exception Constructor_stopped why -> Error why
    | exception e when stack_ran_out e -> Error Too_deep
  in
  let check_call (pos, (call : call)) =
    recover () @@ fun () ->
    let name = call.callee.of_type and args = call.args in
    (* The reason starts with what could not be run: the values given, or new itself. *)
    let refuse what values why =
      left.refused <- call :: left.refused;
      fail pos
        (sprintf "%s(...) could not be checked at compile time: %s %s.\n%s" name what
           (match why with
            | Too_long -> "takes too long" ^ values
            | Too_large -> "builds more than 64 MB of texts and lists" ^ values
            | Too_deep -> "calls too many functions inside one another" ^ values
            | Changing f -> sprintf "uses %s, whose result changes at each run" f)
           (if args = [] then
              sprintf "Without a value given, new always runs at compile time: write another function, like %s.create(), to run it with the program." name
            else "Put a value in a variable first to check it when the program runs."))
    in
    match attempt (fun () -> interpreter.values args) with
    | Error why -> refuse "making its values" "" why
    | Ok values -> (
        match attempt (fun () -> interpreter.run call.callee values) with
        | Error why -> refuse (name ^ ".new") (if args = [] then "" else " with these values") why
        | Ok (V_error er) ->
            let error = match er with V_record (n, _) | V_builtin_error n | V_message_error (n, _) -> n | _ -> failwith "not an error" in
            let message = match er with V_builtin_error _ -> None | _ -> Result.to_option (attempt (fun () -> interpreter.message_of er)) in
            fail pos
              (sprintf "%s(...) always fails with these values, with %s%s" name error
                 (match message with Some m -> ":\n" ^ m | None -> "."))
        | Ok _ -> ())
  in
  (* Only a new that gives a Result can refuse its values. *)
  List.iter (fun ((_, (call : call)) as made) -> if is_result call.callee.ret then check_call made) c.pending;
  stop_on_errors ()

(* vexc --run: runs a program until its tasks ended, waiting with select(2), and gives its
   exit code. *)
let interpret (c : checked) ~(print : string -> unit) : int =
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
  let code = start_program c ~print in
  ignore (run_tasks ~blocking:true);
  Hashtbl.iter (fun _ lookup -> http_lookup_end lookup) http_lookups;
  tcp_close_all ();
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
        evaluate_constructors c;
        Some (generate c))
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
          evaluate_constructors c;
          Some c)
    in
    stop_on_errors_and_unused ();
    Option.get checked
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
  | c -> (
      match interpret c ~print:write_output with
      | code -> exit code
      | exception Stack_overflow ->
          prerr_endline "The program called itself too deeply, and stopped.";
          exit 2
      (* Like a compiled program, and like it without asking for memory. *)
      | exception Out_of_memory ->
          let message = "vex: out of memory\n" in
          (try ignore (Unix.write_substring Unix.stderr message 0 (String.length message)) with Unix.Unix_error _ -> ());
          Unix._exit 134)

(* vexc --format main.vex: rewrites the program and the files it imports in their one
   layout. Each file must read as Vex, but not compile yet. *)
let format_files (main_path : string) =
  (* A file past the largest size allowed is an error, instead of a signal ending vexc. *)
  Sys.set_signal Sys.sigxfsz Sys.Signal_ignore;
  try
    ignore (load main_path);
    let changed =
      List.filter
        (fun path ->
          let src = read_file path in
          let out = formatted path src in
          (if out <> src then
             try replace_file ~synced:true path out
             with Unix.Unix_error (e, _, _) -> raise (Sys_error (sprintf "%s: %s" path (Unix.error_message e))));
          out <> src)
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

(* What f gives, or the errors to show in the page, which never gets an exception. *)
let for_page (f : unit -> 'a) : ('a, (pos * string) list) result =
  match f () with
  | x -> Ok x
  | exception Compile_error (pos, msg) -> Error [ (pos, msg) ]
  | exception Compile_errors found -> Error found
  | exception Stack_overflow -> Error [ (no_pos, "This program is nested too deeply for the compiler.") ]
  | exception e -> Error [ (no_pos, "The compiler failed unexpectedly: " ^ Printexc.to_string e) ]

(* The page's program, read and checked: None when it has errors, then listed in [errors]
   for the caller to stop on. The playground checks one file in the browser, where there is
   no folder to import from. *)
let checked_page (name : string) (src : string) : checked option =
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
  recover None (fun () ->
      let c = check (with_built_in_types main) in
      evaluate_constructors c;
      Some c)

(* What the page shows of a program: its C, since the browser has no C compiler, or its errors. *)
let check_source (name : string) (src : string) : (string, (pos * string) list) result =
  for_page @@ fun () ->
  let code = Option.map generate (checked_page name src) in
  recover () (fun () ->
      let out = formatted name src in
      if out <> src then begin
        let line, expected = first_difference src out in
        not_formatted name src line expected "press Format to rewrite it"
      end);
  stop_on_errors_and_unused ();
  Option.get code

(* The playground's Run button. The program runs as tasks, like with vexc --run, but the
   page is never blocked: run_step runs them until they all wait or ended, or until they
   ran for 30 milliseconds, then gives the page back with what to do next. The layout is
   not checked, like with vexc --run. *)
type run_session = {
  out : Buffer.t;  (* printed since the page last took it *)
  lines : string Queue.t;  (* lines of input the page gave, not read yet *)
  mutable input_ended : bool;
  mutable code : int option ref;
}

type run_step =
  | Finished of int  (* the exit code *)
  | Stopped of string  (* why it stopped *)
  (* It goes on with run_step, after that many seconds, or, for infinity, once a line of
     input or its end is given; input: a task waits for that. *)
  | Goes_on of { input : bool; after : float }

let run_start (name : string) (src : string) : (run_session, (pos * string) list) result =
  let checked =
    for_page @@ fun () ->
    let c = checked_page name src in
    stop_on_errors_and_unused ();
    Option.get c
  in
  match checked with
  | Error e -> Error e
  | Ok c ->
      let session = { out = Buffer.create 256; lines = Queue.create (); input_ended = false; code = ref None } in
      let print line = Buffer.add_string session.out line; Buffer.add_char session.out '\n' in
      input_source := (fun () -> if Queue.is_empty session.lines then None else Some (Queue.pop session.lines));
      let has_line () = session.input_ended || not (Queue.is_empty session.lines) in
      (* The playground stops a program before it waits on the network. *)
      wait_ready := (function Input_line -> has_line () | Output -> true | _ -> false);
      came := (fun _ watched -> if has_line () then List.map snd (By_order.bindings watched) else []);
      (* A task computing for long gives the page a turn too: it then goes on before any
         other, as if it had not stopped. *)
      on_steps := (fun () -> if steady_time () >= !turn_ends then Effect.perform (Wait Turn));
      session.code <- start_program c ~print;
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
  turn_ends := steady_time () +. 0.03;
  let goes_on after = Goes_on { input = not (By_order.is_empty !watched); after } in
  match run_tasks ~blocking:false with
  | Over -> ( match !(session.code) with Some n -> Finished n
      | None -> Stopped "Every task waits, and none can go on.")
  | Page_turn -> goes_on 0.0
  | Until limit -> goes_on (max 0.0 (limit -. steady_time ()))
  | exception No_network ->
      clear_tasks ();
      Stopped no_network_message
  | exception e ->
      clear_tasks ();
      if stack_ran_out e then Stopped "The program called itself too deeply, and stopped."
      else
        Stopped
          (match e with
           | Out_of_memory -> "The program ran out of memory, and stopped."
           | e -> "The playground failed to run this program: " ^ Printexc.to_string e)

(* Stop: its tasks are dropped. *)
let run_stop () = clear_tasks ()

(* The playground's Format button: the program in its one layout, when it reads as Vex. *)
let format_playground (name : string) (src : string) : (string, (pos * string) list) result =
  for_page (fun () -> parsed_and_formatted name src)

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

(* What the editor gets is always UTF-8, as JSON must be: a byte that is not, like one of a
   file's name, is written as U+FFFD, the character that stands for one that cannot be read. *)
let as_utf8 s =
  if String.is_valid_utf_8 s then s
  else begin
    let b = Buffer.create (String.length s + 8) and i = ref 0 in
    while !i < String.length s do
      let d = String.get_utf_8_uchar s !i in
      Buffer.add_utf_8_uchar b (Uchar.utf_decode_uchar d);
      i := !i + Uchar.utf_decode_length d
    done;
    Buffer.contents b
  end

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
        (as_utf8 s);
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
   or every program of its project, found in the project's folder and those below it, not
   through links to folders, like files(recursive = Boolean.True). What cannot be read is
   left out. *)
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
                  match fs_entry p with
                  | `Folder -> scan p
                  | `File when Filename.check_suffix e ".vex" -> (
                      match read_file p with
                      | src when line_after "platform " src <> None && line_after "module " src <> None -> found := p :: !found
                      | _ -> ()
                      | exception Sys_error _ -> ())
                  | `File | `Link_to_folder -> ()
                  | exception Unix.Unix_error _ -> ())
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
          evaluate_constructors c);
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
      match parsed_and_formatted path src with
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

(* The C compiler that builds programs: cc, or what the variable CC asks for, with its
   options when it has some, like CC="ccache gcc" for make. One that does not exist is told
   here, since the shell that runs it would only say that its name was not found. *)
let c_compiler () =
  let runs file = Sys.file_exists file && (not (Sys.is_directory file)) && match Unix.access file [ X_OK ] with () -> true | exception Unix.Unix_error _ -> false in
  let exists name =
    if String.contains name '/' then runs name
    else
      let folders = String.split_on_char ':' (Option.value ~default:"/usr/local/bin:/usr/bin:/bin" (Sys.getenv_opt "PATH")) in
      List.exists (fun folder -> runs (Filename.concat (if folder = "" then "." else folder) name)) folders
  in
  match Option.map String.trim (Sys.getenv_opt "CC") with
  | None | Some "" ->
      if exists "cc" then Ok "cc"
      else
        Error
          "vexc needs a C compiler to build programs, and there is none named cc here. Install one, or give the name of yours: CC=clang vexc main.vex"
  | Some asked -> (
      let words = List.filter (fun word -> word <> "") (String.split_on_char ' ' (String.map (function '\t' | '\n' -> ' ' | c -> c) asked)) in
      (* The shell reads what is written for it: a variable set for the compiler, quotes. *)
      let for_the_shell word = String.exists (fun c -> String.contains "='\"\\$`~*?;&|<>()" c) word in
      match words with
      | name :: _ when not (for_the_shell name || exists name) ->
          Error
            (sprintf
               "The variable CC asks for the C compiler \"%s\", and there is no such program. Give CC one that is installed, or unset it to use cc."
               name)
      | _ -> Ok asked)

(* How the C compiler is called: -O2, or with --quick, for a program tried soon after each
   change, what compiles much sooner while calls go as deep as with -O2. That leaves out
   -O0 and -Og: they give each call two or three times as much of the stack, and a function
   ending with a call to another one, which with -O2 jumps to it, would fill the stack.
   -O1 does as -O2, once told to jump too. The passes of gcc left out each take 3 % of the
   time or more, and make programs little faster. clang has none of them and refuses the
   options, so the compiler is asked first, which takes a millisecond. *)
let cc_level cc ~quick =
  if not quick then "-O2"
  else begin
    let passes = "-fno-tree-dominator-opts -fno-tree-pta -fno-tree-loop-optimize -fno-tree-ch -fno-dse -fno-forward-propagate -fno-tree-bit-ccp" in
    let known = Sys.command (sprintf "%s %s --version >/dev/null 2>&1" cc passes) = 0 in
    "-O1 -foptimize-sibling-calls" ^ if known then " " ^ passes else ""
  end

(* Whether a program's C includes OpenSSL, so it is built with it: only one that can use TLS
   does. A text of the program never holds this line, since its line breaks are written "\\n". *)
let needs_openssl c_code =
  let line = "\n#include <openssl/ssl.h>\n" in
  let rec from i =
    match String.index_from_opt c_code i '\n' with
    | None -> false
    | Some i -> (i + String.length line <= String.length c_code && String.sub c_code i (String.length line) = line) || from (i + 1)
  in
  from 0

(* What the C compiler is told to find OpenSSL 3, before the program's file then after it. On a
   Mac, Homebrew keeps it apart from what compilers read by themselves. The compiler is asked
   first whether it finds it, which takes a few milliseconds: its own errors would not say
   what to install. *)
let openssl_flags cc more =
  let folder = List.find_opt (fun f -> Sys.file_exists (f ^ "/include/openssl/ssl.h")) [ "/opt/homebrew/opt/openssl@3"; "/usr/local/opt/openssl@3" ] in
  let before = match folder with Some f -> sprintf "-I%s/include -L%s/lib " f f | None -> "" in
  let asked = "printf '#include <openssl/opensslv.h>\\n#if OPENSSL_VERSION_MAJOR < 3\\n#error\\n#endif\\n'" in
  if Sys.command (sprintf "%s | %s %s%s-E -x c - >/dev/null 2>&1" asked cc more before) = 0 then Ok (before, " -lssl -lcrypto")
  else
    Error
      "This program can use TLS, which needs OpenSSL 3, and the C compiler does not find it. Install it: the package libssl-dev on Debian and Ubuntu, openssl@3 with Homebrew on a Mac."

(* vexc main.vex: writes main.c next to it, then the program main. *)
let compile_file file ~quick =
  try
    let c_code = compile file in
    let base = Filename.remove_extension file in
    let c_file = base ^ ".c" in
    let oc = open_out_bin c_file in
    output_string oc c_code;
    close_out oc;
    let more = match Sys.getenv_opt "VEX_CFLAGS" with Some f when f <> "" -> f ^ " " | _ -> "" in
    let found = Result.bind (c_compiler ()) (fun cc -> Result.map (fun flags -> (cc, flags)) (if needs_openssl c_code then openssl_flags cc more else Ok ("", ""))) in
    match found with
    | Error why ->
        prerr_endline why;
        exit 1
    | Ok (cc, (before, libraries)) ->
        (* -pthread: before glibc 2.34, the threads looking names up are in a library apart.
           -pipe: the assembler starts while the C is still being compiled. *)
        exit (Sys.command (sprintf "%s -std=gnu11 %s -pipe -pthread %s%s-o %s %s%s -lm" cc (cc_level cc ~quick) more before (Filename.quote base) (Filename.quote c_file) libraries))
  with
  | Compile_error (pos, msg) ->
      print_errors file [ (pos, msg) ];
      exit 1
  | Compile_errors found ->
      print_errors file found;
      exit 1
  | Sys_error msg ->
      prerr_endline msg;
      exit 1

let main () =
  match Sys.argv with
  | [| _; "--lsp" |] -> lsp ()
  | [| _; "--format"; file |] -> format_files file
  | [| _; "--run"; file |] -> run_file file
  | [| _; "--todos"; file |] -> list_todos file ~fail_if_any:false
  | [| _; "--todos"; "--fail"; file |] | [| _; "--fail"; "--todos"; file |] -> list_todos file ~fail_if_any:true
  | [| _; "--quick"; file |] -> compile_file file ~quick:true
  | [| _; file |] -> compile_file file ~quick:false
  | _ ->
      prerr_endline "usage: vexc [--quick] <file.vex>\n       vexc --format <file.vex>\n       vexc --run <file.vex>\n       vexc --todos [--fail] <file.vex>\n       vexc --lsp";
      exit 2

(* In the browser, the playground calls check_source instead. *)
let () = match Sys.backend_type with Sys.Native | Sys.Bytecode -> main () | Sys.Other _ -> ()
