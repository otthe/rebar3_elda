-module(rebar3_elda).
-export([init/1]).

%% Plugin entry point. rebar3 calls init/1 when the plugin is loaded.
%% Registering the compiler is all that is needed: from then on
%% `rebar3 compile` (and eunit, ct, shell, release ...) also builds
%% the .elda files in src/.
-spec init(rebar_state:t()) -> {ok, rebar_state:t()}.
init(State) ->
    {ok, rebar_state:append_compilers(State, [rebar3_elda_compiler])}.
