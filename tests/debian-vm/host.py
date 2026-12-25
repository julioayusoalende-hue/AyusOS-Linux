#!/usr/bin/env python3
"""Boot the original candidate ISO in disposable KVM, exercising real GNOME."""
import argparse
import http.server
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import threading
import time

parser=argparse.ArgumentParser()
parser.add_argument("iso",type=Path)
parser.add_argument("firmware",choices=["bios","uefi"])
parser.add_argument("results",type=Path)
args=parser.parse_args()
results=args.results.resolve()
results.mkdir(parents=True,exist_ok=True)
root=Path(__file__).resolve().parent
mode=args.firmware
assert Path("/dev/kvm").exists()
assert args.iso.is_file()
qmp_path=results/"qmp.sock"
if qmp_path.exists():qmp_path.unlink()

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path!="/guest.sh":
            self.send_error(404);return
        payload=(root/"live-guest.sh").read_bytes()
        self.send_response(200);self.end_headers();self.wfile.write(payload)
    def do_POST(self):
        m=re.fullmatch(r"/result/(\d{1,3})",self.path)
        n=int(self.headers.get("Content-Length","0"))
        if not m or not 0<n<=2_000_000:
            self.send_error(400);return
        (results/"guest.log").write_bytes(self.rfile.read(n))
        temp=results/"exit.tmp";temp.write_text(m[1]);temp.replace(results/"exit")
        self.send_response(200);self.end_headers();self.wfile.write(b"ok")

server=http.server.ThreadingHTTPServer(("127.0.0.1",8765),Handler)
threading.Thread(target=server.serve_forever,daemon=True).start()
cmd=["qemu-system-x86_64","-enable-kvm","-machine","q35","-cpu","host","-smp","4","-m","4096",
     "-cdrom",str(args.iso.resolve()),"-boot","d","-drive",f"file={results/'blank.qcow2'},format=qcow2,if=virtio",
     "-netdev","user,id=n0","-device","virtio-net-pci,netdev=n0",
     "-vga","virtio","-device","qemu-xhci","-device","usb-tablet",
     "-display","none","-qmp",f"unix:{qmp_path},server=on,wait=off","-serial",f"file:{results/'serial.log'}","-no-reboot"]
subprocess.run(["qemu-img","create","-f","qcow2",str(results/"blank.qcow2"),"40G"],check=True)
if mode=="uefi":
    code=Path("/usr/share/OVMF/OVMF_CODE_4M.fd")
    vars=Path("/usr/share/OVMF/OVMF_VARS_4M.fd")
    assert code.is_file() and vars.is_file()
    shutil.copyfile(vars,results/"OVMF_VARS.fd")
    cmd+=["-drive",f"if=pflash,format=raw,readonly=on,file={code}","-drive",f"if=pflash,format=raw,file={results/'OVMF_VARS.fd'}"]
log=(results/"qemu.log").open("w")
vm=subprocess.Popen(cmd,stdout=log,stderr=subprocess.STDOUT)
s=None
try:
    for _ in range(60):
        if qmp_path.exists():break
        assert vm.poll() is None
        time.sleep(1)
    s=socket.socket(socket.AF_UNIX);s.settimeout(30);s.connect(str(qmp_path));f=s.makefile("rwb",buffering=0)
    assert "QMP" in json.loads(f.readline())
    def qmp(name,arguments=None):
        data={"execute":name}
        if arguments is not None:data["arguments"]=arguments
        f.write(json.dumps(data).encode()+b"\n")
        while True:
            result=json.loads(f.readline())
            if "error" in result:raise RuntimeError(result["error"])
            if "return" in result:return result["return"]
    qmp("qmp_capabilities")
    def key(combo):
        qmp("human-monitor-command",{"command-line":"sendkey "+combo+" 80"})
        time.sleep(.14)
    def screen(name):
        ppm=results/(name+".ppm")
        qmp("screendump",{"filename":str(ppm)})
        png=results/(name+".png")
        subprocess.run(["convert",str(ppm),str(png)],check=True)
        ppm.unlink()
        value=subprocess.check_output(["tesseract",str(png),"stdout","-l","spa+eng","--psm","11"],text=True,stderr=subprocess.DEVNULL)
        (results/(name+".txt")).write_text(value)
        print(name,value,flush=True)
        return value
    def wait_text(name,pattern,tries=30):
        for i in range(tries):
            value=screen(f"{name}-{i:02}")
            if re.search(pattern,value,re.I):return value
            time.sleep(5)
        raise RuntimeError("No visible expected text: "+pattern)
    def type_text(text,spanish=True):
        # The candidate boots with Spanish keyboard. The physical key mappings
        # below keep ASCII test commands deterministic inside this VM.
        mapping={"/":"shift-7",":":"shift-dot","-":"slash","&":"shift-6",".":"dot"," ":"spc"} if spanish else {"/":"slash",":":"shift-semicolon","-":"minus","&":"shift-7",".":"dot"," ":"spc"}
        for ch in text:
            if ch.isascii() and ch.isalnum():
                key(("shift-" if ch.isupper() else "")+ch.lower())
            elif ch in mapping:key(mapping[ch])
            else:raise ValueError(ch)
    wait_text("boot",r"AyusOS Recovery",tries=18)
    key("down");time.sleep(1);screen("recovery-selected");key("ret")
    time.sleep(45)
    wait_text("recovery-ui",r"Recuperaci.n|Recovery|diagn.stico|Timeshift|GRUB",tries=24)
    # GNOME Alt+F2 opens the actual run dialog. Wait for this visual
    # confirmation rather than sending commands during boot.
    for i in range(18):
        key("alt-f2")
        time.sleep(2)
        value=screen(f"run-dialog-{i:02}")
        if re.search(r"Ejecutar|[Cc]omando|Run (a |an )?[Cc]ommand",value,re.I):break
        time.sleep(8)
    else: raise RuntimeError("GNOME run dialog not detected")
    type_text("gnome-terminal")
    key("ret");time.sleep(5)
    screen("terminal-before")
    type_text("curl -fs http://10.0.2.2:8765/guest.sh -o /tmp/lab.sh && bash /tmp/lab.sh "+mode)
    key("ret")
    for i in range(100):
        if (results/"exit").is_file():break
        if i%10==0:screen(f"guest-progress-{i:02}")
        assert vm.poll() is None
        time.sleep(5)
    else:raise RuntimeError("No guest result")
    screen("guest-result")
    print((results/"guest.log").read_text(),flush=True)
    assert (results/"exit").read_text()=="0"
    assert f"REAL_DEBIAN20_RECOVERY_LIVE_PASS:{mode}" in (results/"guest.log").read_text()
finally:
    if s:s.close()
    vm.terminate()
    try:vm.wait(timeout=10)
    except subprocess.TimeoutExpired:vm.kill();vm.wait()
    log.close()
    server.shutdown()
    # Do not upload a VM disk or QMP socket.
    (results/"blank.qcow2").unlink(missing_ok=True)
    qmp_path.unlink(missing_ok=True)
