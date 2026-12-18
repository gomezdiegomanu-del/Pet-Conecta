from PIL import Image, ImageDraw, ImageFont
import subprocess, os
W,H=1280,720
slides=[
("PET CONECTA","Cómo instalar la aplicación en Android","Guía rápida · Argentina"),
("1. ENTRÁ AL SITIO OFICIAL","https://gomezdiegomanu-del.github.io/Pet-Conecta/","Usá siempre el enlace oficial de PET CONECTA."),
("2. DESCARGÁ EL APK OFICIAL","Ingresá a Releases y elegí una versión publicada.","Si todavía no hay APK, esperá. No descargues archivos de terceros."),
("3. ABRÍ EL ARCHIVO","Buscá el APK en la carpeta Descargas.","Confirmá que el archivo provenga del sitio oficial."),
("4. PERMISO DE ANDROID","Si Android lo solicita, autorizá esa instalación para el navegador o administrador de archivos.","Después, desactivá nuevamente ese permiso. No desactives Play Protect."),
("5. CUIDÁ TUS DATOS","Usá una contraseña única y no compartas códigos ni contraseñas.","Evitá publicar tu domicilio particular o datos sensibles. Verificá comercios antes de pagar."),
("¡LISTO!","Abrí PET CONECTA y mantenela actualizada.","Ante cualquier duda, volvé al sitio oficial. Cuidemos a quienes nos acompañan.")
]
os.makedirs("video_frames",exist_ok=True)
font_b=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",54)
font_m=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",31)
font_s=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",23)
for i,(title,body,foot) in enumerate(slides):
 im=Image.new("RGB",(W,H),(16,47,37)); d=ImageDraw.Draw(im)
 d.rounded_rectangle((54,48,1226,672),radius=34,fill=(24,75,58),outline=(198,166,107),width=4)
 d.rounded_rectangle((90,88,1190,632),radius=25,fill=(10,39,29))
 d.text((130,128),"PET CONECTA  •  INSTALACIÓN Y SEGURIDAD",font=font_s,fill=(224,201,142))
 d.rounded_rectangle((130,190,1150,198),radius=4,fill=(198,166,107))
 d.text((130,245),title,font=font_b,fill=(255,255,255))
 y=355
 for line in [body,foot]:
  words=line.split(); lines=[]; cur=""
  for word in words:
   test=(cur+" "+word).strip()
   if d.textbbox((0,0),test,font=font_m)[2] > 1000:
    lines.append(cur); cur=word
   else: cur=test
  if cur: lines.append(cur)
  for ln in lines:
   d.text((132,y),ln,font=font_m,fill=(226,239,231)); y+=48
  y+=25
 d.text((1080,585),f"{i+1}/7",font=font_s,fill=(224,201,142))
 im.save(f"video_frames/{i:03}.png")
subprocess.run(["ffmpeg","-y","-framerate","1/6","-i","video_frames/%03d.png","-vf","scale=1280:720,format=yuv420p","-r","30","-c:v","libx264","-movflags","+faststart","tutorial-instalacion.mp4"],check=True)
