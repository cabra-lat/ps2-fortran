#!/usr/bin/env python3
"""
Universal PS2 Remote Controller & Telemetry Bridge for ps2-fortran games.

Works in two transports transparently:
  1) Live PS2Link host: bridge (`--serve`): launches any ELF on real PS2 (`ps2client`)
     with `remote` enabled, bridges UDP `127.0.0.1:5555` <-> `host:.ps2_remote_cmd` /
     `host:.ps2_remote_state`, and forwards telemetry + screenshots.
  2) Direct UDP `5555`: talks straight to standalone OPL/MC ELFs linking `ps2sdk_remote`
     with embedded net IRX modules (like `ps2-orbital/remote.py`).

Examples:
  # Serve any single-ELF PS2 game via PS2Link + open local UDP 5555 bridge:
  scripts/ps2-remote.py --serve examples/sdf_ps2/sdf_ps2.elf --cwd examples/sdf_ps2/captures

  # Query live telemetry (FPS, frametime, mesh/scene state):
  scripts/ps2-remote.py --state

  # Tap DualShock 2 buttons, hold analog sticks, run built-in commands, or take shots:
  scripts/ps2-remote.py --tap SELECT
  scripts/ps2-remote.py --pad 0 --lx 1.0 --btn L2 --repeat 10
  scripts/ps2-remote.py --cmd "SHOT host:remote_live.tga"
  scripts/ps2-remote.py --cmd BENCH
  scripts/ps2-remote.py --cmd QUIT

  # Interactive PC keyboard controller:
  scripts/ps2-remote.py
"""
import argparse
import collections
import os
import select
import signal
import socket
import subprocess
import sys
import termios
import threading
import time
import tty

DEFAULT_CLIENT_HOST = "127.0.0.1"
DEFAULT_PS2_IP = "192.168.2.2"
DEFAULT_PORT = 5555

PAD_MASKS = {
    "SELECT": 0x0001,
    "L3": 0x0002,
    "R3": 0x0004,
    "START": 0x0008,
    "UP": 0x0010,
    "RIGHT": 0x0020,
    "DOWN": 0x0040,
    "LEFT": 0x0080,
    "L2": 0x0100,
    "R2": 0x0200,
    "L1": 0x0400,
    "R1": 0x0800,
    "TRIANGLE": 0x1000,
    "CIRCLE": 0x2000,
    "CROSS": 0x4000,
    "SQUARE": 0x8000,
}


def parse_btn_mask(spec: str) -> int:
    if not spec:
        return 0
    mask = 0
    for tok in spec.replace("|", ",").split(","):
        tok = tok.strip().upper()
        if not tok:
            continue
        if tok in PAD_MASKS:
            mask |= PAD_MASKS[tok]
        else:
            mask |= int(tok, 0)
    return mask & 0xFFFF


def float_to_axis(v: float) -> int:
    v = max(-1.0, min(1.0, v))
    return max(0, min(255, int(round(128.0 + v * 127.0))))


def find_ps2client() -> str:
    env_dev = os.environ.get("PS2DEV", "")
    candidates = [
        os.path.join(env_dev, "bin", "ps2client") if env_dev else "",
        os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".ps2dev", "bin", "ps2client")),
        "ps2client",
    ]
    for c in candidates:
        if c and (os.path.isfile(c) or c == "ps2client"):
            return c
    return "ps2client"


def send_udp(sock, addr, msg: str):
    sock.sendto(msg.encode("ascii"), addr)


def query_state(sock, addr, timeout=1.2):
    sock.settimeout(timeout)
    send_udp(sock, addr, "STATE")
    try:
        data, _ = sock.recvfrom(1024)
        return data.decode("ascii", errors="replace").strip()
    except socket.timeout:
        return None


class HostBridge:
    def __init__(self, cwd: str, port: int):
        self.cwd = os.path.abspath(cwd)
        self.cmd_path = os.path.join(self.cwd, ".ps2_remote_cmd")
        self.cmd_tmp = os.path.join(self.cwd, ".ps2_remote_cmd.tmp")
        self.state_path = os.path.join(self.cwd, ".ps2_remote_state")
        self.seq = 0
        self.ring = collections.deque(maxlen=14)
        self.lock = threading.Lock()
        self.stop_event = threading.Event()
        self.quit_seen = threading.Event()
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.sock.bind(("127.0.0.1", port))
        self.sock.settimeout(0.1)

        with open(self.cmd_path, "w", encoding="ascii") as f:
            f.write("")
        if os.path.exists(self.state_path):
            os.remove(self.state_path)

    def push_cmd(self, raw_cmd: str):
        line = raw_cmd.strip()
        if not line:
            return 0
        with self.lock:
            self.seq += 1
            cur_seq = self.seq
            self.ring.append(f"{cur_seq} {line}\n")
            with open(self.cmd_tmp, "w", encoding="ascii") as f:
                f.writelines(self.ring)
            os.replace(self.cmd_tmp, self.cmd_path)
        if line.upper() in ("QUIT", "OPL", "OSDSYS"):
            self.quit_seen.set()
        return cur_seq

    def read_state_for_seq(self, min_seq: int, timeout: float = 0.85) -> str:
        deadline = time.monotonic() + timeout
        last_seen = ""
        while time.monotonic() < deadline and not self.stop_event.is_set():
            if os.path.isfile(self.state_path):
                try:
                    with open(self.state_path, "r", encoding="ascii", errors="replace") as f:
                        txt = f.read().strip()
                    if txt:
                        parts = txt.split(" ", 1)
                        if parts[0].isdigit():
                            ack_seq = int(parts[0])
                            payload = parts[1] if len(parts) > 1 else ""
                            last_seen = payload
                            if ack_seq >= min_seq:
                                return payload
                        else:
                            return txt
                except OSError:
                    pass
            time.sleep(0.025)
        return last_seen

    def run_udp_loop(self):
        while not self.stop_event.is_set():
            try:
                data, peer = self.sock.recvfrom(1024)
            except socket.timeout:
                continue
            except OSError:
                break
            msg = data.decode("ascii", errors="replace").strip()
            if not msg:
                continue
            seq = self.push_cmd(msg)
            upper = msg.upper()
            if upper in ("STATE", "PING"):
                def _reply(target_peer=peer, target_seq=seq):
                    st = self.read_state_for_seq(target_seq, timeout=0.9)
                    reply = f"STATE {st or 'TIMEOUT'}\n".encode("ascii")
                    try:
                        self.sock.sendto(reply, target_peer)
                    except OSError:
                        pass
                threading.Thread(target=_reply, daemon=True).start()

    def close(self):
        self.stop_event.set()
        try:
            self.sock.close()
        except OSError:
            pass


def serve_ps2(args) -> int:
    cwd = os.path.abspath(args.cwd)
    os.makedirs(cwd, exist_ok=True)
    elf_abs = os.path.abspath(args.serve)
    if not os.path.isfile(elf_abs):
        print(f"error: ELF not found: {elf_abs}", file=sys.stderr)
        return 2
    rel_elf = os.path.relpath(elf_abs, cwd)
    ps2client = find_ps2client()

    if not args.no_reset:
        rc = subprocess.run([ps2client, "-h", args.ps2_ip, "-t", "30", "resetcheck"], cwd=cwd).returncode
        if rc != 0:
            return rc

    bridge = HostBridge(cwd, args.port)
    udp_thread = threading.Thread(target=bridge.run_udp_loop, daemon=True)
    udp_thread.start()

    cmd = [ps2client, "-h", args.ps2_ip, "-t", "3600", "-e", "__PS2_DONE__ 0", "execee", f"host:{rel_elf}", "remote"]
    print(f"[ps2-remote] Serving {rel_elf} on {args.ps2_ip} | UDP bridge 127.0.0.1:{args.port}", flush=True)
    proc = subprocess.Popen(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)

    def handle_sig(_sig, _frame):
        bridge.push_cmd("QUIT")
        time.sleep(0.2)
        if proc.poll() is None:
            proc.terminate()

    signal.signal(signal.SIGINT, handle_sig)
    signal.signal(signal.SIGTERM, handle_sig)

    try:
        assert proc.stdout is not None
        for line in proc.stdout:
            sys.stdout.write(line)
            sys.stdout.flush()
            if "__PS2_DONE__" in line:
                break
        rc = proc.wait(timeout=10)
        return rc
    except subprocess.TimeoutExpired:
        proc.kill()
        return 1
    finally:
        bridge.close()


def interactive(host: str, port: int):
    addr = (host, port)
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    print(f"PS2 Remote -> {host}:{port}")
    print("Controls:")
    print("  W/S/A/D = L-Stick    I/K/J/L = R-Stick    Q/E = L2/R2    U/O = L1/R1")
    print("  1=Cross  2=Circle  3=Square  4=Triangle   H=Select(HUD)  Enter=Start")
    print("  P=Query State   F=Screenshot   X=Quit PS2 App   Esc=Exit remote")

    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    try:
        tty.setcbreak(fd)
        while True:
            r, _, _ = select.select([sys.stdin], [], [], 0.05)
            if not r:
                continue
            ch = sys.stdin.read(1)
            if ch in ("\x1b", "\x03"):
                break
            c = ch.lower()
            if c == "w":
                send_udp(sock, addr, "PAD 0 0 128 0 128 128 10")
            elif c == "s":
                send_udp(sock, addr, "PAD 0 0 128 255 128 128 10")
            elif c == "a":
                send_udp(sock, addr, "PAD 0 0 0 128 128 128 10")
            elif c == "d":
                send_udp(sock, addr, "PAD 0 0 255 128 128 128 10")
            elif c == "i":
                send_udp(sock, addr, "PAD 0 0 128 128 128 0 10")
            elif c == "k":
                send_udp(sock, addr, "PAD 0 0 128 128 128 255 10")
            elif c == "j":
                send_udp(sock, addr, "PAD 0 0 128 128 0 128 10")
            elif c == "l":
                send_udp(sock, addr, "PAD 0 0 128 128 255 128 10")
            elif c == "q":
                send_udp(sock, addr, "PAD 0 0100 128 128 128 128 10")
            elif c == "e":
                send_udp(sock, addr, "PAD 0 0200 128 128 128 128 10")
            elif c == "u":
                send_udp(sock, addr, "PAD 0 0400 128 128 128 128 10")
            elif c == "o":
                send_udp(sock, addr, "PAD 0 0800 128 128 128 128 10")
            elif c == "1":
                send_udp(sock, addr, "TAP 0 4000")
            elif c == "2":
                send_udp(sock, addr, "TAP 0 2000")
            elif c == "3":
                send_udp(sock, addr, "TAP 0 8000")
            elif c == "4":
                send_udp(sock, addr, "TAP 0 1000")
            elif c == "h":
                send_udp(sock, addr, "TAP 0 0001")
            elif ch in ("\r", "\n"):
                send_udp(sock, addr, "TAP 0 0008")
            elif c == "f":
                send_udp(sock, addr, "SHOT host:remote_shot.tga")
                print("\rRequested screenshot host:remote_shot.tga")
            elif c == "x":
                send_udp(sock, addr, "QUIT")
                print("\rSent QUIT")
            elif c == "p":
                st = query_state(sock, addr, timeout=0.9)
                print(f"\r{st or 'TIMEOUT'}")
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
        print()


def main():
    ap = argparse.ArgumentParser(description="Universal PS2 Remote Controller & PS2Link UDP Bridge")
    ap.add_argument("--serve", help="Run ELF on PS2 with PS2Link host: remote bridge + UDP server")
    ap.add_argument("--cwd", default=".", help="Working directory for host: files when using --serve")
    ap.add_argument("--ps2-ip", default=DEFAULT_PS2_IP, help="PS2 IP address for ps2client in --serve")
    ap.add_argument("--no-reset", action="store_true", help="Skip ps2client resetcheck before --serve")
    ap.add_argument("--host", default=DEFAULT_CLIENT_HOST, help="Target UDP host (127.0.0.1 for bridge, or PS2 IP)")
    ap.add_argument("--port", type=int, default=DEFAULT_PORT, help="UDP port (default: 5555)")
    ap.add_argument("--state", action="store_true", help="Query live PS2 telemetry once")
    ap.add_argument("--cmd", help="Send raw remote command (e.g. 'BENCH', 'SHOT host:a.tga', 'HUD 2', 'QUIT')")
    ap.add_argument("--pad", type=int, choices=[0, 1], help="Inject virtual DualShock 2 state on port 0 or 1")
    ap.add_argument("--lx", type=float, default=0.0, help="Left stick X [-1..1] for --pad")
    ap.add_argument("--ly", type=float, default=0.0, help="Left stick Y [-1..1] for --pad")
    ap.add_argument("--rx", type=float, default=0.0, help="Right stick X [-1..1] for --pad")
    ap.add_argument("--ry", type=float, default=0.0, help="Right stick Y [-1..1] for --pad")
    ap.add_argument("--btn", default="", help="Comma-separated buttons or hex mask for --pad / --tap")
    ap.add_argument("--ttl", type=int, default=20, help="Hold duration in frames for --pad (default: 20)")
    ap.add_argument("--tap", help="Tap button(s) for 1 frame (e.g. 'SELECT', 'CROSS', 'SQUARE,L1')")
    ap.add_argument("--pad-port", type=int, default=0, choices=[0, 1], help="Port for --tap (default: 0)")
    ap.add_argument("--repeat", type=int, default=1, help="Repeat --cmd/--pad N times at 20 Hz")
    args = ap.parse_args()

    if args.serve:
        return serve_ps2(args)

    addr = (args.host, args.port)
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    if args.state:
        st = query_state(sock, addr, timeout=1.5)
        print(st or "TIMEOUT")
        return 0 if st and st != "STATE TIMEOUT" else 1

    if args.tap:
        mask = parse_btn_mask(args.tap)
        send_udp(sock, addr, f"TAP {args.pad_port} {mask:04x}")
        return 0

    if args.pad is not None:
        mask = parse_btn_mask(args.btn)
        msg = (
            f"PAD {args.pad} {mask:04x} "
            f"{float_to_axis(args.lx)} {float_to_axis(args.ly)} "
            f"{float_to_axis(args.rx)} {float_to_axis(args.ry)} {args.ttl}"
        )
        for i in range(args.repeat):
            send_udp(sock, addr, msg)
            if i + 1 < args.repeat:
                time.sleep(0.05)
        return 0

    if args.cmd:
        for i in range(args.repeat):
            send_udp(sock, addr, args.cmd)
            if i + 1 < args.repeat:
                time.sleep(0.05)
        return 0

    interactive(args.host, args.port)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
