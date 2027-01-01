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

open%server Lwt.Syntax

[%%server
exception Error_while_cropping of Unix.process_status
exception Error_while_resizing of Unix.process_status
exception Unknown_format]

(* The name of each format for ImageMagick, and its signature: strings expected
   at given positions in the file. *)
let%server formats =
  let heic brand = "heic", [4, "ftyp" ^ brand] in
  [ "jpeg", [0, "\xFF\xD8\xFF"]
  ; "png", [0, "\x89PNG\r\n\x1A\n"]
  ; "gif", [0, "GIF8"]
  ; "webp", [0, "RIFF"; 8, "WEBP"]
  ; heic "avif"
  ; heic "avis"
  ; heic "heic"
  ; heic "heix"
  ; heic "hevc"
  ; heic "mif1"
  ; heic "msf1"
  ]

let%server format_of_header header =
  let contains (position, signature) =
    let length = String.length signature in
    String.length header >= position + length
    && String.sub header position length = signature
  in
  List.find_opt
    (fun (_, signatures) -> List.for_all contains signatures)
    formats
  |> Option.map fst

(* ImageMagick is told the format. When it guesses it, it also accepts formats
   that include other files, such as SVG. Of an animation, it only reads the
   first picture. *)
let%server source file =
  let* header =
    Lwt_io.with_file ~mode:Lwt_io.input file (Lwt_io.read ~count:12)
  in
  match format_of_header header with
  | Some format -> Lwt.return (Printf.sprintf "%s:%s[0]" format file)
  | None -> Lwt.fail Unknown_format

let%server remove file =
  Lwt.catch
    (fun () -> Lwt_unix.unlink file)
    (function
      | Unix.Unix_error (Unix.ENOENT, _, _) -> Lwt.return_unit
      | e -> Lwt.reraise e
      )

(* Turns the picture as the camera says, then makes a JPEG file. Of what was
   written in the picture, only the colour profile stays. ImageMagick may write a
   file even if it fails: [dst] only changes at the end. *)
let%server convert ?(settings = [||]) ~error ~src ~dst operations =
  let* source = source src in
  let temporary = dst ^ ".tmp" in
  let* status =
    Lwt_process.exec
      ( ""
      , Array.concat
          [ [|"convert"|]
          ; settings
          ; [|source; "-auto-orient"; "+repage"|]
          ; operations
          ; [| "+profile"
             ; "!icc,*"
             ; "+set"
             ; "comment"
             ; "-interlace"
             ; "Plane"
             ; "-quality"
             ; "85"
             ; (* In case of transparent image *)
               "-background"
             ; "white"
             ; "-flatten"
             ; "jpg:" ^ temporary
            |]
          ]
      )
  in
  match status with
  | Unix.WEXITED 0 -> Lwt_unix.rename temporary dst
  | status ->
      let* () = remove temporary in
      Lwt.fail (error status)

let%server resize_image ~src ?(dst = src) ~width ~height () =
  convert ~src ~dst
    ~error:(fun status -> Error_while_resizing status)
    ~settings:
      [|"-define"; Printf.sprintf "jpeg:size=%dx%d" (2 * width) (2 * height)|]
    [|"-resize"; Printf.sprintf "%dx%d!" width height|]

let%server shrink (width, height) =
  [|"-resize"; Printf.sprintf "%dx%d>" width height|]

let%server shrink_image ~src ?(dst = src) ~max_size () =
  convert ~src ~dst
    ~error:(fun status -> Error_while_resizing status)
    (shrink max_size)

(* Once the picture is turned *)
let%server get_image_size file =
  let* source = source file in
  let* size =
    Lwt_process.pread
      ("", [|"convert"; source; "-auto-orient"; "-format"; "%w %h"; "info:"|])
  in
  match List.map int_of_string_opt (String.split_on_char ' ' size) with
  | [Some width; Some height] -> Lwt.return (width, height)
  | _ -> Lwt.fail Unknown_format

let%server get_image_width file = Lwt.map fst (get_image_size file)
let%server get_image_height file = Lwt.map snd (get_image_size file)

(* The numbers come from the client: they may be anything. *)
let%server pixels percent size =
  Float.to_int (Float.round (percent *. float_of_int size /. 100.))
  |> max 0 |> min size

(* The largest size with this ratio *)
let%server with_ratio ratio (width, height) =
  let scale ratio length =
    Float.to_int (Float.round (float_of_int length *. ratio))
  in
  min width (scale ratio height), min height (scale (1. /. ratio) width)

let%server crop_image
    ~src ?(dst = src) ?ratio ?max_size ~top ~right ~bottom ~left () =
  let* src_width, src_height = get_image_size src in
  let left = pixels left src_width and top = pixels top src_height in
  let width = src_width - left - pixels right src_width in
  let width, height =
    match ratio with
    | None -> width, src_height - top - pixels bottom src_height
    | Some ratio -> with_ratio ratio (width, src_height - top)
  in
  if width <= 0 || height <= 0
  then Lwt.fail (Invalid_argument "Os.Uploader.crop_image")
  else
    convert ~src ~dst
      ~error:(fun status -> Error_while_cropping status)
      (Array.append
         [| "-crop"
          ; Printf.sprintf "%dx%d+%d+%d" width height left top
          ; "+repage"
         |]
         (Option.fold max_size ~none:[||] ~some:shrink)
      )

let%server record_image directory ?ratio ?cropping ?max_size file =
  let src = Eliom.Request_info.get_tmp_filename file in
  let name =
    Ocsigen_base.Lib.make_cryptographic_safe_string ()
    |> String.map (function '+' -> '-' | '/' -> '_' | c -> c)
  in
  let dst = directory ^ "/" ^ name in
  let* () =
    match cropping, max_size with
    | Some (top, right, bottom, left), _ ->
        crop_image ~src ~dst ?ratio ?max_size ~top ~right ~bottom ~left ()
    | None, Some max_size -> shrink_image ~src ~dst ~max_size ()
    | None, None -> Lwt_unix.link src dst
  in
  Lwt.return name
