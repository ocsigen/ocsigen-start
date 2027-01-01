open Lwt.Syntax

let run command =
  let* status = Lwt_process.exec ("", Array.of_list command) in
  if status = Unix.WEXITED 0
  then Lwt.return_unit
  else Lwt.fail_with (String.concat " " command)

let show_width name file =
  let* width =
    Lwt.catch
      (fun () -> Lwt.map string_of_int (Os.Uploader.get_image_width file))
      (function
        | Os.Uploader.Unknown_format -> Lwt.return "unknown format"
        | e -> Lwt.reraise e
        )
  in
  Lwt_io.printlf "%s: %s" name width

(* The name of the file does not say its format *)
let formats directory =
  let file = Filename.concat directory "picture" in
  let picture ?(colours = ["xc:red"]) name format =
    let* () =
      run (["convert"; "-size"; "40x20"] @ colours @ [format ^ ":" ^ file])
    in
    show_width name file
  in
  let* () = Lwt_list.iter_s (fun f -> picture f f) ["jpeg"; "png"; "gif"] in
  let* () = picture "animation" "gif" ~colours:["xc:red"; "xc:blue"] in
  let* () =
    Lwt_io.with_file ~mode:Lwt_io.output file (fun channel ->
        Lwt_io.write channel
          {|<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20"/>|}
    )
  in
  show_width "svg" file

let () = Lwt_main.run (Lwt_io.with_temp_dir formats)
