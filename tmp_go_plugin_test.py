import json, subprocess, sys
exe=r"D:\Git Repos\ZhongYuToolBox_Next\plugin\go-example\plugin.exe"
p=subprocess.Popen([exe,"--page","home","--plugin","demo","--data",r"D:\Git Repos\ZhongYuToolBox_Next\build\go-plugin-data"],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,encoding="utf-8")
tree=None
for line in p.stdout:
    m=json.loads(line)
    if m.get("t")=="ready": print("READY",m["payload"])
    if m.get("t")=="tree":
        tree=m["payload"]["tree"]; break
print("root",tree["type"],"children",len(tree.get("children") or []))
# find button by label
def walk(n):
    if not isinstance(n,dict): return None
    pr=n.get("props") or {}
    if pr.get("label")=="加一": return n
    for c in n.get("children") or []:
        r=walk(c)
        if r: return r
    for v in pr.values():
        if isinstance(v,dict):
            r=walk(v)
            if r: return r
    return None
btn=walk(tree); print("btn", btn["id"] if btn else None)
p.stdin.write(json.dumps({"t":"event","payload":{"node":btn["id"],"event":"press","args":[]}})+"\n"); p.stdin.flush()
line=p.stdout.readline(); print("patch",line.strip()[:300])
p.stdin.write(json.dumps({"t":"shutdown"})+"\n"); p.stdin.flush()
try: p.wait(timeout=3)
except: p.kill()
print("stderr",p.stderr.read()[:300])
