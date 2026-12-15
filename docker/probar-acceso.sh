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
revisar "Colombia ve el portal"                   "$IP_CO"     /                 200
revisar "Colombia: ruta inventada da 404"         "$IP_CO"     /.env             404
revisar "Afuera no ve el portal"                  "$IP_AFUERA" /                 403
revisar "Afuera no ve index.html"                 "$IP_AFUERA" /index.html       403
revisar "Afuera: ruta inventada también bloqueada" "$IP_AFUERA" /.env             403
revisar "Afuera ve el estilo de la página de aviso" "$IP_AFUERA" /css/main.css    200
revisar "Afuera ve robots.txt"                    "$IP_AFUERA" /robots.txt       200
revisar "La página de aviso no se abre directo"   "$IP_CO"     /acceso-restringido.html 404

# El 403 debe traer la página de aviso, no la de nginx. wget no muestra el
# cuerpo de un error: se pide con curl o, si no está, con una petición directa.
cuerpo_afuera() {
    if command -v curl >/dev/null 2>&1; then
        curl -s -H "X-Forwarded-For: $IP_AFUERA" http://127.0.0.1/
    else
        printf 'GET / HTTP/1.0\r\nHost: localhost\r\nX-Forwarded-For: %s\r\n\r\n' "$IP_AFUERA" \
            | nc 127.0.0.1 80
    fi
}
if cuerpo_afuera | grep -q 'Acceso restringido'; then
    echo "  OK     Afuera ve la página de acceso restringido"
else
    echo "  FALLA  Afuera no ve la página de acceso restringido"
    FALLAS=$((FALLAS + 1))
fi

nginx -s quit
if [ "$FALLAS" -eq 0 ]; then
    echo "TODO BIEN: se puede desplegar."
else
    echo "HAY $FALLAS FALLAS: no despliegues."
    exit 1
fi
