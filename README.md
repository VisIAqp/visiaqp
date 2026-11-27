# visiaqp

## Video en vivo por WebRTC

En **Monitoreo → Detalle de cámara**, **Ver en vivo** abre el reproductor de MediaMTX para la cámara seleccionada. El navegador se conecta a MediaMTX. FFmpeg puede seguir publicando por RTSP y `visiaqp-ai` sigue consumiendo su fuente habitual.

### Desarrollo en la misma PC

1. En tu instancia de MediaMTX habilita WebRTC y confirma el puerto TCP **8889** para el reproductor y **8189/UDP** para el video. Comprueba primero la ruta de un stream desde el navegador, por ejemplo `http://127.0.0.1:8889/stream1/`.
2. Configura el origen de MediaMTX en `visiaqp-api/.env`. `127.0.0.1` funciona cuando el navegador del operador y MediaMTX están en la misma PC, incluso si la API está en un contenedor.

   ```dotenv
   VIDEO_EN_VIVO_BASE_URL=http://127.0.0.1:8889
   ```

3. Si usas el Compose del proyecto, ejecuta `docker compose up -d --build` para actualizar la API y el frontend y ejecutar la migración. Si ejecutas la API fuera de Docker, aplica `python -m alembic upgrade head` desde `visiaqp-api` con el entorno de la API.
4. En **Cámaras**, registra o edita una cámara y escribe el nombre exacto de su ruta en **Ruta de video en vivo**, por ejemplo `camara4`. El cambio queda disponible en Monitoreo al guardar.

Al actualizar una instalación existente, la migración importa las rutas de `VIDEO_EN_VIVO_RUTAS` para los IDs que existan en la base de datos. Déjala definida hasta aplicar la migración y luego puedes retirarla del `.env`.

Si el reproductor abre pero el video simulado no se muestra, revisa el códec del stream. Para un archivo de prueba sin audio, puedes publicar H.264 sin fotogramas B:

```powershell
ffmpeg -re -stream_loop -1 -i video.mp4 -an -c:v libx264 -pix_fmt yuv420p -profile:v baseline -preset veryfast -tune zerolatency -f rtsp rtsp://127.0.0.1:8554/stream1
```

### Red municipal

- Configura `VIDEO_EN_VIVO_BASE_URL` con el origen HTTPS interno de MediaMTX, con un certificado de confianza para los equipos de monitoreo. Si el frontend tiene una política `frame-src`, incluye ese origen.
- En MediaMTX anuncia la IP o el nombre interno accesible para los operadores en `webrtcAdditionalHosts` si se requiere. Permite el puerto de señalización y el puerto ICE únicamente desde la red autorizada. Para esta topología se puede usar la conexión directa por UDP sin un relé TURN.
- Restringe en MediaMTX el permiso de lectura a los operadores y rutas correspondientes. El reproductor integrado usa la autenticación de MediaMTX. La sesión de VisIAqp protege la consulta del detalle de cámara y el servidor de video controla el acceso a la señal.
- Si el navegador pide permiso para acceder a la red local, el operador debe concederlo para abrir el reproductor integrado. El detalle también ofrece abrir el reproductor en otra pestaña.
