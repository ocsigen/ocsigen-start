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

[%%shared.start]

(** This module contains pre-defined handlers for connect, disconnect, sign up,
    add a new email, etc. Each handler has a corresponding service in
    {!Services}.
 *)

val connect_handler : unit -> (string * string) * bool -> unit Lwt.t
(** [connect_handler () ((login, password), keepMeLoggedIn)] connects the user
    with [login] and [password] and keeps the user logged in between different
    session if [keepMeLoggedIn] is set to [true]. *)

val disconnect_handler : ?main_page:bool -> unit -> unit -> unit Lwt.t
(** [disconnect_handler ?main_page () ()] disconnects the current user. *)

val sign_up_handler : unit -> string -> unit Lwt.t
(** [sign_up_handler () email] signes up an user with email [email]. *)

val add_email_handler :
  unit -> string * string option -> (unit, User.add_email_error) result Lwt.t
(** [add_email_handler () (email, current_password)] adds a new e-mail address
    for the current user and sends an activation link, valid for 24 hours. This
    link does not connect the user.
    [current_password] can be [None] if {!Current_user.needs_current_password}
    is [false].
    If no user is connected, it fails with {!Session.Not_connected}.
*)

val set_password_handler :
     unit
  -> string option * (string * string)
  -> (unit, User.password_error) result Lwt.t
(** [set_password_handler () (current_password, (password, confirmation))]
    changes the password of the current user. [current_password] can be [None] if
    {!Current_user.needs_current_password} is [false]. Otherwise it must be the
    right one.
    The other sessions of the user are closed. To keep them, write your own
    handler with [Current_user.update_password] (server side).
    If no user is connected, it fails with {!Session.Not_connected}. *)

val set_personal_data_handler :
  unit -> (string * string) * (string * string) -> unit Lwt.t
(** [set_personal_data_handler () ((firstname, lastname), (password,
    confirmation))] sets the name and the password of the current user, for
    example when they have just activated their account. If they already have a
    password, [password] must be this one, unless they are recovering their
    account (see {!Current_user.needs_current_password}).
    If the data is wrong, it is put in [Msg.wrong_pdata] (server side).
    If no user is connected, it fails with {!Session.Not_connected}. *)

exception Custom_action_link of Types.Action_link_key.info * bool
(** Exception raised when something went wrong with an action link key. The
    action link key is given as parameter as a type
    {!Types.Action_link_key.info}.
 *)

(* If true, the link corresponds to a phantom user
              (user who never created its account).
              In that case, you probably want to display a sign-up form,
              and in the other case a login form. *)

exception Account_already_activated_unconnected of Types.Action_link_key.info
(** Exception raised when an account has been already activated and no user is
    connected.
 *)

exception Invalid_action_key of Types.Action_link_key.info
(** Exception raised when the key is oudated. *)

exception No_such_resource
(** Exception raised when the requested resource is not available. *)

[%%shared.start]

val action_link_handler :
     int64 option
  -> string
  -> unit
  -> 'a Eliom.Registration.application_content Eliom.Registration.kind Lwt.t
(** [action_link_handler userid_o activation_key ()] is the handler for
    activation keys.

    Depending on the error, {!No_such_resource}, {!Custom_action_link},
    {!Invalid_action_key} or {!Account_already_activated_unconnected} can be
    raised.
 *)

val confirm_code_signup_handler :
  unit -> string * (string * (string * string)) -> unit Lwt.t
(** [confirm_code_signup_handler () (first_name, (last_name, (pass,
    number)))] sends a verification code to [number], displays a popup
    for confirming the code, and creates the account if all goes
    well.

    This handler and the next two choose the next page themselves. Register
    them with [Eliom.Registration.Action.register ~options:`NoReload]:
    otherwise, the page is loaded again, which hides their messages. *)

val confirm_code_extra_handler : unit -> string * string option -> unit Lwt.t
(** [confirm_code_extra_handler () (number, current_password)] is like
    [confirm_code_signup_handler] but for adding an additional number to
    the account. The new phone is added to the account, if [current_password] is
    right, or not needed (see {!Current_user.needs_current_password}). *)

val confirm_code_recovery_handler : unit -> string -> unit Lwt.t
(** [confirm_code_recovery_handler () number] is like
    [confirm_code_signup_handler] but for recovering a lost
    password. The user is redirected to the settings page for setting
    a new password. *)

[%%server.start]

val forgot_password_handler :
     ( unit
     , unit
     , Eliom.Service.get
     , Eliom.Service.att
     , _
     , Eliom.Service.non_ext
     , _
     , _
     , unit
     , unit
     , 'c
     )
     Eliom.Service.t
  -> unit
  -> string
  -> unit Lwt.t
(** [forgot_password_handler service () email] creates and sends an action link
    to [email] if the user forgot his password and redirects to [service].
    If [email] doesn't correspond to any user, {!User.user_does_not_exist}
    is set to [true] and {!Msg.msg} is called with the level [`Err].
 *)

val preregister_handler : unit -> string -> unit Lwt.t
(** [preregister_handler () email] preregisters the email [email]. *)

[%%client.start]

val restart : ?url:string -> unit -> unit
(** [restart ?url ()] restarts the client and redirects to the url [url]. *)
