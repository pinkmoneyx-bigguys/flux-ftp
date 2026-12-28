"""FTP server for the tests. python server.py <port> <folder> [tls|implicit|legacy|slow|limit|active]"""
import sys, os, datetime, warnings
warnings.filterwarnings("ignore")
from pyftpdlib.authorizers import DummyAuthorizer
from pyftpdlib.handlers import FTPHandler, TLS_FTPHandler, ThrottledDTPHandler
from pyftpdlib.servers import ThreadedFTPServer

port, root, mode = int(sys.argv[1]), sys.argv[2], (sys.argv[3] if len(sys.argv) > 3 else "plain")
os.makedirs(root, exist_ok=True)
auth = DummyAuthorizer()
auth.add_user("demo", "demo", root, perm="elradfmwMT")
auth.add_anonymous(root, perm="elradfmwMT")

def cert(path):
    from cryptography import x509
    from cryptography.x509.oid import NameOID
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    key = ec.generate_private_key(ec.SECP256R1())
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "localhost")])
    now = datetime.datetime.utcnow()
    c = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
         .serial_number(1).not_valid_before(now - datetime.timedelta(days=1))
         .not_valid_after(now + datetime.timedelta(days=30)).sign(key, hashes.SHA256()))
    with open(path, "wb") as f:
        f.write(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
        f.write(c.public_bytes(serialization.Encoding.PEM))

base = TLS_FTPHandler if mode in ("tls", "implicit") else FTPHandler
class H(base):
    authorizer = auth
    banner = "Flux test server"
if mode in ("tls", "implicit"):
    pem = os.path.join(os.path.dirname(os.path.abspath(root)), f"cert-{port}.pem")
    cert(pem)
    H.certfile = pem
    H.tls_control_required = H.tls_data_required = True
if mode == "tls":  # shows whether the data connection resumes the TLS session of the control one
    from pyftpdlib.handlers import TLS_DTPHandler
    class T(TLS_DTPHandler):
        def handle_ssl_established(self):
            from OpenSSL.SSL import _lib; print("reused", bool(_lib.SSL_session_reused(self.socket._ssl)), flush=True)
            super().handle_ssl_established()
    H.dtp_handler = T
if mode == "implicit":
    class H(H):
        def handle(self):
            self.secure_connection(self.ssl_context)
        def handle_ssl_established(self):
            super().handle()
if mode == "legacy":  # an old server: LIST only, Windows-1251
    H.encoding = "cp1251"
    H.proto_cmds = {k: v for k, v in FTPHandler.proto_cmds.items() if k not in ("MLSD", "MLST", "EPSV", "FEAT", "MFMT")}
if mode == "active":  # refuses passive mode
    H.proto_cmds = {k: v for k, v in FTPHandler.proto_cmds.items() if k not in ("PASV", "EPSV")}
if mode == "slow":
    class D(ThrottledDTPHandler):
        read_limit = write_limit = int(os.environ.get("RATE", 1500000))
    H.dtp_handler = D
srv = ThreadedFTPServer(("127.0.0.1", port), H)
if mode == "limit":
    srv.max_cons_per_ip = 1
print("ready", port, mode, flush=True)
srv.serve_forever()
