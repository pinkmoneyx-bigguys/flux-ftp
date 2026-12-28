"""SFTP server for the tests. python sftp.py <port> <folder>

demo/demo signs in with a password, code/demo is also asked for a one-time code (123456),
key signs in with one of the keys written next to the folder."""
import asyncio, base64, hashlib, hmac, os, struct, sys
import asyncssh

port, root = int(sys.argv[1]), sys.argv[2]
os.makedirs(root, exist_ok=True)
side = os.path.dirname(os.path.abspath(root))


def string(b):
    return struct.pack(">I", len(b)) + b


def ppk(key, comment="test", passphrase=None):
    """The key in PuTTY's own format, version 2."""
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    from cryptography.hazmat.primitives import serialization as s
    k = s.load_ssh_private_key(key.export_private_key("openssh"), None)
    pub = k.public_key().public_bytes(s.Encoding.Raw, s.PublicFormat.Raw)
    prv = k.private_bytes(s.Encoding.Raw, s.PrivateFormat.Raw, s.NoEncryption())
    public = string(b"ssh-ed25519") + string(pub)
    private = string(prv)
    enc = "none"
    if passphrase:
        enc = "aes256-cbc"
        pad = -len(private) % 16
        private += hashlib.sha1(private).digest()[:pad]
    mac_key = hashlib.sha1(b"putty-private-key-file-mac-key" + (passphrase or "").encode()).digest()
    data = b"".join(map(string, [b"ssh-ed25519", enc.encode(), comment.encode(), public, private]))
    mac = hmac.new(mac_key, data, hashlib.sha1).hexdigest()
    if passphrase:
        p = passphrase.encode()
        aes = (hashlib.sha1(b"\0\0\0\0" + p).digest() + hashlib.sha1(b"\0\0\0\1" + p).digest())[:32]
        e = Cipher(algorithms.AES(aes), modes.CBC(bytes(16))).encryptor()
        private = e.update(private) + e.finalize()

    def lines(b):
        t = base64.b64encode(b).decode()
        t = [t[i:i + 64] for i in range(0, len(t), 64)]
        return f"{len(t)}\r\n" + "\r\n".join(t)

    return (f"PuTTY-User-Key-File-2: ssh-ed25519\r\nEncryption: {enc}\r\nComment: {comment}\r\n"
            f"Public-Lines: {lines(public)}\r\nPrivate-Lines: {lines(private)}\r\nPrivate-MAC: {mac}\r\n")


def write(name, data):
    with open(os.path.join(side, name), "wb") as f:
        f.write(data if isinstance(data, bytes) else data.encode())


ed, rsa = asyncssh.generate_private_key("ssh-ed25519"), asyncssh.generate_private_key("ssh-rsa", key_size=2048)
write("id_ed", ed.export_private_key("openssh"))
write("id_ed_locked", ed.export_private_key("openssh", passphrase="secret"))
write("id_rsa", rsa.export_private_key("pkcs1-pem"))
write("id.ppk", ppk(ed))
write("id_locked.ppk", ppk(ed, passphrase="secret"))
allowed = asyncssh.import_authorized_keys((ed.export_public_key() + rsa.export_public_key()).decode())


class Server(asyncssh.SSHServer):
    def connection_made(self, conn):
        print("connection", flush=True)
        self.conn = conn

    def begin_auth(self, username):
        self.user = username
        if username == "key":
            self.conn.set_authorized_keys(allowed)
        return True

    def public_key_auth_supported(self):
        return self.user == "key"

    def password_auth_supported(self):
        return self.user == "demo"

    def validate_password(self, username, password):
        return password == "demo"

    def kbdint_auth_supported(self):
        return self.user == "code"

    def get_kbdint_challenge(self, username, lang, submethods):
        self.step = 0
        return "", "", "", [("Password: ", False)]

    def validate_kbdint_response(self, username, responses):
        self.step += 1
        if self.step == 1:
            return ("Two steps", "Look at your phone", "", [("Code: ", True)]) if responses == ["demo"] else False
        return responses == ["123456"]


class Files(asyncssh.SFTPServer):
    def __init__(self, chan):
        super().__init__(chan, chroot=root)


async def main():
    await asyncssh.create_server(Server, "127.0.0.1", port, sftp_factory=Files,
                                 server_host_keys=[asyncssh.generate_private_key("ssh-ed25519")])
    print("ready", flush=True)
    await asyncio.Event().wait()


asyncio.run(main())
