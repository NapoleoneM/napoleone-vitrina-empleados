# Etapa 1: lista de rangos IP de Colombia, de las estadísticas públicas de
# LACNIC. Se descarga en cada construcción, así se actualiza sola al desplegar.
# Si la descarga falla o llega dañada, la construcción se detiene y el portal
# que está corriendo no se toca.
FROM python:3-alpine AS rangos
ADD https://ftp.lacnic.net/pub/stats/lacnic/delegated-lacnic-latest /tmp/lacnic.txt
ADD https://ftp.lacnic.net/pub/stats/lacnic/delegated-lacnic-latest.md5 /tmp/lacnic.md5
COPY docker/rangos_pais.py /tmp/rangos_pais.py
RUN python /tmp/rangos_pais.py /tmp/lacnic.txt /tmp/lacnic.md5 /tmp/paises-permitidos.conf CO

# Etapa 2: el portal
FROM nginx:alpine

# Limpiamos la configuración por defecto
RUN rm -rf /usr/share/nginx/html/*

# Copiamos tu carpeta public
COPY public/ /usr/share/nginx/html/

# Configuración del sitio y lista de países permitidos
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=rangos /tmp/paises-permitidos.conf /etc/nginx/geo/paises-permitidos.conf

# Prueba del bloqueo por país, para correrla antes de desplegar
COPY docker/probar-acceso.sh /usr/local/bin/probar-acceso
RUN chmod 755 /usr/local/bin/probar-acceso

EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
