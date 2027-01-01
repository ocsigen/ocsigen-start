# Ocsigen Start

Ocsigen Start is a ready-to-use application skeleton for building client-server web and mobile applications with [Eliom](./../../eliom/dev/index.md) and [Ocsigen Toolkit](./../../ocsigen-toolkit/dev/index.md). It ships with user management, notifications, a database schema and many code examples, so you can focus on your own features from day one.

Use it to learn Ocsigen or to quickly create your own Minimum Viable Product. The application is cross-platform: it works as a Web app or as a mobile app for iOS or Android (via [Cordova](https://cordova.apache.org/)).

Ocsigen Start is part of the [Ocsigen project](https://ocsigen.org).

New to Ocsigen? Start with the `Ocsigen tutorial`. Its chapter `Your first app in 5 minutes` creates an application from the Ocsigen Start template.

## Demo

If you want to test the demo application before installing Ocsigen Start, **a live version is running [here](https://ocsigen.org/ocsigen-start/demo/)**.

You can also download the mobile app: the [APK for Android](https://ocsigen.org/ocsigen-start/latest/files/osdemo.apk) or the [iOS version](https://ocsigen.org/ocsigen-start/latest/files/osdemo-ios.tgz) (to be installed using XCode).

![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start1.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start2.png)

![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start-mobile-1.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start-mobile-2.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start-mobile-4.png)

Ocsigen Start is composed of two main parts:

- The generated code which gives a default behaviour to your application. Adapt it to your needs and remove the parts you don't need. Feel free to redistribute it as you wish.<br/> It includes a demo of many features from Eliom, Js\_of\_ocaml, Tyxml, Ocsigen Toolkit. Use it to learn quickly the main principles of multi-tier programming.
- A library with user management (authentication, registration of new users with activation links sent by email, recovery of lost passwords, a page to update settings, etc.), tips for new users, notifications to send information to other users, and more.

![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start3.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start4.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start5.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start6.png)

![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start-mobile-3.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start-mobile-6.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start-mobile-7.png)
![Ocsigen Start](https://ocsigen.org/ocsigen-start/latest/files/screenshots/start-mobile-8.png)

## Getting started

Read [this page](https://ocsigen.org/tuto/latest/start.html) to learn how to build your first Ocsigen Start app in 5 minutes.

## Implementation overview

### Template

The library portion of Ocsigen Start contains core functionality that is common across Ocsigen Start applications, while the template can be customized for the specific application at hand.

The template additionally contains a demonstration of relevant [Ocsigen Toolkit](https://github.com/ocsigen/ocsigen-toolkit) widgets. The demo portion can easily be removed.

### Database

For implementing users, a database is needed. Specifically, we use [PostgreSQL](https://www.postgresql.org/) via the [PGOCaml](https://github.com/darioteixeira/pgocaml) library. The template and the library make common assumptions about the database schema. The tables of Ocsigen Start are defined in the file `ocsigen_start.sql` of the template, and the tables of the application in `PROJECT_NAME.sql`. `make db-update` applies both: it creates the tables on a new database, and brings them up to date on an existing one. `ocsigen_start.sql` can be applied again and again, and `PROJECT_NAME.sql` must stay so (see its header). After an upgrade of Ocsigen Start, back up the database, replace `ocsigen_start.sql` with the one of the new template (`$(opam var lib)/eliom/templates/os/ocsigen_start.sql`), and run `make db-update` again.

The same database can be used for the specific needs of the application at hand. For that, add new tables to `PROJECT_NAME.sql`, keeping it replayable. The tables of Ocsigen Start should remain in place for it to work correctly.

When a table references `ocsigen_start.users`, choose what happens when [`Os.User.delete`](./ocsigen-start.server/Os-User.md#val-delete) deletes a user. With `ON DELETE CASCADE`, the rows of the user are deleted too. By default, they prevent the deletion: use the argument `?before` to archive or anonymise them first. This function needs the `ocsigen_start.sql` of the same version of Ocsigen Start.

### Internationalization (i18n)

The template is available in multiple languages (English and French) using [ocsigen-i18n](https://github.com/ocsigen/ocsigen-i18n). The translations used in the template are defined in the files `assets/PROJECT_NAME_i18n.tsv` and, for the demo, `assets/PROJECT_NAME_Demo_i18n.tsv`. Dune rules in `lib/dune` generate the Eliom modules `PROJECT_NAME_i18n` and `PROJECT_NAME_Demo_i18n`, and generate them again whenever a TSV file changes.

To add a language, add it to `--languages` in both rules, and add a column for it to each TSV file. `--default-language` sets the default language.

### Passwords

Users must give their current password to choose a new one, or to add an email or a phone number to their account. They do not need it if they have no password yet, or if they have just recovered their account by email or SMS: [`Os.Current_user.needs_current_password`](./ocsigen-start.server/Os-Current_user.md#val-needs_current_password) says it. When the password changes, their other sessions are closed.

If your application has its own way to recover an account, call [`Os.Current_user.allow_new_password`](./ocsigen-start.server/Os-Current_user.md#val-allow_new_password) once the users have proved who they are. Before another sensitive action, check their password with [`Os.Current_user.check_current_password`](./ocsigen-start.server/Os-Current_user.md#val-check_current_password).

### Managing e-mails

The template application keeps track of users' e-mails and implements e-mail validation. For that, `sendmail` (or another mail transfer agent compatible with it) needs to be installed on the host.

### Style

The application provides a standard style matching contemporary aesthetics. For this, we use [SASS](https://sass-lang.com/). The style can be customized by modifying the SASS files that are part of the template.

## Installation

Ocsigen Start can be installed via [OPAM](https://opam.ocaml.org/). The package name is `ocsigen-start`. The template application can be instantiated via `eliom-distillery`:

```shell
eliom-distillery -name $APP_NAME -template os
```
(Replace \$APP\_NAME by the name of your application).

Then install the opam packages that the generated project depends on, from its directory:

```shell
opam install --deps-only .
```
For details on creating the database and launching the application, refer to the file `README.md` of the generated project (also online for the template of [Ocsigen Start 9\.0.0](https://github.com/ocsigen/ocsigen-start/blob/9.0.0/template.distillery/README.md)).

## Migrating from version 9

Since version 10, the current password is needed to change the password or to add an email or a phone number (see the Passwords section above). Accept this version in `PROJECT_NAME.opam`. The compiler then shows what to adapt:

- give `~needs_current_password` to [`Os.User_view.password_form`](./ocsigen-start.server/Os-User_view.md#val-password_form), with the result of [`Os.Current_user.needs_current_password`](./ocsigen-start.server/Os-Current_user.md#val-needs_current_password);
- [`Os.Handlers.set_password_handler`](./ocsigen-start.server/Os-Handlers.md#val-set_password_handler) works on both sides and checks that the user is connected: remove your call to `Os.Session.connected_fun` and the use of `set_password_rpc`. It returns a result: display a message to the user, and register the service with `Eliom.Registration.Action`, as the message would be lost after a `Redirection`;
- register [`Os.Handlers.set_personal_data_handler`](./ocsigen-start.server/Os-Handlers.md#val-set_personal_data_handler) directly, on both sides. It no longer replaces an existing password;
- use [`Os.User_view.add_email_form`](./ocsigen-start.server/Os-User_view.md#val-add_email_form) with [`Os.Services.add_email_service`](./ocsigen-start.server/Os-Services.md#val-add_email_service). [`Os.Handlers.add_email_handler`](./ocsigen-start.server/Os-Handlers.md#val-add_email_handler) returns a result too. It no longer sets [`Os.User.user_already_exists`](./ocsigen-start.server/Os-User.md#val-user_already_exists);
- if your application adds phone numbers, give the current password to [`Os.Services.confirm_code_extra_service`](./ocsigen-start.server/Os-Services.md#val-confirm_code_extra_service). Ask for it if [`Os.Current_user.needs_current_password`](./ocsigen-start.server/Os-Current_user.md#val-needs_current_password) is `true`, and give `None` otherwise;
- if you have your own form for one of these services, add the current password.
It cannot show everything:

- [`Os.User.update_password`](./ocsigen-start.server/Os-User.md#val-update_password), [`Os.User.update`](./ocsigen-start.server/Os-User.md#val-update) and [`Os.User.update'`](./ocsigen-start.server/Os-User.md#val-update') do not check the current password. To change the password of the current user, call [`Os.Current_user.update_password`](./ocsigen-start.server/Os-Current_user.md#val-update_password) instead;
- [`Os.Connect_phone.confirm_code`](./ocsigen-start.server/Os-Connect_phone.md#val-confirm_code), `Os.Db.Phone.add` and `Os.Db.User.add_email_to_user` do not check it either: call [`Os.Current_user.check_current_password`](./ocsigen-start.server/Os-Current_user.md#val-check_current_password) before;
- [`Os.Connect_phone.request_code`](./ocsigen-start.server/Os-Connect_phone.md#val-request_code) is now for the sign-up only. To add a phone number, call [`Os.Connect_phone.request_code_extra`](./ocsigen-start.server/Os-Connect_phone.md#val-request_code_extra);
- if you send your own links to recover an account, with [`Os.User.add_actionlinkkey`](./ocsigen-start.server/Os-User.md#val-add_actionlinkkey), give them the action ``PasswordReset`. With the default one, the users still need their current password.
The link sent to an added email no longer connects the user. Those that version 9 has sent still do, and have no expiry. To remove them, with the links of this kind that your application has created:

```sql
DELETE FROM ocsigen_start.activation
 WHERE action = 'activation' AND autoconnect AND expiry IS NULL;
```
See `PROJECT_NAME.eliom`, `PROJECT_NAME_settings.eliom` and `PROJECT_NAME_handlers.eliom` in a new project. The settings page also has a button for users who are connected but do not remember their password: take its texts in `PROJECT_NAME_i18n.tsv`, and its style in `os.scss`.

## Migrating from version 8

Since version 9, the modules of Ocsigen Start are submodules of [`Os`](./ocsigen-start.server/Os.md): write `Os.Session`, `Os.User` or `Os.Email` instead of `Os_session`, `Os_user` or `Os_email`. Ocsigen Start 9 also requires Eliom 13, Ocsigen Server 8 and Ocsigen Toolkit 5, which rename their modules the same way (`Eliom.Content.Html` instead of `Eliom_content.Html`, `Ocsigen.Server` instead of `Ocsigen_server`, `Ot.Popup` instead of `Ot_popup`).

To migrate progressively, install the `ocsigen-start-compat` package and add the libraries `ocsigen-start-compat.server` and `ocsigen-start-compat.client` to the server and client parts of your application, respectively. They define the old `Os_xxx` modules, each of which includes the new module, so that existing code keeps compiling while you rename the references. Other packages do the same for the rest of the stack: `eliom-compat` (libraries `eliom-compat.server` and `eliom-compat.client`), `ocsigenserver-compat` (library `ocsigenserver-compat`) and `ocsigen-toolkit-compat` (libraries `ocsigen-toolkit-compat.server` and `ocsigen-toolkit-compat.client`).

The tables of Ocsigen Start are now in `ocsigen_start.sql`, separate from those of the application (see the Database section above). To move an existing project to this layout:

- copy `ocsigen_start.sql` from the new template;
- take the target `db-update`, which replaces `db-schema`, and the variable `OS_PSQL_FILE` from the `Makefile.db` and `Makefile.options` of the new template;
- remove the tables of Ocsigen Start from `PROJECT_NAME.sql`, and make the rest replayable, as the header of the new `PROJECT_NAME.sql` explains;
- back up the database, then run `make db-update`.
The dune rules of the template are now generated by [ocsigen-dune-rules](https://github.com/ocsigen/ocsigen-dune-rules) (instead of `tools/gen_dune.ml`), with the code of the application in `lib/` and its entry point in `app/`. Generating a new project with `eliom-distillery` and comparing it with yours is the simplest way to see what changed.

## Library overview

We provide a tour of the Ocsigen Start library. Most modules have server- and client-side versions, documented separately in the libraries `ocsigen-start.server` and `ocsigen-start.client`. The links below go to the server side. (On ocsigen.org, there are links near the top of each module page for selecting the side.)

The template uses all these modules, and can thus act as a good starting guide. Look around\!

### User interface

Various modules for producing icons, messages, custom pages, tips, connection forms, etc.

- [`Os.Icons`](./ocsigen-start.server/Os-Icons.md): manage CSS icons.
- [`Os.Msg`](./ocsigen-start.server/Os-Msg.md): display messages to the user, such as error messages.
- [`Os.Page`](./ocsigen-start.server/Os-Page.md): utilities for building HTML pages that follow the standard Ocsigen Start layout.
- [`Os.Tips`](./ocsigen-start.server/Os-Tips.md): display tips to the user.
- [`Os.User_view`](./ocsigen-start.server/Os-User_view.md): functions for creating password forms and other common UI elements appearing in applications and for managing the user connection box.
- [`Os.Uploader`](./ocsigen-start.server/Os-Uploader.md): ImageMagick-based tools to crop and reduce the pictures that users send, such as avatars.

### Users and groups

- [`Os.User`](./ocsigen-start.server/Os-User.md), [`Os.Current_user`](./ocsigen-start.server/Os-Current_user.md), [`Os.Group`](./ocsigen-start.server/Os-Group.md): manage users and groups thereof.
- [`Os.Connect_phone`](./ocsigen-start.server/Os-Connect_phone.md): register and connect users with their phone number, through codes sent by SMS.
- [`Os.Db`](./ocsigen-start.server/Os-Db.md): directly access the database. In many cases, it is a better idea to use higher-level modules (e.g., [`Os.User`](./ocsigen-start.server/Os-User.md)).
- [`Os.Types`](./ocsigen-start.server/Os-Types.md): core types shared by [`Os.Db`](./ocsigen-start.server/Os-Db.md) and the higher-level modules.

### Communication

- [`Os.Notif`](./ocsigen-start.server/Os-Notif.md): send notifications to connected users.
- [`Os.Email`](./ocsigen-start.server/Os-Email.md): send e-mails.
- [`Os.Fcm_notif`](./ocsigen-start.server/Os-Fcm_notif.md): send push notifications to mobile devices.
- [`Os.Comet`](./ocsigen-start.server/Os-Comet.md): manage the bi-directional communication channel between client and server. This is a low-level module that you probably don't need.

### Services, handlers, sessions

- [`Os.Services`](./ocsigen-start.server/Os-Services.md): Eliom services pre-defined by Ocsigen Start. These produce the default user interface of the template. See [the Eliom manual page on services](./../../eliom/dev/server/services/types.md) for a general introduction to Eliom services.
- [`Os.Handlers`](./ocsigen-start.server/Os-Handlers.md): The handlers (functions) that implement the services in [`Os.Services`](./ocsigen-start.server/Os-Services.md). [The Eliom manual page on service handlers](./../../eliom/dev/server/services/handlers.md) explains how to implement handlers.
- [`Os.Session`](./ocsigen-start.server/Os-Session.md): manage user sessions, e.g., execute actions when users connect or disconnect.

### Other utilities

- [`Os.Date`](./ocsigen-start.server/Os-Date.md): utilities for manipulating date and time values.
- [`Os.Platform`](./ocsigen-start.server/Os-Platform.md): obtain information about the platform we are on (Android, iOS, ...).
- [`Os.Request_cache`](./ocsigen-start.server/Os-Request_cache.md), [`Os.User_proxy`](./ocsigen-start.server/Os-User_proxy.md): different forms of caching data.
The template also uses [ocsigen-ppx-rpc](https://github.com/ocsigen/ocsigen-ppx-rpc), a *ppx* syntax extension to call server-side functions from the client (`let%rpc`).
