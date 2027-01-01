(* Ocsigen Start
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

open%server Lwt.Syntax

type%shared sms_error_core = [`Unknown | `Send | `Limit | `Invalid_number]
type%shared sms_error = [`Ownership | sms_error_core]
type%shared code_error = [`Wrong_code | `No_code | `Ownership]

let%server log_section = Logs.Src.create "os:connect-phone"

(* On average, these limits leave 30 attempts a day on a number, for a million
   codes. *)
let%server max_attempts = 3
let%server code_lifetime = 600. (* seconds *)
let%server max_sms_per_day = 10l

(* adapted from Ocsigen_base.Lib.make_cryptographic_safe_string *)
let%server random_code =
  let rng = Cryptokit.Random.device_rng "/dev/urandom" in
  fun () ->
    let random_number = Cryptokit.Random.string rng 5 in
    let n = ref 0L in
    for i = 0 to String.length random_number - 1 do
      n := Int64.(add (shift_left !n 8) (of_int (Char.code random_number.[i])))
    done;
    let n = Int64.(shift_right (Int64.mul !n 1_000_000L) 40) in
    Printf.sprintf "%06Ld" n

(* The code that a client process has to confirm *)
type%server pending_code =
  {number : string; code : string; expiry : float; attempts_left : int}

let%server activation_code_ref :
    pending_code option Eliom.Reference.Volatile.eref =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.default_process_scope None

let%server recovery_code_ref : pending_code option Eliom.Reference.Volatile.eref
    =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.default_process_scope None

let%server digits =
  Lib.string_filter (function '0' .. '9' -> true | _ -> false)

(* The number to which [code] was sent. The code is then forgotten. No Lwt
   promise here: simultaneous requests cannot share an attempt or a code. *)
let%server use_code reference code =
  (* It may have been pasted with spaces *)
  let code = digits code in
  let set = Eliom.Reference.Volatile.set reference in
  match Eliom.Reference.Volatile.get reference with
  | None -> Error `No_code
  | Some pending when Unix.gettimeofday () > pending.expiry ->
      set None; Error `No_code
  | Some pending when String.equal pending.code code ->
      set None; Ok pending.number
  | Some pending when pending.attempts_left > 1 ->
      set (Some {pending with attempts_left = pending.attempts_left - 1});
      Error `Wrong_code
  | Some _ -> set None; Error `No_code

let send_sms_handler =
  ref @@ fun ~number message ->
  Printf.printf
    "INFO: send SMS %s to %s\n\
     You have not defined an SMS handler.\n\
     Please see Connect_phone.set_send_sms_handler\n\
     %!"
    message number;
  Lwt.return (Error `Send)

let set_send_sms_handler = ( := ) send_sms_handler

let send_sms ~number message : (unit, sms_error_core) result Lwt.t =
  !send_sms_handler ~number message

(* The same number can be written with spaces, and with + or 00. *)
let%server number_id number =
  Re.Str.replace_first (Re.Str.regexp "^0+") "" (digits number)

let%server log_error message =
  Logs.err ~src:log_section (fun fmt -> fmt "cannot send a code: %s" message)

let%server string_of_sms_error = function
  | `Unknown -> "unknown error"
  | `Send -> "error while sending the SMS"
  | `Limit -> "limit of the SMS provider"
  | `Invalid_number -> "invalid number"

let%server send_code reference number =
  let code = random_code () in
  let* result =
    Lwt.catch
      (fun () ->
        let* result = send_sms ~number code in
        Result.iter_error (fun e -> log_error (string_of_sms_error e)) result;
        Lwt.return result
      )
      (fun exn ->
        log_error (Printexc.to_string exn);
        Lwt.return_error `Send
      )
  in
  ( match result with
  | Ok () ->
      Eliom.Reference.Volatile.set reference
        (Some
           { number
           ; code
           ; expiry = Unix.gettimeofday () +. code_lifetime
           ; attempts_left = max_attempts
           }
        )
  | Error _ -> ()
  );
  Lwt.return (result :> (unit, sms_error) result)

let%server request_code reference number =
  Lwt.catch
    (fun () ->
      let* allowed =
        Db.Phone.count_sms ~max_per_day:max_sms_per_day (number_id number)
      in
      if allowed
      then (
        Eliom.Reference.Volatile.set reference None;
        send_code reference number
      )
      else Lwt.return_error `Limit
    )
    (fun exn ->
      log_error (Printexc.to_string exn);
      Lwt.return_error `Unknown
    )

(* [phone_regexp] also accepts a number followed by other lines *)
let%server request_wrapper number f =
  if
    Re.Str.string_match Lib.phone_regexp number 0
    && Re.Str.match_end () = String.length number
  then f number
  else Lwt.return_error `Invalid_number

let%rpc request_recovery_code (number : string) : (unit, sms_error) result Lwt.t
    =
  request_wrapper number @@ fun number ->
  let* b = Db.Phone.exists number in
  if not b
  then Lwt.return_error `Ownership
  else request_code recovery_code_ref number

let%rpc request_code (number : string) : (unit, sms_error) result Lwt.t =
  request_wrapper number @@ fun number ->
  let* b = Db.Phone.exists number in
  if b
  then Lwt.return_error `Ownership
  else request_code activation_code_ref number

let%server with_current_password current_password f =
  let* checked = Current_user.check_current_password current_password in
  match checked with
  | Error (#User.current_password_error as error) -> Lwt.return_error error
  | Ok () -> f ()

let%rpc request_code_extra ~(current_password : string option) (number : string)
    : (unit, [sms_error | User.current_password_error]) result Lwt.t =
  with_current_password current_password @@ fun () ->
  ( request_code number
    :> (unit, [sms_error | User.current_password_error]) result Lwt.t
  )

let%server confirm_code myid code =
  match use_code activation_code_ref code with
  | Error e -> Lwt.return_error e
  | Ok number ->
      let* added = Db.Phone.add myid number in
      if added then Lwt.return_ok () else Lwt.return_error `Ownership

let%rpc confirm_code_extra
    myid ~(current_password : string option) (code : string) :
    (unit, [code_error | User.current_password_error]) result Lwt.t =
  with_current_password current_password @@ fun () ->
  ( confirm_code myid code
    :> (unit, [code_error | User.current_password_error]) result Lwt.t
  )

let%server confirm_code_signup_no_connect
    ~first_name ~last_name ~code ~password () =
  match use_code activation_code_ref code with
  | Error e -> Lwt.return_error e
  | Ok number ->
      let* user =
        User.create ~password ~firstname:first_name ~lastname:last_name ()
      in
      let userid = User.userid_of_user user in
      let* added = Db.Phone.add userid number in
      if added
      then Lwt.return_ok userid
      else
        (* Without the number, nobody could connect to this account. *)
        let* () = User.delete userid in
        Lwt.return_error `Ownership

let%rpc confirm_code_signup
    ~(first_name : string)
    ~(last_name : string)
    ~(code : string)
    ~(password : string)
    () : (unit, code_error) result Lwt.t =
  let* result =
    confirm_code_signup_no_connect ~first_name ~last_name ~code ~password ()
  in
  match result with
  | Error e -> Lwt.return_error e
  | Ok userid ->
      let* () = Session.connect userid in
      Lwt.return_ok ()

let%rpc confirm_code_recovery (code : string) : (unit, code_error) result Lwt.t
    =
  match use_code recovery_code_ref code with
  | Error e -> Lwt.return_error e
  | Ok number -> (
      let* userid = Db.Phone.userid number in
      match userid with
      | Some userid ->
          let* () = Session.connect userid in
          Current_user.allow_new_password ();
          Lwt.return_ok ()
      | None -> Lwt.return_error `Ownership
    )

let%rpc connect ~(keepmeloggedin : bool) ~(password : string) (number : string)
    : [`Login_ok | `Wrong_password | `No_such_user | `Password_not_set] Lwt.t =
  Lwt.catch
    (fun () ->
      let* userid = Db.User.verify_password_phone ~password ~number in
      let* () = Session.connect ~expire:(not keepmeloggedin) userid in
      Lwt.return `Login_ok
    )
    (function
      | Db.Empty_password | Db.Wrong_password -> Lwt.return `Wrong_password
      | Db.No_such_user -> Lwt.return `No_such_user
      | Db.Password_not_set -> Lwt.return `Password_not_set
      | exc -> Lwt.reraise exc
      )
