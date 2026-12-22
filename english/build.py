from pathlib import Path as P
import re,json,shutil,runpy
base=P(__file__).resolve().parent
src=base.parent
dst=base/'game'
mapping=json.loads((base/'translations.json').read_text(encoding='utf8'))
for fr,en in mapping.items():
    fmt=r'%(?:\.[0-9]+|\+|0\d)?[sdf%]'
    if re.findall(fmt,fr)!=re.findall(fmt,en):
        raise ValueError(f'Format mismatch: {fr} -> {en}')
runpy.run_path(str(base/'catalog.py'))
dst.mkdir(exist_ok=True)
for f in src.iterdir():
 if f.name.startswith('.') or f.suffix not in ['.gd','.uid','.tscn','.gdshader','.json','.tres','.godot']:continue
 text=f.read_text(encoding='utf8')
 if f.name not in ("locale_data.gd","locale_catalog.gd","station_dialogue.tres","station_crew.gd"): text=re.sub(r'"([^"\n]*)"',lambda m:'"'+mapping.get(m[1],m[1])+'"',text)
 if f.name=='project.godot': text=text.replace('config/name="Last Station"','config/name="Last Station EN"')
 if f.name=='game_over.gd':text=text.replace('"s" if int(d.bosses) > 1','"es" if int(d.bosses) != 1')
 if f.name in ['convoy_drawer.gd','journey_icons.gd','leaderboard_dialog.gd']:text=text.replace('.replace(".", ",")','')
 if f.name=="project.godot": text+='\n[internationalization]\n\nlocale/test="en"\nlocale/fallback="en"\n'
 (dst/f.name).write_text(text,encoding='utf8')
shutil.copytree(src/'assets',dst/'assets',dirs_exist_ok=True,ignore=shutil.ignore_patterns('previews'))

