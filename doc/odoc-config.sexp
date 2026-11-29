; Per-package odoc configuration (read by odoc_driver, both on ocaml.org and
; by wodoc). Declares the packages and libraries whose modules and pages the
; manual references with the {!/package-or-library/...} path syntax, whether
; they are dependencies or not. Those that depend on this package are in
; x-extra-doc-deps (opam template) rather than in depends, which would make a
; cycle.
(packages eliom ocsigen-toolkit ocsigen)
