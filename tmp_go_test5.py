import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
profile = {"id":1,"userName":"u","surname":"吴","name":"翌轩","fullName":"吴翌轩","className":"义班","number":"1","picture":"http://x/a.png","pictrue":"http://x/a.png"}
msgs=[{"t":"init","payload":{"page":{"id":"profile","context":{}},"host":{"pluginId":"p","schoolName":"省锡中"},"env":{}}},
      {"t":"rpcResult","id":1,"payload":{"ok":True,"value":profile}}]
inp="".join(json.dumps(m,ensure_ascii=False)+"\n" for m in msgs)
p=subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile","--entry","index.js","--export","Profile","--plugin","p","--sdk",sdk],input=inp,capture_output=True,text=True,encoding="utf-8",timeout=30)
for l in p.stdout.splitlines():
    m=json.loads(l)
    if m.get("t")=="render":
        t=m["payload"]["tree"]
        print("SEQ",m["payload"]["seq"],"type",t.get("type"),"keys",list(t.keys()),"children",len(t.get("children") or []))
        print(json.dumps(t,ensure_ascii=False)[:600])
print("stderr",p.stderr[:500])
