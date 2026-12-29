"""Check the installed executable from an empty directory under isolation."""
import fcntl
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

binary, golden, sentinel = sys.argv[1:]
flag = "--paper-read-check"
key = "ALPACA_PAPER_KEY_ID"
secret = "ALPACA_PAPER_SECRET_KEY"
dummy = {key: "sample+private", secret: "hidden%test", "GHCRTS": "secret-option"}
bad = b"Invalid arguments. Run without arguments for offline replay.\n"
blocked = (b"paper\n6 blocked Credentials\n" +
           b"".join(str(n).encode() + b" unattempted\n" for n in (15,12,13,28,21,30,24,26)) +
           b"requests 0\n")


def check(args, env, code, output, guard=True, stdout=subprocess.PIPE):
    env = dict(env)
    if guard:
        env["LD_PRELOAD"] = sentinel
    result = subprocess.run([binary, *args], env=env, cwd=empty, stdout=stdout,
                            stderr=subprocess.PIPE, timeout=5)
    if (result.returncode, result.stdout, result.stderr) != (code, output, b""):
        sys.exit("installed CLI mismatch, status " + str(result.returncode))


def unavailable_stdout(args):
    # Close fd 1 before exec, allowing the RTS to reuse its number. Even a
    # complete opt-in must fail before credential lookup in this case.
    result = subprocess.run([binary, *args], env=dict(dummy, LD_PRELOAD=sentinel),
                            cwd=empty, preexec_fn=lambda: os.close(1),
                            stderr=subprocess.PIPE, timeout=5)
    if result.returncode != 1 or result.stderr:
        sys.exit("closed stdout did not fail silently before key lookup")
    with open(os.devnull, "rb") as readonly:
        check(args, dummy, 1, None, stdout=readonly)


def interrupt_output(args):
    reader, writer = os.pipe()
    with os.fdopen(reader, "rb") as source, os.fdopen(writer, "wb") as target:
        filler = b"x" * fcntl.fcntl(writer, fcntl.F_GETPIPE_SZ)
        if os.write(writer, filler) != len(filler):
            sys.exit("could not fill stdout pipe")
        with subprocess.Popen([binary, *args], cwd=empty, env={}, stdout=target,
                              stderr=subprocess.PIPE) as child:
            target.close()
            try:
                time.sleep(0.5)
                if child.poll() is not None:
                    sys.exit("expected blocked stdout")
                child.send_signal(signal.SIGINT)
                if child.wait(timeout=3) != -signal.SIGINT:
                    sys.exit("failed to interrupt blocked stdout")
                if child.stderr.read() or source.read() != filler:
                    sys.exit("unexpected output after cancellation")
            finally:
                if child.poll() is None:
                    child.kill()


with tempfile.TemporaryDirectory() as empty:
    # Positive controls for the same hooks, including the actual CLI key lookup.
    check([flag], dummy, 81, b"")
    for code, probe in [(82, "socket.socket()"), (83, "socket.getaddrinfo('127.0.0.1',443)")]:
        rc = subprocess.run([sys.executable, "-I", "-c", "import socket; " + probe],
                            env={"LD_PRELOAD": sentinel}, cwd=empty, capture_output=True).returncode
        if rc != code:
            sys.exit("inactive network sentinel")
    for env in ({}, dummy):
        for guard in (True, False):
            check([], env, 0, Path(golden).read_bytes(), guard)
    reader, writer = os.pipe()
    os.close(reader)
    with os.fdopen(writer, "wb") as broken, open("/dev/full", "wb") as full:
        for destination in (full, broken):
            check([], dummy, 1, None, stdout=destination)
    print("PASS offline output failures on full device and closed pipe")
    for args in ([], ["--paper"], [flag, "private"], [flag]):
        unavailable_stdout(args)
        interrupt_output(args)
    print("PASS closed and read-only stdout, SIGINT on full pipes in all modes")
    for args in ([""], ["--paper"], ["--help"], ["--"], ["--", flag], [flag, flag],
                 [flag + "=secret"], ["--key", "private"], [flag, "private"], ["url", flag],
                 [flag, "+RTS", "-RTS"], ["--RTS", flag], ["+RTS", "hidden"], [b"\xff"]):
        check(args, dummy, 1, bad)
    for var in (key, secret):
        for value in (None, "", " ", "hidden text", "\t", "a\nb", "a\x7f", "ő", b"\xff"):
            env = dict(dummy, APCA_API_KEY_ID="fallback", APCA_API_SECRET_KEY="poison")
            if value is None:
                del env[var]
            else:
                env[var] = value
            check([flag], env, 1, blocked, False)
    check([flag], {}, 1, blocked, False)
    if os.listdir(empty):
        sys.exit("unexpected output file")
print("PASS installed transcript, active key and network sentinels, exact arguments and credentials")
