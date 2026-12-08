-module(drafts_ffi).

-export([arguments/0, set_mtime_seconds/2]).

%% Gleam strings are binaries, while Erlang's argument list is a charlist.
%% Convert at the boundary so the Gleam side stays typed.
arguments() ->
    [unicode:characters_to_binary(Argument)
     || Argument <- init:get_plain_arguments()].

%% Pin a file's modification time to a POSIX timestamp in seconds, so tests
%% can give their fixtures a known recency: the one-second mtime granularity
%% would otherwise tie files written back to back, leaving the pick to the
%% directory listing order. Erlang's file:change_time/2 reads its datetime
%% as local time (and rejects POSIX integers on OTP 29), so the timestamp
%% is converted to the matching local datetime first.
set_mtime_seconds(Path, Seconds) ->
    Universal =
        calendar:gregorian_seconds_to_datetime(Seconds + 62167219200),
    Local = calendar:universal_time_to_local_time(Universal),
    case file:change_time(Path, Local) of
        ok -> {ok, nil};
        {error, _} -> {error, nil}
    end.
