#!/bin/bash

echo "Provisioning DNS + FTP Server"

# 1. Global Variables 
DOMAIN_NAME="ieszaidinvergeles.org"
NS_HOSTNAME="ns.ieszaidinvergeles.org"
FTP_CNAME="ftp.ieszaidinvergeles.org"

SERVER_IP="192.168.56.101"
NETWORK_CIDR="192.168.56.0/24"
REVERSE_ZONE="56.168.192.in-addr.arpa"
IP_LAST_OCTET="101"

echo "Setting up server $NS_HOSTNAME ($SERVER_IP)"

# 2. INSTALL REQUIRED PACKAGES
apt-get update
apt-get install -y bind9 bind9utils bind9-doc vsftpd openssl

# Use IPv4 for BIND9
echo 'OPTIONS="-u bind -4"' > /etc/default/named

# 3. CONFIGURE DNS 
echo " Configuring DNS "

# named.conf.options
cat > /etc/bind/named.conf.options <<EOF
acl "trusted" {
    localhost;
    localnets;
    $NETWORK_CIDR;
};

options {
    directory "/var/cache/bind";

    listen-on { $SERVER_IP; 127.0.0.1; };
    listen-on-v6 { none; };

    allow-query { any; };
    allow-recursion { "trusted"; };

    forwarders {
        8.8.8.8;
        1.1.1.1;
    };

    dnssec-validation auto;
    auth-nxdomain no;
};
EOF

# named.conf.local
cat > /etc/bind/named.conf.local <<EOF
zone "$DOMAIN_NAME" {
    type master;
    file "/etc/bind/db.$DOMAIN_NAME";
};

zone "$REVERSE_ZONE" {
    type master;
    file "/etc/bind/db.$REVERSE_ZONE";
};
EOF

# Direct zone file
cat > /etc/bind/db.$DOMAIN_NAME <<EOF
\$TTL 604800
@   IN  SOA $NS_HOSTNAME. root.$DOMAIN_NAME. (
        2
        604800
        86400
        2419200
        604800
)
@                   IN NS $NS_HOSTNAME.
$NS_HOSTNAME.       IN A  $SERVER_IP
$FTP_CNAME.         IN CNAME $NS_HOSTNAME.
EOF

# Reverse zone file
cat > /etc/bind/db.$REVERSE_ZONE <<EOF
\$TTL 604800
@   IN  SOA $NS_HOSTNAME. root.$DOMAIN_NAME. (
        1
        604800
        86400
        2419200
        604800
)
@          IN NS $NS_HOSTNAME.
$IP_LAST_OCTET  IN PTR $NS_HOSTNAME.
EOF

# Check and restart DNS
named-checkconf
named-checkzone $DOMAIN_NAME /etc/bind/db.$DOMAIN_NAME
named-checkzone $REVERSE_ZONE /etc/bind/db.$REVERSE_ZONE
systemctl restart bind9

# 4. CONFIGURE FTP (VSFTPD)
echo " Configuring FTP "

# Create test users
useradd -m luis
useradd -m maria
useradd -m miguel

echo "luis:luis" | chpasswd
echo "maria:maria" | chpasswd
echo "miguel:miguel" | chpasswd

# Create test files
touch /home/luis/file1.txt /home/luis/file2.txt
chown luis:luis /home/luis/file*.txt

touch /home/maria/file1.txt /home/maria/file2.txt
chown maria:maria /home/maria/file*.txt

# Create SSL certificate
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/ssl/private/vsftpd.key \
    -out /etc/ssl/certs/vsftpd.pem \
    -subj "/C=ES/ST=Andalucia/L=Granada/O=IESZaidinVergeles/CN=$NS_HOSTNAME"

# Replace vsftpd.conf
mv /etc/vsftpd.conf /etc/vsftpd.conf.backup

cat > /etc/vsftpd.conf <<EOF
listen=YES
listen_ipv4=YES

ftpd_banner=Welcome to the FTP server of $DOMAIN_NAME
banner_file=/etc/vsftpd.banner

idle_session_timeout=720

local_max_rate=5000000
anon_max_rate=2000000

anonymous_enable=YES
anon_upload_enable=NO
anon_mkdir_write_enable=NO

local_enable=YES
write_enable=YES

chroot_local_user=YES
allow_writeable_chroot=YES
chroot_list_enable=YES
chroot_list_file=/etc/vsftpd.chroot_list

ssl_enable=YES
rsa_cert_file=/etc/ssl/certs/vsftpd.pem
rsa_private_key_file=/etc/ssl/private/vsftpd.key
allow_anon_ssl=NO
force_local_data_ssl=YES
force_local_logins_ssl=YES
require_ssl_reuse=NO

pam_service_name=vsftpd
tcp_wrappers=YES
userlist_enable=YES
userlist_deny=NO
EOF

# Anonymous alert message
echo "You are connected to the public FTP server of $DOMAIN_NAME" > /etc/vsftpd.banner

# Allow maria to be outside chroot list
echo "maria" > /etc/vsftpd.chroot_list

systemctl restart vsftpd

# 5. FINAL Configurations and tests
echo " Checking services "
systemctl status bind9 --no-pager
systemctl status vsftpd --no-pager

echo " Checking ports "
ss -tlpn | grep ":53"
ss -tlpn | grep ":21"

echo " Testing DNS "
dig @127.0.0.1 $NS_HOSTNAME
dig @127.0.0.1 $FTP_CNAME
dig @127.0.0.1 -x $SERVER_IP

echo " Provisioning Completed Successfully "
