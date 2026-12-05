import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
profile = {"id":1,"userName":"24wuyixuan","surname":"吴","name":"翌轩","fullName":"吴翌轩","className":"义班",
  "number":"920255437","picture":"http://example.com/a.png","pictrue":"http://example.com/a.png","gender":1,
  "mobile":"13800000000","homeAddress":"某地","enterSchoolYear":"2024","gradeName":"高一"}
msgs=[{"t":"init","payload":{"apiVersion":2,"page":{"id":"profile","context":{}},"host":{"pluginId":"profile","schoolCode":"sxz","schoolName":"省锡中","displayName":"吴翌轩"},"env":{}}},
      {"t":"rpcResult","id":1,"payload":{"ok":True,"value":profile}}]
inp="".join(json.dumps(m,ensure_ascii=False)+"\n" for m in msgs)
p=subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile","--entry","index.js","--export","Profile","--plugin","profile","--sdk",sdk],input=inp,capture_output=True,text=True,encoding="utf-8",timeout=30)
for l in p.stdout.splitlines():
    m=json.loads(l)
    if m.get("t")=="error": print("ERR",m["payload"]["message"])
    if m.get("t")=="render":
        vals=[]
        def walk(n):
            if not isinstance(n,dict): return
            pr=n.get("props") or {}
            for k in ("text","label","title","trailingText","subtitle"):
                if isinstance(pr.get(k),str): vals.append(pr[k])
            for c in n.get("children") or []: walk(c)
        walk(m["payload"]["tree"])
        print("RENDER", m["payload"]["seq"], vals[:25])
print("stderr",p.stderr[:400])
