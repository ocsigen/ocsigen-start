(** A server for the tests of Ocsigen Start, in the same process as the test,
    with a temporary PostgreSQL database. *)

type browser
(** A simulated browser, with its cookies and one tab *)

val new_browser : unit -> browser

val keep_cookies : (string -> bool) -> browser -> browser
(** [keep_cookies keep browser] is a new browser, with a new tab and the cookies
    of [browser] whose name satisfies [keep]. *)

val request :
     ?before:(unit -> unit Lwt.t)
  -> browser
  -> (Os.Types.User.id option -> 'a Lwt.t)
  -> 'a Lwt.t
(** [request browser f] is the result of [f myid_o], run by the server while it
    answers a request of [browser], inside {!Os.Session.Opt.connected_fun}.
    [myid_o] is the user connected in this browser. [before] runs first, in the
    same request, but outside of [connected_fun]. *)

val check : string -> 'a -> 'a -> unit
(** [check name expected result] makes the test fail, with a message, if
    [result] is not [expected]. *)

val check_connected : string -> Os.Types.User.id option -> browser -> unit Lwt.t
(** Same as {!check}, for the user connected in a browser *)

val run : (unit -> unit Lwt.t) -> unit
(** [run test] starts the database, with the tables of Ocsigen Start, and the
    server, then runs [test], stops everything and exits. Without a PostgreSQL
    server, or as root, it only says that the test is skipped. No email is
    sent. *)
