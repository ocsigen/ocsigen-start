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

[%%shared
type id = Types.User.id [@@deriving json]

type t = Types.User.t =
  { userid : id
  ; fn : string
  ; ln : string
  ; avatar : string option
  ; language : string option
  }
[@@deriving json]]

type%shared current_password_error = [`Current_password_needed | `Wrong_password]

type%shared password_error =
  [`Passwords_do_not_match | `Empty_password | current_password_error]

type%shared add_email_error = [`Email_already_exists | current_password_error]

[%%server
exception Already_exists of Types.User.id
exception No_such_user]

let%server wrong_password =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.request_scope false

let%server no_such_user =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.request_scope false

let%server account_not_activated =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.request_scope false

let%server user_already_exists =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.request_scope false

let%server user_does_not_exist =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.request_scope false

let%server user_already_preregistered =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.request_scope false

let%server action_link_key_outdated =
  Eliom.Reference.Volatile.eref ~scope:Eliom.Common.request_scope false

(** Create a user of type [t] using db information. *)
let create_user_from_db0 (userid, fn, ln, avatar, pwdset, language) =
  {userid; fn; ln; avatar; language}, pwdset

let create_user_from_db d = fst (create_user_from_db0 d)

(** Getters functions. *)
let%shared userid_of_user (u : Types.User.t) = u.userid

let%shared firstname_of_user u = u.fn
let%shared lastname_of_user u = u.ln
let%shared avatar_of_user u = u.avatar
let%shared language_of_user u = u.language

let%shared avatar_uri_of_avatar ?absolute_path avatar =
  Eliom.Content.Html.F.make_uri ?absolute_path
    ~service:(Eliom.Service.static_dir ())
    ["avatars"; avatar]

let%shared avatar_uri_of_user ?absolute_path user =
  Option.map (avatar_uri_of_avatar ?absolute_path) (avatar_of_user user)

let%shared fullname_of_user user =
  String.concat " " [firstname_of_user user; lastname_of_user user]

let%shared is_complete user =
  not (firstname_of_user user = "" || lastname_of_user user = "")

let emails_of_user user = Db.User.emails_of_userid (userid_of_user user)
let email_of_user user = Db.User.email_of_userid (userid_of_user user)

include Db.User

(* Using cache tools to prevent multiple same database queries
   during the request. *)
module MCache = Request_cache.Make (struct
  type key = Types.User.id
  type value = Types.User.t * bool

  let compare = compare

  let get key =
    Lwt.catch
      (fun () ->
        let* g = Db.User.user_of_userid key in
        Lwt.return (create_user_from_db0 g)
      )
      (function
        | Db.No_such_resource -> Lwt.fail No_such_user | exc -> Lwt.reraise exc
        )
end)

(* Overwrite the function [user_of_userid] of [Db.User] and use
   the [get] function of the cache module. *)
let user_of_userid userid =
  let* u, _ = MCache.get userid in
  Lwt.return u

let password_set userid =
  let* _, s = MCache.get userid in
  Lwt.return s

(* -----------------------------------------------------------------

   All the following functions are only helpers/wrappers around db
   functions ones. They generally use the type [t] of the module
   and get rid of the part of picking each field of the record [t].
*)

(** Create new user. May raise [Already_exists] *)
let create ?password ?avatar ?language ?email ~firstname ~lastname () =
  let password = match password with Some "" -> None | _ -> password in
  let really_create () =
    let* userid =
      Db.User.create ~firstname ~lastname ?password ?avatar ?language ?email ()
    in
    user_of_userid userid
  in
  match email with
  | Some email ->
      Lwt.catch
        (fun () ->
          let* userid = Db.User.userid_of_email email in
          Lwt.fail (Already_exists userid)
        )
        (function
          | Db.No_such_resource -> really_create () | exc -> Lwt.reraise exc
          )
  | None -> really_create ()

(* Overwrites the function [update] of [Db.User]
   to reset the cache *)
let update ?password ?avatar ?language ~firstname ~lastname userid =
  let* () =
    Db.User.update ?password ?avatar ?language ~firstname ~lastname userid
  in
  MCache.reset userid; Lwt.return_unit

let update' ?password user =
  update ?password ?avatar:(avatar_of_user user)
    ?language:(language_of_user user) ~firstname:(firstname_of_user user)
    ~lastname:(lastname_of_user user) (userid_of_user user)

let update_password ~userid ~password =
  let* () = Db.User.update_password ~userid ~password in
  MCache.reset userid; Lwt.return_unit

let update_language ~userid ~language =
  let* () = Db.User.update_language ~userid ~language in
  MCache.reset userid; Lwt.return_unit

let update_avatar ~userid ~avatar =
  let* () = Db.User.update_avatar ~userid ~avatar in
  MCache.reset userid; Lwt.return_unit

let delete ?before userid =
  let* found = Db.User.delete ?before userid in
  MCache.reset userid;
  if found then Lwt.return_unit else Lwt.fail No_such_user

let get_language userid = Db.User.get_language userid

let get_users ?pattern () =
  let* users = Db.User.get_users ?pattern () in
  Lwt.return (List.map create_user_from_db users)

let set_pwd_crypt_fun a = Db.pwd_crypt_ref := a
let is_email_validated ~userid ~email = Db.User.is_email_validated userid email
let is_main_email ~userid ~email = Db.User.is_main_email ~email ~userid
