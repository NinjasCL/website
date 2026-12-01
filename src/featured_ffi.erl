-module(featured_ffi).

-export([shell_command/1, read_line/1]).

%% Run a shell command from the featured-image tool and return its combined
%% output as a UTF-8 binary — Gleam strings are binaries, while os:cmd/1
%% returns a list. os:cmd/1 does not report the exit status, so the Gleam
%% caller verifies the command's effects on disk instead. Output that is not
%% valid UTF-8 is re-encoded from latin1 so the binary is always a usable
%% Gleam string.
shell_command(Command) ->
    Output = os:cmd(unicode:characters_to_list(Command)),
    case unicode:characters_to_binary(Output) of
        Utf8 when is_binary(Utf8) ->
            Utf8;
        _ ->
            unicode:characters_to_binary(Output, latin1, utf8)
    end.

%% One line from standard input as a UTF-8 binary, empty at end-of-file, so
%% the Gleam side can prompt for a confirmation without a dependency.
read_line(Prompt) ->
    case io:get_line(unicode:characters_to_list(Prompt)) of
        eof ->
            <<>>;
        Line ->
            case unicode:characters_to_binary(Line) of
                Utf8 when is_binary(Utf8) ->
                    Utf8;
                _ ->
                    unicode:characters_to_binary(Line, latin1, utf8)
            end
    end.
