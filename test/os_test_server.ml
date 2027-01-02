open Lwt.Syntax

let host = "os-test"

type browser =
  { mutable cookies : (string * string) list
  ; mutable tab_cookies : (string * string) list
  }

let new_browser () = {cookies = []; tab_cookies = []}

let keep_cookies keep browser =
  { cookies = List.filter (fun (name, _) -> keep name) browser.cookies
  ; tab_cookies = []
  }

type action =
  {before : unit -> unit Lwt.t; run : Os.Types.User.id option -> unit Lwt.t}

(* What the requests must run. The parameter of the service is the key. *)
let requests : (int, action) Hashtbl.t = Hashtbl.create 16

let service =
  Eliom.Service.create ~path:(Eliom.Service.Path ["run"])
    ~meth:(Eliom.Service.Get (Eliom.Parameter.int "request"))
    ()

let () =
  Eliom.Registration.String.register ~service (fun n () ->
      let {before; run} = Hashtbl.find requests n in
      let* () = before () in
      Os.Session.Opt.connected_fun
        (fun myid_o () () ->
          let* () = run myid_o in
          Lwt.return ("", "text/plain")
        )
        () ()
  )

(* The tests have no application, which usually registers these services *)
let () =
  let allow = Eliom.Service.allow_unregistered in
  allow Os.Services.main_service;
  allow Os.Services.preregister_service;
  allow Os.Services.forgot_password_service;
  allow Os.Services.set_personal_data_service;
  allow Os.Services.sign_up_service;
  allow Os.Services.connect_service;
  allow Os.Services.disconnect_service;
  allow Os.Services.action_link_service;
  allow Os.Services.set_password_service;
  allow Os.Services.add_email_service;
  allow Os.Services.update_language_service

let set name value cookies =
  let others = List.remove_assoc name cookies in
  if value = "" then others else (name, value) :: others

let store browser headers =
  List.iter
    (fun (_, cookie) ->
      let name, value = Cohttp.Cookie.Set_cookie_hdr.cookie cookie in
      browser.cookies <- set name value browser.cookies
    )
    (Cohttp.Cookie.Set_cookie_hdr.extract headers);
  let store_tab_cookie name cookie =
    let value =
      match cookie with
      | Ocsigen_cookie_map.OSet (_, value, _) -> value
      | Ocsigen_cookie_map.OUnset -> ""
    in
    browser.tab_cookies <- set name value browser.tab_cookies
  in
  Option.iter
    (fun json ->
      Ocsigen_cookie_map.Map_path.iter
        (fun _ -> Ocsigen_cookie_map.Map_inner.iter store_tab_cookie)
        (Eliom.Cookies_base.cookieset_of_json json)
    )
    (Cohttp.Header.get headers Eliom.Common_base.set_tab_cookies_header_name)

let headers browser =
  Cohttp.Header.of_list
    [ Cohttp.Cookie.Cookie_hdr.serialize browser.cookies
    ; ( Eliom.Common_base.tab_cookies_header_name
      , Deriving_Json.to_string [%json: (string * string) list]
          browser.tab_cookies )
    ]

let ctx = ref None
let last_request = ref 0

let request ?(before = Lwt.return) browser f =
  incr last_request;
  let n = !last_request in
  let result, resolver = Lwt.wait () in
  let run myid_o =
    Lwt.try_bind
      (fun () -> f myid_o)
      (fun v ->
        Lwt.wakeup_later resolver v;
        Lwt.return_unit
      )
      (fun exn ->
        Lwt.wakeup_later_exn resolver exn;
        Lwt.return_unit
      )
  in
  Hashtbl.replace requests n {before; run};
  let* response, body =
    Cohttp_lwt_unix.Client.get ?ctx:!ctx ~headers:(headers browser)
      (Uri.of_string (Printf.sprintf "http://%s/run?request=%d" host n))
  in
  let* () = Cohttp_lwt.Body.drain_body body in
  Hashtbl.remove requests n;
  store browser (Cohttp.Response.headers response);
  match Cohttp.Response.status response with
  | `OK -> result
  | status -> Lwt.fail_with (Cohttp.Code.string_of_status status)

let has_failed = ref false

let check name expected result =
  if result <> expected
  then (
    has_failed := true;
    prerr_endline ("FAILED: " ^ name)
  )

let check_connected name userid_o browser =
  let* myid_o = request browser Lwt.return in
  check name userid_o myid_o; Lwt.return_unit

let execute ?(stdout = Filename.null) command arguments =
  let command = Filename.quote_command command arguments ~stdout in
  if Sys.command command <> 0 then failwith command

(* Ocsigen Server only logs an exception raised during [exit]: the program would
   not end *)
let at_exit f =
  at_exit (fun () ->
      try f ()
      with Failure message | Sys_error message -> prerr_endline message
  )

(* Where the programs of the PostgreSQL server are. Debian does not put them in
   PATH, and can have the client only, or several versions. *)
let postgresql_directory () =
  let debian = "/usr/lib/postgresql" in
  let versions =
    if Sys.file_exists debian
    then List.filter_map int_of_string_opt (Array.to_list (Sys.readdir debian))
    else []
  in
  let directories =
    List.sort (Fun.flip compare) versions
    |> List.map (fun version ->
        List.fold_left Filename.concat debian [string_of_int version; "bin"]
    )
  in
  List.find_opt
    (fun directory -> Sys.file_exists (Filename.concat directory "initdb"))
    (directories @ String.split_on_char ':' (Sys.getenv "PATH"))

let user = "os_test"

(* The database only listens on a socket of the directory [sockets] *)
let start_database ~programs ~sql ~sockets directory =
  let data = Filename.concat directory "database" in
  let pg_ctl arguments =
    execute (Filename.concat programs "pg_ctl") (["-D"; data] @ arguments)
  in
  execute
    (Filename.concat programs "initdb")
    [ "-D"
    ; data
    ; "-U"
    ; user
    ; "-A"
    ; "trust"
    ; "-E"
    ; "UTF8"
    ; "--locale=C"
    ; "--no-sync"
    ];
  (* pg_ctl gives them to a shell *)
  let options = "-F -c listen_addresses= -k " ^ Filename.quote sockets in
  pg_ctl
    [ "-w"
    ; "-l"
    ; Filename.concat directory "postgresql.log"
    ; "-o"
    ; options
    ; "start"
    ];
  at_exit (fun () -> pg_ctl ["-w"; "-m"; "immediate"; "stop"]);
  execute "psql"
    [ "-q"
    ; "-h"
    ; sockets
    ; "-U"
    ; user
    ; "-d"
    ; "postgres"
    ; "-v"
    ; "ON_ERROR_STOP=1"
    ; "-f"
    ; sql
    ];
  Os.Db.init ~unix_domain_socket_dir:sockets ~user ~database:"postgres" ();
  Ocsipersist_settings.set_unix_domain_socket_dir sockets;
  Ocsipersist_settings.set_user user;
  Ocsipersist_settings.set_database "postgres";
  Ocsipersist.init ()

let rec wait_for_server socket =
  let fd = Lwt_unix.socket Unix.PF_UNIX Unix.SOCK_STREAM 0 in
  let* ready =
    Lwt.finalize
      (fun () ->
        Lwt.catch
          (fun () ->
            let* () = Lwt_unix.connect fd (Unix.ADDR_UNIX socket) in
            Lwt.return_true
          )
          (function
            | Unix.Unix_error ((Unix.ENOENT | Unix.ECONNREFUSED), _, _) ->
                Lwt.return_false
            | exn -> Lwt.reraise exn
            )
      )
      (fun () -> Lwt_unix.close fd)
  in
  if ready
  then Lwt.return_unit
  else
    let* () = Lwt_unix.sleep 0.01 in
    wait_for_server socket

let rec remove path =
  if Sys.is_directory path
  then (
    Array.iter
      (fun name -> remove (Filename.concat path name))
      (Sys.readdir path);
    Sys.rmdir path
  )
  else Sys.remove path

let max_duration = 300. (* seconds *)

let run_with_postgresql programs test =
  let sql =
    Filename.concat (Sys.getcwd ()) "../template.distillery/ocsigen_start.sql"
  in
  let temp_dir ?temp_dir () =
    let directory = Filename.temp_dir ?temp_dir "os-test" "" in
    at_exit (fun () -> remove directory);
    directory
  in
  let directory = temp_dir () in
  (* The path of a socket has about 100 characters at most, and the temporary
     directory of dune can be longer. *)
  let sockets = temp_dir ~temp_dir:"/tmp" () in
  start_database ~programs ~sql ~sockets directory;
  Os.Email.set_send (fun ?url:_ ~from_addr:_ ~to_addrs:_ ~subject:_ _ ->
      Lwt.return_unit
  );
  let socket = Filename.concat sockets "server" in
  let hosts = Hashtbl.create 1 in
  Hashtbl.replace hosts host (`Unix_domain_socket socket);
  ctx :=
    Some (Cohttp_lwt_unix.Net.init ~resolver:(Resolver_lwt_unix.static hosts) ());
  Lwt.async (fun () ->
      let* () =
        Lwt.catch
          (fun () ->
            let* () =
              Lwt_unix.with_timeout 20. (fun () -> wait_for_server socket)
            in
            Lwt_unix.with_timeout max_duration test
          )
          (fun exn ->
            has_failed := true;
            prerr_endline (Printexc.to_string exn);
            Lwt.return_unit
          )
      in
      exit (if !has_failed then 1 else 0)
  );
  Ocsigen.Server.start
    ~ports:[`Unix socket, 8080]
    ~command_pipe:(Filename.concat directory "command")
    ~logdir:directory ~datadir:directory
    [Ocsigen.Server.host [Eliom.App.run ()]]

let run test =
  match postgresql_directory () with
  | None -> prerr_endline "Skipped: no PostgreSQL server"
  | Some _ when Unix.geteuid () = 0 ->
      prerr_endline "Skipped: PostgreSQL does not run as root"
  | Some programs -> run_with_postgresql programs test
