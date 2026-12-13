"""Local self-signed TLS certificate manager for encrypted LAN WebSocket (wss://)."""

from __future__ import annotations

import datetime as dt
import hashlib
import ipaddress
import socket
import ssl
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID


class TLSManager:
    """Manages local X.509 certificate generation, fingerprint pinning, and SSLContext."""

    def __init__(self, certs_dir: Path) -> None:
        self._certs_dir = certs_dir
        self.cert_path = certs_dir / "server.crt"
        self.key_path = certs_dir / "server.key"

    def ensure_certificate(self, lan_ips: list[str] | None = None) -> tuple[Path, Path]:
        """Ensure a valid local self-signed ECDSA TLS certificate exists on disk."""
        self._certs_dir.mkdir(parents=True, exist_ok=True)
        if self.cert_path.is_file() and self.key_path.is_file():
            if self._is_certificate_usable():
                return self.cert_path, self.key_path

        self._generate_self_signed_cert(lan_ips or [])
        return self.cert_path, self.key_path

    def _is_certificate_usable(self) -> bool:
        try:
            cert = x509.load_pem_x509_certificate(self.cert_path.read_bytes())
            now = dt.datetime.now(dt.timezone.utc)
            return cert.not_valid_after_utc > (now + dt.timedelta(days=7))
        except Exception:
            return False

    def _generate_self_signed_cert(self, lan_ips: list[str]) -> None:
        private_key = ec.generate_private_key(ec.SECP256R1())
        hostname = socket.gethostname() or "pc-remote-host"
        subject = issuer = x509.Name(
            [
                x509.NameAttribute(NameOID.ORGANIZATION_NAME, "PC Remote Controller"),
                x509.NameAttribute(NameOID.COMMON_NAME, hostname),
            ]
        )

        san_entries: list[x509.GeneralName] = [
            x509.DNSName("localhost"),
            x509.DNSName(hostname),
            x509.IPAddress(ipaddress.IPv4Address("127.0.0.1")),
        ]
        for raw_ip in lan_ips:
            try:
                san_entries.append(x509.IPAddress(ipaddress.ip_address(raw_ip)))
            except ValueError:
                continue

        now = dt.datetime.now(dt.timezone.utc)
        cert = (
            x509.CertificateBuilder()
            .subject_name(subject)
            .issuer_name(issuer)
            .public_key(private_key.public_key())
            .serial_number(x509.random_serial_number())
            .not_valid_before(now - dt.timedelta(minutes=5))
            .not_valid_after(now + dt.timedelta(days=3650))
            .add_extension(
                x509.SubjectAlternativeName(san_entries),
                critical=False,
            )
            .add_extension(
                x509.BasicConstraints(ca=False, path_length=None),
                critical=True,
            )
            .sign(private_key, hashes.SHA256())
        )

        self.key_path.write_bytes(
            private_key.private_bytes(
                encoding=serialization.Encoding.PEM,
                format=serialization.PrivateFormat.PKCS8,
                encryption_algorithm=serialization.NoEncryption(),
            )
        )
        self.cert_path.write_bytes(cert.public_bytes(serialization.Encoding.PEM))

    def get_fingerprint_sha256(self) -> str:
        """Return uppercase colon-free SHA-256 DER fingerprint for client pinning."""
        if not self.cert_path.is_file():
            raise FileNotFoundError(f"Certificate not found at {self.cert_path}")
        cert = x509.load_pem_x509_certificate(self.cert_path.read_bytes())
        der_bytes = cert.public_bytes(serialization.Encoding.DER)
        return hashlib.sha256(der_bytes).hexdigest().upper()

    def build_server_ssl_context(self) -> ssl.SSLContext:
        """Build a hardened TLS 1.2+ server SSLContext."""
        if not self.cert_path.is_file() or not self.key_path.is_file():
            raise FileNotFoundError("TLS certificate/key missing; call ensure_certificate() first.")

        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.load_cert_chain(certfile=str(self.cert_path), keyfile=str(self.key_path))
        return context
