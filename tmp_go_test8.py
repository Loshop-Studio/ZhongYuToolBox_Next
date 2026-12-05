import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
inp=json.dumps({"t":"init","payload":{"page":{"id":"profile","context":{}},"host":{"pluginId":"p","schoolName":"S"},"env":{}}})+"\n"+json.dumps({"t":"rpcResult","id":1,"payload":{"ok":True,"value":{"id":1,"surname":"A","name":"B","className":"C","number":"1"}}})+"\n"
p=subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile","--entry","index.js","--export","Profile","--plugin","p","--sdk",sdk],input=inp.encode(),capture_output=True,timeout=30)
for line in p.stdout.decode().splitlines():
    m=json.loads(line)
    if m.get("t")!="render": continue
    stack=[m["payload"]["tree"]]; texts=[]
    while stack:
        n=stack.pop()
        if not isinstance(n,dict): continue
        pr=n.get("props")
        if isinstance(pr,dict):
            for k in ("text","label","title","trailingText","subtitle"):
                v=pr.get(k)
                if isinstance(v,str): texts.append(v)
        ch=n.get("children")
        if isinstance(ch,list): stack.extend(ch)
    print("seq",m["payload"]["seq"],"texts",len(texts),texts[:6])
