import json, subprocess
exe=r"D:\Git Repos\ZhongYuToolBox_Next\plugin\go-example\plugin.exe"
p=subprocess.Popen([exe,"--page","home","--plugin","demo","--data",r"D:\Git Repos\ZhongYuToolBox_Next\build\go-plugin-data"],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,encoding="utf-8")
for line in p.stdout:
    m=json.loads(line)
    if m.get("t")=="tree":
        t=m["payload"]["tree"]
        def walk(n):
            if not isinstance(n,dict): return
            pr=n.get("props") or {}
            if pr.get("label") in ("加一","归零"):
                print(pr.get("label"), {k:v for k,v in pr.items() if k in ("label","disabled","onPress","variant")})
            for c in n.get("children") or []: walk(c)
            for v in pr.values():
                if isinstance(v,dict): walk(v)
        walk(t); break
p.stdin.close(); p.wait()
