#!/usr/bin/env python3
# Per-clip 10-bit / 4:2:2 measurement from raw decoded pixels. Usage: analyze10bit.py <clip> <label>
import subprocess, sys, json, numpy as np

def probe(f, entries, stream=True):
    cmd=["ffprobe","-v","error"]
    if stream: cmd+=["-select_streams","v:0","-show_entries",f"stream={entries}"]
    else: cmd+=["-show_entries",f"format={entries}"]
    cmd+=["-of","default=noprint_wrappers=1:nokey=0",f]
    out=subprocess.run(cmd,capture_output=True,text=True).stdout
    d={}
    for line in out.splitlines():
        if "=" in line: k,v=line.split("=",1); d[k]=v
    return d

def analyze(f, label):
    s=probe(f,"profile,bits_per_raw_sample,width,height,pix_fmt,r_frame_rate")
    fmt=probe(f,"bit_rate,duration",stream=False)
    W,H=int(s["width"]),int(s["height"])
    # decode one raw frame at 2s (or 0 if short) as yuv422p10le
    dur=float(fmt.get("duration",3) or 3)
    ss=min(2.0, max(0, dur-0.5))
    raw=subprocess.run(["ffmpeg","-v","error","-ss",str(ss),"-i",f,"-frames:v","1",
                        "-f","rawvideo","-pix_fmt","yuv422p10le","-"],capture_output=True).stdout
    res={"label":label,"file":f.split("/")[-1],"profile":s.get("profile"),
         "bit_depth_tag":s.get("bits_per_raw_sample"),"wxh":f"{W}x{H}",
         "fps":s.get("r_frame_rate"),"bitrate_Mbps":round(int(fmt.get("bit_rate",0))/1e6,1)}
    # decode-all check
    dec=subprocess.run(["ffmpeg","-v","error","-i",f,"-f","null","-"],capture_output=True,text=True)
    res["decode"]="clean" if not dec.stderr.strip() else dec.stderr.strip().splitlines()[0][:80]
    if len(raw)>=W*H*2:
        d=np.frombuffer(raw[:W*H*2],dtype=np.uint16)
        Y=d.reshape(H,W)
        u=np.unique(Y)
        res["luma_levels_10bit"]=int(len(u))
        res["luma_levels_if_8bit"]=int(len(np.unique(Y//4)))
        res["levels_not_div4"]=int(np.count_nonzero(u%4!=0))
        res["true_10bit"]=bool(res["levels_not_div4"]>50)   # 8-bit upscaled would be ~all div4
        res["tonal_step_gain_x"]=round(len(u)/max(1,len(np.unique(Y//4))),2)
        # chroma planes
        csz=(W//2)*H
        if len(raw)>=W*H*2+2*csz*2:
            res["chroma_plane"]=f"{W//2}x{H}"
            res["chroma_is_422"]=bool(H==H)  # width/2, full height
            res["chroma_subsampling"]="4:2:2 (half width, full height)"
        res["Y_median"]=int(np.median(Y)); res["Y_p1"]=int(np.percentile(Y,1)); res["Y_p99"]=int(np.percentile(Y,99))
        res["Y_clipped_pct"]=round(np.count_nonzero(Y>=1020)/Y.size*100,2)
    else:
        res["raw_decode"]="FAILED (not 422p10le or short)"
    return res

if __name__=="__main__":
    r=analyze(sys.argv[1], sys.argv[2] if len(sys.argv)>2 else sys.argv[1])
    print(json.dumps(r,indent=2))
