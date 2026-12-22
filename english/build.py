from pathlib import Path as P
import argparse,re,json,shutil,runpy
base=P(__file__).resolve().parent
src=base.parent
parser=argparse.ArgumentParser(description="Build the standalone English edition")
parser.add_argument("--output", type=P, help="New directory for an isolated build")
output=parser.parse_args().output
dst=output.resolve() if output else base/'game'
folders=('core','game','entities','world','ui','resources','shaders','tests')
if output and (dst.exists() or any(dst.is_relative_to(src/d) for d in (*folders,'assets'))):
    parser.error("Choose a new directory outside the source and asset folders")
mapping=json.loads((base/'translations.json').read_text(encoding='utf8'))
for fr,en in mapping.items():
    fmt=r'%(?:\.[0-9]+|\+|0\d)?[sdf%]'
    if re.findall(fmt,fr)!=re.findall(fmt,en):
        raise ValueError(f'Format mismatch: {fr} -> {en}')
runpy.run_path(str(base/'catalog.py'))
dst.mkdir(parents=True,exist_ok=True)
def source_files():
    yield src/'project.godot'
    for folder in folders:
        for path in sorted((src/folder).rglob('*')):
            if path.is_file() and path.suffix in {'.gd','.uid','.tscn','.gdshader','.json','.tres'}:
                yield path

for f in source_files():
 text=f.read_text(encoding='utf8')
 if f.name not in ("locale_data.gd","locale_catalog.gd","station_dialogue.tres","station_crew.gd"): text=re.sub(r'"([^"\n]*)"',lambda m:'"'+mapping.get(m[1],m[1])+'"',text)
 if f.name=='project.godot': text=text.replace('config/name="Last Station"','config/name="Last Station EN"')
 if f.name=='game_over.gd':text=text.replace('"s" if int(d.bosses) > 1','"es" if int(d.bosses) != 1')
 if f.name in ['convoy_drawer.gd','journey_icons.gd','leaderboard_dialog.gd']:text=text.replace('.replace(".", ",")','')
 if f.name=="project.godot": text+='\n[internationalization]\n\nlocale/test="en"\nlocale/fallback="en"\n'
 target=dst/f.relative_to(src)
 target.parent.mkdir(parents=True,exist_ok=True)
 if f.suffix=='.uid':
    shutil.copyfile(f,target)
 else:
    target.write_text(text,encoding='utf8',newline='\n')
shutil.copytree(src/'assets',dst/'assets',dirs_exist_ok=True,ignore=shutil.ignore_patterns('previews'))

