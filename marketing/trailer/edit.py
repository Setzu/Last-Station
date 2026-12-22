from shoot import *
import json
os.chdir(base)
ff=next((base/'tools').rglob('ffmpeg.exe'))
probe=ff.with_name('ffprobe.exe')
def run(*a):
    subprocess.run([ff,'-hide_banner','-loglevel','error','-y',*map(str,a)],check=True)
# name, beats, in frame, framing (width,x,y), tagline
timeline=[
('opening',8,103,(1440,0,132),''),
('first',8,65,(1216,352,150),'START SMALL'),
('produce',12,49,None,'FILL YOUR CARGO HOLD'),
('sell',8,9,None,''),
('buy',8,10,None,''),
('upgrade',8,9,None,''),
('depart',8,12,(1472,0,128),'BUILD YOUR ARSENAL'),
('merchant',8,15,(1504,0,130),''),
('snow',8,85,(1440,0,130),'BRAVE THE ELEMENTS'),
('jungle',8,68,(1488,0,126),''),
('night',8,76,(1504,0,126),''),
('tunnel',8,12,(1456,0,126),''),
('emp',12,42,None,'UNLEASH YOUR POWERS'),
('volcano',8,82,(1504,0,126),''),
('boss',12,80,(1456,70,126),'HOLD THE LINE'),
('final',16,99,(1504,100,126),''),
('end',12,0,None,'')]
def frame(b):return round(b*3600/140.34)
enc=['-c:v','h264_nvenc','-preset','p5','-rc','vbr','-b:v','0','-cq','14','-pix_fmt','yuv420p']
if os.getenv('CPU'):enc=['-c:v','libx264','-preset','veryfast','-crf','15','-pix_fmt','yuv420p']
beat=0
files=[]
for s,b,start,crop,title in timeline:
    n=frame(beat+b)-frame(beat)
    beat+=b
    d=n/60
    out='assets/previews/'+s+'.mov'
    files.append("file '"+out+"'")
    if len(sys.argv)>1 and s not in sys.argv:continue
    print(s,n,flush=True)
    if s=='end':
        args=['-i',src/'assets/ui/terminal.png','-i',raw/'logo.png','-i',raw/'wishlist_now_on_steam.png','-f','lavfi','-i','anullsrc=r=48000:cl=stereo']
        vf=f"[0:v]scale=4000:2250:force_original_aspect_ratio=increase,crop=4000:2250,zoompan=z='1+on*0.00017':x='iw/2-iw/zoom/2':y='ih/2-ih/zoom/2':d={n}:s=1920x1080:fps=60,eq=brightness=-0.08[bg];[1:v]scale=822:-2[logo];[bg][logo]overlay=96:245,drawbox=x=193:y=674:w=620:h=3:color=0xffbc53:t=fill[card];[card][2:v]overlay=-457:695,fade=in:n=16,fade=out:s={n-23}:n=23"
        audio=3
    else:
        audio=0
        args=['-ss',start/60,'-i',raw/(s+'.avi')]
        vf='[0:v]'+('crop=%d:%d:%d:%d,'%(crop[0],crop[0]*9//16,*crop[1:]) if crop else '')+'scale=1920:1080:out_range=tv,setsar=1,eq=saturation=1.07'
        if title:
            args+=['-i',raw/(title.lower().replace(' ','_')+'.png')]
            # Marquee over the unoccupied foreground, above the controls.
            vf+=",drawbox=x=0:y=778:w=iw:h=120:color=0x07191e@0.76:t=fill,drawbox=x=900:y=778:w=120:h=4:color=0xffbc53:t=fill[scene];[scene][1:v]overlay=0:778"
        if s in ['first','depart','boss']: vf+=',fade=in:n=8'
        if s in ['opening','upgrade','volcano','final']:vf+=f',fade=out:s={n-9}:n=9'
    af=f'aresample=48000,apad,atrim=end_sample={n*800},afade=in:d=0.045,afade=out:st={d-.11}:d=0.1'
    run(*args,'-filter_complex',vf+'[v]','-map','[v]','-map',f'{audio}:a','-af',af,'-t',f'{d:.8f}',*enc,'-c:a','pcm_s16le','-video_track_timescale','60000',out)
Path('edit.txt').write_text('\n'.join(files))
duration=frame(beat)/60
mix=f'[0:a]volume=0.48[fx];[1:a]volume=1.03,afade=in:d=0.065,afade=out:st={duration-3.5}:d=3.45[m];[fx][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.93:level=false:latency=1[a]'
film=base/'Last_Station_Steam_Trailer.mp4'
run('-f','concat','-safe','0','-i','edit.txt','-ss','79.64','-i',src/'assets/audio/music_boss.wav','-filter_complex',mix,'-map','0:v','-map','[a]','-c:v','copy','-c:a','aac','-b:a','320k','-movflags','+faststart',film)
data=subprocess.check_output([probe,'-v','error','-show_streams','-show_format','-of','json',film])
Path('report.json').write_bytes(data)
v,a=json.loads(data)['streams']
print(duration,v['nb_frames'],v['avg_frame_rate'],a['codec_name'])
assert (v['width'],v['height'],v['codec_name'],int(v['nb_frames']),a['codec_name'])==(1920,1080,'h264',frame(beat),'aac')
run('-xerror','-i',film,'-f','null','-')
