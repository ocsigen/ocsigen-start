(* Ocsigen-start
 * http://www.ocsigen.org/ocsigen-start
 *
 * Copyright (C) Université Paris Diderot, CNRS, INRIA, Be Sport.
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU Lesser General Public License as published by
 * the Free Software Foundation, with linking exception;
 * either version 2.1 of the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public License
 * along with this program; if not, write to the Free Software
 * Foundation, Inc., 59 Temple Place - Suite 330, Boston, MA 02111-1307, USA.
 *)

(** Registration of default services *)

open%shared Lwt.Syntax
open%client Eliom.Content.Html.F
open%client Js_of_ocaml

let%client storage () =
  Js.Optdef.case
    Dom_html.window##.localStorage
    (fun () -> failwith "Browser storage not supported")
    (fun v -> v)

(* Set personal data *)
let%server set_personal_data (((firstname, lastname), (pwd, pwd2)) as pd) =
  let wrong_data () =
    Eliom.Reference.Volatile.set Msg.wrong_pdata (Some pd);
    Lwt.return_unit
  in
  if firstname = "" || lastname = "" || pwd <> pwd2
  then wrong_data ()
  else
    (* This form is for a user who has no password yet. If there is one, it must
       be the one that they give. *)
    let* needs_current_password = Current_user.needs_current_password () in
    let* result =
      if needs_current_password
      then
        ( Current_user.check_current_password (Some pwd)
          :> (unit, User.password_error) result Lwt.t
        )
      else
        ( Current_user.update_password ~current_password:None pwd
          :> (unit, User.password_error) result Lwt.t
        )
    in
    match result with
    | Ok () ->
        let* user = User.user_of_userid (Current_user.get_current_userid ()) in
        User.update' Types.User.{user with fn = firstname; ln = lastname}
    | Error `Wrong_password ->
        Msg.msg ~level:`Err ~onload:true "Wrong password";
        wrong_data ()
    | Error
        (`Passwords_do_not_match | `Empty_password | `Current_password_needed)
      ->
        wrong_data ()

let%server set_personal_data_handler =
  Session.connected_fun (fun _ () data -> set_personal_data data)

let%rpc set_personal_data_rpc (data : (string * string) * (string * string)) :
    unit Lwt.t =
  set_personal_data data

let%client set_personal_data_handler () = set_personal_data_rpc

(* Set password *)
let%server set_password (current_password, (password, confirmation)) =
  if password = confirmation
  then
    ( Current_user.update_password ~current_password password
      :> (unit, User.password_error) result Lwt.t
    )
  else Lwt.return_error `Passwords_do_not_match

let%server set_password_handler =
  Session.connected_fun (fun _ () passwords -> set_password passwords)

let%rpc set_password_rpc (passwords : string option * (string * string)) :
    (unit, User.password_error) result Lwt.t =
  set_password passwords

let%client set_password_handler () = set_password_rpc

let%server generate_action_link_key
    ?(act_key = Ocsigen_base.Lib.make_cryptographic_safe_string ())
    ?(send_email = true)
    ~service
    ~text
    email =
  let service =
    Eliom.Service.attach ~fallback:service ~service:Services.action_link_service
      ()
  in
  let act_link =
    Eliom.Eliom_uri.make_string_uri ~absolute:true ~service act_key
  in
  (* For debugging we print the action link on standard output
     to make possible to connect even if the mail transport is not
     configured. *)
  if Ocsigen.Config.get_debugmode ()
  then print_endline ("Debug: action link created: " ^ act_link);
  if send_email
  then
    Lwt.async (fun () ->
        Lwt.catch
          (fun () ->
            Email.send
              ~to_addrs:["", email]
              ~subject:"creation" ~url:act_link [text]
          )
          (fun _ -> Lwt.return_unit)
    );
  act_key

(** For default value of [autoconnect], cf. [User.add_actionlinkkey]. *)
let%server send_action_link
    ?autoconnect ?action ?validity ?expiry msg service email userid =
  let act_key = generate_action_link_key ~service ~text:msg email in
  Eliom.Reference.Volatile.set Msg.action_link_key_created true;
  let* () =
    User.add_actionlinkkey ?autoconnect ?action ?validity ?expiry ~act_key
      ~userid ~email ()
  in
  Lwt.return_unit

(* Sign up *)
let%server sign_up_handler () email =
  let send_action_link email userid =
    let msg =
      "Welcome!\r\nTo confirm your e-mail address, please click on this link: "
    in
    send_action_link ~validity:1L
      ~expiry:CalendarLib.Calendar.(add (now ()) (Period.hour 1))
      ~autoconnect:true msg Services.main_service email userid
  in
  Lwt.catch
    (fun () ->
      let* user = User.create ~firstname:"" ~lastname:"" ~email () in
      let userid = User.userid_of_user user in
      Msg.msg ~onload:true ~level:`Msg ~duration:6.
        "An e-mail was sent to this address. Click on the link it contains to \
         activate your account.";
      send_action_link email userid
    )
    (function
      | User.Already_exists userid ->
          let*
              (* If email is not validated, the user never logged in,
       I send an action link, as if it were a new user. *)
              validated =
            Db.User.is_email_validated userid email
          in
          if not validated
          then send_action_link email userid
          else (
            Eliom.Reference.Volatile.set User.user_already_exists true;
            Msg.msg ~level:`Err ~onload:true "E-mail already exists";
            Lwt.return_unit
          )
      | exc -> Lwt.reraise exc
      )

let%rpc sign_up_handler_rpc (email : string) : unit Lwt.t =
  sign_up_handler () email

let%client sign_up_handler () v = sign_up_handler_rpc v

(* Forgot password *)
let%server forgot_password_handler service () email =
  Lwt.catch
    (fun () ->
      let* userid = User.userid_of_email email in
      let msg = "Hi,\r\nTo set a new password, please click on this link: " in
      Msg.msg ~level:`Msg ~onload:true
        "An email was sent to this address. Click on the link it contains to \
         reset your password.";
      send_action_link ~autoconnect:true ~action:`PasswordReset ~validity:1L
        ~expiry:CalendarLib.Calendar.(add (now ()) (Period.hour 1))
        msg service email userid
    )
    (function
      | Db.No_such_resource ->
          Eliom.Reference.Volatile.set User.user_does_not_exist true;
          Msg.msg ~level:`Err ~onload:true "User does not exist";
          Lwt.return_unit
      | exc -> Lwt.reraise exc
      )

let%client restart ?url () =
  (* Restart the client.
     On a Web app, it is just reloading the page.
     On a mobile app, we want to restart from eliom.html.
  *)
  if Eliom.Client.is_client_app ()
  then (
    ( match url with
    | Some url ->
        (storage ())##setItem (Js.string "__os_restart_url") (Js.string url)
    | None -> ()
    );
    Dom_html.window##.location##.href := Js.string "eliom.html"
  )
  else
    match url with
    | Some url ->
        (* [Eliom.Client.exit_to] ends up setting [.href], so we do the
         same. We do not have an "untyped" [exit_to], and
         reconstructing the params from the URL only to rebuild the
         URL would be crazy *)
        Dom_html.window##.location##.href := Js.string url
    | None ->
        (* By default, we restart at main page, to have the same behaviour
         as in the app. *)
        Eliom.Client.exit_to ~service:Services.main_service () ()

(* Disconnection *)
(* By default, disconnect_handler stays on the same page.
   If [main_page] is true, it goes to the main page.
*)
let disconnect_handler ?(main_page = false) () () =
  let*
      (* SECURITY: no check here because we disconnect the session cookie owner. *)
      () =
    Session.disconnect ()
  in
  ignore
    [%client
      ( restart
          ?url:
            ( if ~%main_page
              then None
              else
                Some
                  (make_uri ~absolute:true ~service:Eliom.Service.reload_action
                     ()
                  )
            )
          ()
        : unit
      )];
  Lwt.return_unit

let%rpc disconnect_handler_rpc (main_page : bool) =
  disconnect_handler ~main_page () ()

let%client disconnect_handler ?(main_page = false) () () =
  disconnect_handler_rpc main_page

(* Connection *)
let connect_handler () ((login, pwd), keepmeloggedin) =
  Lwt.catch
    (fun () ->
      let*
          (* SECURITY: no check here. *)
          userid =
        User.verify_password ~email:login ~password:pwd
      in
      let* () = disconnect_handler () () in
      Session.connect ~expire:(not keepmeloggedin) userid
    )
    (function
      | Db.Account_not_activated ->
          Eliom.Reference.Volatile.set User.account_not_activated true;
          Msg.msg ~level:`Err ~onload:true "Account not activated";
          Lwt.return_unit
      | Db.Empty_password | Db.Password_not_set | Db.Wrong_password ->
          Eliom.Reference.Volatile.set User.wrong_password true;
          Msg.msg ~level:`Err ~onload:true "Wrong password";
          Lwt.return_unit
      | Db.No_such_user ->
          Eliom.Reference.Volatile.set User.no_such_user true;
          Msg.msg ~level:`Err ~onload:true "No such user";
          Lwt.return_unit
      | exc -> Lwt.reraise exc
      )

let%rpc connect_handler_rpc (v : (string * string) * bool) : unit Lwt.t =
  connect_handler () v

let%client connect_handler () v = connect_handler_rpc v

exception%shared Custom_action_link of Types.Action_link_key.info * bool
(* If true, the link corresponds to a phantom user
                (user who never created its account).
                In that case, you probably want to display a sign-up form,
                and in the other case a login form. *)

exception%shared
  Account_already_activated_unconnected of Types.Action_link_key.info

exception%server
  Account_already_activated_connected of
    Types.Action_link_key.info * Types.User.id

exception%shared Invalid_action_key of Types.Action_link_key.info
exception%shared No_such_resource

let%rpc action_link_handler_common myid_o (akey : string) :
    [ `Account_already_activated_unconnected of Types.Action_link_key.info
    | `Custom_action_link of Types.Action_link_key.info * bool
    | `Invalid_action_key of Types.Action_link_key.info
    | `No_such_resource
    | `Reload
    | `Restart_if_app ]
    Lwt.t =
  Lwt.catch
    (fun () ->
      let open Types.Action_link_key in
      let* ( {userid; email; validity; expiry; action; data = _; autoconnect} as
             action_link
           ) =
        User.get_actionlinkkey_info akey
      in
      let* () =
        if action = `AccountActivation && validity <= 0L
        then
          match myid_o with
          | Some myid ->
              Lwt.fail (Account_already_activated_connected (action_link, myid))
          | None -> Lwt.fail (Account_already_activated_unconnected action_link)
        else Lwt.return_unit
      in
      let outdated =
        match expiry with
        | None -> false
        | Some e -> e <= CalendarLib.Calendar.now ()
      in
      let* () =
        if validity <= 0L || outdated
        then Lwt.fail (Invalid_action_key action_link)
        else Lwt.return_unit
      in
      let* () =
        if action = `AccountActivation || action = `PasswordReset
        then Db.User.set_email_validated userid email
        else Lwt.return_unit
      in
      (* A recovery always opens a new session *)
      let connects =
        autoconnect && (action = `PasswordReset || myid_o <> Some userid)
      in
      let* () = if connects then Session.connect userid else Lwt.return_unit in
      (* Only for this action: a validation link does not recover an account. *)
      if action = `PasswordReset && (connects || myid_o = Some userid)
      then Current_user.allow_new_password ();
      if connects
      then Lwt.return `Restart_if_app
      else
        match action with
        | `Custom _s ->
            let* existing_user = Db.User.is_email_validated userid email in
            Lwt.return (`Custom_action_link (action_link, not existing_user))
        | _ -> Lwt.return `Reload
    )
    (function
      | Db.No_such_resource -> Lwt.return `No_such_resource
      | Invalid_action_key action_link ->
          Eliom.Reference.Volatile.set User.action_link_key_outdated true;
          Lwt.return (`Invalid_action_key action_link)
      | Account_already_activated_unconnected action_link ->
          Eliom.Reference.Volatile.set User.action_link_key_outdated true;
          Lwt.return (`Account_already_activated_unconnected action_link)
      | Account_already_activated_connected (_action_link, _) ->
          Eliom.Reference.Volatile.set User.action_link_key_outdated true;
          (* Just reload the page without the GET parameters to get rid of the key.
       If the user wasn't already logged in, let the exception pass to the
       next exception handler. *)
          Lwt.return `Reload
      | exc -> Lwt.reraise exc
      )

let%shared reload_without_action_link () =
  Eliom.Registration.(
    appl_self_redirect Redirection.send (Redirection Eliom.Service.reload_action)
  )

let%client restart_if_app () =
  restart
    ~url:(make_uri ~absolute:true ~service:Eliom.Service.reload_action ())
    ();
  Eliom.Registration.(appl_self_redirect Action.send) ()

(* The page must not keep the action key in its URL: the forms of the page would
   be sent twice, as their answer would be a redirection to this URL. *)
let%server restart_if_app = reload_without_action_link

let%shared action_link_handler _myid_o akey () =
  let* a = action_link_handler_common akey in
  match a with
  | `Reload -> reload_without_action_link ()
  | `No_such_resource -> Lwt.fail No_such_resource
  | `Invalid_action_key action_link -> Lwt.fail (Invalid_action_key action_link)
  | `Restart_if_app -> restart_if_app ()
  | `Custom_action_link (action_link, phantom_user) ->
      Lwt.fail (Custom_action_link (action_link, phantom_user))
  | `Account_already_activated_unconnected action_link ->
      Lwt.fail (Account_already_activated_unconnected action_link)

(* Preregister *)
let preregister_handler () email =
  let* is_preregistered = User.is_preregistered email in
  let* is_registered = User.is_registered email in
  Printf.printf "%b:%b%!\n" is_preregistered is_registered;
  if not (is_preregistered || is_registered)
  then User.add_preregister email
  else (
    Eliom.Reference.Volatile.set User.user_already_preregistered true;
    Msg.msg ~level:`Err ~onload:true "E-mail already preregistered";
    Lwt.return_unit
  )

(* Add email *)
let%server send_validation_link email userid =
  let service =
    Option.value (Services.settings_service ()) ~default:Services.main_service
  in
  send_action_link
    ~expiry:CalendarLib.Calendar.(add (now ()) (Period.hour 24))
    "Welcome!\r\nTo confirm your e-mail address, please click on this link: "
    service email userid

let%server add_email (email, current_password) =
  let* checked = Current_user.check_current_password current_password in
  match checked with
  | Error error -> Lwt.return_error (error :> User.add_email_error)
  | Ok () ->
      let* available = Db.Email.available email in
      if available
      then
        let userid = Current_user.get_current_userid () in
        let* () = Db.User.add_email_to_user ~userid ~email in
        let* () = send_validation_link email userid in
        Lwt.return_ok ()
      else Lwt.return_error `Email_already_exists

let%server add_email_handler =
  Session.connected_fun (fun _ () params -> add_email params)

let%rpc add_email_rpc (params : string * string option) :
    (unit, User.add_email_error) result Lwt.t =
  add_email params

let%client add_email_handler () = add_email_rpc
let%shared _ = Comet.__link (* to make sure os_comet is linked *)

(* The popup stays open until [f] returns [`Close], or until the user closes it.
   Then [input_popup] returns. *)
let%client input_popup ?(button_label = "OK") f =
  let closed, close_resolver = Lwt.wait () in
  let onclose () =
    if Lwt.is_sleeping closed then Lwt.wakeup close_resolver ();
    Lwt.return_unit
  in
  let content close =
    let open Eliom.Content.Html in
    let button = D.button ~a:[D.a_class ["button"]] [D.txt button_label] in
    let input = D.Raw.input () in
    let submit text =
      let* result = f text in
      match result with
      | `Close next ->
          let* () = close () in
          next ()
      | `Refused ->
          (To_dom.of_input input)##.value := Js_of_ocaml.Js.string "";
          Lwt.return_unit
      | `Retry -> Lwt.return_unit
    in
    (* A double click, or the button and the Enter key, must not send the same
       input twice: one at a time, and the input is empty once refused. *)
    let running = ref false in
    let submit_once text =
      if !running || text = ""
      then Lwt.return_unit
      else (
        running := true;
        Lwt.finalize
          (fun () -> submit text)
          (fun () ->
            running := false;
            Lwt.return_unit
          )
      )
    in
    Lib.lwt_bind_input_enter ~button input submit_once;
    Lwt.return (D.div [button; input])
  in
  let* _ = Ot.Popup.popup ~close_button:[Icons.F.close ()] ~onclose content in
  closed

let%client string_of_password_error = function
  | `Current_password_needed -> "Your current password is needed"
  | `Wrong_password -> "Wrong password"

let%client confirm_code_popup ~dest f =
  let error message =
    Msg.msg ~level:`Err ~duration:2. message;
    Lwt.return_unit
  in
  let change_page () =
    let service =
      match dest, Services.settings_service () with
      | `Settings, Some service -> service
      | `Settings, None | `Main, _ -> Services.main_service
    in
    Eliom.Client.change_page ~service () ()
  in
  input_popup @@ fun code ->
  Lwt.catch
    (fun () ->
      let* result = f code in
      match result with
      | Ok () -> Lwt.return (`Close change_page)
      | Error `Wrong_code ->
          let* () = error "Wrong SMS activation code" in
          Lwt.return `Refused
      | Error `No_code ->
          Lwt.return
            (`Close
               (fun () ->
                 error "This code is no longer valid. Ask for a new one."
               )
            )
      | Error `Ownership ->
          Lwt.return
            (`Close (fun () -> error "This phone number can no longer be used."))
      | Error (#User.current_password_error as e) ->
          Lwt.return (`Close (fun () -> error (string_of_password_error e)))
    )
    (fun exn ->
      Logs.err (fun fmt ->
          fmt "Cannot confirm the code: %s" (Printexc.to_string exn)
      );
      let* () = error "The code could not be checked. Please try again." in
      Lwt.return `Retry
    )

(* We only need confirm_code_*_service to implement the activation
   UI. Assuming normal user behavior, we will only ever call them via
   a client-side Eliom.Client.change_page, so no server implementation
   is needed. Currently we can't register a service only on the
   client.  Until we fix Eliom, we define dummy server-side
   handlers. *)
let%server confirm_code_handler _ _ =
  Lwt.fail_with "Handlers.confirm_code_*_handler not implemented on the server"

let%server confirm_code_signup_handler = confirm_code_handler
let%server confirm_code_extra_handler = confirm_code_handler
let%server confirm_code_recovery_handler = confirm_code_handler

let%client sms_error error =
  ( match error with
  | `Limit ->
      Msg.msg ~level:`Err ~duration:4.
        "Too many SMS for this number. Please try again tomorrow."
  | `Unknown | `Send | `Invalid_number | `Ownership ->
      Msg.msg ~level:`Err ~duration:2. "SMS error"
  );
  Lwt.return_unit

let%client request_activation_code_wrapper request f =
  Lwt.try_bind
    (fun () -> request)
    (function
      | Ok () -> f ()
      | Error (#User.current_password_error as e) ->
          Msg.msg ~level:`Err ~duration:2. (string_of_password_error e);
          Lwt.return_unit
      | Error `Ownership ->
          Msg.msg ~level:`Err ~duration:2. "Phone taken";
          Lwt.return_unit
      | Error ((`Unknown | `Send | `Limit | `Invalid_number) as error) ->
          sms_error error
      )
    (fun exn ->
      Logs.err (fun fmt ->
          fmt "Cannot ask for a code: %s" (Printexc.to_string exn)
      );
      sms_error `Unknown
    )

let%client confirm_code_signup_handler
    () (first_name, (last_name, (password, number))) =
  request_activation_code_wrapper (Connect_phone.request_code number)
  @@ fun () ->
  confirm_code_popup ~dest:`Main @@ fun code ->
  Connect_phone.confirm_code_signup ~first_name ~last_name ~code ~password ()

let%client confirm_code_extra_handler () (number, current_password) =
  request_activation_code_wrapper
    (Connect_phone.request_code_extra ~current_password number)
  @@ fun () ->
  confirm_code_popup ~dest:`Settings
    (Connect_phone.confirm_code_extra ~current_password)

let%client confirm_code_recovery_handler () number =
  Lwt.bind (Connect_phone.request_recovery_code number) (function
    | Ok () ->
        confirm_code_popup ~dest:`Settings Connect_phone.confirm_code_recovery
    | Error error -> sms_error error
  )
