"""Run with the stage 01 packages installed; never touch the user's history."""

import os
from pathlib import Path
import subprocess
import tempfile
import time


def check():
    zdotdir = Path(__file__).resolve().parents[3] / "zsh"
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        env = dict(os.environ, HOME=tmp, ZDOTDIR=str(zdotdir), XDG_CACHE_HOME=tmp,
                   XDG_STATE_HOME=tmp, XDG_DATA_HOME=tmp, SSH_AUTH_SOCK="/dev/null")
        # Do not launch agents from the test shells.
        agent = root / "ssh-agent"
        agent.write_text("#!/bin/sh\nexit 0\n")
        agent.chmod(0o700)
        env["PATH"] = f"{root}:{env['PATH']}"
        command = ["zsh", "-ic", """
            (( $+functions[compdef] && $+functions[_zsh_autosuggest_start] &&
               $+functions[_zsh_highlight_highlighter_main_paint] &&
               $+functions[prompt_starship_precmd] )) || exit 1
            [[ -n $_comps[git] && $PROMPT == *starship* && -n $STARSHIP_SESSION_KEY ]] || exit 2
            print -r -- "$STARSHIP_SESSION_KEY"
        """]

        def sessions(count=1):
            procs = [subprocess.Popen(command, env=env, stdout=subprocess.PIPE,
                                      stderr=subprocess.PIPE) for _ in range(count)]
            results = [p.communicate(timeout=30) for p in procs]
            assert all(p.returncode == 0 for p in procs), results
            assert not any(err for _, err in results), results
            assert len(set(out for out, _ in results)) == count

        sessions(3)
        dump, = root.glob("zsh/*/zcompdump")
        compiled = dump.with_suffix(".zwc")
        init, = dump.parent.glob("starship-*.zsh")
        assert compiled.stat().st_size and init.stat().st_size
        assert list(dump.parent.glob("highlighters/main/*.zwc"))
        stamps = {f: f.stat().st_mtime_ns for f in (dump, compiled, init)}
        sessions()
        assert all(f.stat().st_mtime_ns == stamp for f, stamp in stamps.items())
        os.utime(dump, (1, 1))
        compiled.unlink()
        init.write_text("")
        sessions()
        assert time.time() - dump.stat().st_mtime < 60
        assert compiled.stat().st_size and init.stat().st_size
        # Simulate an updated Starship binary and a broken compiled plugin.
        wrapper = root / "starship"
        wrapper.write_text('#!/bin/sh\nexec /usr/bin/starship "$@"\n')
        wrapper.chmod(0o700)
        plugin = dump.parent / "zsh-autosuggestions.zsh.zwc"
        plugin.unlink()
        plugin.write_bytes(b"broken")
        sessions()
        assert plugin.stat().st_size > 6
        assert any(f != init for f in dump.parent.glob("starship-*.zsh"))
        env["XDG_CACHE_HOME"] = str(agent)  # Not a directory: use original sources.
        sessions()


if __name__ == "__main__":
    check()
