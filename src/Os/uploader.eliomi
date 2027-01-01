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

(** This module defines functions to manipulate images to be uploaded.

    The images they produce are JPEG files. They only keep the colour profile of
    the original, not what the camera has written in it, such as the position.

    They read the formats JPEG, PNG, GIF, WebP, AVIF and HEIC, if ImageMagick has
    been compiled with them. Of an animation, they keep the first image. For any
    other file, they raise {!Unknown_format}. *)

[%%server.start]

exception Error_while_cropping of Unix.process_status
(** Raised if an error occurred while cropping a picture. The corresponding code status is given in parameter. *)

exception Error_while_resizing of Unix.process_status
(** Raised if an error occurred while resizing a picture. The corresponding code status is given in parameter. *)

exception Unknown_format
(** Raised if a file is not an image in one of the formats above, whatever its
    name says, or if ImageMagick cannot read it. *)

val get_image_height : string -> int Lwt.t
(** Return the height of the given image, as it is displayed: if a camera has
    written in the file that the image has to be turned, this is done first. *)

val get_image_width : string -> int Lwt.t
(** Return the width of the given image, as it is displayed. *)

val resize_image :
  src:string -> ?dst:string -> width:int -> height:int -> unit -> unit Lwt.t
(** Resize the given image ([src]) and save it to [dst] (default is the source
   file). If an error occurred, it raises the exception [Error_while_resizing]
   with the corresponding unix process status. The image may be distorted: see
   also {!shrink_image}.
*)

val shrink_image :
  src:string -> ?dst:string -> max_size:int * int -> unit -> unit Lwt.t
(** Reduce the given image ([src]) to fit in [max_size] (width and height),
    without distortion, and save it to [dst] (default is the source file). An
    image that already fits keeps its size. If an error occurred, it raises the
    exception [Error_while_resizing] with the corresponding unix process
    status. *)

val crop_image :
     src:string
  -> ?dst:string
  -> ?ratio:float
  -> ?max_size:int * int
  -> top:float
  -> right:float
  -> bottom:float
  -> left:float
  -> unit
  -> unit Lwt.t
(** [crop_image ~src ?dst ?ratio ?max_size ~top ~right ~bottom ~left] crops the
    image saved in [src] and saves the result in [dst] (default is the source
    file).
    [top], [right], [bottom] and [left] are the parts of the image to remove on
    each side, in percent of the image as it is displayed. With [ratio], that is
    the width divided by the height, [bottom] is not used: the image is cut at the
    bottom, or on the right, to have this ratio.
    With [max_size], the result is then reduced to fit in this size.
    If nothing is left, it raises the exception [Invalid_argument]. If an error
    occurred, it raises the exception [Error_while_cropping] with the
    corresponding unix process status. Then [dst] does not change.
 *)

val record_image :
     string
  -> ?ratio:float
  -> ?cropping:float * float * float * float
  -> ?max_size:int * int
  -> Ocsigen.Extensions.file_info
  -> string Lwt.t
(** [record_image directory ?ratio ?cropping:(top, right, bottom, left) ?max_size
    file] crops the image like [crop_image], saves it in the directory
    [directory], and returns the name of the new file.
    Without [cropping], [ratio] is not used, and the image is only reduced, like
    with [shrink_image]. With neither [cropping] nor [max_size], the file is kept
    as it is, without any check, and with all that the camera has written in it.
    It raises the same exceptions as these functions.
 *)
