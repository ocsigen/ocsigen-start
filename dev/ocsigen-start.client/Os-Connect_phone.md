# Module `Os.Connect_phone`

```ocaml
type sms_error_core = [ 
  | `Unknown
  | `Send
  | `Limit
  | `Invalid_number
 ]
```
To be used for signalling errors with SMS transmission. ``Limit`: too many SMS were sent to this number today.

```ocaml
type code_error = [ 
  | `Wrong_code
  | `No_code
  | `Ownership
 ]
```
Why a code is refused:

- ``Wrong_code`: this is not the code, the user can try again.
- ``No_code`: no code is expected (any more). It was wrong too many times, it has expired, it has already been used, or none was sent. The user must ask for a new one.
- ``Ownership`: this is the code, but meanwhile another user has taken the number or, for a recovery, the number no longer belongs to a user.
```ocaml
type sms_error = [ 
  | `Ownership
  | sms_error_core
 ]
```
```ocaml
val request_code : string -> (unit, sms_error) result Lwt.t
```
Send a validation code for a new phone number (corresponds to `confirm_code_signup`).

```ocaml
val request_code_extra : 
  current_password:string option ->
  string ->
  (unit, [ sms_error | User.current_password_error ]) result Lwt.t
```
Same as [`request_code`](./#val-request_code), to add a phone number to the account of the currently connected user (corresponds to `confirm_code_extra`). The password is checked with `Current_user.check_current_password`.

```ocaml
val request_recovery_code : string -> (unit, sms_error) result Lwt.t
```
Send a validation code for recovering an existing address.

```ocaml
val confirm_code_extra : 
  current_password:string option ->
  string ->
  (unit, [ code_error | User.current_password_error ]) result Lwt.t
```
Confirm validation code and add extra phone to account of the currently connected user. The password is checked again.

```ocaml
val confirm_code_signup : 
  first_name:string ->
  last_name:string ->
  code:string ->
  password:string ->
  unit ->
  (unit, code_error) result Lwt.t
```
Confirm validation code and complete sign-up with the phone number.

```ocaml
val confirm_code_recovery : string -> (unit, code_error) result Lwt.t
```
Confirm validation code and recover account. We redirect to the settings page for setting a new password: the current one is not needed (see [`Current_user.needs_current_password`](./Os-Current_user.md#val-needs_current_password)).

```ocaml
val connect : 
  keepmeloggedin:bool ->
  password:string ->
  string ->
  [ `Login_ok | `No_such_user | `Wrong_password | `Password_not_set ] Lwt.t
```
