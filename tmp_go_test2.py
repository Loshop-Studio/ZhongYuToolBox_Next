import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
profile = {"id":1,"userName":"24wuyixuan","surname":"吴","name":"翌轩","fullName":"吴翌轩","className":"义班",
  "number":"920255437","picture":"http://example.com/a.png","pictrue":"http://example.com/a.png","gender":1,
  "mobile":"13800000000","homeAddress":"某地"}
msgs = [
  {"t":"init","payload":{"apiVersion":2,"page":{"id":"profile","context":{}},
    "host":{"pluginId":"profile","schoolCode":"sxz","schoolName":"省锡中","displayName":"吴翌轩"},"env":{}}},
  {"t":"rpcResult","id":1,"payload":{"ok":True,"value":profile}},
]
inp = "".join(json.dumps(m, ensure_ascii=False)+"\n" for m in msgs)
p = subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile","--entry","index.js",
  "--export","Profile","--plugin","profile","--sdk",sdk], input=inp, capture_output=True, text=True, encoding="utf-8", timeout=30)
print("exit", p.returncode)
lines = [l for l in p.stdout.splitlines() if l.strip()]
for l in lines:
    m = json.loads(l)
    print("MSG", m.get("t"), (m.get("payload") or {}).get("message",""))
renders = [json.loads(l)["payload"]["tree"] for l in lines if json.loads(l).get("t")=="render"]
texts=[]
def walk(n):
    if not isinstance(n,dict): return
    pr=n.get("props") or {}
    for k in ("text","label","title","trailingText","subtitle"):
        if isinstance(pr.get(k),str): texts.append(pr[k])
    if n.get("type")=="Image": texts.append("IMAGE:"+str(pr.get("url")))
    for c in n.get("children") or []: walk(c)
for r in renders: walk(r)
print("renders",len(renders),"class",any("义班" in t for t in texts),"avatar",any(t.startswith("IMAGE:") for t in texts),"phone",any("13800000000" in t for t in texts))
print("stderr", p.stderr[:300])
