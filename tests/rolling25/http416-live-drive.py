#!/usr/bin/env python3
"""Single bounded read-only-media KVM lab, no host/external guest networking."""
import json, os, re, select, socket, subprocess, sys, time
from pathlib import Path
pid=int(sys.argv[1])
root=Path("live-proof").resolve()
serial_log=root/"serial.log"
def alive():
    os.kill(pid,0)
def connect(path,deadline):
    while time.monotonic()<deadline:
        alive()
        s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM)
        try:
            s.connect(str(path));return s
        except OSError:
            s.close();time.sleep(.25)
    raise RuntimeError(f"socket unavailable: {path.name}")
def collect(s,seconds,condition):
    end=time.monotonic()+seconds
    stream=serial_log.read_text()[-200000:] if serial_log.exists() else ""
    if condition(stream): return stream
    while time.monotonic()<end:
        alive()
        r,_,_=select.select([s],[],[],min(1,max(0,end-time.monotonic())))
        if r:
            b=s.recv(65536)
            if not b: raise RuntimeError("serial disconnected")
            text=b.decode("utf-8","replace").replace("\r","")
            with serial_log.open("a") as f: f.write(text)
            stream=(stream+text)[-200000:]
            if condition(stream): return stream
    raise RuntimeError("serial phase timed out")
serial=connect(root/"serial.sock",time.monotonic()+30)
try:
    # First prove an actual shell prompt. The command echo cannot impersonate
    # the marker as it formats the middle field at runtime.
    collect(serial,180,lambda s: bool(re.search(r"(?:# |root@[^ ]+)",s)))
    serial.sendall(b"printf '\\nAYUS_%s_READY\\n' LIVE\n")
    collect(serial,20,lambda s: "\nAYUS_LIVE_READY\n" in s)
    print("SERIAL_PREFLIGHT_PASS",flush=True)
    # Bootstrap is one line, media mount itself emits a visible status before
    # anything from the guest scripts. All bytes go through the private serial.
    serial.sendall(b"mkdir -p /mnt/ayuslab; for n in {1..20}; do test -e /dev/disk/by-label/AYUSLAB && break; sleep 1; done; mount -o ro,nodev,nosuid /dev/disk/by-label/AYUSLAB /mnt/ayuslab && printf '\\nAYUS_%s_MOUNTED\\n' TOOLS && bash /mnt/ayuslab/entry.sh; printf '\\nAYUS_LIVE_GATE_EXIT %s\\n' \"$?\"\n")
    collect(serial,30,lambda s: "\nAYUS_TOOLS_MOUNTED\n" in s)
    print("TOOLS_MOUNT_SERIAL_PASS",flush=True)
    stream=collect(serial,600,lambda s: bool(re.search(r"\nAYUS_LIVE_GATE_EXIT [0-9]+\n",s)))
    rc=int(re.findall(r"\nAYUS_LIVE_GATE_EXIT ([0-9]+)\n",stream)[-1])
    if rc!=0: raise RuntimeError(f"Live gate failed: exit {rc}")
    raw=serial_log.read_text()
    for marker in ["AYUS_LIVE_MEDIA_HASHES_PASS","CANDIDATE_SIGNED_PACKAGE_UPGRADE_PASS",
                   "NATIVE_HTTP416_ALPM_SIGNED_RECOVERY_PASS",
                   "NATIVE_CONFIGURATION_PRESERVED_PASS","NATIVE_PACKAGE_AND_RANGE_PASS",
                   "LIVE_GUI_PROCESS_STARTED"]:
        assert re.search(r"(?m)^"+marker+r"$",raw),marker
    assert re.search(r"(?m)^NATIVE_LANDLOCK_ABI [1-9][0-9]*$",raw)
    qmp=connect(root/"qmp.sock",time.monotonic()+10)
    qmp.settimeout(10);reader=qmp.makefile("rb");hello=json.loads(reader.readline())
    assert "QMP" in hello
    def execute(command,args=None):
        d={"execute":command}
        if args is not None:d["arguments"]=args
        qmp.sendall(json.dumps(d).encode()+b"\n")
        while True:
            result=json.loads(reader.readline())
            if "error" in result: raise RuntimeError(result["error"])
            if "return" in result:return result["return"]
    execute("qmp_capabilities")
    for n in range(1,9):
        ppm=root/f"native-software-{n}.ppm"
        execute("screendump",{"filename":str(ppm)})
        result=subprocess.run(["tesseract",str(ppm),"stdout","--psm","6"],capture_output=True,text=True,timeout=10)
        text=result.stdout
        (root/f"native-software-{n}.txt").write_text(text)
        if re.search(r"(?i)(Actualizaciones|Updates)",text) and re.search(r"(?i)(AyusOS Software|Actualizar todo|Update all)",text):
            (root/"ui-proof.log").write_text("LIVE_SIGNED_PACKAGE_GUI_PASS\n")
            print("LIVE_SIGNED_PACKAGE_GUI_PASS",flush=True)
            print(text,flush=True)
            break
        time.sleep(4)
    else: raise RuntimeError("native GUI not recognizable; no alternate renderer")
    qmp.close()
finally:
    serial.close()
