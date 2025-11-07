# DNS and FTP Service Deployment with Vagrant  

**Author:** Mario Acosta Vargas  

**Date:** November 2025  

**Technology Stack:** Vagrant · Debian Bullseye · BIND9 · VSFTPD · OpenSSL



This project provides an automated deployment of a fully configured **DNS service (BIND9)** and **FTP/FTPS service (VSFTPD)** inside a Debian Bullseye virtual machine using **Vagrant** and **VirtualBox**.



The environment is provisioned through a single automated script (`bootstrap.sh`), which ensures consistent, repeatable, and reliable configuration across all deployments.



## Overview



The virtual machine includes:



- **Authoritative DNS service** for the domain `ieszaidinvergeles.org`, including:

  - Forward (A)

  - Reverse (PTR)

  - Alias (CNAME) records  

- **Secure FTP/FTPS service**, enabled through automatically generated TLS certificates.

- **Predefined system users** for FTP testing, with controlled directory isolation:

  - Chroot enforced for standard users.

  - Chroot exemption for the user *maria* (as required).

- **Non-interactive provisioning**, ensuring full reproducibility and no manual intervention.



This documentation describes the system architecture, deployment steps, validation procedures, and the locations where project-related screenshots must be stored.



---



# 1. Requirements



Install the following tools on your host machine:



- **Vagrant** → https://www.vagrantup.com/downloads  

- **VirtualBox** → https://www.virtualbox.org/wiki/Downloads  

- **Git** (optional) → https://git-scm.com/downloads  



---



# 2. Project Structure



```



project-folder/

│

├── Vagrantfile

├── config/

│   ├── assets/          

│   └── bootstrap.sh     



````



---



# 3. Server Configuration Summary



| Setting | Value | Description |

|--------|-------|-------------|

| **VM Box** | `debian/bullseye64` | Operating system |

| **Hostname** | `ns.ieszaidinvergeles.org` | DNS server hostname |

| **Domain (Zone)** | `ieszaidinvergeles.org` | Authoritative DNS zone |

| **FTP Alias** | `ftp.ieszaidinvergeles.org` | CNAME record |

| **IP Address** | `192.168.56.101` | Static private IP |

| **Reverse Zone** | `56.168.192.in-addr.arpa` | PTR lookup zone |

| **Users** | luis, maria, miguel | Test FTP users |

| **SSL Certificate** | Generated automatically | Required by FTPS |



This configuration is fully automated through the `bootstrap.sh` script.



---



# 4. Deploy the Server



### Step 1 — Start the virtual machine



```bash

vagrant up

```



![Virtual Machine Started Successfully](config/assets/exito.png)



### Step 2 — Access the machine



```bash

vagrant ssh

```



---



# 5. Verify DNS Server



### 5.1 - Check service status



```bash

sudo systemctl status bind9

```

![Bind9 Started Successfully](config/assets/bind9.png)

---



### 5.2 - Validate zone syntax



```bash

sudo named-checkzone ieszaidinvergeles.org /etc/bind/db.ieszaidinvergeles.org

sudo named-checkzone 56.168.192.in-addr.arpa /etc/bind/db.56.168.192.in-addr.arpa

```



---



### 5.3 - Local DNS test (A, CNAME, PTR)



#### A Record



```bash

dig @127.0.0.1 ns.ieszaidinvergeles.org

```



#### CNAME Record



```bash

dig @127.0.0.1 ftp.ieszaidinvergeles.org

```



#### Reverse Lookup



```bash

dig @127.0.0.1 -x 192.168.56.101

```



---



### 5.4 - External DNS resolution (forwarders)



```bash

dig @127.0.0.1 google.com

```



---



# 6. Verify FTP / FTPS Server



### 6.1 - Check VSFTPD status



```bash

sudo systemctl status vsftpd

```



![VSFTPD Started Successfully](config/assets/vsftpd.png)

---



---



### 6.2 - Connect using FileZilla (ANONYMOUS)



```bash

* Host: `ftp.ieszaidinvergeles.org`

* User: `anonymous`

* Password: *(empty)*

```

✅ Should allow **download**

❌ Should NOT allow **upload**



---



### 6.3 - Test user **luis**



* Can upload ✅

* Can download ✅

* Is JAILED to `/home/luis` ✅





---



### 6.4 - Test user **maria** (NOT jailed)



* Can upload ✅

* Can download ✅

* Can navigate outside her home ❗✅





*This is an important requirement for your assignment.*



---



### 6.5 - Test FTPS (SSL)



In FileZilla:


**Encryption → Require explicit FTP over TLS**



Expected:



✅ "TLS connection established"

✅ Certificate common name = `ns.ieszaidinvergeles.org`





---



# 7. How Everything Works



### ✅ DNS Server (BIND9)



Your VM contains:



* `named.conf.options` → global settings (recursion, ACLs, forwarders)

* `named.conf.local` → zone declarations

* `db.ieszaidinvergeles.org` → direct zone (A, SOA, NS, CNAME)

* `db.56.168.192.in-addr.arpa` → reverse zone (PTR)



The server is authoritative for both zones.



---



### ✅ FTP / FTPS Server (VSFTPD)



Users created automatically:

```

| User   | Password | Chroot?      |

| ------ | -------- | ------------ |

| luis   | luis     | ✅ jailed     |

| miguel | miguel   | ✅ jailed     |

| maria  | maria    | ❌ not jailed |

```

SSL Certificate created during provisioning:



```

/etc/ssl/private/vsftpd.key

/etc/ssl/certs/vsftpd.pem

```



FTPS is forced for local users for security reasons.



---



# 8. Troubleshooting



### DNS issues?



```bash

sudo journalctl -u bind9

named-checkconf

```



### FTPS issues?



* Make sure FileZilla uses: **Explicit FTP over TLS**

* Try restarting the service:



```bash

sudo systemctl restart vsftpd

```



---



# 9. Reapply Provisioning



If you edit files in the project:



```bash

vagrant provision

```



If you edit inside the VM:



```bash

sudo systemctl restart bind9

sudo systemctl restart vsftpd

```



---

