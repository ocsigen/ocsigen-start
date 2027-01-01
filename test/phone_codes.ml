(* The codes sent by SMS cannot be guessed: few attempts, each code works once,
   few SMS. *)

open Lwt.Syntax
open Os_test_server
module Phone = Os.Connect_phone

(* The last SMS *)
let sent = ref ""

let () =
  Phone.set_send_sms_handler (fun ~number:_ code ->
      sent := code;
      Lwt.return_ok ()
  )

let wrong_code () = if !sent = "000000" then "000001" else "000000"

let new_user ?password number =
  request (new_browser ()) (fun _ ->
      let* user = Os.User.create ?password ~firstname:"" ~lastname:"" () in
      let userid = Os.User.userid_of_user user in
      let* _ = Os.Db.Phone.add userid number in
      Lwt.return userid
  )

let ask name ?(expected = Ok ()) f browser number =
  let* result = request browser (fun _ -> f number) in
  check name expected result; Lwt.return_unit

let confirm name expected f browser code =
  let* result = request browser (fun _ -> f code) in
  check name expected result; Lwt.return_unit

let sign_up code =
  Phone.confirm_code_signup ~first_name:"Ada" ~last_name:"L" ~code
    ~password:"pwd" ()

let count_users () =
  request (new_browser ()) (fun _ -> Lwt.map List.length (Os.User.get_users ()))

let recovery () =
  let number = "+33600000001" in
  let* userid = new_user number in
  let browser = new_browser () in
  let recover = Phone.confirm_code_recovery in
  let* () = confirm "no code sent" (Error `No_code) recover browser "000000" in
  let* () = ask "recovery" Phone.request_recovery_code browser number in
  check "six digits" 6 (String.length !sent);
  let* () =
    confirm "first wrong code" (Error `Wrong_code) recover browser
      (wrong_code ())
  in
  let* () =
    confirm "code of another visitor" (Error `No_code) recover (new_browser ())
      !sent
  in
  let* () =
    confirm "second wrong code" (Error `Wrong_code) recover browser
      (wrong_code ())
  in
  let pasted =
    Printf.sprintf " %s %s\n" (String.sub !sent 0 3) (String.sub !sent 3 3)
  in
  let* () = confirm "right code, with spaces" (Ok ()) recover browser pasted in
  let* () = check_connected "connected" (Some userid) browser in
  let* () =
    confirm "code already used" (Error `No_code) recover browser !sent
  in
  (* The account is deleted before the confirmation *)
  let browser = new_browser () in
  let* () = ask "recovery again" Phone.request_recovery_code browser number in
  let* () = request browser (fun _ -> Os.User.delete userid) in
  let* () =
    confirm "account deleted meanwhile" (Error `Ownership) recover browser !sent
  in
  check_connected "account deleted: not connected" None browser

let too_many_attempts () =
  let number = "+33600000002" in
  let* _ = new_user number in
  let browser = new_browser () in
  let* () = ask "recovery" Phone.request_recovery_code browser number in
  (* At the same time, and in the same request *)
  let* results =
    request browser (fun _ ->
        Lwt_list.map_p Phone.confirm_code_recovery
          (List.init 5 (fun _ -> wrong_code ()))
    )
  in
  let wrong = Error `Wrong_code and cancelled = Error `No_code in
  check "five wrong codes"
    [wrong; wrong; cancelled; cancelled; cancelled]
    results;
  let* () =
    confirm "right code, too late" cancelled Phone.confirm_code_recovery browser
      !sent
  in
  let* () = check_connected "not connected" None browser in
  let* () = ask "new code" Phone.request_recovery_code browser number in
  confirm "right code" (Ok ()) Phone.confirm_code_recovery browser !sent

let signing_up () =
  let browser = new_browser () in
  let number = "+33600000003" in
  let* () = ask "sign-up" Phone.request_code browser number in
  let wrong name expected = confirm name expected sign_up browser "" in
  let* () = wrong "sign-up: first wrong code" (Error `Wrong_code) in
  let* () = wrong "sign-up: second wrong code" (Error `Wrong_code) in
  let* () = wrong "sign-up: third wrong code" (Error `No_code) in
  let* () =
    confirm "sign-up: too late" (Error `No_code) sign_up browser !sent
  in
  let* () = ask "sign-up again" Phone.request_code browser number in
  let* () = confirm "sign-up: right code" (Ok ()) sign_up browser !sent in
  let* userid_o =
    request (new_browser ()) (fun _ -> Os.Db.Phone.userid number)
  in
  check "user created" true (userid_o <> None);
  check_connected "sign-up: connected" userid_o browser

let adding_a_number () =
  let* userid = new_user "+33600000004" in
  let browser = new_browser () in
  let* () = request browser (fun _ -> Os.Session.connect userid) in
  let add = Phone.confirm_code_extra ~current_password:None in
  let* () = ask "new number" Phone.request_code browser "+33600000005" in
  let old = !sent in
  let* () =
    confirm "new number: wrong code" (Error `Wrong_code) add browser
      (wrong_code ())
  in
  let* () = ask "other number" Phone.request_code browser "+33600000006" in
  let* () =
    if old = !sent
    then Lwt.return_unit
    else confirm "replaced code" (Error `Wrong_code) add browser old
  in
  let* () = confirm "other number: right code" (Ok ()) add browser !sent in
  let* () =
    confirm "other number: code already used" (Error `No_code) add browser !sent
  in
  let* numbers = request browser (fun _ -> Os.Db.Phone.get_list userid) in
  check "numbers"
    ["+33600000004"; "+33600000006"]
    (List.sort String.compare numbers);
  Lwt.return_unit

(* The current password is needed for both steps *)
let adding_with_password () =
  let* userid = new_user ~password:"secret" "+33600000020" in
  let browser = new_browser () in
  let* () = request browser (fun _ -> Os.Session.connect userid) in
  let number = "+33600000021" in
  let needed = Error `Current_password_needed in
  let wrong = Error `Wrong_password in
  let ask_code name expected current_password =
    ask name ~expected
      (Phone.request_code_extra ~current_password)
      browser number
  in
  sent := "";
  let* () = ask_code "code, no password" needed None in
  let* () = ask_code "code, wrong password" wrong (Some "wrong") in
  check "no SMS" "" !sent;
  let* () = ask_code "code, right password" (Ok ()) (Some "secret") in
  let add name expected current_password =
    confirm name expected
      (Phone.confirm_code_extra ~current_password)
      browser !sent
  in
  let* () = add "no password" needed None in
  let* () = add "wrong password" wrong (Some "wrong") in
  let* numbers = request browser (fun _ -> Os.Db.Phone.get_list userid) in
  check "no number added" ["+33600000020"] numbers;
  let* () = add "right password" (Ok ()) (Some "secret") in
  (* After a recovery *)
  let* () =
    request browser (fun _ ->
        Os.Current_user.allow_new_password ();
        Lwt.return_unit
    )
  in
  let* () =
    ask "code, after a recovery"
      (Phone.request_code_extra ~current_password:None)
      browser "+33600000022"
  in
  add "after a recovery" (Ok ()) None

(* Two visitors ask for a code for the same number *)
let taken_number () =
  let number = "+33600000007" in
  let browser = new_browser () in
  let* () = ask "sign-up" Phone.request_code browser number in
  let* userid = new_user number in
  let* before = count_users () in
  let* () =
    confirm "number taken meanwhile" (Error `Ownership) sign_up browser !sent
  in
  let* after = count_users () in
  check "no account without number" before after;
  let* () = check_connected "number taken: not connected" None browser in
  let* () =
    ask "taken number" ~expected:(Error `Ownership) Phone.request_code browser
      number
  in
  let* userid_o = request browser (fun _ -> Os.Db.Phone.userid number) in
  check "owner" (Some userid) userid_o;
  Lwt.return_unit

let too_many_sms () =
  let number = "+33600000008" in
  let ask name expected number =
    ask name ~expected Phone.request_code (new_browser ()) number
  in
  let* () =
    Lwt_list.iter_s
      (fun number ->
        Lwt_list.iter_s (ask "SMS" (Ok ())) (List.init 5 (fun _ -> number))
      )
      [number; "0033 600 000 008 "]
  in
  let* () = ask "eleventh SMS" (Error `Limit) number in
  let* () = ask "other spaces" (Error `Limit) "+33 6 00000008" in
  let* results =
    Lwt_list.map_p
      (fun browser ->
        request browser (fun _ -> Phone.request_code "+33600000011")
      )
      (List.init 12 (fun _ -> new_browser ()))
  in
  check "simultaneous SMS" 10 (List.length (List.filter Result.is_ok results));
  let* () = ask "several lines" (Error `Invalid_number) (number ^ "\n1") in
  let* () = ask "other number" (Ok ()) "+33600000009" in
  (* The limit is the same for a recovery *)
  let* _ = new_user number in
  let recover name expected =
    let* result =
      request (new_browser ()) (fun _ -> Phone.request_recovery_code number)
    in
    check name expected result; Lwt.return_unit
  in
  let* () = recover "recovery after ten sign-ups" (Error `Limit) in
  (* The next day *)
  let* () =
    Os.Db.without_transaction (fun dbh ->
        let* () =
          Os.Db.PGOCaml.prepare dbh
            ~query:
              "UPDATE ocsigen_start.phone_sms SET since = since - interval '1 \
               day'"
            ()
        in
        Lwt.map ignore (Os.Db.PGOCaml.execute dbh ~params:[] ())
    )
  in
  recover "the next day" (Ok ())

let failing_sms () =
  let browser = new_browser () in
  let number = "+33600000010" in
  let* () = ask "first code" Phone.request_code browser number in
  let first = !sent in
  let fails name handler =
    Phone.set_send_sms_handler handler;
    let* () =
      ask name ~expected:(Error `Send) Phone.request_code browser number
    in
    confirm (name ^ ": code not sent") (Error `No_code) sign_up browser !sent
  in
  let* () =
    fails "error of the handler" (fun ~number:_ code ->
        sent := code;
        Lwt.return_error `Send
    )
  in
  let* () =
    confirm "first code cancelled by the second request" (Error `No_code)
      sign_up browser first
  in
  fails "exception of the handler" (fun ~number:_ code ->
      sent := code;
      Lwt.fail_with "no network"
  )

let () =
  run (fun () ->
      Lwt_list.iter_s
        (fun test -> test ())
        [ recovery
        ; too_many_attempts
        ; signing_up
        ; adding_a_number
        ; adding_with_password
        ; taken_number
        ; too_many_sms
        ; failing_sms
        ]
  )
