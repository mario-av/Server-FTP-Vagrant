#!/bin/bash

# Salir inmediatamente si un comando falla
set -e
# Mostrar cada comando que se ejecuta (útil para debug)
set -x

# ===================================================================
# 1. RECIBIR PARÁMETROS DEL VAGRANTFILE
# ===================================================================
# Estos valores vienen del bloque 'args' en Vagrantfile
DOMAIN_NAME="$1"      # ej: "miusuario.test"
NS_HOSTNAME="$2"      # ej: "ns.miusuario.test"
FTP_HOSTNAME="$3"     # ej: "ftp.miusuario.test"
FULL_IP="$4"          # ej: "192.168.56.101"
REVERSE_ZONE_NAME="$5" # ej: "56.168.192.in-addr.arpa"
IP_SUFFIX="$6"        # ej: "101" (último octeto)
BASE_NETWORK="$7"     # ej: "192.168.56"

# Variables calculadas
NETWORK_CIDR="$BASE_NETWORK.0/24" # ej: "192.168.56.0/24"
CONFIG_PATH="/vagrant/config/config-files/etc/bind" # Ruta a las plantillas

echo "--- PROVISIONANDO SERVIDOR: $NS_HOSTNAME ($FULL_IP) ---"
echo "--- DOMINIO: $DOMAIN_NAME ---"

# ===================================================================
# 2. INSTALACIÓN DE PAQUETES (BIND9 + VSFTPD)
# ===================================================================
echo "--- 2. Instalando paquetes: bind9, vsftpd, openssl ---"
apt-get update
# Instalamos DNS, FTP y utilidades (para el cert SSL)
apt-get install -y bind9 bind9utils bind9-doc vsftpd openssl

# Forzar BIND9 a usar solo IPv4 (buena práctica del script anterior)
echo 'OPTIONS="-u bind -4"' > /etc/default/named

# ===================================================================
# 3. CONFIGURACIÓN DE BIND9 (DNS)
# ===================================================================
echo "--- 3. Configurando BIND9 (DNS) ---"

# Copiamos las *plantillas* de configuración
cp "$CONFIG_PATH/named.conf.options.template" /etc/bind/named.conf.options
cp "$CONFIG_PATH/named.conf.local.template" /etc/bind/named.conf.local
cp "$CONFIG_PATH/db.domain.template" /etc/bind/db.$DOMAIN_NAME
cp "$CONFIG_PATH/db.reverse.template" /etc/bind/db.$REVERSE_ZONE_NAME

# --- Reemplazamos placeholders en los archivos copiados ---

# named.conf.options (para el ACL)
sed -i "s/%%NETWORK_CIDR%%/$NETWORK_CIDR/g" /etc/bind/named.conf.options
sed -i "s/%%FULL_IP%%/$FULL_IP/g" /etc/bind/named.conf.options

# named.conf.local (para las declaraciones de zona)
sed -i "s/%%DOMAIN_NAME%%/$DOMAIN_NAME/g" /etc/bind/named.conf.local
sed -i "s/%%REVERSE_ZONE_NAME%%/$REVERSE_ZONE_NAME/g" /etc/bind/named.conf.local

# db.domain (Zona Directa)
sed -i "s/%%DOMAIN_NAME%%/$DOMAIN_NAME/g" /etc/bind/db.$DOMAIN_NAME
sed -i "s/%%NS_HOSTNAME%%/$NS_HOSTNAME/g" /etc/bind/db.$DOMAIN_NAME
sed -i "s/%%FTP_HOSTNAME%%/$FTP_HOSTNAME/g" /etc/bind/db.$DOMAIN_NAME
sed -i "s/%%FULL_IP%%/$FULL_IP/g" /etc/bind/db.$DOMAIN_NAME

# db.reverse (Zona Inversa)
sed -i "s/%%DOMAIN_NAME%%/$DOMAIN_NAME/g" /etc/bind/db.$REVERSE_ZONE_NAME
sed -i "s/%%NS_HOSTNAME%%/$NS_HOSTNAME/g" /etc/bind/db.$REVERSE_ZONE_NAME
sed -i "s/%%IP_SUFFIX%%/$IP_SUFFIX/g" /etc/bind/db.$REVERSE_ZONE_NAME

# --- Verificamos la sintaxis de BIND9 ---
echo "--- 3.1 Verificando sintaxis de BIND9 ---"
named-checkconf /etc/bind/named.conf.options
named-checkconf /etc/bind/named.conf.local
named-checkzone $DOMAIN_NAME /etc/bind/db.$DOMAIN_NAME
named-checkzone $REVERSE_ZONE_NAME /etc/bind/db.$REVERSE_ZONE_NAME

# Reiniciamos BIND9
systemctl restart bind9

# ===================================================================
# 4. CONFIGURACIÓN DE VSFTPD (FTP)
# ===================================================================
echo "--- 4. Configurando VSFTPD (FTP) ---"

# --- 4.1 Crear usuarios de prueba ---
echo "--- 4.1 Creando usuarios FTP: luis, maria, miguel ---"
useradd -m luis
useradd -m maria
useradd -m miguel
echo "luis:luis" | chpasswd
echo "maria:maria" | chpasswd
echo "miguel:miguel" | chpasswd

# --- 4.2 Crear ficheros de prueba ---
touch /home/luis/luis1.txt /home/luis/luis2.txt
chown luis:luis /home/luis/luis*.txt
touch /home/maria/maria1.txt /home/maria/maria2.txt
chown maria:maria /home/maria/maria*.txt

# --- 4.3 Generar Certificado SSL para FTPS ---
# (La guía pide ubicarlo en /etc/ssl/certs/example.com.pem)
echo "--- 4.2 Generando certificado SSL ---"
SSL_CERT_PATH="/etc/ssl/certs"
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout "$SSL_CERT_PATH/$DOMAIN_NAME.key" \
    -out "$SSL_CERT_PATH/$DOMAIN_NAME.pem" \
    -subj "/C=ES/ST=Andalucia/L=Sevilla/O=Formacion/OU=SMR/CN=$NS_HOSTNAME"

# --- 4.4 Configurar VSFTPD ---
echo "--- 4.3 Configurando vsftpd.conf ---"

# Copiamos la plantilla de vsftpd
cp /vagrant/config/config-files/etc/vsftpd.conf.template /etc/vsftpd.conf
cp /vagrant/config/config-files/etc/vsftpd.banner.template /etc/vsftpd.banner

# Reemplazamos placeholders en los archivos
sed -i "s/%%DOMAIN_NAME%%/$DOMAIN_NAME/g" /etc/vsftpd.conf
sed -i "s/%%DOMAIN_NAME%%/$DOMAIN_NAME/g" /etc/vsftpd.banner
sed -i "s|%%SSL_CERT_PATH%%|$SSL_CERT_PATH/$DOMAIN_NAME.pem|g" /etc/vsftpd.conf
sed -i "s|%%SSL_KEY_PATH%%|$SSL_CERT_PATH/$DOMAIN_NAME.key|g" /etc/vsftpd.conf

# --- 4.5 Configurar Enjaulamiento (Chroot) ---
# (Maria NO estará enjaulada, el resto sí)
echo "--- 4.4 Configurando enjaulamiento (chroot) ---"
# Creamos el archivo de excepciones
touch /etc/vsftpd.chroot_list
# Añadimos a 'maria' a la lista de "no enjaulados"
echo "maria" > /etc/vsftpd.chroot_list

# Reiniciamos VSFTPD
systemctl restart vsftpd

# ===================================================================
# 5. VERIFICACIÓN FINAL
# ===================================================================
echo "--- 5. Verificando servicios ---"

# Comprobar estado
systemctl status bind9 --no-pager
systemctl status vsftpd --no-pager

# Comprobar puertos
ss -tlpn | grep ':53' # DNS
ss -tlpn | grep ':21' # FTP

# --- Pruebas de resolución DNS ---
echo "--- 5.1 Probando DNS (Local, CNAME y Reverso) ---"
dig @127.0.0.1 $NS_HOSTNAME
dig @127.0.0.1 $FTP_HOSTNAME  # Prueba del CNAME
dig @127.0.0.1 -x $FULL_IP    # Prueba de zona inversa

echo "--- ¡PROVISIÓN COMPLETADA! ---"