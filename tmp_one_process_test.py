import json, subprocess, sys, time
exe=r"D:\Git Repos\ZhongYuToolBox_Next\plugin\go-example\plugin.exe"
p=subprocess.Popen([exe],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,encoding="utf-8")
def send(o):
    p.stdin.write(json.dumps(o)+"\n"); p.stdin.flush()
def recv():
    return json.loads(p.stdout.readline())
send({"t":"init","payload":{"api":2,"pluginId":"com.example.go","dataDir":r"D:\Git Repos\ZhongYuToolBox_Next\build\go-plugin-data"}})
print("ready",recv()["t"])
send({"t":"declare","id":"1"}); d=recv(); print("declared",d["t"],len(d["payload"]["pages"]))
send({"t":"open","id":"2","payload":{"page":"home","context":{}}}); t=recv(); print("tree",t["t"],t["payload"]["tree"]["type"])
def walk(n):
    pr=n.get("props") or {}
    if pr.get("label")=="加一": return n
    for c in n.get("children") or []:
        r=walk(c)
        if r: return r
    return None
btn=walk(t["payload"]["tree"]); print("btn",btn["id"])
send({"t":"event","payload":{"node":btn["id"],"event":"press","args":[]}}); patch=recv(); print("patch",patch["t"],patch["payload"]["ops"][0])
send({"t":"query","id":"3","payload":{"position":"Note:Detail","context":{}}}); q=recv(); print("query",q["t"],[e["id"] for e in q["payload"]["entries"]])
send({"t":"auth","id":"4","payload":{"provider":"demo","account":{"userName":"小明"}}}); a=recv(); print("auth",a["t"],a["payload"]["ok"],a["payload"].get("auth",{}).get("token"))
send({"t":"shutdown"}); p.stdin.close(); p.wait(timeout=3)
print("stderr",p.stderr.read()[:200])
