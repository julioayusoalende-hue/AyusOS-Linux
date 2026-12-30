"""Use Qt accessibility actions from inside the disposable Wayland desktop."""
import gi,os,sys,time,subprocess
from pathlib import Path
gi.require_version("Atspi","2.0")
from gi.repository import Atspi
Atspi.init()

def visit(node, depth=0):
    if depth>25:
        return
    yield node
    for j in range(min(node.get_child_count(),200)):
        item=node.get_child_at_index(j)
        if item:
            yield from visit(item,depth+1)

def press(node):
    action=node.get_action_iface()
    if action:
        for i in range(action.get_n_actions()):
            kind=action.get_action_name(i).lower()
            if kind in ("press","click","activate"):
                return action.do_action(i)
    return False

mode=sys.argv[1]
seen=set()
for attempt in range(120 if mode=="wait" else 60):
    desk=Atspi.get_desktop(0)
    for i in range(desk.get_child_count()):
        app=desk.get_child_at_index(i)
        name=app.get_name() or ""
        if name not in seen:
            print("Accessible application",name,flush=True)
            seen.add(name)
        pid=app.get_process_id()
        if mode in ("auth","cancel-auth"):
            if name!="polkit-kde-authentication-agent-1":
                continue
            unit=subprocess.check_output(["systemctl","--user","show","plasma-polkit-agent.service","-p","MainPID","--value"],text=True)
            if int(unit)!=pid:
                print("AUTH_PID_MISMATCH",unit.strip(),pid,flush=True)
                continue
            nodes=list(visit(app))
            fields=[n for n in nodes if n.get_role()==Atspi.Role.PASSWORD_TEXT]
            buttons=[n for n in nodes if (n.get_name() or "").replace("&","") in ("Authenticate","OK","Autenticar","Aceptar","Unlock","Authorize")]
            if attempt in (5,15,30):
                print("POLKIT",len(fields),[(n.get_role_name(), n.get_name()) for n in nodes if n.get_role()==Atspi.Role.PUSH_BUTTON],flush=True)
            if len(fields)==1 and fields[0].get_state_set().contains(Atspi.StateType.FOCUSED):
                print("POLKIT_FOCUSED",pid,flush=True)
                if mode=="cancel-auth":
                    subprocess.run(["ydotool","key","1:1","1:0"],check=True)
                    print("POLKIT_CANCEL_SENT",pid)
                    sys.exit(0)
                subprocess.run(["ydotool","type","--file","/run/ayus-guided-vm/credential"],check=True)
                time.sleep(.3)
                subprocess.run(["ydotool","key","28:1","28:0"],check=True)
                print("POLKIT_SUBMITTED",pid)
                sys.exit(0)
            continue
        try:
            exe=Path(os.readlink(f"/proc/{pid}/exe")).name
        except OSError:
            continue
        if mode=='software-press':
            if exe!='cachyos-pi': continue
        elif exe!='ayusos-control-center':
            continue
        if mode=='explicit-row':
            nodes=[n for n in visit(app) if n.get_state_set().contains(Atspi.StateType.SHOWING)]
            target='Revisar /etc/pacman.d/cachyos-v3-mirrorlist'
            buttons=[n for n in nodes if (n.get_name() or '').replace('&','')==target and n.get_state_set().contains(Atspi.StateType.ENABLED)]
            labels=[n for n in nodes if 'Habilitar servidor comentado' in (n.get_name() or '')]
            if len(buttons)==2 and len(labels)>=1:
                # Prefer the visible row containing its explicit label. Some Qt
                # versions flatten delegate accessibility; select the second row
                # only after observing both visible controls and distinct label.
                selected=[]
                for b in buttons:
                    p=b.get_parent()
                    if p and any('Habilitar servidor comentado' in (n.get_name() or '') for n in visit(p)):
                        selected.append(b)
                chosen=selected[0] if len(selected)==1 else buttons[1]
                if press(chosen):
                    print('EXPLICIT_COMMENTED_VISIBLE_ROW_SELECTED',flush=True)
                    sys.exit(0)
            continue
        for node in reversed(list(visit(app))):
            label=(node.get_name() or "").replace("&","")
            if attempt in (5,20) and label:
                print("NODE",label[:230],node.get_role_name(),flush=True)
            if not node.get_state_set().contains(Atspi.StateType.SHOWING):
                continue
            if mode=="wait" and sys.argv[2]=="example.invalid" and node.get_role() in (Atspi.Role.TEXT,Atspi.Role.ENTRY,Atspi.Role.PARAGRAPH):
                area=node.get_text_iface()
                if sys.argv[2] in label or (area and sys.argv[2] in (Atspi.Text.get_text(area,0,-1) or "")):
                    print("DETAIL_TEXT_PASS",flush=True)
                    sys.exit(0)
            if mode=="wait" and sys.argv[2] in label:
                print("RESULT",label,flush=True)
                sys.exit(0)
            if label.startswith(sys.argv[2] if mode=='software-press' else mode) and node.get_state_set().contains(Atspi.StateType.ENABLED) and press(node):
                print("ACTION",label,flush=True)
                sys.exit(0)
    time.sleep(1)
raise SystemExit("Missing control "+mode)
