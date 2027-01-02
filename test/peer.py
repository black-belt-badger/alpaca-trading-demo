"""Installed Demo oracle. Only run inside the pinned Client namespace harness."""
from contextlib import contextmanager
import fcntl
from itertools import product
import json
import os
from pathlib import Path
import select
import signal
import socket
import ssl
import subprocess
import sys
import time
from urllib.parse import quote

HOST = "paper-api.alpaca.markets"
LOCAL = "127.0.0.1"
ROWS = (6, 15, 12, 13, 28, 21, 30, 24, 26)
KEY = "synthetic+key"
SECRET = "dummy%secret"
TAG = "private +λ%2F&="
AID = "eeeeeeee-0000-4000-8000-000000000001"
PID = "eeeeeeee-0000-4000-8000-000000000002"
OID = "eeeeeeee-0000-4000-8000-000000000003"
OTHER = "eeeeeeee-0000-4000-8000-000000000004"
TARGETS = ("account", "clock", "assets?status=active&asset_class=us_equity",
           "assets/" + AID, "positions", "orders?status=all&limit=1", "positions/" + PID,
           "orders/" + OID, "orders:by_client_order_id?client_order_id=" + quote(TAG, safe=""))
asset = dict(id=AID, name="Unlisted example", symbol="ORACLE", exchange="NYSE",
             status="active", tradable=False, fractionable=True, marginable=False,
             shortable=True, cusip="private-cusip", **{"class": "us_equity"})
position = dict(asset_id=PID, symbol="FAKE", exchange="", asset_class="us_equity",
                asset_marginable=False, side="short", qty="-2", avg_entry_price="3",
                cost_basis="-6", market_value="-8", unrealized_pl="-2", unrealized_plpc="-0.333",
                current_price="4", lastday_price="4", change_today="0",
                unrealized_intraday_pl="0", unrealized_intraday_plpc="0")
sparse = dict(type="market", time_in_force="day", notional=None)
order = dict(sparse, id=OID, client_order_id=TAG)
defaults = [
    dict(id=OTHER, status="PRIVATE", equity="54321.987"),
    dict(timestamp="2034-02-01T10:00:00Z", is_open=False,
         next_open="2034-02-01T14:30:00Z", next_close="2034-02-01T21:00:00Z"),
    [asset, dict(asset, id=OTHER)], asset, [position, dict(position, asset_id=OTHER)],
    [order], dict(position, current_price="8"), dict(order, status="new"), dict(order, status="filled")
]


def require(ok, label):
    if not ok:
        raise RuntimeError(label)


require(socket.if_nameindex() == [(1, "lo")], "loopback")
require(Path("bundle").samefile("/etc/ssl/certs/ca-certificates.crt"), "private mount")
require(Path("/etc/nsswitch.conf").read_text() == "hosts: files\n", "files only")
require({a[4] for a in socket.getaddrinfo(HOST, 443)} == {(LOCAL, 443)}, "private origin")
Path("conf").write_text("[req]\ndistinguished_name=names\n[names]\n")


def cert(name, domain, issuer=None):
    cmd = ["openssl", "req", "-config", "conf", "-nodes", "-newkey", "ec",
           "-pkeyopt", "ec_paramgen_curve:prime256v1", "-keyout", name + ".key",
           "-subj", "/CN=" + domain, "-x509", "-days", "1", "-out", name]
    if issuer:
        cmd += ["-CA", issuer, "-CAkey", issuer + ".key", "-addext", "subjectAltName=DNS:" + domain]
    else:
        cmd += ["-addext", "basicConstraints=critical,CA:TRUE"]
    subprocess.run(cmd, check=True, capture_output=True)
    if issuer:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(name, name + ".key")
        context.sni_callback = lambda conn, host, ctx: seen.append(host)
        return context


seen = []
cert("bundle", "Demo")
cert("stranger", "Unknown")
good = cert("leaf", HOST, "bundle")
foreign = cert("untrusted", HOST, "stranger")
wrong = cert("wrong", "else.invalid", "bundle")
sinks = []
for port in (443, 8001, 8002):
    sink = socket.socket()
    sink.bind((LOCAL, port))
    sink.listen()
    sink.settimeout(15)
    sinks.append(sink)
    with socket.create_connection(sink.getsockname()) as probe:
        probe.sendall(b"ok")
        require(select.select(sinks, [], [], 1)[0] == [sink], "sink detection")
        with sink.accept()[0] as check:
            require(check.recv(2) == b"ok", "sink control")
    require(not select.select(sinks, [], [], 0)[0], "counter reset")

env = {k: "http://127.0.0.1:8001" for k in
       ("ALL_PROXY", "all_proxy", "HTTP_PROXY", "http_proxy", "HTTPS_PROXY", "https_proxy")}
env.update(APCA_API_BASE_URL="http://127.0.0.1:8002", APCA_API_KEY_ID="fallback",
           APCA_API_SECRET_KEY="poison", ALPACA_PAPER_KEY_ID=KEY, ALPACA_PAPER_SECRET_KEY=SECRET,
           SSL_CERT_FILE="stranger", SSLKEYLOGFILE="leak", SYSTEM_CERTIFICATE_PATH="stranger")
cases = calls = 0


def exchange(i, context, status, value, headers, stall):
    global calls
    with sinks[0].accept()[0] as sock:
        sock.settimeout(10)
        try:
            tls = context.wrap_socket(sock, server_side=True)
        except ssl.SSLError:
            require(context is not good, "valid certificate rejected")
            return
        with tls:
            require(context is good, "bad certificate accepted")
            data = b""
            while b"\r\n\r\n" not in data:
                block = tls.recv(4096)
                require(block and len(data) < 4096, "request length")
                data += block
            expected = (f"GET /v2/{TARGETS[i]} HTTP/1.1\r\nHost: {HOST}\r\nConnection: close\r\n"
                        f"Accept-Encoding: identity\r\nAPCA-API-KEY-ID: {KEY}\r\n"
                        f"APCA-API-SECRET-KEY: {SECRET}\r\n\r\n")
            require(data == expected.encode() and not tls.pending(), "wire mismatch")
            calls += 1
            if stall:
                tls.settimeout(37)
                require(not tls.recv(1), "timeout cleanup")
                return
            body = json.dumps(value).encode()
            length = "" if "Content-Length" in headers else f"Content-Length: {len(body)}\r\n"
            tls.sendall((f"HTTP/1.1 103 Early\r\n\r\nHTTP/1.1 {status} private-message\r\n"
                         f"X-Private: hidden-header\r\n{headers}{length}\r\n").encode() + body)


@contextmanager
def launch(stdout):
    binary = sys.argv[1]
    piped = stdout == subprocess.PIPE
    command = [binary + ".supervise", binary] if piped else [binary, "--paper-read-check"]
    with subprocess.Popen(command, env=env, stdout=stdout, stderr=subprocess.PIPE) as child:
        try:
            yield child
        finally:
            if piped and child.poll() is None:
                # Give the supervisor time to stop and reap the installed Demo.
                child.terminate()
                try:
                    child.wait(timeout=7)
                except subprocess.TimeoutExpired:
                    child.kill()


def run(changes=None, skips=(), stop=None, reason="", status=200, headers="", context=good,
        stall=False, setup=False, stdout=subprocess.PIPE):
    global cases
    cases += 1
    bodies = defaults.copy()
    for i, body in (changes or {}).items():
        bodies[i] = body
    start = time.monotonic()
    expected = ["paper"]
    attempts = 0
    with launch(stdout) as child:
        for i, row in enumerate(ROWS):
            if stop is not None and i > stop:
                outcome = "unattempted"
            elif i in skips:
                outcome = "unverified · no existing identifier"
            else:
                attempts += 1
                outcome = "failed " + reason if i == stop else "200 verified"
                if not setup:
                    exchange(i, context, status if i == stop else 200, bodies[i],
                             headers if i == stop else "", stall)
            expected.append(f"{row} {outcome}")
        expected.append(f"requests {attempts}")
        out, err = child.communicate(timeout=10)
        output_failure = stdout != subprocess.PIPE
        require(child.returncode == int(stop is not None or output_failure), f"exit case {cases}")
        # Exact bytes also exclude all raw and escaped data, even on failure.
        receipt = None if output_failure else ("\n".join(expected) + "\n").encode()
        require(not err and out == receipt, f"receipt case {cases}")
    require(not select.select(sinks, [], [], 0)[0] and not Path("leak").exists(), "extra traffic or log")
    elapsed = time.monotonic() - start
    require(elapsed < 270 and (not stall or 29 < elapsed < 40), "deadline")


@contextmanager
def blocked(count):
    """Keep the reader open and the pipe full until the child has exited."""
    global cases
    cases += 1
    reader, writer = os.pipe()
    with os.fdopen(reader, "rb") as source, os.fdopen(writer, "wb") as target:
        filler = b"x" * fcntl.fcntl(writer, fcntl.F_GETPIPE_SZ)
        require(os.write(writer, filler) == len(filler), "pipe capacity")
        started = time.monotonic()
        with subprocess.Popen([sys.argv[1], "--paper-read-check"], env=env if count else {},
                              stdout=target, stderr=subprocess.PIPE) as child:
            target.close()
            try:
                for i in range(count):
                    if count == 6 and i == 5:
                        # A fresh 270 seconds for output would miss the bound.
                        time.sleep(5)
                    body = [] if count == 6 and i >= 4 else defaults[i]
                    exchange(i, good, 200, body, "", False)
                time.sleep(0.5)
                require(child.poll() is None, "expected blocked receipt")
                yield child, started
                require(child.poll() is not None, "still blocked")
                require(not child.stderr.read() and source.read() == filler, "late receipt or log")
            finally:
                if child.poll() is None:
                    child.kill()
    require(not select.select(sinks, [], [], 0)[0] and not Path("leak").exists(), "extra traffic or log")


def expired(child, started):
    # Allow for process startup and scheduling. Never drain to induce exit.
    code = child.wait(timeout=started + 273 - time.monotonic())
    elapsed = time.monotonic() - started
    require(code == -signal.SIGALRM and 269 <= elapsed < 273, "overall deadline")
    print(f"PASS blocked receipt, deadline after {elapsed:.2f}s")


for holding, numbered, tagged in product((False, True), repeat=3):
    first = sparse.copy()
    if numbered:
        first["id"] = OID
    if tagged:
        first["client_order_id"] = TAG
    run({4: defaults[4] if holding else [], 5: [first, order]},
        [i for i, yes in enumerate((holding, numbered, tagged), 6) if not yes])
run({4: [], 5: []}, (6, 7, 8))
print("PASS eight presence combinations, first identifiers, empty pages and exact skips")
reader, writer = os.pipe()
os.close(reader)
with os.fdopen(writer, "wb") as broken, open("/dev/full", "wb") as full:
    for destination in (full, broken):
        run(stdout=destination)
        run({4: [], 5: []}, (6, 7, 8), stdout=destination)
print("PASS receipt output failures on full device and closed pipe after six and nine GETs")
with blocked(9) as (interrupted, _):
    interrupted.send_signal(signal.SIGINT)
    require(interrupted.wait(timeout=3) == -signal.SIGINT, "cancel blocked receipt")
print("PASS SIGINT during blocked output after nine GETs")
# Overlap the two real deadlines, with and without credentials.
with blocked(0) as missing, blocked(6) as successful:
    expired(*missing)
    expired(*successful)
print("PASS no delayed output after missing credentials or six GETs")
for i in range(9):
    run(stop=i, reason="Http 500 ServerFailure", status=500)
    run(stop=i, reason="Exhausted", headers="x-ratelimit-remaining: 0\r\n")
print("PASS every stop and quota boundary")
for code, failure in [(204, "UnexpectedSuccess"), (401, "Authentication"), (403, "Forbidden"),
                      (404, "NotFound"), (422, "ClientFailure"), (429, "Throttled"),
                      (600, "UnexpectedStatus")]:
    run(stop=0, status=code, reason=f"Http {code} {failure}")
for code in (301, 302, 303, 307, 308):
    run(stop=0, status=code, reason=f"Http {code} Redirect",
        headers="Location: http://127.0.0.1:8002/private\r\n")
for i, body in [(2, [dict(asset, id="path")]), (4, [dict(position, asset_id="../")]),
                (5, [dict(order, id="bad")]), (5, [dict(order, client_order_id="x"*129)]),
                (5, [order, {}]), (3, {}), (6, {})]:
    run({i: body}, stop=i, reason="Http 200 MalformedSuccess")
run({2: []}, stop=2, reason="NoAsset")
for tag in ("", " ", "\u2028\u2029", "a\nb"):
    run({5: [dict(order, client_order_id=tag)]}, stop=5, reason="Validation")
for i, body in [(3, dict(asset, id=OTHER)), (3, dict(asset, cusip="different")),
                (6, dict(position, asset_id=OTHER)), (7, sparse), (8, sparse),
                (7, dict(order, id=OTHER)), (7, dict(order, client_order_id="changed")),
                (8, dict(order, id=OTHER)), (8, dict(order, client_order_id="changed"))]:
    run({i: body}, stop=i, reason="Identity")
for field in ("asset_id", "group_id"):
    run({7: dict(order, **{field: AID}), 8: dict(order, **{field: OTHER})}, stop=8, reason="Identity")
run({4: [], 5: [dict(sparse, client_order_id=TAG)]}, (6, 7), stop=8,
    status=429, reason="Http 429 Throttled")
print("PASS malformed, missing and conflicting keys, statuses, redirects and no replay")
for ctx in (wrong, foreign):
    run(stop=0, reason="Client (TransportFailed Nothing)", context=ctx)
run(stop=0, reason="Client (BodyTooLarge 200)", headers="Content-Length: 33554433\r\n")
run(stop=0, reason="Client (UnsupportedEncoding 200)", headers="Content-Encoding: gzip\r\n")
run(stop=0, reason="Client (TimedOut Nothing)", stall=True)
Path("bundle").write_bytes(b"")
run(stop=0, reason="Client SetupFailed", setup=True)
require(seen == [HOST] * (calls + 2), "SNI and connection count")
print(f"PASS {cases} installed checks, {calls} exact GETs, TLS, limits, timeout and redaction")
