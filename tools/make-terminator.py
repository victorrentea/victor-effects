#!/usr/bin/env python3
"""🤖 Builds `assetsDir/terminator.mp4`, the picture of tile 55b (`55b_terminator.mp3`):
the opening shot of Terminator 2 (the T-800 skull in the flames) with the opening
credits taken off (Victor, 2026-12-09: *"să-mi ștergi textul"*).

Source: the YouTube upload "Terminator 2 - short intro theme (4K)" (9VBv4LL8rR8,
2560x1066 @ 24 fps, 21.4 s, Victor's pick). Film footage, so only this script is
committed; the video lives in assetsDir (docs/assets-and-licences.md).

- **The credits are light grey, the flames are saturated orange.** Inside the
  lower-centre box where every credit sits, a pixel that is light (V > 140) and
  unsaturated (S < 70) is a letter. Chrome highlights pass that test too, which is
  why the box is as small as the credits allow.
- **The mask is a union over ±12 frames**, so a credit fading in or out (too faint
  for the threshold) is still covered by the frames where it is solid; dilated
  4 px, then inpainted (OpenCV Telea, radius 7). The fill is soft where a letter
  crossed a sharp edge of the skull, invisible at the speed and opacity it plays at.
- Scaled to 1920x800 and H.264 CRF 16, no audio: the theme plays down the routed path.

Needs numpy, opencv-python and ffmpeg.

    yt-dlp -f 'bestvideo[height<=1080]+bestaudio' --merge-output-format mp4 -o src.mp4 9VBv4LL8rR8
    tools/make-terminator.py src.mp4 ~/.victor-effects/assets/terminator.mp4
"""
import subprocess, sys, numpy as np, cv2
src, dst = sys.argv[1], sys.argv[2]
W_, H_ = 1920, 800
fps = subprocess.run(["ffprobe","-v","error","-select_streams","v","-show_entries","stream=r_frame_rate","-of","csv=p=0",src],capture_output=True,text=True).stdout.strip()
dec = subprocess.Popen(["ffmpeg","-v","error","-i",src,"-vf",f"scale={W_}:{H_}","-f","rawvideo","-pix_fmt","bgr24","-"],stdout=subprocess.PIPE)
frames=[]
while True:
    b=dec.stdout.read(W_*H_*3)
    if len(b)<W_*H_*3: break
    frames.append(np.frombuffer(b,np.uint8).reshape(H_,W_,3).copy())
print("frames",len(frames),"fps",fps,file=sys.stderr)
y0,y1,x0,x1 = int(H_*0.50), int(H_*0.90), int(W_*0.25), int(W_*0.75)
masks=[]
for f in frames:
    hsv=cv2.cvtColor(f,cv2.COLOR_BGR2HSV)
    m=((hsv[...,1]<int(sys.argv[3]) if len(sys.argv)>3 else hsv[...,1]<70)&(hsv[...,2]>140)).astype(np.uint8)
    box=np.zeros_like(m); box[y0:y1,x0:x1]=1; m*=box
    # keep only text-like blobs: open away single specks
    m=cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((2,2),np.uint8))
    masks.append(m)
W=12; out=[]
enc=subprocess.Popen(["ffmpeg","-v","error","-y","-f","rawvideo","-pix_fmt","bgr24","-s",f"{W_}x{H_}","-r",fps,"-i","-",
    "-an","-c:v","libx264","-crf","16","-preset","slow","-pix_fmt","yuv420p","-movflags","+faststart",dst],stdin=subprocess.PIPE)
ker=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9,9))
for i,f in enumerate(frames):
    m=np.max(np.stack(masks[max(0,i-W):i+W+1]),axis=0)
    m=cv2.dilate(m,ker)*255
    r=cv2.inpaint(f,m,7,cv2.INPAINT_TELEA)
    enc.stdin.write(r.tobytes())
enc.stdin.close(); enc.wait()
