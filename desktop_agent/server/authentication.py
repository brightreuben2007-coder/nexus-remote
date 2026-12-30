import hashlib
import json
import secrets
import ssl
import time
from datetime import UTC, datetime, timedelta

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec


def identity(directory):
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / "identity.pem"
    if not path.exists():
        key = ec.generate_private_key(ec.SECP256R1())
        subject = x509.Name(
            [x509.NameAttribute(x509.NameOID.COMMON_NAME, "NEXUS Remote")]
        )
        now = datetime.now(UTC)
        cert = (
            x509.CertificateBuilder()
            .subject_name(subject)
            .issuer_name(subject)
            .public_key(key.public_key())
            .serial_number(x509.random_serial_number())
            .not_valid_before(now - timedelta(minutes=5))
            .not_valid_after(now + timedelta(days=3650))
            .sign(key, hashes.SHA256())
        )
        pem = serialization.Encoding.PEM
        with path.open("xb") as stream:
            stream.write(cert.public_bytes(pem))
            stream.write(
                key.private_bytes(
                    pem, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()
                )
            )
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(path)
    cert = x509.load_pem_x509_certificate(path.read_bytes())
    return context, cert.fingerprint(hashes.SHA256()).hex()


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


class Registry:
    """Only accessed on the server event loop."""

    def __init__(self, directory):
        self.path = directory / "devices.json"
        self.devices = json.loads(self.path.read_text()) if self.path.exists() else {}
        self.refresh()

    def refresh(self):
        self.code = secrets.token_hex(8)
        self.expires = time.monotonic() + 120
        self.attempts = 0

    def save(self, devices):
        pending = self.path.with_suffix(".tmp")
        pending.write_text(json.dumps(devices))
        pending.replace(self.path)
        self.devices = devices

    def pair(self, code):
        if not self.code or time.monotonic() >= self.expires:
            raise PermissionError("EXPIRED")
        if not secrets.compare_digest(self.code, code):
            self.attempts += 1
            if self.attempts >= 5:
                self.code = None
            raise PermissionError("INVALID_CODE")
        self.code = None
        token = secrets.token_urlsafe(32)
        label = "Android " + secrets.token_hex(4).upper()
        while label in self.devices.values():
            label = "Android " + secrets.token_hex(4).upper()
        self.save({**self.devices, digest(token): label})
        return token, label

    def revoke(self, label):
        self.save({k: v for k, v in self.devices.items() if v != label})
