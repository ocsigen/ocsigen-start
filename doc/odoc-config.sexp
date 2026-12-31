; Per-package odoc configuration, read by odoc_driver (on ocaml.org, and by
; wodoc for ocsigen.org).
; [packages]: the pages and modules of these packages can be referenced with
; the {!/package/...} path syntax ({!/eliom/page-index}).
; [libraries]: odoc_driver also links against the modules of these
; libraries. The libraries of Ocsigen Start use them only through other
; libraries, so without this, types such as [Lwt.t], [Re.Str.regexp] or
; [Html_types.div] in the API are not links on ocaml.org.
(libraries lwt ocsigenserver ocsigenserver.baselib re tyxml.functor unix)
(packages eliom ocsigen-toolkit ocsigen)
