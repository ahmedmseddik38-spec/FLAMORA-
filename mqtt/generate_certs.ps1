# Generates CA + Server TLS certificates for Mosquitto using OpenSSL
param(
    [string]$OutDir = ".\certs",
    [string]$BrokerCN = "localhost"
)

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# 1. Root CA
openssl genrsa -out "$OutDir\ca.key" 4096
openssl req -x509 -new -nodes -key "$OutDir\ca.key" -sha256 -days 1825 -out "$OutDir\ca.crt" -subj "/CN=FLAMORA-Root-CA"

# 2. Broker Server Key & CSR
openssl genrsa -out "$OutDir\server.key" 2048
openssl req -new -key "$OutDir\server.key" -out "$OutDir\server.csr" -subj "/CN=$BrokerCN"

# 3. Sign Server Certificate
openssl x509 -req -in "$OutDir\server.csr" -CA "$OutDir\ca.crt" -CAkey "$OutDir\ca.key" -CAcreateserial -out "$OutDir\server.crt" -days 825 -sha256

Write-Host "Certificates generated in $OutDir. Copy ca.crt to ESP32 firmware and backend."
