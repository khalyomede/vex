(* TLS on the tasks of vexc --run, under what HttpRequest and WebSocketRequest do: what
   compiled.c does on the C runtime, for the same cases of server.c, and it must print the same. Built by
   tests/run.sh with src/vexc.ml. *)

let byte_at i = Char.chr (((i * 7) + (i / 251)) land 255)
let starts text start = String.starts_with ~prefix:start text
let ended = ref 0

let trusted_by file =
  if file = "computer" then None
  else
    match Vexc.tls_trusting (In_channel.with_open_bin file In_channel.input_all) with
    | Ok trust -> Some trust
    | Error why -> Printf.printf "%s: %s\n" file why; exit 2

let client name port host trusted limit size said place =
  let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  let sent = ref 0 and got = ref 0 and wrong = ref 0 in
  let talk () =
    Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
    if starts name "plain" then begin
      let byte = Bytes.of_string "S" in
      ignore (Unix.write fd byte 0 1);
      ignore (Unix.read fd byte 0 1)
    end;
    (* What is said first, or the end, must be there already. *)
    if starts name "something" || name = "cut at once" then ignore (Unix.select [ fd ] [] [] 10.);
    Unix.set_nonblock fd;
    let within = Int64.of_int (limit * 1000) in
    let until = Vexc.limit_end within in
    match Vexc.tls_secure (trusted_by trusted) fd host ~within until with
    | Error (error, why) -> error ^ ": " ^ why
    | Ok link ->
        Fun.protect ~finally:(fun () -> Vexc.tls_end link) @@ fun () ->
        let into = Bytes.create 5000 in
        let rec read () =
          match Vexc.tls_read_until link fd until into 0 5000 with
          | Ok None -> "too late"
          | Ok (Some 0) -> "the end"
          | Ok (Some n) ->
              for i = 0 to n - 1 do
                let byte = Char.code (byte_at (!got / 2)) in
                if Char.code (Bytes.get into i) <> if !got mod 2 = 0 then byte else lnot byte land 255 then incr wrong;
                incr got
              done;
              read ()
          | Error why -> why
        in
        (match Vexc.tls_write_until link fd until (String.init size byte_at) with
         | Ok true -> sent := size; read ()
         | Ok false -> "too late"
         | Error why -> why)
  in
  let how = talk () in
  Unix.close fd;
  said := if !sent > 0 || !got > 0 then Printf.sprintf "sent %d, read %d, %d wrong, then %s" !sent !got !wrong how else how;
  incr ended;
  place := !ended

let () =
  let lines = In_channel.with_open_bin "cases" In_channel.input_lines in
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  Vexc.clear_tasks ();
  let clients =
    List.map
      (fun line ->
        match String.split_on_char '|' line with
        | name :: port :: host :: trusted :: limit :: size :: _ ->
            let said = ref "" and place = ref 0 in
            Vexc.start_task (fun () -> client name (int_of_string port) host trusted (int_of_string limit) (int_of_string size) said place);
            (name, said, place)
        | _ -> failwith line)
      lines
  in
  ignore (Vexc.run_tasks ~blocking:true);
  List.iter (fun (name, said, _) -> Printf.printf "%s: %s\n" name !said) clients;
  let _, _, first = List.hd clients in
  Printf.printf "the silent one held nobody back: %s\n" (if !first = List.length clients then "yes" else "no")
