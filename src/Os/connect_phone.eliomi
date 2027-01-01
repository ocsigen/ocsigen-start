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

[%%shared.start]

type sms_error_core = [`Unknown | `Send | `Limit | `Invalid_number]
(** To be used for signalling errors with SMS transmission. [`Limit]: too many
    SMS were sent to this number today. *)

type code_error = [`Wrong_code | `No_code | `Ownership]
(** Why a code is refused:
    - [`Wrong_code]: this is not the code, the user can try again.
    - [`No_code]: no code is expected (any more). It was wrong too many times,
      it has expired, it has already been used, or none was sent. The user must
      ask for a new one.
    - [`Ownership]: this is the code, but meanwhile another user has taken the
      number or, for a recovery, the number no longer belongs to a user. *)

[%%server.start]

val set_send_sms_handler :
  (number:string -> string -> (unit, sms_error_core) result Lwt.t) -> unit
(** [set_send_sms_handler f] registers [f] as the function to be
    called to send SMS messages. Used to send the codes that confirm a phone
    number.

    These codes have 6 digits. A code works once, for 10 minutes, in the client
    process that asked for it. After 3 wrong codes, it is cancelled. At most 10
    codes a day can be asked for a number, by all the visitors together, even
    when [f] returns an error. So a visitor can use them all, and the owner of
    the number has to wait for the next day to recover their account by SMS:
    your application can also limit what each visitor asks for. *)

val confirm_code_signup_no_connect :
     first_name:string
  -> last_name:string
  -> code:string
  -> password:string
  -> unit
  -> (Types.User.id, code_error) result Lwt.t
(** Confirm validation code and create corresponding user. *)

val confirm_code : Types.User.id -> string -> (unit, code_error) result Lwt.t
(** Confirm validation code and add extra phone to account of the given
    user. It does not check their password: call
    {!Current_user.check_current_password} before. *)

[%%shared.start]

type sms_error = [`Ownership | sms_error_core]

val request_code : string -> (unit, sms_error) result Lwt.t
(** Send a validation code for a new phone number (corresponds to
    [confirm_code_signup]). *)

val request_code_extra :
     current_password:string option
  -> string
  -> (unit, [sms_error | User.current_password_error]) result Lwt.t
(** Same as {!request_code}, to add a phone number to the account of the
    currently connected user (corresponds to [confirm_code_extra]). The password
    is checked with {!Current_user.check_current_password}. *)

val request_recovery_code : string -> (unit, sms_error) result Lwt.t
(** Send a validation code for recovering an existing address. *)

val confirm_code_extra :
     current_password:string option
  -> string
  -> (unit, [code_error | User.current_password_error]) result Lwt.t
(** Confirm validation code and add extra phone to account of the currently
    connected user. The password is checked again. *)

val confirm_code_signup :
     first_name:string
  -> last_name:string
  -> code:string
  -> password:string
  -> unit
  -> (unit, code_error) result Lwt.t
(** Confirm validation code and complete sign-up with the phone
    number. *)

val confirm_code_recovery : string -> (unit, code_error) result Lwt.t
(** Confirm validation code and recover account. We redirect to the
    settings page for setting a new password: the current one is not needed (see
    {!Current_user.needs_current_password}). *)

val connect :
     keepmeloggedin:bool
  -> password:string
  -> string
  -> [`Login_ok | `No_such_user | `Wrong_password | `Password_not_set] Lwt.t
