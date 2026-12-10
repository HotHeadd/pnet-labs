#!/usr/bin/env python3
"""Compare matched synthetic loads on a temporary loopback SFU on RTC."""

import os
from pathlib import Path
import re
import secrets
import statistics
import subprocess
import tempfile
import time
import urllib.request


URL = "http://127.0.0.1:17880"
METRICS = "http://127.0.0.1:17890/metrics"
HERTZ = os.sysconf("SC_CLK_TCK")
TX_BYTES = Path("/sys/class/net/lo/statistics/tx_bytes")


def sample(pid):
    stat = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    ticks = int(stat[11]) + int(stat[12])
    status = Path(f"/proc/{pid}/status").read_text().splitlines()
    rss = next(line for line in status if line.startswith("VmRSS:")).split()[1]
    return time.monotonic(), ticks, int(rss) / 1024, int(TX_BYTES.read_text())


def summary(label, values, units):
    print(
        f"{label}: median {statistics.median(values):.2f}, "
        f"range {min(values):.2f}–{max(values):.2f} {units}; samples={len(values)}",
        flush=True,
    )


def histograms():
    with urllib.request.urlopen(METRICS, timeout=3) as response:
        rows = response.read().decode().splitlines()
    result = {}
    for metric in ("livekit_jitter_us", "livekit_rtt_ms"):
        buckets = {}
        for line in rows:
            if line.startswith(metric + "_bucket{"):
                boundary = re.search(r'\ble="([^"]+)"', line)
                if boundary:
                    bound = float(boundary[1])
                    buckets[bound] = buckets.get(bound, 0) + int(float(line.split()[-1]))
        result[metric] = buckets
    return result


def report_histograms(before, after):
    for metric, label, factor in (
        ("livekit_jitter_us", "RTCP jitter", 0.001), ("livekit_rtt_ms", "RTCP RTT", 1),
    ):
        brackets = []
        prior_total = 0
        lower = 0
        for upper, count in sorted(after[metric].items()):
            total = count - before[metric].get(upper, 0)
            if total > prior_total:
                brackets.append((lower * factor, upper * factor, total))
            lower, prior_total = upper, total
        if not brackets:
            print(f"{label}: no nonzero observations", flush=True)
            continue
        median = next((lo, hi) for lo, hi, total in brackets if total >= prior_total / 2)
        print(
            f"{label}: median bucket ({median[0]:g}, {median[1]:g}], "
            f"observed buckets ({brackets[0][0]:g}, {brackets[-1][1]:g}] ms; samples={prior_total}",
            flush=True,
        )


with tempfile.TemporaryDirectory(prefix="sa7-load-") as directory:
    root = Path(directory)
    key = "sa7-load-only"
    secret = secrets.token_urlsafe(36)
    config = root / "livekit.yaml"
    config.write_text(
        "port: 17880\nbind_addresses: ['127.0.0.1']\nprometheus:\n  port: 17890\n"
        "rtc:\n  node_ip: 127.0.0.1\n  udp_port: 46000\n  tcp_port: 17881\n"
        "  enable_loopback_candidate: true\n"
        "  interfaces:\n    includes: [lo]\n"
        f"room:\n  auto_create: false\nkeys:\n  {key}: {secret}\n"
    )
    config.chmod(0o600)
    env = dict(os.environ, LIVEKIT_API_KEY=key, LIVEKIT_API_SECRET=secret, LIVEKIT_LEGACY_AUTH="1")
    cli = ["/usr/local/bin/lk", "--url", URL]
    version = subprocess.check_output(["/usr/local/bin/livekit-server", "--version"], text=True).strip()
    cli_version = subprocess.check_output(["/usr/local/bin/lk", "--version"], text=True).strip()
    print(f"{version}; {cli_version}", flush=True)
    with (root / "server.log").open("w") as server_log:
        server = subprocess.Popen(
            ["/usr/local/bin/livekit-server", "--config", str(config)],
            stdout=server_log, stderr=subprocess.STDOUT,
        )
        try:
            for attempt in range(20):
                if server.poll() is not None:
                    raise RuntimeError(f"Temporary SFU exited with code {server.returncode}")
                try:
                    with urllib.request.urlopen(URL, timeout=1):
                        break
                except OSError:
                    if attempt == 19:
                        raise
                    time.sleep(0.25)
            for participants in (2, 4, 6):
                room = f"sa7-load-{participants}"
                subprocess.run(
                    [*cli, "room", "create", "--empty-timeout", "45", room],
                    env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                    check=True, timeout=8,
                )
                print(
                    f"\n{participants} participants: one publisher + {participants - 1} subscribers; "
                    "VP8 low, no simulcast, 15 s, 127.0.0.1 / UDP 46000",
                    flush=True,
                )
                before = histograms()
                with (root / "load.log").open("w+") as load_log:
                    load = subprocess.Popen(
                        [*cli, "load-test", "--room", room, "--duration", "15s",
                         "--video-publishers", "1", "--subscribers", str(participants - 1),
                         "--video-resolution", "low", "--video-codec", "vp8",
                         "--no-simulcast", "--num-per-second", "5"],
                        env=env, stdout=load_log, stderr=subprocess.STDOUT,
                    )
                    try:
                        time.sleep(3)
                        previous = sample(server.pid)
                        cpu, ram, network = [], [], []
                        for _ in range(8):
                            if load.poll() is not None:
                                break
                            time.sleep(1)
                            current = sample(server.pid)
                            elapsed = current[0] - previous[0]
                            cpu.append((current[1] - previous[1]) / HERTZ / elapsed * 100)
                            ram.append(current[2])
                            network.append((current[3] - previous[3]) * 8 / elapsed / 1e6)
                            previous = current
                        status = load.wait(timeout=25)
                        load_log.seek(0)
                        for line in load_log:
                            if "sa7-load-only" not in line and secret not in line:
                                print(line.rstrip())
                        if status != 0 or not cpu:
                            raise RuntimeError(f"Load generator did not complete (exit {status})")
                        summary("SFU CPU", cpu, "% of one vCPU")
                        summary("SFU RSS", ram, "MiB")
                        summary("Loopback TX", network, "Mbit/s")
                        report_histograms(before, histograms())
                    finally:
                        if load.poll() is None:
                            load.kill()
                            load.wait()
        finally:
            if server.poll() is None:
                server.terminate()
                try:
                    server.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    server.kill()
                    server.wait()
