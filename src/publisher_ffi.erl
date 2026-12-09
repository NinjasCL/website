-module(publisher_ffi).
-export([arguments/0, environment/1, sleep/1]).

%% Gleam strings are binaries, while Erlang's argument list and os:getenv/1
%% return charlists. Convert at the boundary so the Gleam side stays typed.
%% Qiita, Akkoma, and Forem share this shim.
arguments() ->
    [unicode:characters_to_binary(Argument)
     || Argument <- init:get_plain_arguments()].

environment(Name) ->
    case os:getenv(unicode:characters_to_list(Name)) of
        false -> <<>>;
        Value -> unicode:characters_to_binary(Value)
    end.

%% Pause the current process between network calls, e.g. to pace image
%% uploads. Returns nil so the Gleam side sees the unit value.
sleep(Milliseconds) ->
    timer:sleep(Milliseconds),
    nil.
