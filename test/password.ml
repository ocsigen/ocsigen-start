(* When the current password is needed to choose a new one or to add an email,
   and what happens to the other sessions *)

open Lwt.Syntax
open Os_test_server

let new_user ?password name =
  let email = name ^ "@example.org" in
  let* user =
    request (new_browser ()) (fun _ ->
        Os.User.create ?password ~firstname:"" ~lastname:"" ~email ()
    )
  in
  let userid = Os.User.userid_of_user user in
  let* () =
    request (new_browser ()) (fun _ ->
        Os.Db.User.set_email_validated userid email
    )
  in
  Lwt.return (userid, email)

let new_session userid =
  let browser = new_browser () in
  let* () = request browser (fun _ -> Os.Session.connect userid) in
  Lwt.return browser

(* Like after a restart of the server: only the persistent session remains. *)
let only_persistent =
  keep_cookies (String.starts_with ~prefix:"eliompersistentsession")

let set_password ?current browser password =
  request browser (fun _ ->
      Os.Handlers.set_password_handler () (current, (password, password))
  )

(* Without the cache of the request *)
let check_password name userid password =
  request (new_browser ()) (fun _ ->
      Lwt.catch
        (fun () -> Os.User.verify_password_userid ~userid ~password)
        (function
          | Os.Db.Wrong_password | Os.Db.Password_not_set ->
              check name "the right password" "another one";
              Lwt.return_unit
          | exn -> Lwt.reraise exn
          )
  )

let check_needed name expected browser =
  let* needed =
    request browser (fun _ -> Os.Current_user.needs_current_password ())
  in
  check name expected needed; Lwt.return_unit

let with_current_password () =
  let* userid, _ = new_user ~password:"old" "current" in
  let* browser = new_session userid in
  let* () = check_needed "needed: with a password" true browser in
  let* result = set_password browser "new" in
  check "no current password" (Error `Current_password_needed) result;
  let* result = set_password browser "new" ~current:"wrong" in
  check "wrong current password" (Error `Wrong_password) result;
  let* result = set_password browser "new" ~current:"" in
  check "empty current password" (Error `Wrong_password) result;
  let* result = set_password browser "" ~current:"old" in
  check "empty password" (Error `Empty_password) result;
  let* result =
    request browser (fun _ ->
        Os.Handlers.set_password_handler () (Some "old", ("new", "other"))
    )
  in
  check "other confirmation" (Error `Passwords_do_not_match) result;
  let* () = check_password "password kept" userid "old" in
  let* result = set_password browser "new" ~current:"old" in
  check "right current password" (Ok ()) result;
  check_password "password changed" userid "new"

let without_password () =
  let* userid, _ = new_user "without" in
  let* browser = new_session userid in
  let* () = check_needed "needed: without password" false browser in
  let* result = set_password browser "first" in
  check "first password" (Ok ()) result;
  let* () = check_needed "needed: after the first password" true browser in
  check_password "first password" userid "first"

(* What the links sent by email do. *)
let follow_link browser ?autoconnect ~action (userid, email) =
  let act_key = Ocsigen_base.Lib.make_cryptographic_safe_string () in
  request browser (fun myid_o ->
      let* () =
        Os.User.add_actionlinkkey ?autoconnect ~action ~act_key ~userid ~email
          ()
      in
      let* _ = Os.Handlers.action_link_handler myid_o act_key () in
      Lwt.return_unit
  )

let with_link () =
  let* ((userid, _) as user) = new_user ~password:"old" "link" in
  (* In a browser where nobody is connected *)
  let browser = new_browser () in
  let* () = follow_link browser ~autoconnect:true ~action:`PasswordReset user in
  let* () = check_connected "connected by the link" (Some userid) browser in
  let* () = check_needed "needed: after the link" false browser in
  let* () =
    let* other = new_session userid in
    check_needed "needed: in another browser" true other
  in
  let* result = set_password browser "new" in
  check "after the link" (Ok ()) result;
  let* () = check_password "after the link" userid "new" in
  let* result = set_password browser "again" in
  check "only once" (Error `Current_password_needed) result;
  (* By the user, already connected: in a new session *)
  let former = keep_cookies (fun _ -> true) browser in
  let* () = follow_link browser ~autoconnect:true ~action:`PasswordReset user in
  let* () = check_connected "link while connected" (Some userid) browser in
  let* () = check_needed "needed: link while connected" false browser in
  let* () = check_connected "former session" None former in
  (* The right ends with the session *)
  let* () = request browser (fun _ -> Os.Session.connect userid) in
  let* () = check_needed "needed: new session" true browser in
  (* In a browser where somebody else is connected, without autoconnect *)
  let* other_userid, _ = new_user ~password:"other" "somebody" in
  let* other = new_session other_userid in
  let* () = follow_link other ~action:`PasswordReset user in
  let* () = check_connected "still connected" (Some other_userid) other in
  let* () = check_needed "needed: link of somebody else" true other in
  (* The link that validates an email *)
  let* () =
    follow_link browser ~autoconnect:true ~action:`AccountActivation user
  in
  let* () = check_needed "needed: after a validation" true browser in
  let browser = new_browser () in
  let* () =
    follow_link browser ~autoconnect:true ~action:`AccountActivation user
  in
  let* () = check_connected "connected by validation" (Some userid) browser in
  check_needed "needed: connected by validation" true browser

let with_a_delay () =
  let* userid, _ = new_user ~password:"old" "delay" in
  let* browser = new_session userid in
  let allow duration =
    request browser (fun _ ->
        Os.Current_user.allow_new_password ?duration ();
        Lwt.return_unit
    )
  in
  let* () = allow None in
  let* () = check_needed "needed: before the end" false browser in
  let* () = allow (Some 0.) in
  check_needed "needed: after the end" true browser

let with_sms () =
  let number = "+33600000101" in
  let sent = ref "" in
  Os.Connect_phone.set_send_sms_handler (fun ~number:_ code ->
      sent := code;
      Lwt.return_ok ()
  );
  let* userid, _ = new_user ~password:"old" "sms" in
  let* _ = request (new_browser ()) (fun _ -> Os.Db.Phone.add userid number) in
  let browser = new_browser () in
  let* _ =
    request browser (fun _ -> Os.Connect_phone.request_recovery_code number)
  in
  let* _ =
    request browser (fun _ -> Os.Connect_phone.confirm_code_recovery !sent)
  in
  let* () = check_connected "connected by SMS" (Some userid) browser in
  check_needed "needed: after the SMS" false browser

(* A session that has been closed is replaced by another one. *)
let session_states browser =
  request browser (fun _ ->
      let volatile = Eliom.State.Ext.current_volatile_data_state () in
      let service = Eliom.State.Ext.current_service_state () in
      let* persistent = Eliom.State.Ext.current_persistent_data_state () in
      Lwt.return (volatile, service, persistent)
  )

let other_sessions () =
  let* userid, _ = new_user ~password:"old" "sessions" in
  let* somebody, _ = new_user ~password:"old" "bystander" in
  let* mine = new_session userid in
  let* other = new_session userid in
  let* bystander = new_session somebody in
  let* _ = set_password mine "new" ~current:"wrong" in
  let* () = check_connected "kept after a refusal" (Some userid) other in
  let* states = session_states mine in
  let* _ = set_password mine "new" ~current:"old" in
  let* () = check_connected "my session" (Some userid) mine in
  let* new_states = session_states mine in
  check "states of my session" states new_states;
  let* () = check_connected "other session" None other in
  let* () = check_connected "somebody else" (Some somebody) bystander in
  let* other = new_session userid in
  let* _ =
    request mine (fun _ ->
        Os.Current_user.update_password ~keep_other_sessions:true
          ~current_password:(Some "new") "newer"
    )
  in
  check_connected "other session, kept" (Some userid) other

(* Browsers that send requests during the change *)
let busy_sessions () =
  let* userid, _ = new_user ~password:"old" "busy" in
  let* mine = new_session userid in
  let* others =
    Lwt_list.map_s (fun _ -> new_session userid) (List.init 20 Fun.id)
  in
  let changed = ref false in
  let rec send_requests browser =
    let* _ = request browser Lwt.return in
    if !changed then Lwt.return_unit else send_requests browser
  in
  let change () =
    let* result = set_password mine "new" ~current:"old" in
    check "changed" (Ok ()) result;
    changed := true;
    Lwt.return_unit
  in
  let* () = Lwt.join (change () :: List.map send_requests others) in
  Lwt_list.iter_s (check_connected "busy session" None) others

(* A browser comes back with only a persistent session, which is read just
   before the change *)
let returning_session () =
  let* userid, _ = new_user ~password:"old" "returning" in
  let* mine = new_session userid in
  let* other = new_session userid in
  let other = only_persistent other in
  let change () =
    let* _ = Eliom.State.get_persistent_data_session_group () in
    let* result = set_password mine "new" ~current:"old" in
    check "changed" (Ok ()) result;
    Lwt.return_unit
  in
  let* myid_o = request ~before:change other Lwt.return in
  check "returning session, during the change" None myid_o;
  check_connected "returning session" None other

(* Two sessions of the same browser, one after the other: they have the same
   data of user_indep_session_scope *)
let same_browser () =
  let data =
    Eliom.Reference.Volatile.eref ~scope:Os.Session.user_indep_session_scope
      None
  in
  let* userid, _ = new_user ~password:"old" "same" in
  let* browser = new_session userid in
  let* () =
    request browser (fun _ ->
        Eliom.Reference.Volatile.set data (Some "kept");
        Lwt.return_unit
    )
  in
  let browser = keep_cookies (String.ends_with ~suffix:"userindep") browser in
  let* () = request browser (fun _ -> Os.Session.connect userid) in
  let* _ = set_password browser "new" ~current:"old" in
  let* data =
    request browser (fun _ -> Lwt.return (Eliom.Reference.Volatile.get data))
  in
  check "data of my browser" (Some "kept") data;
  Lwt.return_unit

let personal_data () =
  let set browser password =
    request browser (fun _ ->
        Os.Handlers.set_personal_data_handler ()
          (("Ada", "Lovelace"), (password, password))
    )
  in
  let check_name name expected userid =
    let* user =
      request (new_browser ()) (fun _ -> Os.User.user_of_userid userid)
    in
    check name expected (Os.User.firstname_of_user user);
    Lwt.return_unit
  in
  let* userid, _ = new_user "profile" in
  let* browser = new_session userid in
  let* () = set browser "first" in
  let* () = check_name "new profile" "Ada" userid in
  let* () = check_password "new profile" userid "first" in
  let* userid, _ = new_user ~password:"old" "profile2" in
  let* browser = new_session userid in
  let* () = set browser "new" in
  let* () = check_name "profile, other password" "" userid in
  let* () = check_password "profile, other password" userid "old" in
  let* other = new_session userid in
  let* () = set browser "old" in
  let* () = check_name "profile, same password" "Ada" userid in
  let* () = check_password "profile, same password" userid "old" in
  check_connected "profile, same password: other session" (Some userid) other

let add_email () =
  let add ?current browser email =
    request browser (fun _ -> Os.Handlers.add_email_handler () (email, current))
  in
  let check_emails name expected userid =
    let* emails =
      request (new_browser ()) (fun _ -> Os.User.emails_of_userid userid)
    in
    check name (List.sort compare expected) (List.sort compare emails);
    Lwt.return_unit
  in
  let* userid, email = new_user ~password:"old" "emails" in
  let* browser = new_session userid in
  let* result = add browser "refused@example.org" in
  check "email, no password" (Error `Current_password_needed) result;
  let* result = add browser "refused@example.org" ~current:"wrong" in
  check "email, wrong password" (Error `Wrong_password) result;
  (* The password is checked first *)
  let* result = add browser email ~current:"wrong" in
  check "known email, wrong password" (Error `Wrong_password) result;
  let* () = check_emails "no email added" [email] userid in
  let* result = add browser email ~current:"old" in
  check "known email" (Error `Email_already_exists) result;
  let* result = add browser "second@example.org" ~current:"old" in
  check "email added" (Ok ()) result;
  let* () = check_emails "email added" [email; "second@example.org"] userid in
  let* () =
    request browser (fun _ ->
        Os.Current_user.allow_new_password ();
        Lwt.return_unit
    )
  in
  let* result = add browser "recovered@example.org" in
  check "email, after a recovery" (Ok ()) result;
  let* userid, email = new_user "emails2" in
  let* browser = new_session userid in
  let* result = add browser "third@example.org" in
  check "email, account without password" (Ok ()) result;
  check_emails "email, account without password"
    [email; "third@example.org"]
    userid

(* The link only validates the email, for 24 hours. *)
let add_email_link () =
  let link = ref "" in
  Os.Email.set_send (fun ?(url = "") ~from_addr:_ ~to_addrs:_ ~subject:_ _ ->
      link := url;
      Lwt.return_unit
  );
  let* userid, _ = new_user ~password:"old" "emails3" in
  let* owner = new_session userid in
  let add email =
    let* _ =
      request owner (fun _ ->
          Os.Handlers.add_email_handler () (email, Some "old")
      )
    in
    Uri.get_query_param (Uri.of_string !link) "__na_eliom_actionkey"
    |> Option.value ~default:"" |> Lwt.return
  in
  let email = "fourth@example.org" in
  let* act_key = add email in
  let browser = new_browser () in
  let is_validated () =
    request browser (fun _ -> Os.User.is_email_validated ~userid ~email)
  in
  let* validated = is_validated () in
  check "email not validated yet" false validated;
  let* () =
    request browser (fun myid_o ->
        Lwt.map ignore (Os.Handlers.action_link_handler myid_o act_key ())
    )
  in
  let* () = check_connected "not connected by the link" None browser in
  let* validated = is_validated () in
  check "email validated by the link" true validated;
  let* act_key = add "fifth@example.org" in
  let* {Os.Types.Action_link_key.expiry; _} =
    request browser (fun _ -> Os.User.get_actionlinkkey_info act_key)
  in
  let in_hours n = CalendarLib.Calendar.(add (now ()) (Period.hour n)) in
  check "link valid for a day" (Some true)
    (Option.map (fun e -> e > in_hours 23 && e <= in_hours 24) expiry);
  Lwt.return_unit

let not_connected () =
  Lwt.catch
    (fun () ->
      let* _ = set_password (new_browser ()) "new" in
      check "not connected" "refused" "accepted";
      Lwt.return_unit
    )
    (function Os.Session.Not_connected -> Lwt.return_unit | e -> Lwt.reraise e)

let () =
  run (fun () ->
      Lwt_list.iter_s
        (fun test -> test ())
        [ with_current_password
        ; without_password
        ; with_link
        ; with_a_delay
        ; with_sms
        ; other_sessions
        ; busy_sessions
        ; returning_session
        ; same_browser
        ; personal_data
        ; add_email
        ; add_email_link
        ; not_connected
        ]
  )
