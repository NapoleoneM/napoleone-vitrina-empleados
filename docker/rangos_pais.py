"""Arma la lista de rangos IP de un país para el bloque geo de nginx.

Fuente: las estadísticas oficiales de LACNIC (el registro de direcciones IP de
América Latina), que dicen a qué país se asignó cada bloque de direcciones.

Uso: python rangos_pais.py <archivo_lacnic> <archivo_md5> <salida> CO [CO ...]

Falla (y con eso falla la construcción de la imagen, sin tocar el portal que
está corriendo) si el archivo llegó dañado o si la lista sale sospechosamente
corta: una lista vacía dejaría a todo el mundo por fuera.
"""

import hashlib
import ipaddress
import re
import sys

# Colombia tiene millones de direcciones IPv4; menos de esto indica un archivo raro
MINIMO_DIRECCIONES_IPV4 = 1_000_000


def leer_md5_esperado(ruta_md5):
    with open(ruta_md5, encoding="ascii", errors="replace") as f:
        coincidencia = re.search(r"\b[0-9a-fA-F]{32}\b", f.read())
    if not coincidencia:
        sys.exit("El archivo .md5 de LACNIC no trae una suma reconocible.")
    return coincidencia.group(0).lower()


def rangos(lineas, paises):
    ipv4, ipv6 = [], []
    for linea in lineas:
        if not linea or linea.startswith("#"):
            continue
        campos = linea.split("|")
        if len(campos) < 7 or campos[1] not in paises:
            continue
        tipo, inicio, valor, estado = campos[2], campos[3], campos[4], campos[6]
        if estado not in ("allocated", "assigned"):
            continue
        if tipo == "ipv4":
            primera = ipaddress.IPv4Address(inicio)
            ultima = primera + int(valor) - 1
            ipv4.extend(ipaddress.summarize_address_range(primera, ultima))
        elif tipo == "ipv6":
            ipv6.append(ipaddress.IPv6Network(f"{inicio}/{valor}"))
    return list(ipaddress.collapse_addresses(ipv4)), list(ipaddress.collapse_addresses(ipv6))


def main():
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    ruta_datos, ruta_md5, ruta_salida, *paises = sys.argv[1:]

    with open(ruta_datos, "rb") as f:
        contenido = f.read()
    if hashlib.md5(contenido).hexdigest() != leer_md5_esperado(ruta_md5):
        sys.exit("El archivo de LACNIC no coincide con su suma MD5: llegó dañado o incompleto.")

    ipv4, ipv6 = rangos(contenido.decode("ascii", errors="replace").splitlines(), set(paises))
    direcciones = sum(red.num_addresses for red in ipv4)
    if direcciones < MINIMO_DIRECCIONES_IPV4:
        sys.exit(f"Solo salieron {direcciones} direcciones IPv4 para {paises}: se detiene por seguridad.")

    with open(ruta_salida, "w", encoding="utf-8") as f:
        f.write(f"# Rangos de {' '.join(paises)} según LACNIC. Generado al construir la imagen.\n")
        for red in ipv4 + ipv6:
            f.write(f"{red} 1;\n")
    print(f"Rangos de {' '.join(paises)}: {len(ipv4)} IPv4 ({direcciones} direcciones) y {len(ipv6)} IPv6.")


if __name__ == "__main__":
    main()
