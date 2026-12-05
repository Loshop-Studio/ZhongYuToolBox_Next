import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
inp=json.dumps({"t":"init","payload":{"page":{"id":"profile","context":{}},"host":{"pluginId":"p","schoolName":"S"},"env":{}}})+"\n"+json.dumps({"t":"rpcResult","id":1,"payload":{"ok":True,"value":{"id":1,"surname":"A","name":"B","className":"C","number":"1"}}})+"\n"
p=subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile","--entry","index.js","--export","Profile","--plugin","p","--sdk",sdk],input=inp.encode(),capture_output=True,timeout=30)
for line in p.stdout.decode().splitlines():
    m=json.loads(line)
    if m.get("t")=="render":
        t=m["payload"]["tree"]; print("seq",m["payload"]["seq"],"keys",list(t.keys()),"children",type(t.get("children")),"len",len(t.get("children") or []))
        print("first", json.dumps(t.get("children")[0], ensure_ascii=False)[:200])
