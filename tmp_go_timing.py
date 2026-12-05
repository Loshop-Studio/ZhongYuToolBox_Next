import subprocess, time, json, statistics
exe=r"D:\Git Repos\ZhongYuToolBox_Next\runtime\pluginhost\pluginhost.exe"
sdk=r"D:\Git Repos\ZhongYuToolBox_Next\assets\jsplugin_runtime\sdk\index.js"
samples=[]
for _ in range(5):
    t0=time.perf_counter()
    p=subprocess.Popen([exe,"--root",r"D:\Git Repos\ZhongYuToolBox_Next\plugin\js-example","--entry","index.js","--export","Home","--plugin","d","--sdk",sdk],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True,encoding="utf-8")
    p.stdin.write(json.dumps({"t":"init","payload":{"page":{"id":"home","context":{}},"host":{"displayName":"x"},"env":{}}})+"\n"); p.stdin.flush()
    for line in p.stdout:
        if '"t":"render"' in line or '"t": "render"' in line:
            break
    samples.append((time.perf_counter()-t0)*1000)
    p.kill(); p.wait()
print("spawn->first render ms", [round(s,1) for s in samples], "median", round(statistics.median(samples),1))
