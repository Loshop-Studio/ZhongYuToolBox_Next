import subprocess,time,statistics
s=[]
for _ in range(5):
    t=time.perf_counter()
    p=subprocess.Popen([r"D:\Git Repos\ZhongYuToolBox_Next\runtime\hello\hello.exe"],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    p.stdin.write("x\n");p.stdin.flush()
    p.stdout.readline()
    s.append((time.perf_counter()-t)*1000); p.kill(); p.wait()
print("hello spawn->ready ms",[round(x,1) for x in s],"median",round(statistics.median(s),1))
