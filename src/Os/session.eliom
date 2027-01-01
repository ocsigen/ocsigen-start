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

open Lwt.Syntax

let log_section = Logs.Src.create "os:session"
let user_indep_state_hierarchy = Eliom.Common.create_scope_hierarchy "userindep"
let user_indep_process_scope = `Client_process user_indep_state_hierarchy
let user_indep_session_scope = `Session user_indep_state_hierarchy

(* We make it possible to acces the user_indep scope from connected scope *)
let current_user_indep_session_state =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.default_session_scope None

let new_process_eref =
  Eliom.Reference.Volatile.eref ~scope:user_indep_process_scope true

let mk_action_queue name =
  let r = ref (fun _ -> Lwt.return_unit) in
  ( (fun f ->
      let oldf = !r in
      r :=
        fun arg ->
          let* () = oldf arg in
          f arg
    )
  , fun arg ->
      Logs.debug ~src:log_section (fun fmt ->
          fmt "%s" ("handling actions: " ^ name)
      );
      !r arg )

let on_connected_request, connected_request_action =
  mk_action_queue "connected request"

let on_unconnected_request, unconnected_request_action =
  mk_action_queue "unconnected request"

let on_open_session, open_session_action = mk_action_queue "open session"

let on_post_close_session, post_close_session_action =
  mk_action_queue "post close session"

let on_pre_close_session, pre_close_session_action =
  mk_action_queue "pre close session"

let on_request, request_action = mk_action_queue "request"
let on_denied_request, denied_request_action = mk_action_queue "denied request"
let on_start_process, start_process_action = mk_action_queue "start process"

let on_start_connected_process f =
  on_start_process (fun myid_o ->
      match myid_o with Some myid -> f myid | None -> Lwt.return_unit
  )

let on_start_unconnected_process f =
  on_start_process (fun myid_o ->
      match myid_o with Some _myid -> Lwt.return_unit | None -> f ()
  )

[%%shared
exception Not_connected
exception Permission_denied]

(* The service session joins the group too, so that services registered
   with the group scope are shared by all the sessions of the user, and
   closed by [disconnect_all]. *)
let join_service_group uid =
  Eliom.State.set_service_session_group
    ~scope:Eliom.Common.default_session_scope uid

let connect_volatile uid =
  join_service_group uid;
  Eliom.State.set_volatile_data_session_group
    ~scope:Eliom.Common.default_session_scope uid;
  let uid = Int64.of_string uid in
  Eliom.Reference.Volatile.set current_user_indep_session_state
    (Some
       (Eliom.State.Ext.current_volatile_data_state
          ~scope:user_indep_session_scope ()
       )
    );
  open_session_action uid

let connect_string uid =
  let* () =
    Eliom.State.set_persistent_data_session_group
      ~scope:Eliom.Common.default_session_scope uid
  in
  let* () = connect_volatile uid in
  let uid = Int64.of_string uid in
  start_process_action (Some uid)

let disconnect () =
  let* () = pre_close_session_action () in
  let* () = Eliom.State.discard ~scope:Eliom.Common.default_session_scope () in
  let* () = Eliom.State.discard ~scope:Eliom.Common.default_process_scope () in
  let* () = Eliom.State.discard ~scope:Eliom.Common.request_scope () in
  post_close_session_action ()

let connect ?(expire = false) userid =
  let* () = disconnect () in
  let* () =
    if expire
    then (
      let open Eliom.Common in
      let cookie_scope = (default_session_scope :> cookie_scope) in
      Eliom.State.set_service_cookie_exp_date ~cookie_scope None;
      Eliom.State.set_volatile_data_cookie_exp_date ~cookie_scope None;
      Eliom.State.set_persistent_data_cookie_exp_date ~cookie_scope None
    )
    else Lwt.return_unit
  in
  connect_string (Int64.to_string userid)

let set_warn_connection_change, warn_connection_changed =
  let r = ref (fun _ -> ()) in
  (fun f -> r := f), fun state -> !r state; Lwt.return_unit

(* For each kind of state, the group of the sessions of a user. The persistent
   one is the first one to close: otherwise, a request received meanwhile would
   find the persistent session, and open the volatile one again. *)
let session_groups userid =
  let group_name = Int64.to_string userid in
  [ Eliom.State.Ext.persistent_data_group_state
      ~scope:Eliom.Common.default_group_scope group_name
  ; Eliom.State.Ext.volatile_data_group_state
      ~scope:Eliom.Common.default_group_scope group_name
  ; Eliom.State.Ext.service_group_state ~scope:Eliom.Common.default_group_scope
      group_name
  ]

type any_session =
  ([`Session], [`Data | `Pers | `Service]) Eliom.State.Ext.state

(* The states of user_indep_session_scope of the browsers where the user is
   connected *)
let get_user_indep_states ?sitedata ?(keep : any_session list = []) userid =
  List.fold_left
    (fun acc state ->
      if List.mem (state :> any_session) keep
      then acc
      else
        Lwt.bind
          (Eliom.Reference.Ext.get state
             ( current_user_indep_session_state
               :> ( [< `Session_group | `Session | `Client_process]
                  , [< `Data | `Pers]
                  )
                  Eliom.State.Ext.state
                  option
                  Eliom.Reference.eref
             )
          )
          (function
            | None -> acc
            | Some s ->
                let* acc = acc in
                Lwt.return (s :: acc)
            )
    )
    Lwt.return_nil
    (Eliom.State.Ext.fold_volatile_sub_states ?sitedata
       ~state:
         (Eliom.State.Ext.volatile_data_group_state
            ~scope:Eliom.Common.default_group_scope (Int64.to_string userid)
         )
       (fun acc s -> s :: acc)
       []
    )

let close_sessions ?sitedata ?(keep : any_session list = []) userid =
  Lwt_list.iter_s
    (fun state ->
      Eliom.State.Ext.iter_sub_states ?sitedata ~state @@ fun state ->
      if List.mem state keep
      then Lwt.return_unit
      else Eliom.State.Ext.discard_state ?sitedata ~state ()
    )
    (session_groups userid)

let close_user_indep_states ?sitedata ~user_indep ui_states =
  let*
      (* Warn every client process that the session is closed: *)
      () =
    Lwt_list.iter_s
      (fun state ->
        Eliom.State.Ext.iter_sub_states ?sitedata ~state warn_connection_changed
      )
      ui_states
  in
  (* Closing user_indep states, if requested: *)
  if user_indep
  then
    Lwt_list.iter_s
      (fun state -> Eliom.State.Ext.discard_state ?sitedata ~state ())
      ui_states
  else Lwt.return_unit

let userid_of_group () =
  Option.bind
    (Eliom.State.get_volatile_data_session_group ())
    Int64.of_string_opt

let disconnect_all
    ?sitedata
    ?userid
    ?(user_indep = true)
    ?(forget = false)
    ?(with_restart = true)
    () =
  let close_my_sessions = userid = None in
  let* () =
    if close_my_sessions then pre_close_session_action () else Lwt.return_unit
  in
  let userid = if close_my_sessions then userid_of_group () else userid in
  match userid with
  | None -> Lwt.return_unit
  | Some userid ->
      (* We close the group only to forget the user, as it may contain user
         data. Otherwise, we close all sessions from group instead. *)
      let* ui_states = get_user_indep_states ?sitedata userid in
      let* () = close_sessions ?sitedata userid in
      let* () =
        if forget
        then
          Lwt_list.iter_s
            (fun state -> Eliom.State.Ext.discard_state ?sitedata ~state ())
            (session_groups userid)
        else Lwt.return_unit
      in
      let* () =
        if close_my_sessions
        then post_close_session_action ()
        else Lwt.return_unit
      in
      let* () = close_user_indep_states ?sitedata ~user_indep ui_states in
      let () =
        if with_restart then ignore [%client (Handlers.restart () : unit)]
      in
      Lwt.return_unit

let disconnect_others ?(user_indep = true) () =
  match userid_of_group () with
  | None -> Lwt.return_unit
  | Some userid ->
      let volatile = Eliom.State.Ext.current_volatile_data_state () in
      let service = Eliom.State.Ext.current_service_state () in
      let* persistent = Eliom.State.Ext.current_persistent_data_state () in
      let keep =
        [ (volatile :> any_session)
        ; (service :> any_session)
        ; (persistent :> any_session)
        ]
      in
      let* ui_states = get_user_indep_states ~keep userid in
      (* An older session of this browser has the same user_indep state *)
      let my_ui_state =
        Eliom.State.Ext.current_volatile_data_state
          ~scope:user_indep_session_scope ()
      in
      let ui_states = List.filter (fun s -> s <> my_ui_state) ui_states in
      let* () = close_sessions ~keep userid in
      close_user_indep_states ~user_indep ui_states

let check_allow_deny userid allow deny =
  let* b =
    match allow with
    | None -> Lwt.return_true (* By default allow all *)
    | Some l ->
        (* allow only users from one of the groups of list l *)
        Lwt_list.fold_left_s
          (fun b group ->
            let* b2 = Group.in_group ~userid ~group () in
            Lwt.return (b || b2)
          )
          false l
  in
  let* b =
    match deny with
    | None -> Lwt.return b (* By default deny nobody *)
    | Some l ->
        (* allow only users that are not
                     in one of the groups of list l *)
        Lwt_list.fold_left_s
          (fun b group ->
            let* b2 = Group.in_group ~userid ~group () in
            Lwt.return (b && not b2)
          )
          b l
  in
  if b
  then Lwt.return_unit
  else
    let* () = denied_request_action (Some userid) in
    Lwt.fail Permission_denied

(* Reads the persistent session of the browser again in the database: it may have
   been closed since the beginning of the request. *)
let persistent_session_is_open () =
  let* state = Eliom.State.Ext.current_persistent_data_state () in
  Lwt.catch
    (fun () ->
      let* _ = Eliom.State.Ext.get_persistent_cookie_info state in
      Lwt.return_true
    )
    (function Not_found -> Lwt.return_false | exn -> Lwt.reraise exn)

let get_session () =
  let uids = Eliom.State.get_volatile_data_session_group () in
  let get_uid uid =
    try Option.map Int64.of_string uid with Failure _ -> None
  in
  let* uid =
    match get_uid uids with
    | None -> (
        let* uids = Eliom.State.get_persistent_data_session_group () in
        match get_uid uids with
        | Some uid ->
            let*
                (* A persistent session exists, but the volatile session has gone.
            It may be due to a timeout or may be the server has been
            relaunched.
            We restart the volatile session silently
            (comme si de rien n'était, pom pom pom). *)
                () =
              connect_volatile (Int64.to_string uid)
            in
            (* After connect_volatile: if the persistent session is still
               open, the one who closes it will see the volatile one. *)
            let* is_open = persistent_session_is_open () in
            if is_open
            then Lwt.return_some uid
            else
              let* () = disconnect () in
              Lwt.return_none
        | None -> Lwt.return_none
      )
    | Some uid ->
        (* The service session may have left the group while the volatile
           data session stayed in it (other timeout or limit, services
           discarded): it joins the group again. *)
        if
          not
            (Option.equal String.equal
               (Eliom.State.get_service_session_group ())
               uids
            )
        then join_service_group (Int64.to_string uid);
        Lwt.return_some uid
  in
  (* Check if the user exists in the DB *)
  match uid with
  | None -> Lwt.return_none
  | Some uid ->
      Lwt.catch
        (fun () ->
          let* _user = User.user_of_userid uid in
          Lwt.return_some uid
        )
        (function
          | User.No_such_user ->
              let*
                  (* If session exists and no user in DB, close the session *)
                  () =
                disconnect ()
              in
              Lwt.return_none
          | exc -> Lwt.reraise exc
          )

(** The connection wrapper checks whether the user is connected,
    and calls the page generator accordingly.
    It is usually recommended to have both a connected and non-connected
    version of each page. By default, the non-connected version
    will display a connection form.

    If connected, [gen_wrapper connected non_connected gp pp]
    calls the [connected] function given as parameters,
    taking user id, GET parameters [gp] and POST parameters [pp].

    If not, it calls the [not_connected] function.

    If we are launching a new client side process,
    functions [on_start_process] is called,
    and also [on_start_connected_process] if connected.

    If [allow] or [deny] are present, it will check that the user belongs
    or not to these groups, and call function [deny_fun] otherwise.
    By default, it raises [Permission_denied].
*)
let%server gen_wrapper
    ~allow
    ~deny
    ?(force_unconnected = false)
    ?(deny_fun = fun _ -> Lwt.fail Permission_denied)
    connected
    not_connected
    gp
    pp =
  let new_process =
    (not force_unconnected) && Eliom.Reference.Volatile.get new_process_eref
  in
  let* uid = if force_unconnected then Lwt.return_none else get_session () in
  let* () = request_action uid in
  let* () =
    if new_process
    then (
      Eliom.Reference.Volatile.set new_process_eref false;
      start_process_action uid
    )
    else Lwt.return_unit
  in
  match uid with
  | None ->
      if allow = None
      then
        let* () = unconnected_request_action () in
        not_connected gp pp
      else
        let* () = denied_request_action None in
        deny_fun None
  | Some id ->
      Lwt.catch
        (fun () ->
          let* () = check_allow_deny id allow deny in
          let* () = connected_request_action id in
          connected id gp pp
        )
        (function Permission_denied -> deny_fun uid | exc -> Lwt.reraise exc)

let%client get_current_userid_o = ref (fun () -> assert false)

(* On client-side, we do no security check.
   They are done by the server. *)
let%client gen_wrapper
    ~allow:_
    ~deny:_
    ?(force_unconnected = false)
    ?deny_fun:_
    connected
    not_connected
    gp
    pp =
  let myid_o = if force_unconnected then None else !get_current_userid_o () in
  match myid_o with
  | None -> not_connected gp pp
  | Some myid -> connected myid gp pp

let%shared connected_fun ?allow ?deny ?deny_fun f gp pp =
  gen_wrapper ~allow ~deny ?deny_fun f (fun _ _ -> Lwt.fail Not_connected) gp pp

let%shared connected_rpc ?allow ?deny ?deny_fun f pp =
  gen_wrapper ~allow ~deny ?deny_fun
    (fun myid _ p -> f myid p)
    (fun _ _ -> Lwt.fail Not_connected)
    () pp

let%shared connected_wrapper ?allow ?deny ?deny_fun ?force_unconnected f pp =
  gen_wrapper ?force_unconnected ~allow ~deny ?deny_fun
    (fun _myid _ p -> f p)
    (fun _ p -> f p)
    () pp

[%%shared
module Opt = struct
  let connected_fun ?allow ?deny ?deny_fun ?force_unconnected f gp pp =
    gen_wrapper ?force_unconnected ~allow ~deny ?deny_fun
      (fun myid gp pp -> f (Some myid) gp pp)
      (fun gp pp -> f None gp pp)
      gp pp

  let connected_rpc ?allow ?deny ?deny_fun ?force_unconnected f pp =
    gen_wrapper ?force_unconnected ~allow ~deny ?deny_fun
      (fun myid _ p -> f (Some myid) p)
      (fun _ p -> f None p)
      () pp
end]

let%client disconnect =
  ~%(Eliom.Client.server_function ~name:"Session.disconnect" [%json: unit]
       (connected_wrapper disconnect)
    )

let%client disconnect_all ?(user_indep = true) () =
  ~%(Eliom.Client.server_function ~name:"Session.disconnect_all" [%json: bool]
       (connected_wrapper (fun user_indep -> disconnect_all ~user_indep ()))
    )
    user_indep
