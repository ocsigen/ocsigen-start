# Module `Os.User`

This module provides functions and types about users.

```ocaml
type id = Types.User.id
```
Type alias to [`Types.User.id`](./Os-Types-User.md#type-id) to allow to use `User.id`.

```ocaml
val id_of_json : Deriving_Json_lexer.lexbuf -> id
```
```ocaml
val id_to_json : Buffer.t -> id -> unit
```
```ocaml
val id_json : id Deriving_Json.t
```
```ocaml
type t = Types.User.t = {
  userid : id;
  fn : string;
  ln : string;
  avatar : string option;
  language : string option;
}
```
Type alias to [`Types.User.t`](./Os-Types-User.md#type-t) to allow to use `User.t`.

```ocaml
val of_json : Deriving_Json_lexer.lexbuf -> t
```
```ocaml
val to_json : Buffer.t -> t -> unit
```
```ocaml
val json : t Deriving_Json.t
```
```ocaml
type current_password_error = [ 
  | `Current_password_needed
  | `Wrong_password
 ]
```
Why a sensitive action is refused: the current password is not given (see [`Current_user.needs_current_password`](./Os-Current_user.md#val-needs_current_password)), or not the right one

```ocaml
type password_error = [ 
  | `Passwords_do_not_match
  | `Empty_password
  | current_password_error
 ]
```
Why a password has not been changed. ``Passwords_do_not_match` means that the confirmation is not the same.

```ocaml
type add_email_error = [ 
  | `Email_already_exists
  | current_password_error
 ]
```
Why an email has not been added to an account

```ocaml
exception Already_exists of Types.User.id
```
Exception used if an user already exists. The parameter is the userid of the existing user.

```ocaml
exception No_such_user
```
Exception used if an user doesn't exist.

```ocaml
val password_set : Types.User.id -> bool Lwt.t
```
`password_set userid` returns `true` if the user with ID `userid` has set a password. Else `false`.

```ocaml
val wrong_password : bool Eliom.Reference.Volatile.eref
```
Reference used to remember if a wrong password has been already typed.

```ocaml
val no_such_user : bool Eliom.Reference.Volatile.eref
```
Reference used to remember if a wrong user has already been typed.

```ocaml
val account_not_activated : bool Eliom.Reference.Volatile.eref
```
Reference used to remember if the account is activated.

```ocaml
val user_already_exists : bool Eliom.Reference.Volatile.eref
```
Reference used to remember if the user already exists.

```ocaml
val user_does_not_exist : bool Eliom.Reference.Volatile.eref
```
Reference used to remember if the user exists.

```ocaml
val user_already_preregistered : bool Eliom.Reference.Volatile.eref
```
Reference used to remember if the user is already preregistered.

```ocaml
val action_link_key_outdated : bool Eliom.Reference.Volatile.eref
```
Reference used to remember if an action link key is outdated.

```ocaml
val userid_of_user : Types.User.t -> Types.User.id
```
`userid_of_user user` returns the userid of the user `user`.

```ocaml
val firstname_of_user : Types.User.t -> string
```
`firstname_of_user user` returns the first name of the user `user`

```ocaml
val lastname_of_user : Types.User.t -> string
```
`lastname_of_user user` returns the last name of the user `user`

```ocaml
val avatar_of_user : Types.User.t -> string option
```
`avatar_of_user user` returns the avatar of the user `user` as `Some avatar_uri`. It returns `None` if the user `user` has no avatar.

```ocaml
val avatar_uri_of_avatar : 
  ?absolute_path:bool ->
  string ->
  Eliom.Content.Xml.uri
```
`avatar_uri_of_avatar ?absolute_path avatar` returns the URI (absolute or relative) depending on the value of `absolute_path`) of the avatar `avatar`.

```ocaml
val avatar_uri_of_user : 
  ?absolute_path:bool ->
  Types.User.t ->
  Eliom.Content.Xml.uri option
```
`avatar_uri_of_user user` returns the avatar URI (absolute or relative) depending on the value of `absolute_path`) of the avatar of the user `user`. It returns `None` is the user `user` has no avatar.

```ocaml
val language_of_user : Types.User.t -> string option
```
`language_of_user user` returns the language of the user `user`

```ocaml
val fullname_of_user : Types.User.t -> string
```
Retrieve the full name of user (which is the concatenation of the first name and last name).

```ocaml
val is_complete : Types.User.t -> bool
```
`is_complete user` returns `true` if the first name and the last name of `user` have been filled in.

```ocaml
val add_actionlinkkey : 
  ?autoconnect:bool ->
  ?action:[ `AccountActivation | `PasswordReset | `Custom of string ] ->
  ?data:string ->
  ?validity:int64 ->
  ?expiry:CalendarLib.Calendar.t ->
  act_key:string ->
  userid:Types.User.id ->
  email:string ->
  unit ->
  unit Lwt.t
```
`add_actionlinkkey ?autoconnect ?action ?data ?validity ?expiry ~act_key ~userid ~email ()` adds the action key in the database.

```ocaml
val verify_password : email:string -> password:string -> Types.User.id Lwt.t
```
`verify_password ~email ~password` returns the userid if user with email `email` is registered with the password `password`. If the password is wrong, it fails with exception [`Db.Wrong_password`](./Os-Db.md#exception-Wrong_password). If user exists but account is not validated, it fails with exception [`Db.Account_not_activated`](./Os-Db.md#exception-Account_not_activated). If user has no password, it fails with exception [`Db.Password_not_set`](./Os-Db.md#exception-Password_not_set). If user is not found, it fails with exception [`Db.No_such_user`](./Os-Db.md#exception-No_such_user). If password is empty, it fails with exception [`Db.Empty_password`](./Os-Db.md#exception-Empty_password).

```ocaml
val verify_password_userid : 
  userid:Types.User.id ->
  password:string ->
  unit Lwt.t
```
`verify_password_userid ~userid ~password` returns if `password` is the password of the user with ID `userid`. It works for all the users, even without any email or phone number. If the password is wrong, it fails with exception [`Db.Wrong_password`](./Os-Db.md#exception-Wrong_password). If user has no password, it fails with exception [`Db.Password_not_set`](./Os-Db.md#exception-Password_not_set). If user is not found, it fails with exception [`Db.No_such_user`](./Os-Db.md#exception-No_such_user). If password is empty, it fails with exception [`Db.Empty_password`](./Os-Db.md#exception-Empty_password).

```ocaml
val user_of_userid : Types.User.id -> Types.User.t Lwt.t
```
`user_of_userid userid` returns the information about the user with ID `userid`.

```ocaml
val get_actionlinkkey_info : string -> Types.Action_link_key.info Lwt.t
```
Retrieve the data corresponding to an action link key, each call decrements the validity of the key by `1` if it exists and `validity > 0` (it remains at `0` if it's already `0`). It is up to you to adapt the actions according to the value of validity\! Raises [`Db.No_such_resource`](./Os-Db.md#exception-No_such_resource) if the action link key is not found.

```ocaml
val userid_of_email : string -> Types.User.id Lwt.t
```
`userid_of_email email` returns the userid of the user with email `email`. It raises the exception [`Db.No_such_resource`](./Os-Db.md#exception-No_such_resource) if the email `email` is not used.

```ocaml
val emails_of_userid : Types.User.id -> string list Lwt.t
```
`emails_of_userid userid` returns the emails list of user with ID `userid`.

```ocaml
val email_of_userid : Types.User.id -> string option Lwt.t
```
`email_of_userid userid` returns the main email of user with ID `userid`.

```ocaml
val emails_of_user : Types.User.t -> string list Lwt.t
```
`emails_of_user user` returns the emails list of user `user`.

```ocaml
val email_of_user : Types.User.t -> string option Lwt.t
```
`email_of_user user` returns the main email of user `user`.

```ocaml
val get_language : Types.User.id -> string option Lwt.t
```
`get_language userid` returns the language of the user with ID `userid`. The language is retrieved from the database.

```ocaml
val get_users : ?pattern:string -> unit -> Types.User.t list Lwt.t
```
`get_users ?pattern ()` gets users who match the `pattern` (useful for completion).

```ocaml
val create : 
  ?password:string ->
  ?avatar:string ->
  ?language:string ->
  ?email:string ->
  firstname:string ->
  lastname:string ->
  unit ->
  Types.User.t Lwt.t
```
`create ?password ?avatar ?language ~firstname ~lastname email` creates a new user with the given information. An email, the first name and the last name are mandatory.

```ocaml
val update : 
  ?password:string ->
  ?avatar:string ->
  ?language:string ->
  firstname:string ->
  lastname:string ->
  Types.User.id ->
  unit Lwt.t
```
`update ?password ?avatar ?language ~firstname ~lastname userid` update the given information of the user with ID `userid`. Only given information are updated. To change the password of the current user, prefer [`Current_user.update_password`](./Os-Current_user.md#val-update_password): here, nothing is checked, and the sessions stay open.

```ocaml
val update' : ?password:string -> Types.User.t -> unit Lwt.t
```
Another version of [`update`](./#val-update) using a type [`Types.User.t`](./Os-Types-User.md#type-t) instead of label.

```ocaml
val update_password : userid:Types.User.id -> password:string -> unit Lwt.t
```
`update_password ~userid ~password` updates the password only. `password` must not be hashed: it is done by the function `f_crypt` of the tuple [`Db.pwd_crypt_ref`](./Os-Db.md#val-pwd_crypt_ref). For the current user, prefer [`Current_user.update_password`](./Os-Current_user.md#val-update_password): here, nothing is checked, and the sessions stay open.

```ocaml
val update_avatar : userid:Types.User.id -> avatar:string -> unit Lwt.t
```
`update_avatar ~userid ~avatar` updates the avatar of the user with ID `userid`.

```ocaml
val update_language : userid:Types.User.id -> language:string -> unit Lwt.t
```
`update_language ~userid ~language` updates the language of the user with ID `userid`.

```ocaml
val delete : 
  ?before:(Db.PGOCaml.pa_pg_data Db.PGOCaml.t -> unit Lwt.t) ->
  Types.User.id ->
  unit Lwt.t
```
`delete userid` deletes the user, with their emails, phone numbers, activation links and memberships. What happens to the rows of the application that reference `ocsigen_start.users` depends on its tables: they are deleted if the foreign key says `ON DELETE CASCADE`. By default, they prevent the deletion, which fails with `Db.PGOCaml.PostgreSQL_Error` and deletes nothing. It is the same if the database has the tables of an older version of `ocsigen_start.sql`. If there is no such user, it fails with [`No_such_user`](./#exception-No_such_user).

`before` is executed just before, in the same transaction, for example to archive what the law requires to keep. It must write with the connection that it receives: on another one, a change that concerns the user would wait for the end of the transaction, for ever. By default, it does nothing. If it fails, nothing is deleted.

Afterwards, close the sessions of the user and discard their data, which are not in these tables: `Session.disconnect_all ~forget:true ()` if they delete their own account, or `Session.disconnect_all ~userid ~forget:true ~with_restart:false ()` if somebody else does. Do it only then, for the user to stay connected if the deletion fails. The image of the avatar is not deleted.

```ocaml
val is_registered : string -> bool Lwt.t
```
`is_registered email` returns `true` if a user exists with email `email`. Else, it returns `false`.

```ocaml
val is_preregistered : string -> bool Lwt.t
```
`is_preregistered email` returns `true` if a user exists with email `email`. Else, it returns `false`.

```ocaml
val add_preregister : string -> unit Lwt.t
```
`add_preregister email` adds an email into the preregister collections.

```ocaml
val remove_preregister : string -> unit Lwt.t
```
`remove_preregister email` removes an email from the preregister collections.

```ocaml
val all : ?limit:int64 -> unit -> string list Lwt.t
```
Get `limit` (default: 10\) emails from the preregister collections.

```ocaml
val set_pwd_crypt_fun : 
  ((string -> string) * (Types.User.id -> string -> string -> bool)) ->
  unit
```
By default, passwords are encrypted using Bcrypt. You can customize this by calling this function with a pair of function (crypt and check password). The first parameter of the second function is the user id (in case you need it). Then it takes as second parameter the password given by user, and as third parameter the hash found in database.

```ocaml
val remove_email_from_user : userid:Types.User.id -> email:string -> unit Lwt.t
```
`remove_email_from_user ~userid ~email` removes the email `email` from the user with the id `userid`. If the email is registered as the main email for the user it fails with the exception [`Db.Main_email_removal_attempt`](./Os-Db.md#exception-Main_email_removal_attempt).

```ocaml
val is_email_validated : userid:Types.User.id -> email:string -> bool Lwt.t
```
`is_email_validated ~userid ~email` returns whether for a user designated by its id the given email has been validated.

```ocaml
val is_main_email : userid:Types.User.id -> email:string -> bool Lwt.t
```
`is_main_email ~userid ~email` returns whether an email is the main email registered for a given user designated by its id.

```ocaml
val update_main_email : userid:Types.User.id -> email:string -> unit Lwt.t
```
`update_mail_email ~userid ~email` sets the main email for a user with the ID `userid` as the email `email`.
