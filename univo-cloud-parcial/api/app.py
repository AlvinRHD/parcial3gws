import json
import os
import time
import redis

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

cache = redis.Redis(
    host=os.getenv("REDIS_HOST", "redis"),
    port=6379,
    decode_responses=True
)


class Servidor(BaseHTTPRequestHandler):

    def do_GET(self):
        if self.path != "/api/datos":
            self.send_error(404)
            return

        try:
            # Buscar los datos en Redis
            datos = cache.get("univo:datos")

            if datos:
                estado = "HIT"
            else:
                # Generar datos cuando no existen
                informacion = {
                    "empresa": "UNIVO Cloud Services",
                    "servicio": "API de datos dinamicos",
                    "generado_en": time.time_ns()
                }

                datos = json.dumps(informacion)

                # Guardar por 60 segundos
                cache.setex("univo:datos", 60, datos)
                estado = "MISS"

        except redis.RedisError:
            self.send_error(503, "Redis no disponible")
            return

        respuesta = datos.encode("utf-8")

        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(respuesta)))
        self.send_header("X-Redis-Cache", estado)
        self.send_header("Cache-Control", "no-store")
        self.end_headers()

        self.wfile.write(respuesta)


servidor = ThreadingHTTPServer(("0.0.0.0", 8000), Servidor)

print("API iniciada en el puerto 8000", flush=True)

servidor.serve_forever()
