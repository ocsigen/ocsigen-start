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
  let text name contents =
    let* () =
      Lwt_io.with_file ~mode:Lwt_io.output file (fun channel ->
          Lwt_io.write channel contents
      )
    in
    show_width name file
  in
  let* () = picture "animation" "gif" ~colours:["xc:red"; "xc:blue"] in
  let* () =
    text "svg"
      {|<svg xmlns="http://www.w3.org/2000/svg" width="40" height="20"/>|}
  in
  text "start of a jpeg" "\xFF\xD8\xFF\xE0 and nothing else"

(* Stored as 400x200, displayed as 200x400 with the top quarter in red *)
let turned = "turned.jpg"

let show_size () =
  let* width = Os.Uploader.get_image_width turned in
  let* height = Os.Uploader.get_image_height turned in
  Lwt_io.printlf "turned: %dx%d" width height

let crop directory (name, ratio, (top, right, bottom, left)) =
  let dst = Filename.concat directory "cropped" in
  let* result =
    Lwt.catch
      (fun () ->
        let* () =
          Os.Uploader.crop_image ~src:turned ~dst ?ratio ~top ~right ~bottom
            ~left ()
        in
        Lwt_process.pread
          ( ""
          , [| "convert"
             ; dst
             ; "-format"
             ; "%wx%h, white: %[fx:mean>0.9]"
             ; "info:"
            |]
          )
      )
      (function
        | Invalid_argument _ -> Lwt.return "invalid argument"
        | e -> Lwt.reraise e
        )
  in
  Lwt_io.printlf "%s: %s" name result

let shrink directory max_size =
  let dst = Filename.concat directory "shrunk" in
  let* () = Os.Uploader.shrink_image ~src:turned ~dst ~max_size () in
  let* width = Os.Uploader.get_image_width dst in
  let* height = Os.Uploader.get_image_height dst in
  let* contents = Lwt_io.with_file ~mode:Lwt_io.input dst Lwt_io.read in
  let metadata = Str.regexp_string "SECRET-GPS" in
  let has_metadata =
    try Str.search_forward metadata contents 0 >= 0 with Not_found -> false
  in
  let max_width, max_height = max_size in
  Lwt_io.printlf "at most %dx%d: %dx%d, metadata: %b" max_width max_height width
    height has_metadata

let () =
  Lwt_main.run
    (Lwt_io.with_temp_dir (fun directory ->
         let* () = formats directory in
         let* () = show_size () in
         let* () = Lwt_list.iter_s (shrink directory) [100, 100; 1000, 1000] in
         Lwt_list.iter_s (crop directory)
           [ "all", None, (0., 0., 0., 0.)
           ; "without the top", None, (25., 0., 25., 0.)
           ; "square", Some 1., (25., 0., 0., 0.)
           ; "square at the bottom", Some 1., (75., 0., 0., 0.)
           ; "nothing", None, (0., 100., 0., 0.)
           ; "outside", None, (0., -1000., 0., 0.)
           ]
     )
    )
