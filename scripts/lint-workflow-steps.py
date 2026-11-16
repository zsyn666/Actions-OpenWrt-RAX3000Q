"""bash -n every `run:` block of a workflow file.

Usage: python scripts/lint-workflow-steps.py [workflow.yml]
"""
import sys, os, shutil, pathlib, tempfile, subprocess

try:
    import yaml
except ImportError:
    sys.exit("pyyaml is required: python -m pip install pyyaml")

ROOT = pathlib.Path(__file__).resolve().parents[1]
wf = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / ".github/workflows/build-nss.yml"

CANDIDATES = [
    shutil.which("bash"),
    r"C:\Program Files\Git\bin\bash.exe",
    r"C:\Program Files\Git\usr\bin\bash.exe",
    r"C:\Program Files (x86)\Git\bin\bash.exe",
    "/bin/bash",
    "/usr/bin/bash",
]
bash = next((c for c in CANDIDATES if c and os.path.exists(c)), None)
if not bash:
    sys.exit("no bash found")

d = yaml.safe_load(wf.read_text(encoding="utf-8"))
steps = d["jobs"]["build"]["steps"]
fail = 0
for s in steps:
    run = s.get("run")
    if not run:
        continue
    with tempfile.NamedTemporaryFile("w", suffix=".sh", delete=False, encoding="utf-8", newline="\n") as f:
        f.write(run)
        path = f.name
    try:
        r = subprocess.run([bash, "-n", path], capture_output=True, text=True)
        print(f"{'OK  ' if r.returncode == 0 else 'FAIL'} {s.get('name')}")
        if r.returncode != 0:
            print("     ", r.stderr.strip()[:400])
            fail = 1
    finally:
        os.unlink(path)

print("shell syntax:", "all OK" if not fail else "FAILURES")
sys.exit(fail)
