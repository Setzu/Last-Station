from pathlib import Path
import subprocess,sys
folder=Path(__file__).resolve().parent
for script in ('shoot.py','edit.py'):
    subprocess.run([sys.executable,str(folder/script)],cwd=folder,check=True)
