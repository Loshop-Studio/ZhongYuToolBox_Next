import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
msgs = [
 {"t":"init","payload":{"apiVersion":2,"page":{"id":"home","context":{"posId":"Homepage:Menu"}},
   "host":{"pluginId":"demo","displayName":"测试用户","username":"demo","apiBaseUrl":""},"env":{}}},
 {"t":"event","payload":{"handler":"h1","args":[]}},
]
inp="".join(json.dumps(m,ensure_ascii=False)+"\n" for m in msgs)
p=subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-example","--entry","index.js","--export","Home","--plugin","demo","--sdk",sdk],input=inp,capture_output=True,text=True,encoding="utf-8",timeout=30)
texts=[]
for l in p.stdout.splitlines():
    m=json.loads(l)
    if m.get("t")!="render": continue
    def walk(n):
        if not isinstance(n,dict): return
        t=(n.get("props") or {}).get("text")
        if isinstance(t,str): texts.append(t)
        for c in n.get("children") or []: walk(c)
    walk(m["payload"]["tree"])
print("counts", [t for t in texts if "点击次数" in t])
print("stderr", p.stderr[:200])
