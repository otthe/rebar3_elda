-module(rebar3_elda_compiler).
-behaviour(rebar_compiler).

%% A rebar_compiler implementation for Elda.
%%
%% rebar3 drives it in this order for every application it builds:
%%   context/1       which directories and extension to look at, where output goes
%%   needed_files/4  which of the found .elda files must be (re)compiled
%%   dependencies/3  files each source depends on (none: Elda has no includes)
%%   compile/4       compile one file into ebin/
%%   clean/2         remove the outputs on `rebar3 clean`

-export([context/1, needed_files/4, dependencies/3, compile/4, clean/2]).

-define(SRC_EXT, ".elda").
-define(OUT_EXT, ".beam").

%% =================================================
%% rebar_compiler callbacks
%% =================================================

context(AppInfo) ->
    #{src_dirs     => ["src"],
      include_dirs => [],
      src_ext      => ?SRC_EXT,
      out_mappings => [{?OUT_EXT, rebar_app_info:ebin_dir(AppInfo)}]}.

%% Recompile a file when its .beam is missing or older than the source.
%% Returns {{FirstFiles, Opts}, {RestFiles, Opts}}; Elda has no files that
%% must be compiled first, so FirstFiles is always empty.
needed_files(_Graph, FoundFiles, Mappings, _AppInfo) ->
    OutDir = out_dir(Mappings),
    Needed = [Src || Src <- FoundFiles, needs_compile(Src, OutDir)],
    {{[], []}, {Needed, []}}.

dependencies(_Source, _SourceDir, _IncludeDirs) ->
    [].

compile(Source, Mappings, _Config, _Opts) ->
    OutDir = out_dir(Mappings),
    Expected = list_to_atom(filename:basename(Source, ?SRC_EXT)),
    case elda:compile(Source, [{outdir, OutDir}, no_load]) of
        {ok, Expected, Warnings} ->
            {ok, format(Source, "warning", Warnings)};
        {ok, Other, Warnings} ->
            %% A module whose name differs from its file name would be
            %% recompiled on every build and could not be found by name.
            _ = file:delete(beam_path(OutDir, Other)),
            Msg = lists:flatten(io_lib:format(
                    "module name '~ts' does not match file name '~ts~ts'",
                    [Other, Expected, ?SRC_EXT])),
            {error, format(Source, "error", [{{1, 1}, Msg}]),
                    format(Source, "warning", Warnings)};
        {error, Errors} ->
            {error, format(Source, "error", Errors), []}
    end.

clean(Files, AppInfo) ->
    EbinDir = rebar_app_info:ebin_dir(AppInfo),
    lists:foreach(
      fun(Src) ->
              Mod = filename:basename(Src, ?SRC_EXT),
              _ = file:delete(beam_path(EbinDir, Mod))
      end, Files).

%% =================================================
%% Helpers
%% =================================================

out_dir(Mappings) ->
    {?OUT_EXT, OutDir} = lists:keyfind(?OUT_EXT, 1, Mappings),
    OutDir.

beam_path(Dir, Mod) when is_atom(Mod) ->
    beam_path(Dir, atom_to_list(Mod));
beam_path(Dir, Mod) ->
    filename:join(Dir, Mod ++ ?OUT_EXT).

needs_compile(Source, OutDir) ->
    Target = beam_path(OutDir, filename:basename(Source, ?SRC_EXT)),
    %% last_modified/1 returns 0 for a missing file, which sorts
    %% before any date tuple, so a missing .beam always recompiles.
    filelib:last_modified(Source) > filelib:last_modified(Target).

%% Turn Elda's [{Pos, Message}] into the strings rebar3 prints, using the
%% same formatter as elda:compile/1: an erlc-style first line (which editors
%% and CI tools recognise) followed by the source line and a caret:
%%
%%   src/kv_server.elda:72:33: error: use 'and' instead of ',' in guards
%%      |
%%   72 | expiry(Ttl) when is_integer(Ttl), Ttl > 0 -> now_ms() + Ttl
%%      |                                 ^
%%
%% rebar3 prints a newline after every message, so the trailing newline
%% from the formatter is removed to avoid blank lines.
format(Source, Kind, Items) ->
    File = relative(Source),
    [string:trim(unicode:characters_to_list(D), trailing, "\n")
     || D <- elda:format_diagnostics(File, Kind, Items)].

relative(Path) ->
    {ok, Cwd} = file:get_cwd(),
    case string:prefix(Path, Cwd ++ "/") of
        nomatch -> Path;
        Rel     -> Rel
    end.
