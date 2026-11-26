import argparse
import os
import shlex
import subprocess
import sys


POPUP_PATTERN = "mux-popup-" + "[0-9a-f]" * 32
FILTER = (
    "#{&&:#{==:#{@mux-popup-parent},},#{==:#{m:"
    + POPUP_PATTERN + ",#{session_name}},0}}"
)
SHELL_CHOICE = "Shell (without tmux)"


def shell(fallback):
    executable = os.environ.get("SHELL") or fallback
    os.execvpe(executable, [executable, "-i"], os.environ)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fallback-shell", required=True)
    args = parser.parse_args()
    os.environ.pop("TMUX", None)
    os.environ.pop("TMUX_PANE", None)
    result = subprocess.run(
        ["tmux", "-N", "list-sessions", "-f", FILTER, "-F", "#{pid}/#{start_time}\t#{session_id}\t#{session_name}"],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
    )
    if result.returncode:
        error = result.stderr.decode(errors="replace").strip()
        if not (error.startswith("no server running on ") or error == "no sessions"
                or (error.startswith("error connecting to ") and error.endswith("(No such file or directory)"))):
            print(error, file=sys.stderr, flush=True)
            raise subprocess.CalledProcessError(result.returncode, result.args, result.stdout, result.stderr)
        shell(args.fallback_shell)
        return
    rows = result.stdout.decode().removesuffix("\n").split("\n") if result.stdout else []
    if not rows:
        shell(args.fallback_shell)
        return
    choices = {SHELL_CHOICE: None}
    for row in rows:
        server, session_id, name = row.split("\t", 2)
        choices[f"{name} ({session_id})"] = (server, session_id)
    chooser_env = {key: value for key, value in os.environ.items()
                   if key not in ("FZF_DEFAULT_OPTS", "FZF_DEFAULT_OPTS_FILE")}
    picked = subprocess.run(
        ["fzf", "--read0", "--print0", "--no-multi", "--prompt", "tmux> "],
        input="\0".join(choices).encode() + b"\0", stdout=subprocess.PIPE, check=False,
        env=chooser_env,
    )
    if picked.returncode in (1, 130):
        shell(args.fallback_shell)
        return
    picked.check_returncode()
    selection = picked.stdout.decode().removesuffix("\0")
    target = choices[selection]
    if target is None:
        shell(args.fallback_shell)
        return
    server, session_id = target
    attached = subprocess.run(
        ["tmux", "-N", "if-shell", "-F", "#{==:#{pid}/#{start_time}," + server + "}",
         "attach-session -t " + shlex.quote(session_id), "run-shell 'exit 1'"], check=False,
    )
    if attached.returncode:
        print(f"mux-start: could not attach to {session_id}; starting a shell", file=sys.stderr, flush=True)
        shell(args.fallback_shell)


if __name__ == "__main__":
    main()
