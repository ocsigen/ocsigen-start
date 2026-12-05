# Module `Os.Msg`

```ocaml
val msg : 
  ?level:[ `Err | `Msg ] ->
  ?duration:float ->
  ?onload:bool ->
  string ->
  unit
```
Call this function either from client or server side to display an error message in the page.

The message is a `"p"` element added to a special box (a `"div"` with id `"os-msg"` created automatically in the body of the page).

It is displayed during a short amount of time then disappears. You may change the duration in seconds with the parameter `duration` (default can be set on the server using function `Msg.set_default_duration`).

The level sets the CSS class of the message: messages of level ``Err` (the default) have class `"os-err"`, messages of level ``Msg` have no class.

If `?onload` is `true`, the message is displayed after the next page is displayed (default `false`). When called on server side, this is always the case.
