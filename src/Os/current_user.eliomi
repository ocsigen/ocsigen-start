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

(** This module provides functions and types to manage the current user. *)

(** On server side, this will work only if the current request in wrapped
    in {!Session.connected_wrapper}, or {!Session.connected_fun},
    etc.
    Otherwise, an exception is raised.
*)

type current_user = CU_idontknown | CU_notconnected | CU_user of Types.User.t

val get_current_user : unit -> Types.User.t
(** [get_current_user ()] returns the current user as a {!Types.User.t} type.
    If no user is connected, it fails with {!Session.Not_connected}. *)

val get_current_userid : unit -> Types.User.id
(** [get_current_userid ()] returns the ID of the current user.
    If no user is connected, it fails with {!Session.Not_connected}. *)

(** Instead of exception, the module [Opt] returns an option. *)
module Opt : sig
  val get_current_user : unit -> Types.User.t option
  (** [get_current_user ()] returns the current user as a [Types.User.t option]
      type. If no user is connected, [None] is returned. *)

  val get_current_userid : unit -> Types.User.id option
  (** [get_current_userid ()] returns the ID of the current user as an option.
      If no user is connected, [None] is returned. *)
end

val remove_email_from_user : string -> unit Lwt.t
(** [remove_email_from_user email] removes the email [email] of the current
    user.
    If no user is connected, it fails with {!Session.Not_connected}. If
    [email] is the main email of the current user, it fails with
    [Db.Main_email_removal_attempt]. Called from the client, both failures
    reach the caller as [Eliom.Client_value.Exception_on_server].
 *)

val update_main_email : string -> unit Lwt.t
(** [update_main_email email] sets the main email of the current user to
    [email].
    If no user is connected, it fails with {!Session.Not_connected}.
 *)

val update_language : string -> unit Lwt.t
(** [update_language language] updates the language of the current user.
    If no user is connected, it fails with {!Session.Not_connected}.
*)

val needs_current_password : unit -> bool Lwt.t
(** [needs_current_password ()] tells whether the current user must give their
    current password to choose a new one, or for another sensitive action like
    adding an email to their account. It is [false] if they have no password
    yet, or if they have just recovered their account by email or SMS (see
    [allow_new_password], server side).
    If no user is connected, it fails with {!Session.Not_connected}.
*)

[%%server.start]

val is_email_validated : string -> bool Lwt.t
(** [is_email_validated email] returns [true] if [email] is a valided email for
    the current user.
    If no user is connected, it fails with {!Session.Not_connected}.
    It returns [false] in all other cases.
 *)

val is_main_email : string -> bool Lwt.t
(** [is_main_email email] returns [true] if [email] is the main email of the current user. *)

val check_current_password :
  string option -> (unit, User.current_password_error) result Lwt.t
(** [check_current_password current_password] is [Ok ()] if [current_password] is
    the password of the current user, or if {!needs_current_password} is
    [false]. Otherwise, the error is [`Current_password_needed] (for [None]) or
    [`Wrong_password]. Use it before the sensitive actions of your application.
    If no user is connected, it fails with {!Session.Not_connected}.
*)

val update_password :
     ?keep_other_sessions:bool
  -> current_password:string option
  -> string
  -> (unit, [`Empty_password | User.current_password_error]) result Lwt.t
(** [update_password ~current_password password] changes the password of the
    current user, if [current_password] is the right one. It can be [None] when
    {!needs_current_password} is [false]: after the change, it is [true].
    The other sessions of the user are closed, unless [?keep_other_sessions] is
    [true].
    If no user is connected, it fails with {!Session.Not_connected}.
*)

val allow_new_password : ?duration:float -> unit -> unit
(** [allow_new_password ()] lets the user of the current session choose a new
    password without the current one, once, in the next [duration] seconds (15
    minutes by default). Until then, {!check_current_password} accepts their
    other sensitive actions too.
    {!Handlers.action_link_handler} calls it for a [`PasswordReset] link, and
    {!Connect_phone.confirm_code_recovery} after the code.
    Call it if you have your own way to recover an account, after
    {!Session.connect}, and only if the user has just proved who they are.
    Do not call it for the other action links: they only validate an email.
*)

[%%client.start]

val me : current_user ref
