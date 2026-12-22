from pathlib import Path
import os,subprocess,shutil,struct,sys,concurrent.futures
base=Path(__file__).resolve().parent
src=base.parents[1]
work=base/'work'
game=work/'game'
raw=base/'assets/previews'
god=os.getenv('GODOT',r'C:/Users/David/Downloads/Godot_v4.7.1-stable_win64.exe/Godot_v4.7.1-stable_win64_console.exe')
shots='opening sell final produce buy upgrade emp boss first depart merchant snow jungle tunnel night volcano'.split()
def shoot(s):
    out=raw/(s+'.avi')
    home=work/s
    home.mkdir(exist_ok=True)
    with (work/(s+'.log')).open('w') as log:
        subprocess.run([god,'--path','.','--windowed','--position','10000,10000','--disable-vsync','--resolution','1920x1080','--fixed-fps','60','--write-movie',str(out),'--quit-after',str(dict(final=540,boss=450,produce=410,emp=410).get(s,325)),'--script','capture.gd','--',s],cwd=game,env=dict(os.environ,APPDATA=str(home),ART=str(raw)),stdout=log,stderr=subprocess.STDOUT,check=True)
    with out.open('rb') as f: b=f.read(200)
    size=struct.unpack_from('<II',b,b.index(b'avih')+40)
    print(s,size,flush=True)
    log=(work/(s+'.log')).read_text(errors='replace')
    assert size==(1920,1080) and 'TAKE ' in log and 'SCRIPT ERROR' not in log,s
if __name__=='__main__':
    raw.mkdir(parents=True,exist_ok=True)
    game.mkdir(parents=True,exist_ok=True)
    for f in src.iterdir():
        if not f.name.startswith('.') and f.suffix in ('.gd','.tscn','.gdshader','.tres','.uid','.json'): shutil.copy2(f,game)
    shutil.copy2(base/'capture.gd',game)
    for d in ('assets','.godot/imported'): shutil.copytree(src/d,game/d,dirs_exist_ok=True,ignore=shutil.ignore_patterns('previews'))
    for f in ('global_script_class_cache.cfg','uid_cache.bin','scene_groups_cache.cfg'):
        if (src/'.godot'/f).exists(): shutil.copy2(src/'.godot'/f,game/'.godot')
    (game/'project.godot').write_text((src/'project.godot').read_text(encoding='utf8').replace('width_override=1600','width_override=1920').replace('height_override=900','height_override=1080'),encoding='utf8')
    shutil.copy2(base/"branding.gd",game)
    subprocess.run([god,"--position","10000,10000","--windowed","--path",".","--script","branding.gd"],cwd=game,env=dict(os.environ,APPDATA=str(work),ART=str(raw)),check=True)
    with concurrent.futures.ThreadPoolExecutor(4) as pool: list(pool.map(shoot,sys.argv[1:] or shots))


