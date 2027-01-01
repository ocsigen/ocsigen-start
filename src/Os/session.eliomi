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

(** Connection and disconnection of users,
    restrict access to services or server functions,
    define actions to be executed at some points of the session. *)

val on_start_process : (Types.User.id option -> unit Lwt.t) -> unit
(** Call this to add an action to be done on server side
    when the process starts *)

val on_start_connected_process : (Types.User.id -> unit Lwt.t) -> unit
(** Call this to add an action to be done
    when the process starts in connected mode, or when the user logs in *)

val on_start_unconnected_process : (unit -> unit Lwt.t) -> unit
(** Call this to add an action to be done on server side
    when the process starts but only when not in connected mode *)

val on_connected_request : (Types.User.id -> unit Lwt.t) -> unit
(** Call this to add an action to be done at each connected request.
    The function takes the user id as parameter. *)

val on_unconnected_request : (unit -> unit Lwt.t) -> unit
(** Call this to add an action to be done at each unconnected request. *)

val on_open_session : (Types.User.id -> unit Lwt.t) -> unit
(** Call this to add an action to be done just after opening a session
    The function takes the user id as parameter. *)

val on_pre_close_session : (unit -> unit Lwt.t) -> unit
(** Call this to add an action to be done just before closing the session *)

val on_post_close_session : (unit -> unit Lwt.t) -> unit
(** Call this to add an action to be done just after closing the session *)

val on_request : (Types.User.id option -> unit Lwt.t) -> unit
(** Call this to add an action to be done just before handling a request *)

val on_denied_request : (Types.User.id option -> unit Lwt.t) -> unit
(** Call this to add an action to be done just for each denied request.
    The function takes the user id as parameter, if some user is connected. *)

(** Scopes that are independent from user connection.
    Use this scopes for example when you want to store
    server side data for one browser or tab, but not user dependent.
    (Remains when user logs out). *)

val user_indep_state_hierarchy : Eliom.Common.scope_hierarchy
val user_indep_process_scope : [> Eliom.Common.client_process_scope]
val user_indep_session_scope : [> Eliom.Common.session_scope]

[%%shared.start]

exception Not_connected
exception Permission_denied

[%%server.start]

val connect : ?expire:bool -> Types.User.id -> unit Lwt.t
(** Close current session (if any) by calling disconnect,
    then open a new session for a user by setting a session group for the browser
    which initiated the current request.
    Ocsigen-start puts the persistent data session, the volatile data
    session and the service session in the group of the user, so that
    states and services with scope [Eliom.Common.default_group_scope]
    are shared by all the sessions of the user.
    The volatile groups (data and service) are recreated from the
    persistent group if absent, and the service session joins the group
    again if it has left it, in the requests that go through the
    connection wrappers ({!connected_fun} and the others).
    By default, the connection does not expire; by setting the optional
    argument [expire] to true, the session will expire when the browser
    exits.
*)

val disconnect_all :
     ?sitedata:Eliom.Common.sitedata
  -> ?userid:Types.User.id
  -> ?user_indep:bool
  -> ?forget:bool
  -> ?with_restart:bool
  -> unit
  -> unit Lwt.t
(** Close all sessions of current user (or [userid] if present).
    If [?user_indep] is [true]
    (default), will also affect [user_indep_session_scope].
    If [?forget] is [true] ([false] by default), will also discard the data
    of scope [Eliom.Common.default_group_scope], like the tips already seen.
    If [?with_restart] is [true]
    (default), will also restart the client.
    If you do not call the function during
    a request or during the initialisation phase of the Eliom module:

    - [?userid] must not be [None]
    - [?with_restart] must be [false]
    - you must provide the extra parameter [?sitedata],
      that you can get by calling [Eliom.Request_info.get_sitedata]
      during the initialisation phase of the Eliom module.
*)

val disconnect_others : ?user_indep:bool -> unit -> unit Lwt.t
(** Close all the sessions of the current user, except the one of the current
    request. Call it for example when the password has changed.
    If [?user_indep] is [true] (default), will also affect
    [user_indep_session_scope] in the other browsers.
    The actions registered with [on_pre_close_session] and
    [on_post_close_session] are not executed: they are for the session of the
    current request.
*)

[%%client.start]

val disconnect_all : ?user_indep:bool -> unit -> unit Lwt.t
(** Close all sessions of current user.
    If [?user_indep] is [true] (default),
    will also affect [user_indep_session_scope].
*)

[%%shared.start]

val disconnect : unit -> unit Lwt.t
(** Close a session by discarding server side states for current browser
    (session and session group), current client process (tab) and current
    request.
    Only default Eliom scopes are affected, but not user independent scopes.
    The actions registered on the server with [on_pre_close_session]
    are executed just before the session is closed, and those registered
    with [on_post_close_session] just after.
*)

val connected_fun :
     ?allow:Types.Group.t list
  -> ?deny:Types.Group.t list
  -> ?deny_fun:(Types.User.id option -> 'c Lwt.t)
  -> (Types.User.id -> 'a -> 'b -> 'c Lwt.t)
  -> 'a
  -> 'b
  -> 'c Lwt.t
(** Wrapper for service handlers that fetches automatically connection
    information.
    Register [(connected_fun f)] as handler for your services,
    where [f] is a function taking user id, GET parameters and POST parameters.
    If no user is connected, the service will fail by raising [Not_connected].
    Otherwise it calls function [f].
    To provide another behaviour in case the user is not connected,
    have a look at {!Opt.connected_fun} or module {!Page}.

    Arguments [?allow] and [?deny] make possible to restrict access to some
    user groups. If access is denied, function [?deny_fun] will be called.
    By default, it raises {!Permission_denied}.

    When called on client side, no security check is done.

    Use only one connection wrapper for each request!
*)

val connected_rpc :
     ?allow:Types.Group.t list
  -> ?deny:Types.Group.t list
  -> ?deny_fun:(Types.User.id option -> 'b Lwt.t)
  -> (Types.User.id -> 'a -> 'b Lwt.t)
  -> 'a
  -> 'b Lwt.t
(** Wrapper for server functions (see {!connected_fun}). *)

val connected_wrapper :
     ?allow:Types.Group.t list
  -> ?deny:Types.Group.t list
  -> ?deny_fun:(Types.User.id option -> 'b Lwt.t)
  -> ?force_unconnected:bool
  -> ('a -> 'b Lwt.t)
  -> 'a
  -> 'b Lwt.t
(** Wrapper for server functions when you do not need userid
    (see {!connected_fun}).
    It is recommended to use this wrapper for all your server functions!

    If optional argument [force_unconnected] is [true],
    it will not try to find session information, and behave as if user were
    not connected (default is [false]). This allows to use functions
    from module {!Current_user} in functions outside application
    without failing. *)

module Opt : sig
  val connected_fun :
       ?allow:Types.Group.t list
    -> ?deny:Types.Group.t list
    -> ?deny_fun:(Types.User.id option -> 'c Lwt.t)
    -> ?force_unconnected:bool
    -> (Types.User.id option -> 'a -> 'b -> 'c Lwt.t)
    -> 'a
    -> 'b
    -> 'c Lwt.t
  (** Same as {!Session.connected_fun} but instead of failing in case the
      user is not connected, the function given as parameter takes an
      [Types.User.id option] for user id.
      For [force_unconnected], see {!connected_wrapper}.
  *)

  val connected_rpc :
       ?allow:Types.Group.t list
    -> ?deny:Types.Group.t list
    -> ?deny_fun:(Types.User.id option -> 'b Lwt.t)
    -> ?force_unconnected:bool
    -> (Types.User.id option -> 'a -> 'b Lwt.t)
    -> 'a
    -> 'b Lwt.t
  (** Same as {!Session.connected_rpc} but instead of failing in case the
      user is not connected, the function given as parameter takes an
      [Types.User.id option] for user id.
      For [force_unconnected], see {!connected_wrapper}.
  *)
end

(**/**)

[%%client.start]

val get_current_userid_o : (unit -> Types.User.id option) ref
(** internal. Do not use *)

[%%server.start]

val set_warn_connection_change :
  (([`Session], [`Data]) Eliom.State.Ext.state -> unit) -> unit
