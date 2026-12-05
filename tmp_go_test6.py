import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
profile = {"id":1,"userName":"u","surname":"\u5434","name":"\u7fca\u8f69","fullName":"\u5434\u7fca\u8f69","className":"\u4e49\u73ed","number":"1","picture":"http://x/a.png","pictrue":"http://x/a.png"}
msgs=[{"t":"init","payload":{"page":{"id":"profile","context":{}},"host":{"pluginId":"p","schoolName":"\u7701\u9521\u4e2d"},"env":{}}},
      {"t":"rpcResult","id":1,"payload":{"ok":True,"value":profile}}]
inp="".join(json.dumps(m,ensure_ascii=False)+"\n" for m in msgs)
p=subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile","--entry","index.js","--export","Profile","--plugin","p","--sdk",sdk],input=inp.encode("utf-8"),capture_output=True,timeout=30)
out=p.stdout.decode("utf-8")
for line in out.splitlines():
    m=json.loads(line)
    if m.get("t")!="render": continue
    vals=[]
    def walk(n):
        if not isinstance(n,dict): return
        pr=n.get("props") or {}
        for k in ("text","label","title","trailingText","subtitle"):
            if isinstance(pr.get(k),str): vals.append(pr[k])
        for c in (n.get("children") or []): walk(c)
    walk(m["payload"]["tree"])
    print("seq",m["payload"]["seq"],"count",len(vals),"has", "\u4e49\u73ed" in "".join(vals))
    print([v for v in vals if v in ("\u4e49\u73ed","1","\u5434\u7fca\u8f69")][:6])
print("stderr", p.stderr.decode("utf-8","replace")[:300])

