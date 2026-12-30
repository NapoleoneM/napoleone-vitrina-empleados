#!/bin/sh
# Prueba el bloqueo por país dentro de un contenedor de prueba, antes de
# desplegar. Arranca nginx aquí mismo y simula visitas de distintos países
# con la cabecera X-Forwarded-For, como las manda Traefik.
# Uso: docker compose run --rm --no-deps --label traefik.enable=false vitrina_empleados probar-acceso

LISTA=/etc/nginx/geo/paises-permitidos.conf
FALLAS=0

# Nunca en el contenedor en línea: al final apaga nginx y tumbaría el portal
if pgrep -x nginx >/dev/null 2>&1; then
    echo "nginx ya está corriendo aquí. Esta prueba es para un contenedor nuevo"
    echo "(docker compose run ...), nunca para el que está en línea."
    exit 1
fi

nginx -t -q || exit 1
nginx

# Una IP de Colombia sacada de la propia lista (la primera del primer rango)
IP_CO=$(grep -m1 -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/' "$LISTA" | cut -d/ -f1)
IP_AFUERA=8.8.8.8

codigo() {
    # $1 = IP simulada, $2 = ruta. Imprime el código HTTP de la respuesta.
    wget -S -O /dev/null --header "X-Forwarded-For: $1" "http://127.0.0.1$2" 2>&1 \
        | grep -o 'HTTP/1\.[01] [0-9]*' | head -1 | cut -d' ' -f2
}

revisar() {
    # $1 = descripción, $2 = IP, $3 = ruta, $4 = código esperado
    obtenido=$(codigo "$2" "$3")
    if [ "$obtenido" = "$4" ]; then
        echo "  OK     $1 → $obtenido"
    else
        echo "  FALLA  $1 → $obtenido (se esperaba $4)"
        FALLAS=$((FALLAS + 1))
    fi
}

echo "Rangos de Colombia: $(grep -c ' 1;$' "$LISTA")  ·  IP de prueba de Colombia: $IP_CO"
revisar "Colombia: portada"                    "$IP_CO"     /             200
revisar "Colombia: ruta inventada"             "$IP_CO"     /.env         404
revisar "Afuera: portada, sin error"           "$IP_AFUERA" /             200
revisar "Afuera: ruta inventada, igual que acá" "$IP_AFUERA" /.env         404
revisar "Afuera: estilo de la página"          "$IP_AFUERA" /css/main.css 200
revisar "Afuera: robots.txt"                   "$IP_AFUERA" /robots.txt   200
revisar "La página de marca no se abre directo" "$IP_CO"     /inicio.html  404
revisar "Tampoco desde afuera"                 "$IP_AFUERA" /inicio.html  404

# Las dos portadas responden 200: lo que las distingue es el contenido. La de
# afuera no puede traer el nombre ni la dirección de ningún sistema.
PISTAS='erp\.|calculadora\.|flows\.|miestilo\.|auditoriachatcenter|inventariolocal|Portal Operativo|restringid|ubicaci'
revisar_contenido() {
    # $1 = descripción, $2 = IP, $3 = ruta, $4 = "portal" o "marca"
    cuerpo=$(wget -q -O - --header "X-Forwarded-For: $2" "http://127.0.0.1$3" 2>/dev/null)
    if [ -z "$cuerpo" ]; then
        obtenido=vacio
    elif echo "$cuerpo" | grep -qiE "$PISTAS"; then
        obtenido=portal
    else
        obtenido=marca
    fi
    if [ "$obtenido" = "$4" ]; then
        echo "  OK     $1 → $obtenido"
    else
        echo "  FALLA  $1 → $obtenido (se esperaba $4)"
        FALLAS=$((FALLAS + 1))
    fi
}
revisar_contenido "Colombia ve el portal"              "$IP_CO"     /             portal
revisar_contenido "Afuera ve solo la página de marca"  "$IP_AFUERA" /             marca
revisar_contenido "Afuera, pidiendo index.html"        "$IP_AFUERA" /index.html   marca
revisar_contenido "El JS no trae pistas"               "$IP_AFUERA" /js/main.js   marca

nginx -s quit
if [ "$FALLAS" -eq 0 ]; then
    echo "TODO BIEN: se puede desplegar."
else
    echo "HAY $FALLAS FALLAS: no despliegues."
    exit 1
fi
