import json, subprocess
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
inp=json.dumps({"t":"init","payload":{"page":{"id":"profile","context":{}},"host":{"pluginId":"p"},"env":{}}})+"\n"
p=subprocess.run([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile","--entry","index.js","--export","Profile","--plugin","p","--sdk",sdk],input=inp.encode(),capture_output=True,timeout=30)
line=p.stdout.decode().splitlines()[1]
m=json.loads(line)
t=m["payload"]["tree"]
print("root", type(t), t["type"], len(t["children"]))
c=t["children"][0]
print("c", c["type"], list(c.keys()))
print("c props", type(c["props"]), list(c["props"].keys()))
print("c props children", type(c["props"]["children"]), len(c["props"]["children"]))
col=c["props"]["children"][0]
print("col", col["type"], list(col["props"].keys()), type(col["props"]["children"]))
txt=col["props"]["children"][1]
print("txt", txt, isinstance(txt["props"].get("text"), str))
