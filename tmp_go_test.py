import json, subprocess, sys, time
exe = r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk = r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
p = subprocess.Popen([exe, "--root", r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-profile",
    "--entry", "index.js", "--export", "Profile", "--plugin", "profile", "--sdk", sdk],
    stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding="utf-8")
p.stdin.write(json.dumps({"t":"init","payload":{"apiVersion":2,"page":{"id":"profile","context":{}},
    "host":{"pluginId":"profile","schoolCode":"sxz","schoolName":"省锡中","displayName":"吴翌轩"},"env":{}}})+"\n")
p.stdin.flush()
profile = {"id":1,"userName":"24wuyixuan","surname":"吴","name":"翌轩","fullName":"吴翌轩","className":"义班",
  "number":"920255437","picture":"http://example.com/a.png","pictrue":"http://example.com/a.png","gender":1,
  "mobile":"13800000000","homeAddress":"某地"}
renders = []
deadline = time.time()+10
try:
    while time.time()<deadline:
        line = p.stdout.readline()
        if not line: break
        m = json.loads(line)
        if m.get("t") == "rpc":
            mid = m["id"]; method = m["payload"]["method"]
            val = profile if method=="profile.get" else {"saved":True,"profile":profile}
            p.stdin.write(json.dumps({"t":"rpcResult","id":mid,"payload":{"ok":True,"value":val}})+"\n")
            p.stdin.flush()
        elif m.get("t") == "render":
            renders.append(m["payload"]["tree"])
        elif m.get("t") == "error":
            print("ERROR", m["payload"]["message"]); break
finally:
    p.stdin.close(); p.wait(timeout=5)
texts=[]
def walk(n):
    if not isinstance(n, dict): return
    pr=n.get("props") or {}
    for k in ("text","label","title","trailingText","subtitle"):
        if isinstance(pr.get(k),str): texts.append(pr[k])
    if n.get("type")=="Image": texts.append("IMAGE:"+str(pr.get("url")))
    for c in n.get("children") or []: walk(c)
for r in renders: walk(r)
print("renders", len(renders))
print("has class", any("义班" in t for t in texts))
print("has avatar", any(t.startswith("IMAGE:") for t in texts))
print("has phone", any("13800000000" in t for t in texts))
print("sample", texts[:12])
print("stderr", p.stderr.read()[:500])
