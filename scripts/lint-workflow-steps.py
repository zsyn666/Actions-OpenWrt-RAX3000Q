import sys, pathlib, yaml, tempfile, subprocess, os

wf = pathlib.Path(__file__).resolve().parents[1] / ".github/workflows/build-nss.yml"
d = yaml.safe_load(wf.read_text(encoding="utf-8"))
steps = d["jobs"]["build"]["steps"]
bash = "bash"
fail = 0
for s in steps:
    run = s.get("run")
    if not run:
        continue
    with tempfile.NamedTemporaryFile("w", suffix=".sh", delete=False, encoding="utf-8", newline="\n") as f:
        f.write(run)
        path = f.name
    r = subprocess.run([bash, "-n", path], capture_output=True, text=True)
    status = "OK  " if r.returncode == 0 else "FAIL"
    if r.returncode != 0:
        fail = 1
    print(f"{status} {s.get('name')}")
    if r.returncode != 0:
        print("   ", r.stderr.strip()[:400])
    os.unlink(path)
print("shell syntax:", "all OK" if not fail else "FAILURES")
sys.exit(fail)

