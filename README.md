# rebar3_elda

A [rebar3](https://rebar3.org) plugin for building projects written in
[Elda](https://github.com/otthe/elda), a simplified Erlang dialect.

With the plugin, an Elda project works like any other Erlang project:

```sh
rebar3 compile     # compiles the .elda files in src/
rebar3 shell       # starts a shell with your modules loaded
rebar3 eunit       # runs your tests
rebar3 release     # builds a release, Elda modules included
```

Elda and Erlang modules can live side by side in the same `src/` folder
and call each other freely. Once compiled, there's no difference between
them.

> **Status: preview.** Elda and this plugin are early versions. Things may
> change between releases, and feedback is very welcome.

---

## Contents

1. [Requirements](#requirements)
2. [Quick start](#quick-start)
3. [Adding Elda to an existing project](#adding-elda-to-an-existing-project)
4. [Project layout](#project-layout)
5. [Everyday use](#everyday-use)
6. [Error messages](#error-messages)
7. [File naming rule](#file-naming-rule)
8. [How it works](#how-it-works)
9. [Troubleshooting](#troubleshooting)
10. [Limitations](#limitations)
11. [Contributing](#contributing)

---

## Requirements

- rebar3 3.14 or newer
- Erlang/OTP 28

The Elda compiler is fetched automatically. You don't need to install it
separately.

---

## Quick start

Create a new project:

```sh
rebar3 new app hello
cd hello
```

Add the plugin and Elda to `rebar.config`:

```erlang
{plugins, [
    {rebar3_elda, {git, "https://github.com/otthe/rebar3_elda", {branch, "main"}}}
]}.

{deps, [
    {elda, {git, "https://github.com/otthe/elda", {branch, "main"}}}
]}.
```

Add `elda` to the `applications` list in `src/hello.app.src`:

```erlang
{applications, [kernel, stdlib, elda]},
```

Write your first Elda module, `src/greeter.elda`:

```
module greeter

pub hello(Name) ->
    println("Hello, ~ts!", [Name])
```

Run it:

```sh
rebar3 shell
```

```erlang
1> greeter:hello("world").
Hello, world!
ok
```

---

## Adding Elda to an existing project

An Elda project needs Elda in two places, for two different reasons:

| Setting | Why |
|---|---|
| `plugins` → `rebar3_elda` | **Build time:** compiles your `.elda` files. |
| `deps` → `elda`, plus `elda` in your `.app.src` `applications` | **Run time:** provides `println`, `input`, `inspect` and the other built-in functions that Elda code can call. |

rebar3 doesn't include plugins in what it ships with your application, so
the run-time entry is needed even though the plugin uses Elda too.

**`rebar.config`:**

```erlang
{plugins, [
    {rebar3_elda, {git, "https://github.com/otthe/rebar3_elda", {branch, "main"}}}
]}.

{deps, [
    {elda, {git, "https://github.com/otthe/elda", {branch, "main"}}}
]}.
```

**`src/my_app.app.src`:**

```erlang
{applications, [kernel, stdlib, elda]},
```

If you leave out the `applications` entry, `rebar3 shell` and
`rebar3 eunit` still work, but a release built with `rebar3 release` won't
include Elda, and the first call to `println` crashes with `undef`.

### Pinning a version

`{branch, "main"}` always fetches the latest code. For a project you want
to keep stable, pin a release tag instead:

```erlang
{rebar3_elda, {git, "https://github.com/otthe/rebar3_elda", {tag, "v0.1.0"}}}
{elda,        {git, "https://github.com/otthe/elda",        {tag, "v0.1.0"}}}
```

### `plugins`, not `project_plugins`

List the plugin under `plugins`. If your Elda application is later used as
a dependency of another project, rebar3 only runs that dependency's
`plugins`, not its `project_plugins`, so with the latter its `.elda` files
wouldn't be compiled.

---

## Project layout

```
my_app/
  rebar.config          plugins and deps, see above
  src/
    my_app.app.src
    my_app_app.elda     Elda modules ...
    my_app_sup.elda
    my_server.elda
    helpers.erl         ... and Erlang modules, side by side
  test/
    my_server_tests.erl tests are written in Erlang
```

- `.elda` files are compiled from `src/`.
- The compiled `.beam` files go to `_build/<profile>/lib/<app>/ebin/`,
  next to the ones from `.erl` files.
- Leave `{modules, []}` in your `.app.src`. rebar3 fills in the list
  automatically, including Elda modules.

---

## Everyday use

Nothing changes compared with an Erlang project:

```sh
rebar3 compile
rebar3 shell
rebar3 eunit
rebar3 ct
rebar3 release
rebar3 clean        # also removes the .beam files built from .elda files
```

Only changed files are recompiled. In `rebar3 shell`, `r3:compile()`
recompiles and reloads changed `.elda` files, just as it does for `.erl`
files.

---

## Error messages

Errors point to the exact place in your source:

```
===> Compiling my_app
src/my_server.elda:12:33: error: use 'and' instead of ',' in guards
   |
12 | check(X) when is_integer(X), X > 0 -> ok
   |                             ^
===> Compiling src/my_server.elda failed
```

The first line uses the standard `file:line:column:` format, so editors
and CI tools that understand Erlang compiler output can jump straight to
the problem.

Warnings look the same, but don't stop the build:

```
src/my_server.elda:20:1: warning: function helper/1 is unused
   |
20 | helper(X) -> X
   | ^
```

---

## File naming rule

A file's module name must match its file name: `src/my_server.elda` must
start with `module my_server`. Otherwise the build stops with:

```
src/my_server.elda:1:1: error: module name 'server' does not match file name 'my_server.elda'
```

Erlang has the same rule. It's how rebar3 knows which files need
recompiling, and how other code finds your module by name.

---

## How it works

You don't need to know this to use the plugin, but it helps when
something goes wrong.

rebar3 lets plugins add compilers for other languages. When the plugin
loads, it registers an Elda compiler alongside rebar3's own Erlang
compiler. Then, for each application in your project, rebar3:

1. **finds** the `.elda` files in `src/`
2. **skips** files whose `.beam` is newer than the source
3. **compiles** each remaining file with the Elda compiler, writing the
   `.beam` to the application's `ebin/` folder, and prints any errors or
   warnings
4. carries on as for any Erlang project: generating the `.app` file,
   running tests, building releases

Erlang files are compiled first, so an Elda module can use a behaviour
defined in an Erlang module of the same project.

At run time, Elda code is ordinary Erlang code. The only extra piece is
the `elda` application, which provides the built-in functions such as
`println`.

---

## Troubleshooting

**`.elda` files are ignored.**
The plugin isn't loaded. Check that it's listed under `plugins` (not
`project_plugins` or `deps`) in `rebar.config`, then run
`rebar3 plugins list`.

**The program crashes with `undef` for `elda_io:println/1` (or `input`,
`inspect` ...).**
Elda is missing as a run-time dependency. Add it to `deps` in
`rebar.config` **and** to `applications` in your `.app.src`. See
[Adding Elda to an existing project](#adding-elda-to-an-existing-project).

**`undef` for an `elda:...` function while compiling.**
rebar3 is using an old copy of the compiler. Update it:

```sh
rebar3 plugins upgrade rebar3_elda
rebar3 upgrade elda
rebar3 clean
rebar3 compile
```

**A new version of the plugin or Elda has no effect.**
rebar3 keeps the copies it fetched earlier, recorded in `rebar.lock`. Run
the commands above. If that doesn't help, delete `_build` and
`rebar.lock` and build again.

**Error messages show only the first line, without the source snippet.**
The snippet is shown when the source file can be read at the path in the
message. Run rebar3 from the project's root folder.

---

## Limitations

- `.elda` files are only compiled from `src/`, not from `test/`. Write
  tests in Erlang. They can call Elda modules like any other module.
- Files are recompiled based on timestamps. After upgrading Elda, run
  `rebar3 clean` so everything is rebuilt with the new compiler.
- Erlang compiler options in `erl_opts`, such as `warnings_as_errors`,
  don't apply to `.elda` files yet.

---

## Contributing

Bug reports and ideas are welcome as
[GitHub issues](https://github.com/otthe/rebar3_elda/issues).

To work on the plugin locally, point a test project at your local copy
with a `file://` URL. rebar3 fetches only what's **committed**:

```erlang
{rebar3_elda, {git, "file:///path/to/rebar3_elda", {branch, "main"}}}
```

After committing a change, run `rebar3 plugins upgrade rebar3_elda` and
`rebar3 clean` in the test project.